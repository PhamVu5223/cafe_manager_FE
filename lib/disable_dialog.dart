// lib/disable_dialog.dart
//
// HỘP THOẠI CHỌN THỜI ĐIỂM VÔ HIỆU HÓA TÀI KHOẢN (xóa mềm có hẹn giờ)
// Dùng ở 2 nơi: admin vô hiệu hóa trực tiếp (admin_accounts_page.dart) và
// admin đồng ý yêu cầu xóa của quản lý (admin_delete_requests_page.dart).
// Admin chọn một trong 3 cách:
//   1) Ngay lập tức                       -> ngayCuoi = null
//   2) Hết tuần làm việc này (Chủ nhật)   -> ngayCuoi = Chủ nhật của tuần này
//   3) Chọn ngày làm việc cuối cùng bất kỳ (trong 90 ngày tới)
// "Ngày làm việc cuối cùng" = hết ngày đó nhân sự vẫn làm bình thường; từ 00:00 hôm sau
// tài khoản tự vô hiệu hóa (server xử lý, xem 20_hen_vo_hieu.sql).
import 'package:flutter/material.dart';

import 'app_style.dart';

/// Kết quả chọn. ngayCuoi = null nghĩa là vô hiệu hóa ngay lập tức.
class DisableChoice {
  const DisableChoice(this.ngayCuoi);
  final DateTime? ngayCuoi;

  /// Dạng 'yyyy-MM-dd' để gửi lên server (null nếu ngay lập tức).
  String? get iso => ngayCuoi == null
      ? null
      : '${ngayCuoi!.year.toString().padLeft(4, '0')}-'
      '${ngayCuoi!.month.toString().padLeft(2, '0')}-'
      '${ngayCuoi!.day.toString().padLeft(2, '0')}';
}

String _dmy(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Hiện hộp thoại. Trả về null nếu admin bấm Hủy.
Future<DisableChoice?> showDisableDialog(
    BuildContext context, {
      required String name,
      required String phone,
      String title = 'Vô hiệu hóa tài khoản?',
    }) {
  return showDialog<DisableChoice>(
    context: context,
    builder: (_) => _DisableDialog(name: name, phone: phone, title: title),
  );
}

enum _Mode { now, endOfWeek, pickDate }

class _DisableDialog extends StatefulWidget {
  const _DisableDialog(
      {required this.name, required this.phone, required this.title});
  final String name;
  final String phone;
  final String title;

  @override
  State<_DisableDialog> createState() => _DisableDialogState();
}

class _DisableDialogState extends State<_DisableDialog> {
  _Mode _mode = _Mode.endOfWeek;
  DateTime? _picked;

  late final DateTime _today = DateUtils.dateOnly(DateTime.now());

  /// Chủ nhật của tuần này (tuần bắt đầu thứ Hai; hôm nay là Chủ nhật thì chính hôm nay).
  DateTime get _sunday =>
      _today.add(Duration(days: DateTime.sunday - _today.weekday));

  Future<void> _pickDate() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _picked ?? _sunday,
      firstDate: _today,
      lastDate: _today.add(const Duration(days: 90)),
      helpText: 'Ngày làm việc cuối cùng',
    );
    if (d != null) setState(() => _picked = d);
  }

  /// Ngày cuối cùng theo lựa chọn hiện tại (null = ngay lập tức hoặc chưa chọn ngày).
  DateTime? get _ngayCuoi {
    switch (_mode) {
      case _Mode.now:
        return null;
      case _Mode.endOfWeek:
        return _sunday;
      case _Mode.pickDate:
        return _picked;
    }
  }

  bool get _ready => _mode != _Mode.pickDate || _picked != null;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${widget.name} (${widget.phone})',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text(
              'Sau khi vô hiệu hóa, tài khoản chỉ còn xem được phiếu lương. '
                  'Dữ liệu chấm công, lương được giữ nguyên và có thể kích hoạt lại.',
              style: TextStyle(fontSize: 13, color: AppStyle.soft),
            ),
            const SizedBox(height: 8),
            RadioListTile<_Mode>(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _Mode.now,
              groupValue: _mode,
              onChanged: (v) => setState(() => _mode = v!),
              title: const Text('Ngay lập tức'),
              subtitle: const Text('Hủy các ca từ hôm nay trở đi'),
            ),
            RadioListTile<_Mode>(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _Mode.endOfWeek,
              groupValue: _mode,
              onChanged: (v) => setState(() => _mode = v!),
              title: const Text('Hết tuần làm việc này'),
              subtitle: Text('Làm đến hết Chủ nhật ${_dmy(_sunday)}'),
            ),
            RadioListTile<_Mode>(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _Mode.pickDate,
              groupValue: _mode,
              onChanged: (v) {
                setState(() => _mode = v!);
                if (_picked == null) _pickDate();
              },
              title: const Text('Chọn ngày làm việc cuối cùng'),
              subtitle: Text(_picked == null
                  ? 'Chưa chọn ngày'
                  : 'Làm đến hết ${_dmy(_picked!)}'),
            ),
            if (_mode == _Mode.pickDate)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_month, size: 18),
                  label: const Text('Chọn / đổi ngày'),
                ),
              ),
            if (_mode != _Mode.now && _ngayCuoi != null)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppStyle.background,
                  borderRadius: BorderRadius.circular(AppStyle.radius),
                ),
                child: Text(
                  'Nhân sự làm bình thường đến hết ${_dmy(_ngayCuoi!)}. Các ca sau ngày này bị hủy '
                      'ngay và không đăng ký thêm được. Tài khoản tự vô hiệu hóa từ 00:00 hôm sau.',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppStyle.danger),
          onPressed: _ready
              ? () => Navigator.pop(context, DisableChoice(_ngayCuoi))
              : null,
          child: Text(_mode == _Mode.now ? 'Vô hiệu hóa ngay' : 'Hẹn vô hiệu hóa'),
        ),
      ],
    );
  }
}