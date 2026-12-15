import 'package:flutter/material.dart';

import '../admin/admin_accounts_page.dart';
import '../admin/admin_delete_requests_page.dart';
import '../admin/admin_password_requests_page.dart';
import '../admin/admin_phanloai_page.dart';
import '../admin/admin_shift_types_page.dart';
import 'app_style.dart';
import '../nhan_vien/leave_shift_page.dart';
import 'leave_shift_widgets.dart';
import 'login_page.dart';
import '../quan_ly/manager_leave_page.dart';
import 'notification_bell.dart';
import '../quan_ly_va_admin/payroll_page.dart';
import '../nhan_vien/payslip_page.dart';
import 'profile_page.dart';
import '../nhan_vien/schedule_page.dart';
import '../quan_ly_va_admin/send_notification_page.dart';
import 'AppSession.dart';
import '../quan_ly/shift_assign_page.dart';
import '../nhan_vien/shift_register_page.dart';
import '../quan_ly_va_admin/staff_list_page.dart';
import '../quan_ly_va_admin/thongke_page.dart';

final _profileRev = ValueNotifier<int>(0);
class MenuItem {
  final IconData icon;
  final String label;
  final int badge;
  final VoidCallback? onTap; // null = chưa làm
  const MenuItem(this.icon, this.label, {this.badge = 0, this.onTap});
}

class _MenuShell extends StatelessWidget {
  final Map<String, dynamic> user;
  final String roleLabel;
  final List<MenuItem> items;
  final Widget? top;
  final bool showBell; // false với tài khoản vô hiệu (không dùng được thông báo)

  const _MenuShell({
    required this.user,
    required this.roleLabel,
    required this.items,
    this.top,
    this.showBell = true,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppStyle.background,
      appBar: AppBar(
        backgroundColor: AppStyle.primary,
        foregroundColor: Colors.white,
        title: Text('Cafe Manager · $roleLabel'),
        actions: [
          if (showBell) const NotificationBell(),
          IconButton(
            tooltip: 'Đăng xuất',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              final sure = await confirmDialog(context,
                  title: 'Đăng xuất?',
                  message: 'Bạn sẽ cần đăng nhập lại để tiếp tục sử dụng.',
                  okText: 'Đăng xuất',
                  danger: true);
              if (sure != true) return;
              // Thu hồi mã phiên (token) ở server trước khi xóa phiên tại
              // máy, để thiết bị này không còn dùng được nữa sau khi
              // đăng xuất.
              await AppSession.dangXuat();
              if (!context.mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginPage()),
                    (_) => false,
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ValueListenableBuilder<int>(
            valueListenable: _profileRev,
            builder: (_, __, ___) => Text(
                'Xin chào, ${user['tennhansu'] ?? user['manhansu']}',
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppStyle.ink)),
          ),
          const SizedBox(height: 12),
          if (top != null) ...[top!, const SizedBox(height: 16)],
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [for (final it in items) _Tile(item: it)],
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final MenuItem item;
  const _Tile({required this.item});

  @override
  Widget build(BuildContext context) {
    Widget icon = Icon(item.icon, size: 36, color: AppStyle.primary);
    if (item.badge > 0) {
      icon = Badge.count(count: item.badge, child: icon);
    }
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: item.onTap ??
                () => ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                  content: Text('Chức năng "${item.label}" sẽ làm sau')),
            ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              icon,
              const SizedBox(height: 10),
              Text(
                item.label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    fontWeight: FontWeight.w600, color: AppStyle.ink),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScanButton extends StatelessWidget {
  const _ScanButton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 64,
      child: FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: AppStyle.primary,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppStyle.radius)),
        ),
        icon: const Icon(Icons.qr_code_scanner, size: 30),
        label: const Text('Quét mã chấm công',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Quét mã chấm công sẽ làm sau')),
        ),
      ),
    );
  }
}

/// Ô "Thông tin cá nhân" dùng chung cho mọi vai trò.
MenuItem _profileItem(BuildContext context, Map<String, dynamic> user) {
  return MenuItem(
    Icons.person,
    'Thông tin cá nhân',
    onTap: () async {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => ProfilePage(user: user)),
      );
      _profileRev.value++;
    },
  );
}

/// Ô "Gửi thông báo" cho quản lý và admin.
MenuItem _sendNoticeItem(BuildContext context) {
  return MenuItem(
    Icons.campaign,
    'Gửi thông báo',
    onTap: () => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SendNotificationPage()),
    ),
  );
}

