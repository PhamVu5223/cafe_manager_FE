// lib/leave_shift_page.dart
import 'package:flutter/material.dart';

import 'app_style.dart';
import 'AppSession.dart';
import 'leave_shift_widgets.dart';

/// Nhân viên: xin nghỉ phép và pass ca.
/// - Nghỉ phép: từ 3 ngày liên tiếp, không nằm trong tuần sau. Quản lý duyệt.
/// - Pass ca: chỉ ca ĐÃ CHỐT của tuần sau. Người nhận đồng ý thì lịch tự chuyển sang họ.
class LeaveShiftPage extends StatelessWidget {
  /// initialTab: 0 = Nghỉ phép, 1 = Pass ca (dùng khi mở từ thông báo).
  const LeaveShiftPage({super.key, this.initialTab = 0});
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
            tabs: [Tab(text: 'Nghỉ phép'), Tab(text: 'Pass ca')],
          ),
        ),
        body: const TabBarView(children: [_LeaveTab(), _PassTab()]),
      ),
    );
  }
}

// =====================================================================
// Tab nghỉ phép
// =====================================================================
class _LeaveTab extends StatefulWidget {
  const _LeaveTab();

  @override
  State<_LeaveTab> createState() => _LeaveTabState();
}

class _LeaveTabState extends State<_LeaveTab> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String _tuanSauTu = '';
  String _tuanSauDen = '';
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
      final res = await callRpc('nv_ds_nghiphep') as Map;
      if (!mounted) return;
      setState(() {
        _tuanSauTu = '${res['tuan_sau_tu']}';
        _tuanSauDen = '${res['tuan_sau_den']}';
        _ds = asList(res['ds']);
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _request() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final range = await showDateRangePicker(
      context: context,
      firstDate: today,
      lastDate: today.add(const Duration(days: 365)),
      helpText: 'Chọn khoảng ngày nghỉ',
      saveText: 'Chọn',
    );
    if (range == null || !mounted) return;

    final tu = isoOf(range.start);
    final den = isoOf(range.end);
    final soNgay = range.end.difference(range.start).inDays + 1;
    if (soNgay < 3) {
      showMsg(context, 'Nghỉ phép phải từ 3 ngày liên tiếp trở lên.');
      return;
    }
    if (soNgay > 30) {
      showMsg(context, 'Mỗi đơn nghỉ phép tối đa 30 ngày.');
      return;
    }
    // chuỗi ngày dạng yyyy-MM-dd so sánh được theo thứ tự chữ
    if (_tuanSauTu.isNotEmpty &&
        tu.compareTo(_tuanSauDen) <= 0 &&
        den.compareTo(_tuanSauTu) >= 0) {
      showMsg(
          context,
          'Không xin nghỉ phép trong tuần sau (${dm(_tuanSauTu)} - ${dm(_tuanSauDen)}). '
              'Muốn đổi ca tuần sau, hãy dùng Pass ca.');
      return;
    }

    final lydo = await _askReason(tu, den, soNgay);
    if (lydo == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await callRpc('nv_xin_nghiphep', {
        'p_tungay': tu,
        'p_denngay': den,
        'p_lydo': lydo,
      });
      if (!mounted) return;
      showMsg(context, 'Đã gửi đơn nghỉ phép cho quản lý.');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _askReason(String tu, String den, int soNgay) {
    final ctl = TextEditingController();
    String? err;
    return showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: const Text('Xin nghỉ phép'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${ngayVN(tu)} đến ${ngayVN(den)} ($soNgay ngày)',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              TextField(
                controller: ctl,
                autofocus: true,
                minLines: 2,
                maxLines: 4,
                maxLength: 200,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  hintText: 'Lý do nghỉ',
                  errorText: err,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Hủy')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
              onPressed: () {
                if (ctl.text.trim().length < 5) {
                  setD(() => err = 'Lý do tối thiểu 5 ký tự');
                  return;
                }
                Navigator.pop(ctx, ctl.text.trim());
              },
              child: const Text('Gửi quản lý'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _cancel(Map<String, dynamic> x) async {
    final ok = await confirmDialog(context,
        title: 'Hủy đơn nghỉ phép?',
        message:
        'Đơn ${dm('${x['tungay']}')} - ${dm('${x['denngay']}')} sẽ bị hủy.',
        okText: 'Hủy đơn',
        danger: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await callRpc('nv_huy_nghiphep', {'p_ma': x['manghiphep']});
      if (!mounted) return;
      showMsg(context, 'Đã hủy đơn.');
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

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          InfoBanner('Nghỉ phép phải từ 3 ngày liên tiếp trở lên và không nằm '
              'trong tuần sau (${_tuanSauTu.isEmpty ? '' : '${dm(_tuanSauTu)} - ${dm(_tuanSauDen)}'}). '
              'Quản lý sẽ duyệt đơn của bạn.'),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: AppStyle.primary,
                padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: _busy ? null : _request,
            icon: const Icon(Icons.event_busy),
            label: const Text('Xin nghỉ phép'),
          ),
          const SectionTitle('Đơn của tôi'),
          if (_ds.isEmpty) const EmptyNote('Bạn chưa có đơn nghỉ phép nào.'),
          for (final x in _ds) _leaveCard(x),
        ],
      ),
    );
  }

  Widget _leaveCard(Map<String, dynamic> x) {
    final note = '${x['ghichu_xuly'] ?? ''}'.trim();
    return CardBox(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${ngayVN('${x['tungay']}')} - ${ngayVN('${x['denngay']}')}',
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, color: AppStyle.ink),
                ),
              ),
              leaveChip(x['trangthai'] as String?),
            ],
          ),
          const SizedBox(height: 4),
          Text('${x['songay']} ngày • ${x['lydo']}',
              style: const TextStyle(color: AppStyle.soft, fontSize: 13)),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Ghi chú của quản lý: $note',
                style: const TextStyle(fontSize: 13, color: AppStyle.ink)),
          ],
          if (x['trangthai'] == 'cho_duyet')
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy ? null : () => _cancel(x),
                child: const Text('Hủy đơn',
                    style: TextStyle(color: AppStyle.danger)),
              ),
            ),
        ],
      ),
    );
  }
}

