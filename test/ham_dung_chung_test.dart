import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:do_an_chuyen_nganh/for_all/fa_app_session.dart';
import 'package:do_an_chuyen_nganh/for_all/fa_widget_nghiphep_passca.dart';

void main() {
  test('vnd chèn dấu chấm hàng nghìn', () {
    expect(vnd(0), '0');
    expect(vnd(999), '999');
    expect(vnd(1500000), '1.500.000');
    expect(vnd(112499.6), '112.500'); // làm tròn đến đồng
  });

  test('ngày hiển thị kiểu Việt Nam', () {
    expect(ngayVN('2026-12-07'), '07/12/2026');
    expect(dm('2026-12-07'), '07/12');
    expect(thuNgay('2026-12-14'), 'Thứ Hai, 14/12');
    expect(thuNgay('2026-12-20'), 'Chủ nhật, 20/12');
  });

  test('isoOf luôn đủ hai chữ số, đúng dạng server cần', () {
    expect(isoOf(DateTime(2026, 1, 5)), '2026-01-05');
  });

  test('so2 và ngayGio dùng chung', () {
    expect(so2(7), '07');
    expect(so2(12), '12');
    expect(ngayGio('2026-12-07T14:05:00'), '07/12 14:05');
    expect(ngayGio('2026-12-07T14:05:00', coNam: true), '07/12/2026 14:05');
    expect(ngayGio(null), '');
  });

  test('giờ bỏ phần giây', () {
    expect(hm('06:30:00'), '06:30');
  });

  test('tên ca', () {
    expect(caName('ca_toi'), 'Ca tối');
    expect(caName('ca_dem'), 'Ca dem'); // ca admin tự thêm
  });

  test('errText chỉ lấy câu báo lỗi của server', () {
    expect(errText(const PostgrestException(message: 'Tuan nay da khoa')),
        'Tuan nay da khoa');
  });
}
