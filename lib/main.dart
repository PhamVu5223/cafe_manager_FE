
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'for_all/fa_app_style.dart';
import 'for_all/fa_app_session.dart';
import 'for_all/fa_trang_dang_nhap.dart';
import 'startup_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Supabase.initialize(
    url: 'https://jyjvelebxghzlnqghhwa.supabase.co',
    publishableKey: 'sb_publishable_WQESTfsjp8hj1d020--OfQ_s1VeX6eF',
  );

  // Khi hết phiên (5 phút không thao tác), AppSession gọi hàm này để đưa
  // người dùng về lại màn hình đăng nhập.
  AppSession.onHetPhien = () {
    AppSession.navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
          (_) => false,
    );
  };

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: AppSession.navigatorKey,
      title: 'Blooming Brew Staff',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: AppStyle.primary,
      ),
      // Bọc toàn bộ app để bắt sự kiện chạm màn hình ở bất kỳ đâu, dùng để
      // "hoãn" đồng hồ tự đăng xuất sau 5 phút không thao tác.
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => AppSession.baoCoHoatDong(),
        child: child!,
      ),
      // StartupGate tự kiểm tra có phiên đã lưu (F5/mở lại app) không
      // trước khi quyết định vào thẳng app hay về màn hình đăng nhập.
      home: const StartupGate(),
    );
  }
}