// =====================================================================
// Tab pass ca
// =====================================================================
class _PassTab extends StatefulWidget {
  const _PassTab();

  @override
  State<_PassTab> createState() => _PassTabState();
}

class _PassTabState extends State<_PassTab> {
  bool _loading = true;
  bool _busy = false;
  String? _error;
  List<Map<String, dynamic>> _gui = [];
  List<Map<String, dynamic>> _nhan = [];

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
      final res = await callRpc('nv_ds_pass_ca') as Map;
      if (!mounted) return;
      setState(() {
        _gui = asList(res['gui']);
        _nhan = asList(res['nhan']);
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ----- bắt đầu pass một ca -----
  Future<void> _start() async {
    setState(() => _busy = true);
    Map res;
    try {
      res = await callRpc('nv_ca_co_the_pass') as Map;
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showMsg(context, errText(e));
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);

    final ca = asList(res['ca']);
    if (ca.isEmpty) {
      showMsg(
          context,
          'Bạn chưa có ca đã chốt của tuần sau '
              '(${dm('${res['tu_ngay']}')} - ${dm('${res['den_ngay']}')}).');
      return;
    }

    final picked = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 8),
              child: Text('Chọn ca muốn pass',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            for (final c in ca)
              ListTile(
                enabled: c['dang_cho'] != true,
                leading: const Icon(Icons.access_time),
                title: Text('${caName('${c['maca']}')} • ${thuNgay('${c['ngaylam']}')}'),
                subtitle: Text(c['dang_cho'] == true
                    ? 'Đang chờ người nhận trả lời'
                    : '${hm(c['giobatdau'])} - ${hm(c['gioketthuc'])}'),
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;

    final done = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => PickRecipientPage(ca: picked)),
    );
    if (done == true) _load();
  }

  Future<void> _reply(Map<String, dynamic> y, bool nhan) async {
    final ca = '${caName('${y['maca']}')} ${thuNgay('${y['ngaylam']}')}';
    final ok = await confirmDialog(
      context,
      title: nhan ? 'Nhận ca?' : 'Từ chối ca?',
      message: nhan
          ? '$ca của ${y['doi_tac']} sẽ chuyển sang bạn và lịch làm tự cập nhật.'
          : 'Ca $ca vẫn thuộc về ${y['doi_tac']}.',
      okText: nhan ? 'Nhận ca' : 'Từ chối',
      danger: !nhan,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = await callRpc('nv_tra_loi_pass_ca', {
        'p_mayeucau': y['mayeucau'],
        'p_nhan': nhan,
      }) as Map;
      if (!mounted) return;
      if (res['ok'] == false) {
        showMsg(context, '${res['ly_do']}');
      } else {
        showMsg(context,
            nhan ? 'Đã nhận ca. Lịch làm đã cập nhật.' : 'Đã từ chối.');
      }
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel(Map<String, dynamic> y) async {
    final ok = await confirmDialog(context,
        title: 'Hủy yêu cầu pass ca?',
        message: 'Yêu cầu gửi ${y['doi_tac']} sẽ bị hủy.',
        okText: 'Hủy yêu cầu',
        danger: true);
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await callRpc('nv_huy_pass_ca', {'p_mayeucau': y['mayeucau']});
      if (!mounted) return;
      showMsg(context, 'Đã hủy yêu cầu.');
      await _load();
    } catch (e) {
      if (mounted) showMsg(context, errText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _gui.isEmpty && _nhan.isEmpty && _error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _gui.isEmpty && _nhan.isEmpty) {
      return ErrorView(_error!, _load);
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          const InfoBanner(
              'Chỉ pass được ca đã chốt lịch của tuần sau. Người nhận đồng ý '
                  'thì lịch làm tự chuyển sang họ, quản lý xem được yêu cầu này.'),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
                backgroundColor: AppStyle.primary,
                padding: const EdgeInsets.symmetric(vertical: 14)),
            onPressed: _busy ? null : _start,
            icon: const Icon(Icons.swap_horiz),
            label: const Text('Pass ca của tôi'),
          ),
          const SectionTitle('Yêu cầu gửi đến tôi'),
          if (_nhan.isEmpty) const EmptyNote('Chưa có ai nhờ bạn nhận ca.'),
          for (final y in _nhan) _card(y, incoming: true),
          const SectionTitle('Yêu cầu tôi đã gửi'),
          if (_gui.isEmpty) const EmptyNote('Bạn chưa gửi yêu cầu pass ca nào.'),
          for (final y in _gui) _card(y, incoming: false),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> y, {required bool incoming}) {
    final waiting = y['trangthai'] == 'cho_nguoi_nhan' && y['het_han'] != true;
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
          Text(
            '${hm(y['giobatdau'])} - ${hm(y['gioketthuc'])} • '
                '${incoming ? 'Từ' : 'Gửi cho'} ${y['doi_tac']}',
            style: const TextStyle(color: AppStyle.soft, fontSize: 13),
          ),
          if (lydo.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text('Lý do: $lydo', style: const TextStyle(fontSize: 13)),
          ],
          if (waiting && incoming)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy ? null : () => _reply(y, false),
                      child: const Text('Từ chối'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: AppStyle.primary),
                      onPressed: _busy ? null : () => _reply(y, true),
                      child: const Text('Nhận ca'),
                    ),
                  ),
                ],
              ),
            ),
          if (waiting && !incoming)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy ? null : () => _cancel(y),
                child: const Text('Hủy yêu cầu',
                    style: TextStyle(color: AppStyle.danger)),
              ),
            ),
        ],
      ),
    );
  }
}

