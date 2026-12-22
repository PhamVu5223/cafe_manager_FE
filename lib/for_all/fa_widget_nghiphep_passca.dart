import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fa_app_style.dart';
import 'fa_app_session.dart';

const kGreen = Color(0xFF2E7D32);
const kAmber = Color(0xFFEF6C00);

/// Gọi hàm RPC kèm tài khoản đang đăng nhập.
Future<dynamic> callRpc(String fn, [Map<String, dynamic> extra = const {}]) {
  return Supabase.instance.client.rpc(fn, params: {
    'p_sdt': AppSession.sdt,
    'p_password': AppSession.password,
    ...extra,
  });
}

List<Map<String, dynamic>> asList(dynamic v) =>
    (v as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

String caName(String maca) {
  switch (maca) {
    case 'ca_sang':
      return 'Ca sáng';
    case 'ca_trua':
      return 'Ca trưa';
    case 'ca_chieu':
      return 'Ca chiều';
    case 'ca_toi':
      return 'Ca tối';
    default:
      final t = maca.replaceAll('_', ' ').trim();
      return t.isEmpty ? maca : t[0].toUpperCase() + t.substring(1);
  }
}

/// Tên vai trò hiển thị: 'quan_ly' -> 'Quản lý'.
String tenVaiTro(String? r) => switch (r) {
      'admin' => 'Admin',
      'quan_ly' => 'Quản lý',
      _ => 'Nhân viên',
    };

/// '06:00:00' -> '06:00'
String hm(dynamic t) {
  final s = '$t';
  return s.length >= 5 ? s.substring(0, 5) : s;
}

/// '2026-12-14' -> '14/12'
String dm(String iso) {
  final p = iso.split('-');
  return p.length == 3 ? '${p[2]}/${p[1]}' : iso;
}

/// '2026-12-14' -> 'Thứ Hai, 14/12'
String thuNgay(String iso) {
  final d = DateTime.tryParse(iso);
  if (d == null) return iso;
  const thu = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ nhật'
  ];
  return '${thu[d.weekday - 1]}, ${dm(iso)}';
}

String isoOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, this.color, {super.key});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(30),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(label,
          style: TextStyle(
              fontSize: 12, fontWeight: FontWeight.w600, color: color)),
    );
  }
}

/// Chip trạng thái của đơn nghỉ phép.
Widget leaveChip(String? status) {
  switch (status) {
    case 'da_duyet':
      return const StatusChip('Đã duyệt', kGreen);
    case 'tu_choi':
      return const StatusChip('Bị từ chối', AppStyle.danger);
    case 'da_huy':
      return const StatusChip('Đã hủy', AppStyle.soft);
    default:
      return const StatusChip('Chờ duyệt', kAmber);
  }
}

/// Chip trạng thái của yêu cầu pass ca.
Widget passChip(Map<String, dynamic> y) {
  final expired = y['het_han'] == true;
  switch (y['trangthai']) {
    case 'hoan_tat':
      return const StatusChip('Đã đổi ca', kGreen);
    case 'tu_choi':
      return const StatusChip('Bị từ chối', AppStyle.danger);
    case 'da_huy':
      return const StatusChip('Đã hủy', AppStyle.soft);
    case 'cho_duyet':
      return const StatusChip('Chờ duyệt', kAmber);
    default:
      return expired
          ? const StatusChip('Hết hạn', AppStyle.soft)
          : const StatusChip('Chờ trả lời', kAmber);
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
        border: Border.all(color: AppStyle.line),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 18, color: AppStyle.soft),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 13, color: AppStyle.ink)),
          ),
        ],
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView(this.message, this.onRetry, {super.key});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppStyle.danger)),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Thử lại')),
          ],
        ),
      ),
    );
  }
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 2, 8),
      child: Text(text,
          style: const TextStyle(
              fontSize: 15, fontWeight: FontWeight.w700, color: AppStyle.ink)),
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Text(text,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppStyle.soft)),
      ),
    );
  }
}

/// Khung thẻ trắng dùng chung.
class CardBox extends StatelessWidget {
  const CardBox({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(AppStyle.radius),
        border: Border.all(color: AppStyle.line),
      ),
      child: child,
    );
  }
}

/// 7 -> '07' (luôn đủ 2 chữ số).
String so2(int n) => n.toString().padLeft(2, '0');

/// Thời điểm server trả về -> '07/12 14:05' (giờ máy).
/// coNam: true -> '07/12/2026 14:05'. Không đọc được -> ''.
String ngayGio(dynamic iso, {bool coNam = false}) {
  final d = DateTime.tryParse('$iso')?.toLocal();
  if (d == null) return '';
  final ngay = coNam
      ? '${so2(d.day)}/${so2(d.month)}/${d.year}'
      : '${so2(d.day)}/${so2(d.month)}';
  return '$ngay ${so2(d.hour)}:${so2(d.minute)}';
}

/// Mô tả mật khẩu mặc định, dùng trong các hộp thoại của admin.
const kMatKhauMacDinh = 'do admin quy định';

void showMsg(BuildContext context, String text) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
}

Future<bool> confirmDialog(BuildContext context,
    {required String title,
      required String message,
      String okText = 'Đồng ý',
      bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Đóng')),
        FilledButton(
          style: FilledButton.styleFrom(
              backgroundColor: danger ? AppStyle.danger : AppStyle.primary),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(okText),
        ),
      ],
    ),
  );
  return r == true;
}