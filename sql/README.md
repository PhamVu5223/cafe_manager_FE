# SQL của Cafe Manager

Bộ file 01 đến 13 được xuất từ database Supabase ngày 19/12/2026, cộng các thay đổi trong `nang_cap/`.

**Không chạy file 01 đến 13 trên Supabase đang dùng.** Chỉ dùng khi dựng database mới.

| File | Nội dung |
| --- | --- |
| `01_bang_du_lieu.sql` | Bảng, khóa, chỉ mục, RLS |
| `02_dang_nhap_va_phien.sql` | Đăng nhập, mã phiên và khóa tạm khi nhập sai nhiều lần |
| `03_tai_khoan_nhan_su.sql` | Tạo tài khoản, đổi vai trò, vô hiệu hóa, yêu cầu xóa, hồ sơ cá nhân |
| `04_email_va_quen_mat_khau.sql` | Đổi mật khẩu, quên mật khẩu, email và mã xác nhận |
| `05_cai_dat_ca_lam.sql` | Ca làm, giờ mở cửa và đề xuất đổi ca |
| `06_dang_ky_va_chot_lich.sql` | Đăng ký lịch, phân công ca, chốt lịch, yêu cầu sửa lịch |
| `07_tu_dong_xep_lich.sql` | Quy định xếp lịch từng người và tự xếp lịch |
| `08_nghi_phep_va_pass_ca.sql` | Nghỉ phép và pass ca |
| `09_cham_cong_va_sua_cong.sql` | Chấm công vào, ra và sửa công |
| `10_luong_va_thong_ke.sql` | Phiếu lương, bảng lương và thống kê |
| `11_thong_bao.sql` | Thông báo trong app và nhắc lịch |
| `12_tac_vu_hen_gio.sql` | Các tác vụ tự chạy theo giờ |
| `13_phan_quyen_ham.sql` | Quyền gọi hàm, luôn chạy cuối |

## Nâng cấp database đang dùng

Các file trong `nang_cap/` chạy trên Supabase đang dùng, mỗi file một lần, theo thứ tự số. Nội dung của chúng đã có sẵn trong file 01 đến 13.

| File | Nội dung |
| --- | --- |
| `nang_cap/14_sua_cong_va_luong.sql` | Giờ công theo khung ca, khóa tuần đã trả lương, quản lý không đi ca |
| `nang_cap/15_ca_trung_gio_va_pass_ca.sql` | Chặn đăng ký ca trùng giờ, kiểm tra ngày làm cuối khi pass ca |
| `nang_cap/16_sua_loi_luong_va_cham_cong.sql` | Chặn trả lương khi còn ca chưa chấm ra hoặc tổng âm, bỏ phụ cấp khi vắng cả tuần, chấm ra ca tối sau nửa đêm |
| `nang_cap/17_sua_loi_quy_trinh_va_thiet_ke.sql` | Chốt và xếp ca tuần đang chạy khi quên chốt, lưu giờ ca vào từng dòng đăng ký, phụ cấp theo tuần, lương giờ phải lớn hơn 0, giờ tối đa ở mọi cách xếp, chặn pass ca đã chấm. Có đổi bảng, nên sao lưu dữ liệu trước khi chạy |
| `nang_cap/18_khoa_xep_ca_va_an_so_dien_thoai.sql` | Khóa dòng nhân sự khi xếp ca (hai người xếp cùng lúc không tạo được ca chồng giờ), quên mật khẩu không lộ số admin, chặn gọi 3 hàm không dùng, quản lý không nhận danh sách số điện thoại (thêm hàm `ql_sdt_nhansu`), xin nghỉ phép được cho mọi tuần chưa chốt lịch |
| `nang_cap/19_lich_co_dinh_va_doi_mat_khau.sql` | Đổi mật khẩu chủ động cần có email; lịch cố định của nhân viên (bảng `lichcodinh`, bật/tắt), sáng thứ Hai 08:05 tự đăng ký tuần sau cho người đang bật; đăng ký ca không giới hạn giờ, giờ tối đa kiểm tra lúc chốt lịch |
## Dựng database mới

1. Tạo dự án Supabase mới. Trong Database → Extensions, bật `pg_net` và `pg_cron`.
2. Vào SQL Editor, chạy lần lượt từ file 01 đến file 13.
3. Tạo tài khoản admin đầu tiên. Thay ba chỗ trong ngoặc nhọn rồi chạy, không lưu lại vào Git:

```sql
insert into public.nhansu (tennhansu, sdt, hashpassword, vaitro, luongtheogio, ngayvaolam)
values ('<Họ tên>', '<Số điện thoại>',
        extensions.crypt('<Mật khẩu>', extensions.gen_salt('bf')), 'admin', 0, current_date);
```

4. Điền cấu hình gửi email trong bảng `cauhinh`: `email_api_key`, `email_gui_tu`, `email_ten_gui`.
5. Đổi địa chỉ và khóa công khai Supabase trong `lib/main.dart`.

## Khi sửa một hàm

Sửa trong file tương ứng, chạy riêng hàm đó trên Supabase rồi commit. Nếu thêm hàm mới, thêm cả dòng phân quyền vào file 13.

## Kiểm thử

`bash test/sql/chay_kiem_thu.sh` dựng một database PostgreSQL tạm từ file 01 đến 13 rồi chạy 99 bài kiểm thử về lương, chấm công, lịch, nghỉ phép, phân quyền và bảo mật. GitHub Actions tự chạy mỗi lần push. Không chạy trên Supabase.