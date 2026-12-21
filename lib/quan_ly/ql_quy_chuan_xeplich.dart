import 'package:flutter/material.dart';

import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';

class QuyDinhXepLichPage extends StatefulWidget {
  const QuyDinhXepLichPage({super.key});

  @override
  State<QuyDinhXepLichPage> createState() => _QuyDinhXepLichPageState();
}

/// Trạng thái đang chỉnh sửa của 1 dòng (1 nhân viên) trên bảng.
class _Dong {
  _Dong({
    required this.manhansu,
    required this.ten,
    required this.gioToiDa,
    required this.choPhepCaGay,
    required this.choPhepXuyenCa,
  });
  final int manhansu;
  final String ten;
  final TextEditingController gioToiDa;
  bool choPhepCaGay;
  bool choPhepXuyenCa;
  bool luuGioDangCho = false; // đang gọi RPC lưu giờ cho dòng này

  void dispose() => gioToiDa.dispose();
}

class _QuyDinhXepLichPageState extends State<QuyDinhXepLichPage> {
  bool _loading = true;
  String? _error;
  final List<_Dong> _dong = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final d in _dong) {
      d.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc('ql_ds_quydinh_xeplich');
      if (!mounted) return;
      final ds = asList(res);
      setState(() {
        for (final d in _dong) {
          d.dispose();
        }
        _dong
          ..clear()
          ..addAll(ds.map((n) => _Dong(
            manhansu: n['manhansu'] as int,
            ten: '${n['ten']}',
            gioToiDa: TextEditingController(
                text: n['gio_toi_da_tuan'] == null ? '' : '${n['gio_toi_da_tuan']}'),
            choPhepCaGay: n['cho_phep_ca_gay'] != false,
            choPhepXuyenCa: n['cho_phep_xuyen_ca'] != false,
          )));
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save(_Dong d) async {
    final raw = d.gioToiDa.text.trim();
    double? gio;
    if (raw.isNotEmpty) {
      gio = double.tryParse(raw);
      if (gio == null || gio <= 0) {
        showMsg(context, 'Giờ tối đa/tuần phải là số lớn hơn 0 (hoặc để trống để dùng mức chung)');
        return;
      }
    }
    setState(() => d.luuGioDangCho = true);
    try {
      await callRpc('ql_dat_quydinh_xeplich', {
        'p_manhansu': d.manhansu,
        'p_gio_toi_da_tuan': gio,
        'p_cho_phep_ca_gay': d.choPhepCaGay,
        'p_cho_phep_xuyen_ca': d.choPhepXuyenCa,
      });
      if (!mounted) return;
      showMsg(context, 'Đã lưu quy định cho ${d.ten}');
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => d.luuGioDangCho = false);
    }
  }

  /// Tích ✓/✗ lưu ngay, không cần bấm nút riêng.
  Future<void> _toggle(_Dong d, {bool? caGay, bool? xuyenCa}) async {
    setState(() {
      if (caGay != null) d.choPhepCaGay = caGay;
      if (xuyenCa != null) d.choPhepXuyenCa = xuyenCa;
    });
    await _save(d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Quy định xếp lịch'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? ErrorView(_error!, _load)
          : RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const InfoBanner(
                'Dùng cho "Xếp lịch tự động": mỗi tối thứ 5, hệ thống tự bù '
                    'các ca còn thiếu người của tuần sau, chỉ chọn người thỏa '
                    'đúng quy định dưới đây của họ. Tích ✓/✗ lưu ngay; ô giờ gõ '
                    'xong bấm nút lưu ở cuối dòng (để trống = dùng mức chung, mặc định 48 giờ). '
                    'Mức này áp dụng cả khi nhân viên tự đăng ký, quản lý xếp tay và nhận pass ca.'),
            const SizedBox(height: 10),
            _bang(),
          ],
        ),
      ),
    );
  }

  Widget _bang() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
        border: Border.all(color: AppStyle.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingTextStyle: const TextStyle(fontWeight: FontWeight.w700, color: AppStyle.ink),
          columns: const [
            DataColumn(label: Text('Nhân viên')),
            DataColumn(label: Text('Giờ tối đa/tuần')),
            DataColumn(label: Text('Ca gãy'), tooltip: '1 ngày làm 2 ca cách quãng'),
            DataColumn(label: Text('Xuyên ca'), tooltip: '2 ca liền nhau, không nghỉ'),
            DataColumn(label: Text('')),
          ],
          rows: [
            for (final d in _dong)
              DataRow(cells: [
                DataCell(Text(d.ten)),
                DataCell(SizedBox(
                  width: 90,
                  child: TextField(
                    controller: d.gioToiDa,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      isDense: true,
                      border: OutlineInputBorder(),
                      hintText: 'Không giới hạn',
                    ),
                    onSubmitted: (_) => _save(d),
                  ),
                )),
                DataCell(Checkbox(
                  value: d.choPhepCaGay,
                  activeColor: AppStyle.primary,
                  onChanged: (v) => _toggle(d, caGay: v ?? true),
                )),
                DataCell(Checkbox(
                  value: d.choPhepXuyenCa,
                  activeColor: AppStyle.primary,
                  onChanged: (v) => _toggle(d, xuyenCa: v ?? true),
                )),
                DataCell(
                  d.luuGioDangCho
                      ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2))
                      : IconButton(
                    tooltip: 'Lưu giờ tối đa',
                    icon: const Icon(Icons.save, size: 20, color: AppStyle.primary),
                    onPressed: () => _save(d),
                  ),
                ),
              ]),
          ],
        ),
      ),
    );
  }
}