/// Menu của tài khoản đã bị VÔ HIỆU HÓA (xóa mềm): chỉ có "Phiếu lương".
/// Mọi chức năng khác đã bị chặn ở máy chủ nên ở đây cũng không hiển thị.
class DisabledMenu extends StatelessWidget {
  final Map<String, dynamic> user;
  const DisabledMenu({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return _MenuShell(
      user: user,
      roleLabel: 'Tài khoản vô hiệu',
      showBell: false,
      top: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFF3E0),
          borderRadius: BorderRadius.circular(AppStyle.radius),
          border: Border.all(color: const Color(0xFFFFB74D)),
        ),
        child: const Text(
          'Tài khoản của bạn đã bị vô hiệu hóa. Bạn chỉ còn xem được phiếu lương. '
              'Liên hệ quản lý nếu cần hỗ trợ.',
          style: TextStyle(fontSize: 13, color: AppStyle.ink),
        ),
      ),
      items: [
        MenuItem(
          Icons.receipt_long,
          'Phiếu lương',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PayslipPage()),
          ),
        ),
      ],
    );
  }
}

/// Menu nhân viên
class StaffMenu extends StatelessWidget {
  final Map<String, dynamic> user;
  const StaffMenu({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return _MenuShell(
      user: user,
      roleLabel: 'Nhân viên',
      top: const _ScanButton(),
      items: [
        MenuItem(
          Icons.calendar_view_week,
          'Lịch làm việc',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SchedulePage()),
          ),
        ),
        MenuItem(
          Icons.edit_calendar,
          'Đăng ký lịch tuần sau',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ShiftRegisterPage()),
          ),
        ),
        MenuItem(
          Icons.receipt_long,
          'Phiếu lương',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PayslipPage()),
          ),
        ),
        MenuItem(
          Icons.swap_horiz,
          'Nghỉ phép & Pass ca',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const LeaveShiftPage()),
          ),
        ),
        _profileItem(context, user),
      ],
    );
  }
}

/// Menu quản lý
class ManagerMenu extends StatelessWidget {
  final Map<String, dynamic> user;
  const ManagerMenu({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return _MenuShell(
      user: user,
      roleLabel: 'Quản lý',
      items: [
        MenuItem(
          Icons.people,
          'Nhân viên',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const StaffListPage(canRequestDelete: true)),
          ),
        ),
        MenuItem(
          Icons.calendar_month,
          'Phân công ca',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ShiftAssignPage()),
          ),
        ),
        const MenuItem(Icons.fact_check, 'Chấm công'),
        MenuItem(
          Icons.event_busy,
          'Nghỉ phép & Pass ca',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ManagerLeavePage()),
          ),
        ),
        MenuItem(
          Icons.payments,
          'Bảng lương',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PayrollPage()),
          ),
        ),
        MenuItem(
          Icons.insights,
          'Thống kê',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ThongKePage()),
          ),
        ),
        _sendNoticeItem(context),
        _profileItem(context, user),
      ],
    );
  }
}

/// Menu admin
class AdminMenu extends StatelessWidget {
  final Map<String, dynamic> user;
  const AdminMenu({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    return _MenuShell(
      user: user,
      roleLabel: 'Admin',
      top: _AdminInfoCard(user: user),
      items: [
        MenuItem(
          Icons.manage_accounts,
          'Quản lý tài khoản',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AdminAccountsPage()),
          ),
        ),
        MenuItem(
          Icons.people,
          'Danh sách nhân sự',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const StaffListPage()),
          ),
        ),
        MenuItem(
          Icons.badge_outlined,
          'Cài đặt vai trò',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AdminPhanLoaiPage()),
          ),
        ),
        MenuItem(
          Icons.key,
          'Yêu cầu mật khẩu',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const AdminPasswordRequestsPage()),
          ),
        ),
        MenuItem(
          Icons.person_remove,
          'Yêu cầu xóa tài khoản',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) => const AdminDeleteRequestsPage()),
          ),
        ),
        MenuItem(
          Icons.payments,
          'Bảng lương',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const PayrollPage()),
          ),
        ),
        MenuItem(
          Icons.insights,
          'Thống kê',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ThongKePage()),
          ),
        ),
        _sendNoticeItem(context),
        MenuItem(
          Icons.settings,
          'Cài đặt hệ thống',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AdminShiftTypesPage()),
          ),
        ),
        _profileItem(context, user),
      ],
    );
  }
}

class _AdminInfoCard extends StatelessWidget {
  final Map<String, dynamic> user;
  const _AdminInfoCard({required this.user});

  @override
  Widget build(BuildContext context) {
    final sdt = '${user['sdt'] ?? ''}';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppStyle.primary,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 26,
            backgroundColor: Colors.white,
            child: Icon(Icons.admin_panel_settings,
                size: 30, color: AppStyle.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Quản trị viên',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.white)),
                if (sdt.isNotEmpty)
                  Text(sdt, style: const TextStyle(color: Colors.white70)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}