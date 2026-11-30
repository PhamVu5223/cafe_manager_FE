import 'package:supabase_flutter/supabase_flutter.dart';

/// Lưu tạm tài khoản đang đăng nhập (chỉ trong bộ nhớ, tắt app là mất).
/// Các hàm trên Supabase dùng nó để kiểm tra quyền mỗi lần gọi.
class AppSession {
  static String sdt = '';
  static String password = '';

  static void clear() {
    sdt = '';
    password = '';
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