// =====================================================================
// Chọn người nhận ca
// =====================================================================
class PickRecipientPage extends StatefulWidget {
  const PickRecipientPage({super.key, required this.ca});
  final Map<String, dynamic> ca;

  @override
  State<PickRecipientPage> createState() => _PickRecipientPageState();
}

class _PickRecipientPageState extends State<PickRecipientPage> {
  final _reasonCtl = TextEditingController();
  List<Map<String, dynamic>> _people = [];
  int? _selected;
  String _q = '';
  bool _loading = true;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _reasonCtl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await callRpc(
          'nv_ds_nguoi_nhan_pass', {'p_madangky': widget.ca['madangky']});
      if (!mounted) return;
      setState(() => _people = asList(res));
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send() async {
    final id = _selected;
    if (id == null) return;
    setState(() => _sending = true);
    try {
      await callRpc('nv_gui_pass_ca', {
        'p_madangky': widget.ca['madangky'],
        'p_nguoinhan': id,
        'p_lydo': _reasonCtl.text.trim(),
      });
      if (!mounted) return;
      showMsg(context, 'Đã gửi yêu cầu. Chờ người nhận trả lời.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _sending = false);
        showMsg(context, errText(e));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.ca;
    final q = _q.trim().toLowerCase();
    final shown = _people
        .where((n) => q.isEmpty || '${n['ten']}'.toLowerCase().contains(q))
        .toList();

    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        title: const Text('Chọn người nhận ca'),
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: CardBox(
              child: Row(
                children: [
                  const Icon(Icons.access_time, color: AppStyle.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${caName('${c['maca']}')} • ${thuNgay('${c['ngaylam']}')}\n'
                          '${hm(c['giobatdau'])} - ${hm(c['gioketthuc'])}',
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, color: AppStyle.ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Tìm tên đồng nghiệp',
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(child: _list(shown)),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: AppStyle.line)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _reasonCtl,
                    maxLength: 150,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      isDense: true,
                      hintText: 'Lý do (không bắt buộc)',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                          backgroundColor: AppStyle.primary,
                          padding: const EdgeInsets.symmetric(vertical: 14)),
                      onPressed: (_selected == null || _sending) ? null : _send,
                      child: Text(_sending ? 'Đang gửi...' : 'Gửi yêu cầu'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list(List<Map<String, dynamic>> shown) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) return ErrorView(_error!, _load);
    if (shown.isEmpty) return const EmptyNote('Không có ai phù hợp.');
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: shown.length,
      itemBuilder: (_, i) {
        final n = shown[i];
        final id = n['manhansu'] as int;
        final trung = n['trung'] == true;
        final nghi = n['dang_nghi'] == true;
        final blocked = trung || nghi;
        final selected = _selected == id;
        return Card(
          elevation: 0,
          color: selected ? const Color(0xFFFFF3E0) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppStyle.radius),
            side: BorderSide(
                color: selected ? AppStyle.primary : AppStyle.line),
          ),
          child: ListTile(
            enabled: !blocked,
            onTap: () => setState(() => _selected = id),
            leading: CircleAvatar(
              backgroundColor: AppStyle.line,
              child: Text(
                '${n['ten']}'.isEmpty ? '?' : '${n['ten']}'.trim()[0],
                style: const TextStyle(color: AppStyle.ink),
              ),
            ),
            title: Text('${n['ten']}'),
            subtitle: Text(
              nghi
                  ? 'Đang nghỉ phép ngày này'
                  : trung
                  ? 'Đã có ca trùng giờ'
                  : (n['vaitro'] == 'quan_ly' ? 'Quản lý' : 'Nhân viên'),
              style: TextStyle(color: blocked ? AppStyle.danger : null),
            ),
            trailing: selected
                ? const Icon(Icons.check_circle, color: AppStyle.primary)
                : null,
          ),
        );
      },
    );
  }
}