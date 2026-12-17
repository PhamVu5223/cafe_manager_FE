import 'package:flutter/material.dart';

import 'fa_app_style.dart';
import 'fa_widget_nghiphep_passca.dart';

/// Một tên hiển thị trong ô: chữ gì, màu gì, có in đậm (ví dụ: chính mình) không.
/// - faded: tên bị "xóa tạm" -> hiện mờ và gạch ngang (chưa xóa thật, còn khôi phục được).
/// - onTap: chạm trực tiếp vào tên (ví dụ: quản lý bật/tắt xóa tạm). null = không chạm được.
class GridPerson {
  const GridPerson(this.name, this.color,
      {this.bold = false, this.faded = false, this.onTap, this.icon});
  final String name;
  final Color color;
  final bool bold;
  final bool faded;
  final VoidCallback? onTap;
  // Icon nho truoc ten (vd: danh dau "he thong tu xep ca"). null = khong co.
  final IconData? icon;
}

class WeekGrid extends StatelessWidget {
  const WeekGrid({
    super.key,
    required this.days,
    required this.ca,
    required this.peopleOf,
    this.onCellTap,
    this.highlight,
    this.noteOf,
  });

  /// 7 ngày của tuần, dạng 'yyyy-MM-dd' (bắt đầu từ thứ Hai).
  final List<String> days;

  /// Danh sách ca: mỗi phần tử có 'maca', 'giobatdau', 'gioketthuc'.
  final List<Map<String, dynamic>> ca;

  /// Trả về những người hiển thị trong ô (ngày, ca).
  final List<GridPerson> Function(String day, String maca) peopleOf;

  /// Chạm vào một ô. null = bảng chỉ để xem.
  final void Function(String day, String maca)? onCellTap;

  /// Ô nào cần tô nền nhấn mạnh (ví dụ: ô mình đã chọn).
  final bool Function(String day, String maca)? highlight;

  /// Ghi chú nhỏ hiện dưới danh sách tên trong ô (vd: "Thiếu 1 người").
  /// Trả về null = không có ghi chú.
  final String? Function(String day, String maca)? noteOf;

  static const _thuNgan = ['Thứ 2', 'Thứ 3', 'Thứ 4', 'Thứ 5', 'Thứ 6', 'Thứ 7', 'CN'];
  static const double _labelW = 72; // bề rộng cột tên ca
  static const double _minColW = 88; // mỗi ngày tối thiểu để đọc được tên

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      // Màn hình rộng thì chia đều; màn hình hẹp thì cho cuộn ngang
      final colW = ((c.maxWidth - _labelW) / 7).clamp(_minColW, 400.0);
      final total = _labelW + colW * 7;
      final table = Table(
        border: TableBorder.all(color: AppStyle.line),
        columnWidths: {
          0: const FixedColumnWidth(_labelW),
          for (var i = 1; i <= 7; i++) i: FixedColumnWidth(colW),
        },
        // "fill" (thay vì "top"): mỗi ô tự giãn CAO BẰNG hàng của nó, để màu
        // nền và nội dung căn giữa phủ hết cả hàng - kể cả khi hàng bị "kéo
        // xuống" cao hơn do ô bên cạnh có nhiều người (ví dụ 7 người).
        defaultVerticalAlignment: TableCellVerticalAlignment.intrinsicHeight,
        children: [
          _headerRow(),
          for (final k in ca) _caRow(k),
        ],
      );
      return Container(
        color: Colors.white,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SizedBox(width: total, child: table),
        ),
      );
    });
  }

  /// Hàng tiêu đề: Thứ 2 + ngày/tháng.
  TableRow _headerRow() {
    return TableRow(
      decoration: const BoxDecoration(color: Color(0xFFF3ECE6)),
      children: [
        const SizedBox(height: 44),
        for (var i = 0; i < 7; i++)
          SizedBox(
            height: 44,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(_thuNgan[i],
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13, color: AppStyle.ink)),
                Text(i < days.length ? dm(days[i]) : '',
                    style: const TextStyle(fontSize: 11, color: AppStyle.soft)),
              ],
            ),
          ),
      ],
    );
  }

  /// Một hàng ứng với một ca: ô đầu là tên ca + giờ, 7 ô sau là từng ngày.
  TableRow _caRow(Map<String, dynamic> k) {
    final maca = '${k['maca']}';
    return TableRow(
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 84),
          color: const Color(0xFFF3ECE6),
          padding: const EdgeInsets.all(6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(caName(maca).replaceFirst('Ca ', ''),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              // Bọc FittedBox để giờ ca LUÔN nằm trên 1 dòng (tự thu nhỏ chữ
              // nếu cột quá hẹp), thay vì bị xuống dòng như trước.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${hm(k['giobatdau'])}-${hm(k['gioketthuc'])}',
                    maxLines: 1,
                    style: const TextStyle(fontSize: 10, color: AppStyle.soft)),
              ),
            ],
          ),
        ),
        for (final d in days) _cell(d, maca),
      ],
    );
  }

  Widget _cell(String day, String maca) {
    final people = peopleOf(day, maca);
    final hi = highlight?.call(day, maca) ?? false;
    final note = noteOf?.call(day, maca);
    final content = Container(
      constraints: const BoxConstraints(minHeight: 84),
      width: double.infinity,
      color: hi ? AppStyle.primary.withAlpha(28) : null,
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (final p in people)
          // Chạm vào tên thì chạy onTap của tên (không lan ra việc chạm cả ô)
            InkWell(
              onTap: p.onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                child: Opacity(
                  opacity: p.faded ? 0.35 : 1,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (p.icon != null) ...[
                        Icon(p.icon, size: 11, color: p.color),
                        const SizedBox(width: 2),
                      ],
                      Flexible(
                        child: Text(p.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 12,
                                color: p.color,
                                decoration: p.faded ? TextDecoration.lineThrough : null,
                                fontWeight: p.bold ? FontWeight.w800 : FontWeight.w500)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(note,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 10, color: AppStyle.danger, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
    );
    if (onCellTap == null) return content;
    return InkWell(onTap: () => onCellTap!(day, maca), child: content);
  }
}