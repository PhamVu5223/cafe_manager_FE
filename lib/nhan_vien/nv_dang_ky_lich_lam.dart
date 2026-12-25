import 'package:flutter/material.dart';

import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';
import '../for_all/fa_bang_dang_luoi.dart';

class ShiftRegisterPage extends StatefulWidget {
  const ShiftRegisterPage({super.key});

  @override
  State<ShiftRegisterPage> createState() => _ShiftRegisterPageState();
}

class _ShiftRegisterPageState extends State<ShiftRegisterPage> {
  bool _loading = true;
  bool _saving = false;
  String? _error;

  String _tuNgay = '';
  String _denNgay = '';
  String _trangThai = 'trong'; // trong | du_kien | da_chot (cả tuần)
  List<Map<String, dynamic>> _ca = [];
  Map<String, String> _mine = {};

  final Set<String> _draft = {};

  // Lịch cố định: các (thứ, ca) hệ thống tự đăng ký mỗi tuần, và đang bật hay tắt
  List<Map<String, dynamic>> _coDinh = [];
  bool _coDinhBat = false;
  bool _coDinhBusy = false; // đang lưu / bật / tắt, khóa nút tránh bấm đúp

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Quản lý đã chốt hết: nhân viên không được sửa nữa.
  bool get _locked => _trangThai == 'da_chot';

  /// Có thay đổi chưa lưu không (so sánh lựa chọn trên màn hình với bản trên server).
  bool get _dirty {
    final saved = _mine.keys.toSet();
    return saved.length != _draft.length || !saved.containsAll(_draft);
  }

