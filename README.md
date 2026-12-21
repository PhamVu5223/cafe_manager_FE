# Cafe Manager

App quản lý nhân sự quán cà phê: đăng ký và xếp ca, chấm công, tính lương, nghỉ phép. Đồ án chuyên ngành của PhamVu.

Bản web: https://cafemanager-psi.vercel.app

## Chức năng

| Vai trò | Làm được |
| --- | --- |
| Nhân viên | Đăng ký ca tuần sau, xem lịch, chấm công, xem phiếu lương, xin nghỉ phép, pass ca |
| Quản lý | Phân công và chốt lịch, duyệt nghỉ phép, sửa công, bảng lương, thống kê, gửi thông báo |
| Admin | Quản lý nhân sự, cài đặt ca làm, cấp lại mật khẩu, bảng lương, thống kê |

Hệ thống tự xếp các ca còn thiếu người, nhắc lịch và áp dụng thay đổi ca theo giờ hẹn.

## Công nghệ

- **Giao diện:** Flutter, chạy trên web và Android.
- **Máy chủ:** Supabase (PostgreSQL). Nghiệp vụ và phân quyền viết bằng hàm PL/pgSQL.
- **Tác vụ hẹn giờ:** `pg_cron`. **Email:** ElasticEmail qua `pg_net`.
- **Triển khai:** GitHub Actions kiểm tra build, Vercel đưa bản web lên.

```
App Flutter  ->  hàm RPC (số điện thoại + mã phiên)  ->  hàm PostgreSQL  ->  bảng dữ liệu
```

App không đọc, ghi bảng trực tiếp. Mọi bảng bật Row Level Security, quyền được kiểm tra trong từng hàm.

## Chạy thử

Cần Flutter bản stable mới, có Dart 3.13.7 trở lên.

```
git clone https://github.com/PhamVu5223/cafe_manager_FE
cd cafe_manager_FE
flutter pub get
flutter run -d chrome
```

Muốn dùng database riêng, làm theo [sql/README.md](sql/README.md) rồi đổi địa chỉ Supabase trong `lib/main.dart`.

## Cấu trúc

| Thư mục | Nội dung |
| --- | --- |
| `lib/for_all` | Đăng nhập, phiên, menu, thông báo, hồ sơ |
| `lib/nhan_vien` | Các trang của nhân viên |
| `lib/quan_ly` | Phân công ca, duyệt nghỉ phép, quy định xếp lịch |
| `lib/quan_ly_va_admin` | Danh sách nhân viên, bảng lương, thống kê, gửi thông báo |
| `lib/admin` | Quản lý nhân sự, cài đặt ca, duyệt yêu cầu |
| `sql` | Toàn bộ bảng và hàm của database |
| `test` | Kiểm thử Flutter và kiểm thử SQL |
| `docs` | Thiết kế hệ thống, ERD, sơ đồ luồng, hồ sơ chấm lại |
