// lib/payslip_page.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_style.dart';
import 'AppSession.dart';

/// Phiếu lương của nhân viên: xem theo TUẦN (đầy đủ chi tiết) hoặc THÁNG (chỉ tổng).
/// Quán trả lương theo tuần, nên tháng = các tuần kết thúc (Chủ nhật) trong tháng đó.
/// Mỗi phiếu hiện CẢ HAI số liệu:
///  - LƯƠNG DỰ KIẾN: tính theo lịch làm ĐÃ CHỐT CUỐI CÙNG trong tuần (đã gồm các
///    ca đổi/pass thành công), bất kể đã đến ngày làm hay đã chấm công hay chưa.
///  - LƯƠNG THỰC TẾ: tính theo GIỜ CHẤM CÔNG THẬT, chỉ tính các ca đã chấm công.
///    Đây mới là số tiền cuối cùng được trả.
class PayslipPage extends StatefulWidget {
  const PayslipPage({super.key});

  @override
  State<PayslipPage> createState() => _PayslipPageState();
}

class _PayslipPageState extends State<PayslipPage> {
  static const _green = Color(0xFF2E7D32);
  static const _orange = Color(0xFFE65100);
  static const _amber = Color(0xFFEF6C00);
  static const _amberBg = Color(0xFFFFF3E0);

  static const _thu = [
    'Thứ Hai', 'Thứ Ba', 'Thứ Tư', 'Thứ Năm', 'Thứ Sáu', 'Thứ Bảy', 'Chủ nhật'
  ];

  bool _monthly = false;
  int _tuan = 0; // -8 .. 0
  int _thang = 0; // -5 .. 0
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _week;
  Map<String, dynamic>? _month;
  int _reqId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ---------- tiện ích ----------
  String _two(int n) => n.toString().padLeft(2, '0');

  String _dm(DateTime d) => '${_two(d.day)}/${_two(d.month)}';

