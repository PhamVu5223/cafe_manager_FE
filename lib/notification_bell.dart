// lib/notification_bell.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'AppSession.dart';
import 'notification_panel.dart';

/// Chuông thông báo ở góc trên bên phải menu.
/// Bấm vào thì hiện hộp thông báo nhỏ ngay dưới chuông.
/// Có thông báo chưa đọc: hiện chấm đỏ nhấp nháy kèm số.
/// Tự cập nhật mỗi 45 giây và sau khi đóng hộp thông báo.
class NotificationBell extends StatefulWidget {
  const NotificationBell({super.key});

  @override
  State<NotificationBell> createState() => _NotificationBellState();
}

class _NotificationBellState extends State<NotificationBell>
    with SingleTickerProviderStateMixin {
  int _count = 0;
  Timer? _timer;
  late final AnimationController _blink;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _blink = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    )..repeat(reverse: true);
    _opacity = Tween<double>(begin: 0.4, end: 1.0)
        .animate(CurvedAnimation(parent: _blink, curve: Curves.easeInOut));

    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 45), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _blink.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (AppSession.sdt.isEmpty) return; // tài khoản "Xem thử" không có phiên
    try {
      final res = await Supabase.instance.client.rpc(
        'tb_dem_chua_doc',
        params: {'p_sdt': AppSession.sdt, 'p_password': AppSession.password},
      );
      final n = (res as num?)?.toInt() ?? 0;
      if (mounted && n != _count) setState(() => _count = n);
    } catch (_) {
      // Lỗi mạng: bỏ qua, lần sau thử lại
    }
  }

  Future<void> _open() async {
    await showNotificationPanel(context);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final has = _count > 0;
    return IconButton(
      tooltip: has ? 'Thông báo ($_count chưa đọc)' : 'Thông báo',
      onPressed: _open,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(has ? Icons.notifications_active : Icons.notifications_none,
              size: 26),
          if (has)
            Positioned(
              right: -6,
              top: -6,
              child: FadeTransition(
                opacity: _opacity,
                child: Container(
                  constraints:
                  const BoxConstraints(minWidth: 17, minHeight: 17),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE53935),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: Colors.white, width: 1.2),
                  ),
                  child: Center(
                    child: Text(
                      _count > 99 ? '99+' : '$_count',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        height: 1.1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
