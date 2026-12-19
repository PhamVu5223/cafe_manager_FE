import 'dart:math';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin/ad_yeu_cau_xoa.dart';
import '../admin/ad_yeu_cau_doi_mat_khau.dart';
import 'fa_app_style.dart';
import 'fa_app_session.dart';
import '../nhan_vien/nv_trang_nghiphep_passca.dart';
import '../quan_ly/ql_duyet_nghiphep.dart';
import '../quan_ly/ql_chot_ca_lam.dart';
import '../nhan_vien/nv_dang_ky_lich_lam.dart';
import '../nhan_vien/nv_lich_lam.dart';

/// Mở hộp thông báo nhỏ ngay dưới chuông (góc trên bên phải).
/// Bấm ra ngoài hộp để đóng.
Future<void> showNotificationPanel(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Đóng thông báo',
    barrierColor: Colors.black26,
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (ctx, _, __) => SafeArea(
      child: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding:
          const EdgeInsets.only(top: kToolbarHeight, left: 8, right: 8),
          child: const _NotificationPanel(),
        ),
      ),
    ),
    transitionBuilder: (ctx, anim, _, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOut);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.03),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class _NotificationPanel extends StatefulWidget {
  const _NotificationPanel();

  @override
  State<_NotificationPanel> createState() => _NotificationPanelState();
}

class _NotificationPanelState extends State<_NotificationPanel> {
  static const _red = Color(0xFFE53935);

  List<Map<String, dynamic>> _all = [];
  bool _loading = true;
  String? _error;
  bool _onlyUnread = false;
  dynamic _openId; // thông báo đang mở rộng để đọc nội dung

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Thông báo chốt lịch luôn nói về tuần SAU của ngày gửi. Gửi trong tuần này
  /// thì đó là tuần sau, gửi từ tuần trước thì nay đã thành tuần này.
  bool _guiTrongTuanNay(Map<String, dynamic> n) {
    final gui = DateTime.tryParse('${n['ngaytao']}')?.toLocal();
    if (gui == null) return false;
    final nay = DateTime.now();
    final thuHai = DateTime(nay.year, nay.month, nay.day - (nay.weekday - 1));
    return !gui.isBefore(thuHai);
  }

  /// Thông báo nào có trang xử lý riêng thì bấm vào sẽ mở thẳng trang đó.
  Widget? _targetPage(Map<String, dynamic> n) {
    switch (n['loai'] as String?) {
      case 'yeu_cau_mat_khau':
        return const AdminPasswordRequestsPage();
      case 'yeu_cau_xoa':
        return const AdminDeleteRequestsPage();
      case 'xin_nghi_phep':
        return const ManagerLeavePage();
    // nhân viên lưu lịch / gửi yêu cầu sửa lịch -> quản lý vào thẳng trang phân công ca
      case 'dang_ky_lich':
      case 'yeu_cau_sua_lich':
        return const ShiftAssignPage();
    // đến hạn chốt lịch (tự động, tối thứ Năm) -> quản lý vào thẳng trang chốt
      case 'nhac_chot_lich':
        return const ShiftAssignPage();
    // nhắc đăng ký lịch (thứ Hai / thứ Tư) -> trang đăng ký của nhân viên
      case 'nhac_dang_ky_lich':
        return const ShiftRegisterPage();
    // lịch đã chốt / được xếp thêm ca -> xem lịch, mở đúng tuần được nhắc tới
      case 'chot_lich':
      case 'phan_cong_ca':
        return SchedulePage(tuanBanDau: _guiTrongTuanNay(n) ? 1 : 0);
    // có người nhờ pass ca -> nhân viên vào thẳng tab Pass ca để nhận / từ chối
      case 'pass_ca':
        return const LeaveShiftPage(initialTab: 1);
    // kết quả pass ca. Riêng thông báo "Đổi ca đã hoàn tất" gửi cho QUẢN LÝ
    // (xem sql/08_nghi_phep_va_pass_ca.sql) nên mở trang quản lý; còn lại là của nhân viên.
      case 'pass_ca_ketqua':
        return n['tieude'] == 'Đổi ca đã hoàn tất'
            ? const ManagerLeavePage(initialTab: 1)
            : const LeaveShiftPage(initialTab: 1);
    // kết quả đơn nghỉ phép -> tab Nghỉ phép của nhân viên
      case 'duyet_nghi_phep':
        return const LeaveShiftPage();
    }
    return null;
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  String _when(dynamic iso) {
    final d = DateTime.tryParse('$iso')?.toLocal();
    if (d == null) return '';
    return '${_two(d.day)}/${_two(d.month)}/${d.year} ${_two(d.hour)}:${_two(d.minute)}';
  }

  int get _unread => _all.where((n) => n['dadoc'] != true).length;

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await Supabase.instance.client.rpc(
        'tb_ds',
        params: {'p_sdt': AppSession.sdt, 'p_password': AppSession.password},
      );
      final list = (res as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() => _all = list);
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _markRead(Map<String, dynamic> n) async {
    if (n['dadoc'] == true) return;
    setState(() => n['dadoc'] = true);
    try {
      await Supabase.instance.client.rpc('tb_danh_dau_doc', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
        'p_ma': n['mathongbao'],
      });
    } catch (_) {
      if (mounted) setState(() => n['dadoc'] = false);
    }
  }

