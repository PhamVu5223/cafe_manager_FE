import 'package:flutter/material.dart';

import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import 'ad_chon_thoi_diem_vo_hieu_hoa.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';


class AdminDeleteRequestsPage extends StatefulWidget {
  const AdminDeleteRequestsPage({super.key});

  @override
  State<AdminDeleteRequestsPage> createState() =>
      _AdminDeleteRequestsPageState();
}

class _AdminDeleteRequestsPageState extends State<AdminDeleteRequestsPage> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _ds = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  String _when(dynamic iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    return '${_two(d.day)}/${_two(d.month)} ${_two(d.hour)}:${_two(d.minute)}';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc('ad_ds_yeucau_xoa');
      if (!mounted) return;
      setState(() => _ds = asList(res));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Hộp thoại có ô ghi chú; trả về ghi chú (có thể rỗng) hoặc null nếu hủy.
  Future<String?> _confirm(Map<String, dynamic> y,
      {required bool agree}) async {
    final ctl = TextEditingController();
    final conTk = y['con_tai_khoan'] == true;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(agree
            ? (conTk ? 'Vô hiệu hóa ${y['ten']}?' : 'Đóng yêu cầu?')
            : 'Từ chối yêu cầu?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              agree
                  ? (conTk
                  ? 'Tài khoản ${y['ten']} (${y['sdt']}) sẽ bị VÔ HIỆU HÓA: chỉ còn xem được '
                  'phiếu lương, các ca sắp tới bị hủy. Dữ liệu được giữ nguyên, '
                  'có thể kích hoạt lại ở trang Quản lý tài khoản.'
                  : 'Tài khoản này không còn, chỉ đóng yêu cầu.')
                  : 'Tài khoản ${y['ten']} được giữ nguyên, quản lý đã gửi sẽ nhận thông báo.',
              style: const TextStyle(fontSize: 13),
            ),
            if (!agree) ...[
              const SizedBox(height: 10),
              TextField(
                controller: ctl,
                maxLength: 200,
                minLines: 1,
                maxLines: 3,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  hintText: 'Ghi chú cho quản lý (không bắt buộc)',
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: agree ? AppStyle.danger : AppStyle.primary),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(agree ? (conTk ? 'Vô hiệu hóa' : 'Đóng') : 'Từ chối'),
          ),
        ],
      ),
    );
    final note = ctl.text.trim();
    ctl.dispose();
    return ok == true ? note : null;
  }

  Future<void> _handle(Map<String, dynamic> y, bool agree) async {
    String? note;
    String? ngayCuoi; // ngày làm việc cuối cùng nếu admin chọn hẹn (null = ngay lập tức)
    if (agree && y['con_tai_khoan'] == true) {
      // Đồng ý xóa: cho admin chọn vô hiệu ngay hoặc hẹn đến hết một ngày
      final c = await showDisableDialog(context,
          name: '${y['ten']}', phone: '${y['sdt']}', title: 'Đồng ý vô hiệu hóa?');
      if (c == null || !mounted) return;
      ngayCuoi = c.iso;
      note = '';
    } else {
      note = await _confirm(y, agree: agree);
      if (note == null || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await callRpc('ad_xuly_yeucau_xoa', {
        'p_mayeucau': y['mayeucau'],
        'p_dongy': agree,
        'p_ghichu': note,
        if (ngayCuoi != null) 'p_ngay_cuoi': ngayCuoi,
      });
      if (!mounted) return;
      showMsg(
          context,
          !agree
              ? 'Đã từ chối yêu cầu.'
              : (ngayCuoi == null
              ? 'Đã vô hiệu hóa tài khoản ${y['ten']}.'
              : 'Đã hẹn vô hiệu hóa ${y['ten']} sau ngày ${ngayVN(ngayCuoi)}.'));
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: const Text('Yêu cầu xóa tài khoản'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading && _ds.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _ds.isEmpty) return ErrorView(_error!, _load);

    final cho = _ds.where((y) => y['trangthai'] == 'cho_xu_ly').toList();
    final xong = _ds.where((y) => y['trangthai'] != 'cho_xu_ly').toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text('Đang chờ (${cho.length})',
              style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: AppStyle.ink)),
          const SizedBox(height: 8),
          if (cho.isEmpty) const EmptyNote('Không có yêu cầu nào đang chờ.'),
          for (final y in cho) _card(y),
          const SectionTitle('Đã xử lý (60 ngày gần đây)'),
          if (xong.isEmpty) const EmptyNote('Chưa có yêu cầu nào.'),
          for (final y in xong) _card(y),
        ],
      ),
    );
  }

  Widget _statusChip(String? s) {
    switch (s) {
      case 'da_xoa':
        return const StatusChip('Đã vô hiệu hóa', kGreen);
      case 'tu_choi':
        return const StatusChip('Đã từ chối', AppStyle.soft);
      default:
        return const StatusChip('Chờ xử lý', kAmber);
    }
  }

  Widget _card(Map<String, dynamic> y) {
    final waiting = y['trangthai'] == 'cho_xu_ly';
    final conTk = y['con_tai_khoan'] == true;
    final note = '${y['ghichu_xuly'] ?? ''}'.trim();
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${y['ten']}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: AppStyle.ink)),
              ),
              _statusChip(y['trangthai'] as String?),
            ],
          ),
          const SizedBox(height: 2),
          Text('${y['sdt']}',
              style: const TextStyle(color: AppStyle.soft, fontSize: 13)),
          const SizedBox(height: 6),
          Text(
            'Quản lý ${y['nguoi_gui'] ?? '(đã bị xóa)'} đề nghị xóa • ${_when(y['ngaygui'])}',
            style: const TextStyle(fontSize: 13, color: AppStyle.ink),
          ),
          const SizedBox(height: 2),
          Text('Lý do: ${y['lydo']}', style: const TextStyle(fontSize: 13)),
          if (!waiting && note.isNotEmpty)
            Text('Ghi chú: $note',
                style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
          if (waiting && !conTk)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text('Tài khoản này không còn.',
                  style: TextStyle(fontSize: 12, color: AppStyle.soft)),
            ),
          if (waiting)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => _handle(y, false),
                      child: const Text('Từ chối'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: AppStyle.danger),
                      onPressed: _busy ? null : () => _handle(y, true),
                      child: Text(conTk ? 'Vô hiệu hóa' : 'Đóng yêu cầu'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}