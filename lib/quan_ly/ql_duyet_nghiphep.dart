import 'package:flutter/material.dart';

import '../for_all/fa_app_style.dart';
import '../for_all/fa_app_session.dart';
import '../for_all/fa_widget_nghiphep_passca.dart';

/// Quản lý: duyệt nghỉ phép và xem các yêu cầu pass ca của nhân viên.
class ManagerLeavePage extends StatelessWidget {
  /// initialTab: 0 = Duyệt nghỉ phép, 1 = Pass ca (dùng khi mở từ thông báo).
  const ManagerLeavePage({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      initialIndex: initialTab,
      length: 2,
      child: Scaffold(
        backgroundColor: AppStyle.background,
        appBar: AppBar(
          title: const Text('Nghỉ phép & Pass ca'),
          backgroundColor: AppStyle.primary,
          foregroundColor: Colors.white,
          bottom: const TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Color(0xCCFFFFFF),
            indicatorColor: Colors.white,
            tabs: [Tab(text: 'Duyệt nghỉ phép'), Tab(text: 'Pass ca')],
          ),
        ),
        body: const TabBarView(children: [_LeaveApproveTab(), _PassViewTab()]),
      ),
    );
  }
}

// =====================================================================
// Duyệt nghỉ phép
// =====================================================================
class _LeaveApproveTab extends StatefulWidget {
  const _LeaveApproveTab();

  @override
  State<_LeaveApproveTab> createState() => _LeaveApproveTabState();
}

class _LeaveApproveTabState extends State<_LeaveApproveTab> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _ds = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc('ql_ds_nghiphep');
      if (!mounted) return;
      setState(() => _ds = asList(res));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handle(Map<String, dynamic> x, bool duyet) async {
    final ctl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(duyet ? 'Duyệt đơn nghỉ phép?' : 'Từ chối đơn nghỉ phép?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${x['ten']}: ${ngayVN('${x['tungay']}')} - ${ngayVN('${x['denngay']}')} '
                  '(${x['songay']} ngày)',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (duyet)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  'Các ca đã xếp của nhân viên trong thời gian nghỉ (chưa chấm công) sẽ bị hủy.',
                  style: TextStyle(fontSize: 13, color: AppStyle.soft),
                ),
              ),
            const SizedBox(height: 10),
            TextField(
              controller: ctl,
              maxLength: 200,
              minLines: 1,
              maxLines: 3,
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                hintText: 'Ghi chú (không bắt buộc)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Đóng')),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: duyet ? kGreen : AppStyle.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(duyet ? 'Duyệt' : 'Từ chối'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final res = await callRpc('ql_xuly_nghiphep', {
        'p_ma': x['manghiphep'],
        'p_duyet': duyet,
        'p_ghichu': ctl.text.trim(),
      }) as Map;
      if (!mounted) return;
      final huy = res['so_ca_huy'] ?? 0;
      showMsg(
          context,
          duyet
              ? 'Đã duyệt. Đã hủy $huy ca trong thời gian nghỉ.'
              : 'Đã từ chối đơn.');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _ds.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _ds.isEmpty) return ErrorView(_error!, _load);

    final cho = _ds.where((x) => x['trangthai'] == 'cho_duyet').toList();
    final xong = _ds.where((x) => x['trangthai'] != 'cho_duyet').toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          SectionTitleFirst('Chờ duyệt (${cho.length})'),
          if (cho.isEmpty) const EmptyNote('Không có đơn nào đang chờ.'),
          for (final x in cho) _card(x, canAct: true),
          const SectionTitle('Đã xử lý (60 ngày gần đây)'),
          if (xong.isEmpty) const EmptyNote('Chưa có đơn nào.'),
          for (final x in xong) _card(x, canAct: false),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> x, {required bool canAct}) {
    final note = '${x['ghichu_xuly'] ?? ''}'.trim();
    final by = '${x['nguoi_xuly'] ?? ''}'.trim();
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('${x['ten']}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, color: AppStyle.ink)),
              ),
              leaveChip(x['trangthai'] as String?),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${ngayVN('${x['tungay']}')} - ${ngayVN('${x['denngay']}')} • ${x['songay']} ngày',
            style: const TextStyle(fontSize: 13, color: AppStyle.ink),
          ),
          const SizedBox(height: 2),
          Text('Lý do: ${x['lydo']}',
              style: const TextStyle(fontSize: 13, color: AppStyle.soft)),
          if (!canAct && by.isNotEmpty)
            Text('Xử lý bởi $by${note.isEmpty ? '' : ' • $note'}',
                style: const TextStyle(fontSize: 12, color: AppStyle.soft)),
          if (canAct)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => _handle(x, false),
                      child: const Text('Từ chối'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(backgroundColor: kGreen),
                      onPressed: _busy ? null : () => _handle(x, true),
                      child: const Text('Duyệt'),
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

/// Tiêu đề mục đầu tiên (không cách lề trên nhiều).
class SectionTitleFirst extends StatelessWidget {
  const SectionTitleFirst(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8),
      child: Text(text,
          style: const TextStyle(
              fontSize: 15, fontWeight: FontWeight.w700, color: AppStyle.ink)),
    );
  }
}

// =====================================================================
// Xem yêu cầu pass ca
// =====================================================================
class _PassViewTab extends StatefulWidget {
  const _PassViewTab();

  @override
  State<_PassViewTab> createState() => _PassViewTabState();
}

class _PassViewTabState extends State<_PassViewTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _ds = [];
  String _filter = 'all'; // all | cho | xong

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc('ql_ds_pass_ca');
      if (!mounted) return;
      setState(() => _ds = asList(res));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isWaiting(Map<String, dynamic> y) =>
      y['trangthai'] == 'cho_nguoi_nhan' && y['het_han'] != true;

  @override
  Widget build(BuildContext context) {
    if (_loading && _ds.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _ds.isEmpty) return ErrorView(_error!, _load);

    final shown = _ds.where((y) {
      if (_filter == 'cho') return _isWaiting(y);
      if (_filter == 'xong') return y['trangthai'] == 'hoan_tat';
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const InfoBanner(
              'Nhân viên tự pass ca cho nhau. Khi người nhận đồng ý, lịch làm '
                  'tự cập nhật. Đây là danh sách để quản lý theo dõi.'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              for (final f in const [
                ('all', 'Tất cả'),
                ('cho', 'Đang chờ'),
                ('xong', 'Đã đổi ca'),
              ])
                ChoiceChip(
                  label: Text(f.$2),
                  selected: _filter == f.$1,
                  onSelected: (_) => setState(() => _filter = f.$1),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (shown.isEmpty) const EmptyNote('Không có yêu cầu nào.'),
          for (final y in shown) _card(y),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> y) {
    final lydo = '${y['lydo'] ?? ''}'.trim();
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${caName('${y['maca']}')} • ${thuNgay('${y['ngaylam']}')}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppStyle.ink),
                ),
              ),
              passChip(y),
            ],
          ),
          const SizedBox(height: 4),
          Text('${hm(y['giobatdau'])} - ${hm(y['gioketthuc'])}',
              style: const TextStyle(fontSize: 13, color: AppStyle.soft)),
          const SizedBox(height: 6),
          Row(
            children: [
              Flexible(
                child: Text('${y['nguoi_gui']}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child: Icon(Icons.arrow_forward, size: 16, color: AppStyle.soft),
              ),
              Flexible(
                child: Text('${y['nguoi_nhan']}',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          if (lydo.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Lý do: $lydo', style: const TextStyle(fontSize: 13)),
          ],
        ],
      ),
    );
  }
}