  List<String> get _days {
    final d0 = DateTime.tryParse(_tuNgay);
    if (d0 == null) return [];
    return List.generate(7, (i) => isoOf(d0.add(Duration(days: i))));
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final m = Map<String, dynamic>.from(
          await callRpc('nv_lich_quan', {'p_tuan': 1}) as Map);
      // Lịch cố định: lỗi (vd server chưa nâng cấp) thì coi như chưa có, trang vẫn dùng được
      Map<String, dynamic> cd = {'ca': [], 'bat': false};
      try {
        cd = Map<String, dynamic>.from(
            await callRpc('nv_xem_lich_co_dinh') as Map);
      } catch (_) {
        // bỏ qua: không có lịch cố định thì vẫn đăng ký tay bình thường
      }
      final toi = m['toi'] as int;
      // chỉ giữ đăng ký của chính mình, bỏ đăng ký của người khác
      final dk = asList(m['dang_ky']).where((x) => x['manhansu'] == toi).toList();
      final mine = <String, String>{};
      for (final x in dk) {
        if (x['manhansu'] == toi) mine['${x['ngaylam']}|${x['maca']}'] = '${x['trangthai']}';
      }
      if (!mounted) return;
      setState(() {
        _tuNgay = '${m['tu_ngay']}';
        _denNgay = '${m['den_ngay']}';
        _trangThai = '${m['trangthai']}';
        _ca = asList(m['ca']);
        _mine = mine;
        _draft
          ..clear()
          ..addAll(mine.keys);
        _coDinh = asList(cd['ca']);
        _coDinhBat = cd['bat'] == true;
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final list = _draft.map((k) {
        final p = k.split('|');
        return {'ngaylam': p[0], 'maca': p[1]};
      }).toList();
      final r = Map<String, dynamic>.from(
          await callRpc('nv_luu_lich_tuan_sau', {'p_ca': list}) as Map);
      if (!mounted) return;
      showMsg(
          context,
          r['thongbao'] == true
              ? 'Đã lưu lịch và gửi thông báo cho quản lý'
              : 'Lịch không có thay đổi mới');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static const _tenThu = ['', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];

  /// Mô tả ngắn lịch cố định, ví dụ "T2 Ca sáng, T4 Ca tối".
  String get _moTaCoDinh {
    final ds = [..._coDinh]..sort((a, b) {
        final t = (a['thu'] as int).compareTo(b['thu'] as int);
        return t != 0 ? t : '${a['maca']}'.compareTo('${b['maca']}');
      });
    return ds
        .map((x) => '${_tenThu[x['thu'] as int]} ${caName('${x['maca']}')}')
        .join(', ');
  }

  /// Lấy các ô đang chọn trên bảng, quy về (thứ, ca) rồi lưu làm lịch cố định.
  Future<void> _luuCoDinh() async {
    if (_coDinhBusy) return;
    // Chỉ lưu ca do mình ĐĂNG KÝ. Ca quản lý đã chốt thì không lấy làm lịch cố định
    final dangKy = _locked
        ? <String>[]
        : _draft.where((k) => _mine[k] != 'da_chot').toList();
    if (dangKy.isEmpty) {
      // Không có ca đăng ký để lưu: dùng lại lịch cố định đã lưu trước đó (nếu có)
      if (_coDinh.isNotEmpty) {
        await _chayCoDinh(() => callRpc('nv_bat_lich_co_dinh', {'p_bat': true}),
            'Đã bật lại lịch cố định đã lưu');
        return;
      }
      showMsg(
          context,
          _locked
              ? 'Lịch tuần sau đã chốt. Sang tuần mới, hãy chọn ca trên bảng rồi bật lịch cố định'
              : 'Hãy chọn các ca trên bảng trước khi bật lịch cố định');
      return;
    }
    final ca = dangKy.map((k) {
      final p = k.split('|');
      // weekday: 1 = thứ Hai ... 7 = Chủ nhật, khớp với cách server lưu
      return {'thu': DateTime.parse(p[0]).weekday, 'maca': p[1]};
    }).toList();
    final ok = await confirmDialog(context,
        title: 'Bật lịch cố định?',
        message: 'Lưu các ca bạn đăng ký trên bảng để những tuần sau khỏi phải chọn lại. '
            'Sáng thứ Hai hằng tuần, hệ thống tự đăng ký các ca này cho tuần kế tiếp '
            '(nếu bạn chưa tự đăng ký), quản lý vẫn chốt lịch như thường. '
            'Bạn có thể tắt bất cứ lúc nào.',
        okText: 'Bật');
    if (!ok || !mounted) return;
    await _chayCoDinh(() => callRpc('nv_luu_lich_co_dinh', {'p_ca': ca}),
        'Đã lưu và bật lịch cố định');
  }

  /// Công tắc: bật = lưu các ca mình đăng ký trên bảng làm lịch cố định; tắt = ngừng tự đăng ký (vẫn giữ lịch đã lưu).
  Future<void> _batTatCoDinh(bool bat) => bat
      ? _luuCoDinh()
      : _chayCoDinh(() => callRpc('nv_bat_lich_co_dinh', {'p_bat': false}),
          'Đã tắt, hệ thống sẽ không tự đăng ký nữa');

  /// Gọi server, tải lại lịch cố định, báo kết quả.
  Future<void> _chayCoDinh(Future<dynamic> Function() goi, String okMsg) async {
    setState(() => _coDinhBusy = true);
    try {
      await goi();
      final cd = Map<String, dynamic>.from(
          await callRpc('nv_xem_lich_co_dinh') as Map);
      if (!mounted) return;
      setState(() {
        _coDinh = asList(cd['ca']);
        _coDinhBat = cd['bat'] == true;
      });
      showMsg(context, okMsg);
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => _coDinhBusy = false);
    }
  }

  /// Chạm vào một ô: chọn / bỏ chọn ca của mình.
  void _tapCell(String day, String maca) {
    if (_locked) {
      showMsg(context, 'Quản lý đã chốt lịch tuần sau, bạn không thể sửa');
      return;
    }
    final key = '$day|$maca';
    if (_mine[key] == 'da_chot') {
      showMsg(context, 'Ca này đã được chốt, không thể bỏ. Hãy dùng Pass ca.');
      return;
    }
    setState(() {
      if (!_draft.remove(key)) _draft.add(key);
    });
  }

  /// Trong ô chỉ hiện chữ "Bạn" nếu mình đang chọn ca đó (theo lựa chọn hiện tại trên màn hình).
  List<GridPerson> _people(String day, String maca) {
    final key = '$day|$maca';
    final out = <GridPerson>[];
    if (_draft.contains(key)) {
      final st = _mine[key];
      // tên mình hiển thị là "Bạn" cho dễ nhận ra
      const ten = 'Bạn';
      out.insert(
          0,
          GridPerson(
              ten,
              st == 'da_chot'
                  ? kGreen
                  : st == 'da_dang_ky'
                  ? kAmber
                  : AppStyle.primary,
              bold: true));
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Đăng ký lịch tuần sau'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(_error!, _load)
          : _content(),
      bottomNavigationBar:
      (_loading || _error != null || _locked) ? null : _saveBar(),
    );
  }

  Widget _content() {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CardBox(
            child: Row(
              children: [
                const Icon(Icons.event_available, color: AppStyle.primary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tuần ${dm(_tuNgay)} - ${dm(_denNgay)}',
                          style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 16, color: AppStyle.ink)),
                      const SizedBox(height: 2),
                      Text(
                        _locked
                            ? 'Quản lý đã chốt lịch tuần này.'
                            : 'Chạm vào ô để chọn hoặc bỏ ca của bạn, rồi bấm Lưu. Bạn chỉ thấy ca của mình.',
                        style: const TextStyle(color: AppStyle.soft, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (!_locked)
            const InfoBanner(
                'Lịch chưa được quản lý chốt chỉ là lịch tạm thời và có thể thay đổi. '
                    'Chỉ ca màu xanh (đã chốt) mới là lịch chính thức.'),
          const SizedBox(height: 10),
          const Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              _Dot(AppStyle.primary, 'Bạn đang chọn (chưa lưu)'),
              _Dot(kAmber, 'Chờ chốt'),
              _Dot(kGreen, 'Đã chốt'),
            ],
          ),
          const SizedBox(height: 10),
          WeekGrid(
            days: _days,
            ca: _ca,
            peopleOf: _people,
            onCellTap: _tapCell,
            // tô nền ô mà mình đang đăng ký
            highlight: (d, m) => _draft.contains('$d|$m'),
          ),
          const SizedBox(height: 16),
          _theCoDinh(),
        ],
      ),
    );
  }

  /// Thẻ "Lịch cố định": lưu lựa chọn trên bảng làm lịch mỗi tuần, bật / tắt tự đăng ký.
  Widget _theCoDinh() {
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.event_repeat, color: AppStyle.primary),
              const SizedBox(width: 12),
              const Expanded(
                child: Text('Lịch cố định mỗi tuần',
                    style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 15,
                        color: AppStyle.ink)),
              ),
              // Công tắc bật / tắt; bật là lưu luôn các ca trên bảng
              Switch(
                value: _coDinhBat,
                onChanged: _coDinhBusy ? null : _batTatCoDinh,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _coDinh.isEmpty
                ? 'Chưa có. Chọn các ca trên bảng rồi bật công tắc '
                    'để hệ thống tự đăng ký giống vậy mỗi tuần.'
                : '${_coDinhBat ? 'Đang bật' : 'Đã tắt'}: $_moTaCoDinh',
            style: const TextStyle(color: AppStyle.soft, fontSize: 13),
          ),
          if (_coDinhBat)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                  'Sáng thứ Hai hệ thống tự đăng ký tuần kế tiếp nếu bạn chưa tự đăng ký. '
                      'Muốn đổi lịch cố định: chọn lại ca trên bảng, tắt rồi bật lại công tắc.',
                  style: TextStyle(color: AppStyle.soft, fontSize: 12)),
            ),
        ],
      ),
    );
  }

  /// Thanh dưới: số ca đã chọn + nút lưu.
  Widget _saveBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        decoration: const BoxDecoration(
          color: Colors.white,
          boxShadow: [BoxShadow(color: Color(0x1F000000), blurRadius: 8, offset: Offset(0, -2))],
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Đã chọn ${_draft.length} ca',
                      style: const TextStyle(fontWeight: FontWeight.w700, color: AppStyle.ink)),
                  Text(
                    _dirty ? 'Có thay đổi chưa lưu' : 'Đã lưu, chờ quản lý chốt',
                    style: TextStyle(
                        fontSize: 12, color: _dirty ? AppStyle.danger : AppStyle.soft),
                  ),
                ],
              ),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppStyle.primary,
                minimumSize: const Size(0, 48),
              ),
              onPressed: (_dirty && !_saving) ? _save : null,
              icon: _saving
                  ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send),
              label: const Text('Lưu và gửi quản lý'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Chấm màu + chữ chú thích.
class _Dot extends StatelessWidget {
  const _Dot(this.color, this.text);
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
      const SizedBox(width: 6),
      Text(text, style: const TextStyle(fontSize: 12, color: AppStyle.ink)),
    ]);
  }
}