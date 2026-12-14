// lib/AppSession.dart
//
// Lưu tạm tài khoản đang đăng nhập (chỉ trong RAM, tắt app là mất) và quản
// lý phiên làm việc:
//   - Ghi nhớ SĐT đăng nhập gần nhất bằng SharedPreferences (còn nguyên cả
//     khi tắt hẳn app) để tự điền sẵn ở màn hình đăng nhập lần sau.
//   - Tự động đăng xuất sau 5 PHÚT KHÔNG THAO TÁC (không chạm màn hình) kể
//     từ lần chạm gần nhất. main.dart bắt sự kiện chạm trên toàn app và gọi
//     AppSession.baoCoHoatDong() để "hoãn" đồng hồ đếm ngược.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AppSession {
  static String sdt = '';
  static String password = '';

  /// Khóa điều hướng dùng chung, gắn vào MaterialApp (main.dart) để có thể
  /// chuyển về màn hình đăng nhập mà không cần BuildContext khi hết phiên.
  static final navigatorKey = GlobalKey<NavigatorState>();

  /// main.dart gán hàm này đúng 1 lần: đưa người dùng về lại LoginPage khi
  /// phiên hết hạn do không thao tác.
  static VoidCallback? onHetPhien;

  static void clear() {
    sdt = '';
    password = '';
    dungTheoDoiPhien();
  }

  // ---------------------------------------------------------------------
  // Ghi nhớ số điện thoại đăng nhập gần nhất (bền với việc tắt app).
  // Chỉ lưu SĐT, KHÔNG lưu mật khẩu.
  // ---------------------------------------------------------------------
  static const _khoaSdtGanNhat = 'sdt_gan_nhat';

  static Future<void> luuSdtGanNhat(String sdt) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_khoaSdtGanNhat, sdt);
  }

  static Future<String> docSdtGanNhat() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_khoaSdtGanNhat) ?? '';
  }

  // ---------------------------------------------------------------------
  // Tự động đăng xuất sau 5 phút không thao tác.
  // ---------------------------------------------------------------------
  static const thoiGianKhongHoatDong = Duration(minutes: 5);
  static Timer? _henGio;

  /// Gọi ngay sau khi đăng nhập thành công: bắt đầu đếm ngược.
  static void batDauTheoDoiPhien() => _datLaiHenGio();

  /// Gọi khi đăng xuất (thủ công hoặc tự động): dừng đếm ngược.
  static void dungTheoDoiPhien() {
    _henGio?.cancel();
    _henGio = null;
  }

  /// main.dart gọi hàm này mỗi khi người dùng chạm màn hình, để "hoãn" đồng
  /// hồ. Chỉ có tác dụng khi đang có phiên đăng nhập đang được theo dõi.
  static void baoCoHoatDong() {
    if (_henGio != null) _datLaiHenGio();
  }

  static void _datLaiHenGio() {
    _henGio?.cancel();
    _henGio = Timer(thoiGianKhongHoatDong, () {
      _henGio = null;
      final dangDangNhap = sdt.isNotEmpty;
      clear();
      if (dangDangNhap) onHetPhien?.call();
    });
  }
}

/// Lấy thông báo lỗi dễ đọc từ lỗi Supabase.
String errText(Object e) => e is PostgrestException ? e.message : '$e';

/// 1500000 -> 1.500.000
String vnd(num v) => v
    .round()
    .toString()
    .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');

/// '2026-12-07' -> '07/12/2026'
String ngayVN(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}/${p[0]}' : iso;
}