  /// 6 -> "6", 5.83 -> "5.83", 12.50 -> "12.5"
  String _h(num v) {
    var s = v.toStringAsFixed(2);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  String _money(num v) => '${vnd(v)} đ';

  String _caName(String maca) {
    switch (maca) {
      case 'ca_sang':
        return 'Ca sáng';
      case 'ca_chieu':
        return 'Ca chiều';
      case 'ca_trua':
        return 'Ca trưa';
      case 'ca_toi':
        return 'Ca tối';
      default:
        final t = maca.replaceAll('_', ' ').trim();
        return t.isEmpty ? maca : t[0].toUpperCase() + t.substring(1);
    }
  }

  String _hm(dynamic t) {
    if (t == null) return '--:--';
    final s = '$t';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  // ---------- tải dữ liệu ----------
  Future<void> _load() async {
    final id = ++_reqId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.rpc(
        _monthly ? 'nv_luong_thang' : 'nv_luong_tuan',
        params: {
          'p_sdt': AppSession.sdt,
          'p_password': AppSession.password,
          if (_monthly) 'p_thang': _thang else 'p_tuan': _tuan,
        },
      );
      if (!mounted || id != _reqId) return;
      final m = Map<String, dynamic>.from(res as Map);
      setState(() {
        if (_monthly) {
          _month = m;
        } else {
          _week = m;
        }
      });
    } catch (e) {
      if (mounted && id == _reqId) setState(() => _error = errText(e));
    } finally {
      if (mounted && id == _reqId) setState(() => _loading = false);
    }
  }

  void _move(int delta) {
    setState(() {
      if (_monthly) {
        _thang = (_thang + delta).clamp(-5, 0);
      } else {
        _tuan = (_tuan + delta).clamp(-8, 0);
      }
    });
    _load();
  }

  void _setMode(bool monthly) {
    if (monthly == _monthly) return;
    setState(() => _monthly = monthly);
    _load();
  }

  // ---------- giao diện ----------
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Phiếu lương'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: SegmentedButton<bool>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: false, label: Text('Theo tuần')),
                    ButtonSegment(value: true, label: Text('Theo tháng')),
                  ],
                  selected: {_monthly},
                  onSelectionChanged: (s) => _setMode(s.first),
                ),
              ),
              _navigator(),
              Expanded(child: _content()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navigator() {
    final canBack = _monthly ? _thang > -5 : _tuan > -8;
    final canNext = _monthly ? _thang < 0 : _tuan < 0;

    String label;
    if (_monthly) {
      final m = _month;
      label = m == null
          ? 'Tháng'
          : 'Tháng ${m['thang']}/${m['nam']}${_thang == 0 ? ' (tháng này)' : ''}';
    } else {
      final w = _week;
      if (w == null) {
        label = 'Tuần';
      } else {
        final a = DateTime.parse('${w['tu_ngay']}');
        final b = DateTime.parse('${w['den_ngay']}');
        final tag = _tuan == 0
            ? ' (tuần này)'
            : _tuan == -1
            ? ' (tuần trước)'
            : '';
        label = 'Tuần ${_dm(a)} – ${_dm(b)}$tag';
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: _monthly ? 'Tháng trước' : 'Tuần trước',
            icon: const Icon(Icons.chevron_left),
            onPressed: (canBack && !_loading) ? () => _move(-1) : null,
          ),
          Expanded(
            child: Text(label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppStyle.ink)),
          ),
          IconButton(
            tooltip: _monthly ? 'Tháng sau' : 'Tuần sau',
            icon: const Icon(Icons.chevron_right),
            onPressed: (canNext && !_loading) ? () => _move(1) : null,
          ),
        ],
      ),
    );
  }

  Widget _content() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppStyle.danger)),
              const SizedBox(height: 12),
              FilledButton(
                style:
                FilledButton.styleFrom(backgroundColor: AppStyle.primary),
                onPressed: _load,
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }
    if (_monthly) {
      final m = _month;
      return m == null ? const SizedBox.shrink() : _monthView(m);
    }
    final w = _week;
    return w == null ? const SizedBox.shrink() : _weekView(w);
  }

  // ---------- THEO THÁNG: chỉ tổng giờ và tiền nhận ----------
  Widget _monthView(Map<String, dynamic> m) {
    final tong = m['tong_nhan'] as num;
    final gio = m['tong_gio'] as num;
    final tongDk = (m['tong_nhan_dukien'] as num?) ?? tong;
    final gioDk = (m['tong_gio_dukien'] as num?) ?? gio;
    final tam = m['tam_tinh'] == true;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // LƯƠNG DỰ KIẾN: theo lịch đã chốt, trước khi trừ hao hụt đi muộn/vắng
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _amberBg,
            borderRadius: BorderRadius.circular(AppStyle.radius),
            border: Border.all(color: _amber),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Lương dự kiến (theo lịch đã chốt)',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: Color(0xFFE65100))),
              const SizedBox(height: 4),
              Text('${_money(tongDk)} · ${_h(gioDk)} giờ',
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppStyle.ink)),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // LƯƠNG THỰC TẾ: theo giờ chấm công, số tiền sẽ được trả
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppStyle.primary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Lương thực tế (theo giờ chấm công)',
                        style: TextStyle(color: Colors.white70)),
                  ),
                  if (tam) _chip('Tạm tính', const Color(0xFFFFB74D)),
                ],
              ),
              const SizedBox(height: 6),
              Text(_money(tong),
                  style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              const SizedBox(height: 16),
              const Text('Tổng giờ làm',
                  style: TextStyle(color: Colors.white70)),
              const SizedBox(height: 2),
              Text('${_h(gio)} giờ',
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Colors.white)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(AppStyle.radius),
          ),
          child: Text(
            'Tổng hợp từ ${m['so_tuan']} tuần kết thúc trong tháng '
                '(quán trả lương theo tuần).'
                '${tam ? ' Có tuần chưa kết thúc nên số liệu là tạm tính.' : ''}'
                ' Dự kiến tính theo lịch đã chốt, thực tế tính theo giờ chấm công '
                '(có thể thấp hơn nếu đi muộn/vắng). Muốn xem chi tiết từng khoản, '
                'chuyển sang "Theo tuần".',
            style: const TextStyle(fontSize: 13, color: AppStyle.soft),
          ),
        ),
      ],
    );
  }

  // ---------- THEO TUẦN: đầy đủ chi tiết ----------
  Widget _weekView(Map<String, dynamic> w) {
    final tong = w['tong_nhan'] as num;
    final tienCa = w['tien_ca'] as num;
    final phucap = w['phucap'] as num;
    final thuong = w['thuong'] as num;
    final phat = w['phat'] as num;
    final gio = w['tong_gio'] as num;
    final rate = w['luongtheogio'] as num;
    final ghichu = w['ghichu'];
    final ca = (w['ca'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final pass = (w['pass_ca'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    // Lương dự kiến: theo lịch đã chốt cuối cùng của tuần (sau pass ca)
    final tongDk = (w['tong_nhan_dukien'] as num?) ?? tong;
    final tienCaDk = (w['tien_ca_dukien'] as num?) ?? tienCa;
    final gioDk = (w['tong_gio_dukien'] as num?) ?? gio;
    final soCaDk = w['so_ca_dukien'] ?? w['so_ca'];

    // nhãn trạng thái phiếu lương
    Widget status;
    if (w['tam_tinh'] == true) {
      status = _chip('Tạm tính', const Color(0xFFFFB74D));
    } else if (w['trangthai'] == 'da_tra') {
      status = _chip('Đã trả', const Color(0xFF81C784));
    } else if (w['trangthai'] == 'chua_tra') {
      status = _chip('Chưa trả', const Color(0xFFFFB74D));
    } else {
      status = _chip('Chưa chốt', Colors.white54);
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Thẻ LƯƠNG DỰ KIẾN: theo lịch làm đã chốt cuối cùng (sau pass ca),
        // không phụ thuộc đã chấm công hay chưa.
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _amberBg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _amber),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.event_available, size: 18, color: Color(0xFFE65100)),
                  SizedBox(width: 6),
                  Text('Lương dự kiến',
                      style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE65100))),
                ],
              ),
              const SizedBox(height: 4),
              Text(_money(tongDk),
                  style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: AppStyle.ink)),
              const SizedBox(height: 6),
              Text(
                'Tính theo lịch đã chốt cuối cùng của tuần này (đã gồm ca đổi/pass '
                    'thành công) · ${_h(gioDk)} giờ · $soCaDk ca',
                style: const TextStyle(fontSize: 12, color: AppStyle.ink),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // Thẻ LƯƠNG THỰC TẾ (số tiền sẽ được trả): theo giờ chấm công thật
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppStyle.primary,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text('Lương thực tế (theo chấm công)',
                        style: TextStyle(color: Colors.white70)),
                  ),
                  status,
                ],
              ),
              const SizedBox(height: 6),
              Text(_money(tong),
                  style: const TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.bold,
                      color: Colors.white)),
              const SizedBox(height: 14),
              Row(
                children: [
                  _stat('Tổng giờ', '${_h(gio)} giờ'),
                  _stat('Số ca', '${w['so_ca']}'),
                  _stat('Ngày làm', '${w['so_ngay']}'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Các khoản (dựa trên số liệu thực tế - số tiền sẽ được trả)
        _card('Các khoản (lương thực tế)', [
          _line('Lương ca (${_h(gio)} giờ)', _money(tienCa)),
          _line('Phụ cấp', '+ ${_money(phucap)}'),
          _line('Thưởng', '+ ${_money(thuong)}'),
          _line('Tiền phạt', '- ${_money(phat)}',
              valueColor: phat > 0 ? AppStyle.danger : null),
          const Divider(height: 20),
          _line('Tổng nhận', _money(tong), bold: true),
          if (tienCaDk != tienCa) ...[
            const SizedBox(height: 4),
            Text(
              'Nếu đi làm đủ đúng lịch đã chốt: lương ca dự kiến '
                  '${_money(tienCaDk)} (chênh lệch do đi muộn/về sớm/vắng/chưa đến ngày làm).',
              style: const TextStyle(fontSize: 11, color: AppStyle.soft),
            ),
          ],
          if (ghichu != null && '$ghichu'.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('Ghi chú: $ghichu',
                style: const TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: AppStyle.soft)),
          ],
          const SizedBox(height: 6),
          Text('Lương giờ hiện tại: ${_money(rate)}/giờ. '
              'Tiền ca = số giờ × lương giờ × hệ số ca.',
              style: const TextStyle(fontSize: 11, color: AppStyle.soft)),
        ]),
        const SizedBox(height: 12),

        // Chi tiết ca
        _card('Chi tiết ca làm', [
          if (ca.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('Chưa có ca làm nào trong tuần này.',
                  style: TextStyle(color: AppStyle.soft)),
            )
          else
            for (final c in ca) _shiftRow(c),
        ]),

        // Pass ca (nếu có)
        if (pass.isNotEmpty) ...[
          const SizedBox(height: 12),
          _card('Pass ca', [
            for (final p in pass) _passRow(p),
          ]),
        ],
      ],
    );
  }

  Widget _shiftRow(Map<String, dynamic> c) {
    final d = DateTime.parse('${c['ngaylam']}');
    final gio = c['sogiolam'] as num;
    final he = c['hesoca'] as num;
    final tien = c['tien'] as num;

    String cc;
    Color ccColor;
    switch (c['chamcong']) {
      case 'dung_gio':
        cc = 'Đúng giờ';
        ccColor = _green;
        break;
      case 'di_muon':
        cc = 'Đi muộn';
        ccColor = _orange;
        break;
      case 've_som':
        cc = 'Về sớm';
        ccColor = _orange;
        break;
      case 'vang':
        cc = 'Vắng';
        ccColor = AppStyle.danger;
        break;
      default:
        cc = c['co_chamcong'] == true ? 'Đang làm' : 'Chưa chấm công';
        ccColor = AppStyle.soft;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${_thu[d.weekday - 1]} ${_dm(d)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, color: AppStyle.ink)),
                const SizedBox(height: 2),
                Text(
                  '${_caName('${c['maca']}')} · ${_hm(c['giovao'])}–${_hm(c['giora'])}'
                      '${he != 1 ? ' · hệ số x${_h(he)}' : ''}',
                  style: const TextStyle(fontSize: 12, color: AppStyle.soft),
                ),
                const SizedBox(height: 3),
                Text(cc,
                    style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: ccColor)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${_h(gio)} giờ',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: AppStyle.ink)),
              const SizedBox(height: 2),
              Text(_money(tien),
                  style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _passRow(Map<String, dynamic> p) {
    final d = DateTime.parse('${p['ngaylam']}');
    final mine = p['huong'] == 'nho_lam_ho';
    final who = '${p['doi_tac']}';
    final lydo = p['lydo'];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(mine ? Icons.call_made : Icons.call_received,
              size: 18, color: AppStyle.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${_dm(d)} · ${_caName('${p['maca']}')}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w600, color: AppStyle.ink),
                ),
                Text(
                  mine ? 'Bạn nhờ $who làm thay' : 'Bạn làm thay $who',
                  style: const TextStyle(fontSize: 13, color: AppStyle.ink),
                ),
                if (lydo != null && '$lydo'.trim().isNotEmpty)
                  Text('Lý do: $lydo',
                      style: const TextStyle(
                          fontSize: 12,
                          fontStyle: FontStyle.italic,
                          color: AppStyle.soft)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- thành phần nhỏ ----------
  Widget _chip(String text, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(text,
        style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: Color(0xFF3E2723))),
  );

  Widget _stat(String label, String value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
        const SizedBox(height: 2),
        Text(value,
            style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: Colors.white)),
      ],
    ),
  );

  Widget _card(String title, List<Widget> children) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(AppStyle.radius),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 15,
                color: AppStyle.primary)),
        const SizedBox(height: 8),
        ...children,
      ],
    ),
  );

  Widget _line(String label, String value,
      {bool bold = false, Color? valueColor}) {
    final style = TextStyle(
      fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
      fontSize: bold ? 16 : 14,
      color: AppStyle.ink,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(value, style: style.copyWith(color: valueColor ?? AppStyle.ink)),
        ],
      ),
    );
  }
}