  Future<void> _markAllRead() async {
    try {
      await Supabase.instance.client.rpc('tb_danh_dau_doc', params: {
        'p_sdt': AppSession.sdt,
        'p_password': AppSession.password,
      });
      if (!mounted) return;
      setState(() {
        for (final n in _all) {
          n['dadoc'] = true;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = errText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final list =
    _onlyUnread ? _all.where((n) => n['dadoc'] != true).toList() : _all;
    final unread = _unread;

    return Material(
      color: Colors.white,
      elevation: 8,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: min(380.0, size.width - 16),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: size.height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Tiêu đề
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                child: Row(
                  children: [
                    const Icon(Icons.notifications,
                        size: 18, color: AppStyle.primary),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('THÔNG BÁO',
                          style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: AppStyle.ink)),
                    ),
                    if (unread > 0)
                      IconButton(
                        tooltip: 'Đánh dấu đã đọc tất cả',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.done_all,
                            size: 20, color: AppStyle.primary),
                        onPressed: _markAllRead,
                      ),
                    IconButton(
                      tooltip: 'Đóng',
                      visualDensity: VisualDensity.compact,
                      icon: const Icon(Icons.close,
                          size: 20, color: AppStyle.soft),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppStyle.primary),

              // Lọc
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                child: Row(
                  children: [
                    _pill('Tất cả', !_onlyUnread,
                            () => setState(() => _onlyUnread = false)),
                    const SizedBox(width: 8),
                    _pill(unread > 0 ? 'Chưa đọc ($unread)' : 'Chưa đọc',
                        _onlyUnread, () => setState(() => _onlyUnread = true)),
                  ],
                ),
              ),

              Flexible(child: _content(list)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, bool selected, VoidCallback onTap) {
    return ChoiceChip(
      label: Text(text),
      selected: selected,
      showCheckmark: false,
      selectedColor: AppStyle.primary,
      backgroundColor: Colors.white,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? AppStyle.primary : AppStyle.line),
      ),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: selected ? Colors.white : AppStyle.primary,
      ),
      onSelected: (_) => onTap(),
    );
  }

  Widget _content(List<Map<String, dynamic>> list) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppStyle.danger)),
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppStyle.primary),
              onPressed: _load,
              child: const Text('Thử lại'),
            ),
          ],
        ),
      );
    }
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Center(
          child: Text(
            _onlyUnread ? 'Không có thông báo chưa đọc' : 'Chưa có thông báo nào',
            style: const TextStyle(color: AppStyle.soft),
          ),
        ),
      );
    }
    return ListView.separated(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: 6),
      itemCount: list.length,
      separatorBuilder: (_, __) =>
      const Divider(height: 1, indent: 16, endIndent: 16),
      itemBuilder: (_, i) => _item(list[i]),
    );
  }

  Widget _item(Map<String, dynamic> n) {
    final unread = n['dadoc'] != true;
    final open = _openId == n['mathongbao'];
    final body = '${n['noidung'] ?? ''}'.trim();
    final from = n['nguoigui'];
    final target = _targetPage(n);

    return InkWell(
      onTap: () {
        _markRead(n);
        if (target != null) {
          // đóng hộp thông báo rồi mở thẳng trang xử lý
          final nav = Navigator.of(context);
          nav.pop();
          nav.push(MaterialPageRoute(builder: (_) => target));
        } else {
          setState(() => _openId = open ? null : n['mathongbao']);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${n['tieude']}',
                    maxLines: open ? null : 2,
                    overflow:
                    open ? TextOverflow.visible : TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: unread ? FontWeight.w700 : FontWeight.w500,
                      color: AppStyle.ink,
                    ),
                  ),
                  if (open || target != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      body.isEmpty ? '(Không có nội dung)' : body,
                      maxLines: open ? null : 3,
                      overflow:
                      open ? TextOverflow.visible : TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 13, color: AppStyle.ink, height: 1.35),
                    ),
                  ],
                  if (target != null) ...[
                    const SizedBox(height: 6),
                    const Text('Bấm để mở trang xử lý →',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppStyle.primary)),
                  ],
                  const SizedBox(height: 4),
                  Text(
                    '${from != null ? 'Từ $from · ' : ''}${_when(n['ngaytao'])}',
                    style: const TextStyle(
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                        color: AppStyle.soft),
                  ),
                ],
              ),
            ),
            if (unread)
              Container(
                width: 10,
                height: 10,
                margin: const EdgeInsets.only(left: 10, top: 4),
                decoration:
                const BoxDecoration(color: _red, shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }
}