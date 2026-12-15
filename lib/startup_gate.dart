import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'for_all/fa_app_style.dart';
import 'for_all/fa_app_session.dart';
import 'for_all/fa_doi_mat_khau.dart';
import 'for_all/fa_trang_dang_nhap.dart';
import 'for_all/fa_menu_pages.dart';

class StartupGate extends StatefulWidget {
  const StartupGate({super.key});

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  @override
  void initState() {
    super.initState();
    _kiemTraPhien();
  }

  Future<void> _kiemTraPhien() async {
    final phien = await AppSession.docPhienDaLuu();
    if (phien == null) {
      _veManHinhDangNhap();
      return;
    }
    final (sdt, token) = phien;

    try {
      final res = await Supabase.instance.client.rpc(
        'tk_thong_tin_hientai',
        params: {'p_sdt': sdt, 'p_password': token},
      );
      if (!mounted) return;

      if (res == null) {
        // Token hết hạn/không hợp lệ: xóa phiên đã lưu, về đăng nhập.
        await AppSession.xoaPhienDaLuu();
        _veManHinhDangNhap();
        return;
      }

      final user = Map<String, dynamic>.from(res as Map);
      final role = '${user['vaitro']}'.trim().toLowerCase();
      final disabled = user['trangthai'] == 'vo_hieu';
      final next = disabled ? DisabledMenu(user: user) : menuForRole(role, user);

      if (next == null) {
        // Dữ liệu bất thường (vai trò không hợp lệ): an toàn nhất là về
        // lại màn hình đăng nhập thay vì đoán mò.
        _veManHinhDangNhap();
        return;
      }

      AppSession.sdt = sdt;
      AppSession.password = token;
      AppSession.batDauTheoDoiPhien();

      final mustChange = user['phaidoimk'] == true && !disabled;
      Navigator.of(context).pushReplacement(MaterialPageRoute(
        builder: (_) =>
        mustChange ? ChangePasswordPage(forced: true, next: next) : next,
      ));
    } catch (_) {
      // Lỗi mạng/server lúc khởi động: không chặn người dùng, cho về
      // màn hình đăng nhập để họ tự thử lại bằng mật khẩu thật.
      if (mounted) _veManHinhDangNhap();
    }
  }

  void _veManHinhDangNhap() {
    if (!mounted) return;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => const LoginPage()));
  }

  @override
  Widget build(BuildContext context) {
    // Màn hình chờ ngắn trong lúc kiểm tra phiên đã lưu (thường dưới 1
    // giây) - tránh hiện màn hình đăng nhập rồi lại chuyển đi ngay gây chớp.
    return const Scaffold(
      backgroundColor: AppStyle.background,
      body: Center(child: CircularProgressIndicator()),
    );
  }
}