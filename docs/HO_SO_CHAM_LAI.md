# Cafe Manager: hồ sơ chấm lại

| Mục | Nội dung |
| --- | --- |
| Đề tài | App quản lý nhân sự quán cà phê |
| Sinh viên | PhamVu |
| Mã nguồn | https://github.com/PhamVu5223/cafe_manager_FE, nhánh `master` |
| Lần chấm trước | 19/12/2026, commit `82ebb59`, 6,5/10 |
| Lần chấm gần nhất | 21/12/2026, commit `580bac8`, 6,6/10 |
| Commit nộp lần này | Commit mới nhất trên `master` |
| Bản web | https://cafemanager-psi.vercel.app |
| Ngày báo cáo | 24/12/2026 |

Hồ sơ này trả lời từng mục của phiếu chấm ngày 21/12. Commit `580bac8` chưa có các bản sửa của file 16 (đã chạy trên Supabase ngày 20/12 nhưng chưa đưa lên GitHub); lần nộp này đưa lên cả file 16 và file 17.

## 1. Tóm tắt

| Mức | Lỗi trong phiếu | Đã sửa | Chưa sửa |
| --- | --- | --- | --- |
| Nặng | N1, N2 | N1 | N2 |
| Vừa | V1 đến V12 | V1 đến V7, V9 đến V12; V8 sửa một phần | Thu hồi đơn nghỉ đã duyệt (phần sau của V9) |
| Nhẹ | 10 lỗi | 3 (ngày vào làm, câu "để trống = không giới hạn", mã ca trùng ở app) | 7 |

- `sql/nang_cap/16_sua_loi_luong_va_cham_cong.sql`: V5, V6, V8, V10. Đã chạy trên Supabase.
- `sql/nang_cap/17_sua_loi_quy_trinh_va_thiet_ke.sql`: N1, V1, V2, V3, V4, V7, V9, V11. Có đổi bảng.
- Các file `sql/01` đến `sql/13` đã gộp cả hai bản sửa. Dựng database mới từ 13 file này cho kết quả giống hệt database cũ chạy thêm file 16 và 17: cùng hàm, cột, trigger và quyền.
- 71 câu kiểm thử SQL ở `test/sql/`, chạy trong CI. Bản hiện tại đạt cả 71.

## 2. Lỗi đã sửa

| Lỗi | Cách sửa | Hàm, file |
| --- | --- | --- |
| N1. Quên chốt lịch | Quản lý chọn "Tuần này" ở trang Phân công ca: chốt, thêm, bỏ được các ca chưa bắt đầu. Ca đã qua hiện ở trang Chấm công với nhãn "Chưa chốt"; sửa công xong thì ca thành đã chốt và được tính lương. 20:00 Chủ nhật nhắc quản lý lần hai nếu tuần sau chưa chốt | `ql_lich_tuan_sau`, `ql_chot_lich` (thêm `p_tuan`), `ql_gan_ca`, `ql_luu_xoa_ca`, `ql_sua_cham_cong`, `ql_cham_cong_ngay`, `job_nhac_lich`; `ql_chot_ca_lam.dart` |
| V1. Pass ca đã chấm vào | Chặn ở cả lúc gửi và lúc nhận; ca đã chấm không hiện trong danh sách pass | `nv_gui_pass_ca`, `nv_tra_loi_pass_ca`, `nv_ca_co_the_pass` |
| V2. Lương giờ 0 | Bỏ `nullif`. Lương giờ phải lớn hơn 0 khi tạo tài khoản và khi sửa lương. Người lương 0 không chấm công, không được xếp, nhận pass hay chốt lịch được; máy tự xếp bỏ qua họ. Form tạo tài khoản không điền sẵn 0 | `_tinh_luong_tuan`, `nv_luong_tuan`, `nv_cham_cong_vao`, `ql_chot_lich`, `ql_gan_ca`, `ql_dat_luong`, `ad_them_nhansu`; `ad_accounts_page.dart`, `qa_danh_sach_nhan_su.dart` |
| V3. Phụ cấp theo thời điểm | Bảng mới `phucap_theo_tuan`. Đổi phụ cấp chỉ áp dụng từ tuần này. Phụ cấp quản lý nhập tay tách khỏi mức mặc định (`luongtuan.phucap` trống = dùng mặc định). Vắng cả tuần thì phụ cấp bằng 0 kể cả khi đã lưu ghi chú (file 16) | `_phucap_mac_dinh`, `_tinh_luong_tuan`, `ql_dat_luong`, `ql_dat_luongtuan`, `ql_bang_luong_tuan` |
| V4. Đổi giờ ca làm sai công cũ | Giờ và hệ số ca lưu vào từng dòng `dangkycalam`. Tuần bắt đầu áp dụng đề xuất đổi ca dùng đúng ca mới khi đăng ký, xếp và chốt. Không thay hay hủy được đề xuất khi tuần áp dụng đã mở đăng ký | `_ds_ca_ngay`, `_ca_theo_ngay`, `_ca_cua_tuan`, trigger `trg_gan_gio_ca`, `ad_de_xuat_doi_ca`, `ad_huy_dexuat_ca` và các hàm chấm công, lương, lịch, pass ca |
| V5. Chấm ra sau nửa đêm | Trả thêm ca hôm qua đã vào, chưa ra, còn trong hạn 4 giờ | `nv_ca_hom_nay` (file 16) |
| V6. Trả lương thiếu kiểm tra | Chặn khi còn ca chưa chấm ra, chặn tổng âm | `ql_dat_luongtuan` (file 16) |
| V7. Giờ tối đa | Kiểm tra 10 giờ/ngày và giờ tối đa/tuần (riêng từng người hoặc mức chung 48 giờ) ở mọi đường ghi: tự đăng ký, quản lý xếp tay, nhận pass ca, máy tự xếp | `_kiem_tra_gio_toi_da`, `nv_luu_lich_tuan_sau`, `ql_gan_ca`, `nv_tra_loi_pass_ca` |
| V8. Đổi email bằng mã phiên cũ | Chỉ phiên tạo trong 10 phút gần nhất mới gửi được mã đổi email | `tk_gui_ma_email` (file 16) |
| V9. Duyệt đơn nghỉ quá hạn | Không duyệt được đơn đã qua ngày bắt đầu; quản lý từ chối rồi sửa công nếu cần | `ql_xuly_nghiphep` |
| V10. Bỏ ca đã chốt không báo | Gửi thông báo cho nhân viên | `ql_luu_xoa_ca` (file 16) |
| V11. Mã ca trùng | Server từ chối hai dòng cùng mã; app sinh mã không trùng với ca đang có | `ad_de_xuat_doi_ca`; `ad_cai_dat_ca_lam.dart` |
| V12. Không có kiểm thử | Thay test mẫu, thêm test SQL, chạy cả hai trong CI | `test/`, `.github/workflows/deploy.yml` |
| Nhẹ: ngày vào làm lệch | Dùng ngày theo giờ Việt Nam | `ad_them_nhansu` |
| Nhẹ: "để trống = không giới hạn" | Sửa câu: để trống dùng mức chung 48 giờ | `ql_quy_chuan_xeplich.dart` |
| Đặt lại mật khẩu | Xóa bộ đếm sai khi đặt lại thành công; từ chối `123456` | `quenmk_xacnhan` (file 16) |
| README | Ghi yêu cầu Flutter theo `pubspec.yaml` (Dart 3.13.7 trở lên) | `README.md` |

## 3. Cách kiểm tra lại

```
flutter test
bash test/sql/chay_kiem_thu.sh
```

Lệnh thứ hai cần PostgreSQL trên máy. Nó dựng một database tạm từ `sql/01` đến `sql/13`, thay `now()` bằng đồng hồ giả rồi chạy `02_kiem_thu.sql` (35 câu) và `03_kiem_thu_quy_trinh.sql` (36 câu). `pg_cron`, `pg_net` và các vai trò của Supabase được giả lập, nên việc hẹn giờ và gửi email thật không nằm trong phạm vi kiểm thử này.

| Lỗi | Ví dụ câu kiểm thử |
| --- | --- |
| N1 | Sáng thứ Hai chốt tuần đang chạy: chỉ ca chưa bắt đầu được chốt; sửa công ca đã qua được 4,5 giờ và ca thành đã chốt |
| V1 | Chấm vào rồi pass thì bị chặn; người gửi chấm vào sau khi gửi thì người nhận không nhận được |
| V2 | Không xếp, chốt, chấm công khi lương 0; không đặt lương 0 |
| V3 | Tăng phụ cấp từ 100.000 lên 500.000: tuần cũ giữ 100.000, tuần này 500.000 |
| V4 | Đổi ca chiều 14:00–18:00 thành 15:00–18:00, sửa công ca cũ 14:00–18:00 vẫn được 4 giờ; tuần áp dụng đăng ký được ca mới, không đăng ký được ca đã bỏ |
| V7 | Đăng ký quá 10 giờ một ngày bị chặn; quản lý xếp tay vượt giờ tối đa tuần bị chặn |
| V9 | Không duyệt đơn nghỉ đã qua ngày bắt đầu |
| V11 | Hai dòng trùng mã ca bị từ chối |

File 17 còn được thử theo cách chạy trên Supabase: dựng database bằng bộ SQL của commit `580bac8`, chạy file 16, thêm dữ liệu (ca đã chấm, lương tuần chưa trả, đề xuất đổi ca đang chờ), rồi chạy file 17 hai lần liền. Cả hai lần không lỗi, và kết quả giống database dựng mới.

## 4. Lỗi chưa sửa

| Lỗi | Lý do và cách xử lý hiện nay |
| --- | --- |
| N2. Mật khẩu mặc định `123456` | Giữ để demo và bàn giao dễ. Server bắt đổi mật khẩu ở lần đăng nhập đầu. Hướng sửa: mật khẩu tạm ngẫu nhiên, có hạn, hiện một lần cho admin; bỏ cờ `phaidoimk` khỏi dữ liệu quản lý nhận |
| V8, phần còn lại | Chưa bắt nhập lại mật khẩu khi đổi email, chưa báo về email cũ |
| V9, phần sau | Chưa có thao tác thu hồi đơn nghỉ đã duyệt |
| N1, phần admin | Admin chưa chốt thay được; quản lý vẫn là người chốt |
| Bảng `calam` nhận ca qua đêm (10:00–09:00) | Chưa kiểm tra ở bảng |

Các lỗi nhẹ còn lại: lưu lịch đúng lúc chốt có thể sót ca (cần khóa theo tuần), báo "đã chốt" khi tuần chỉ có ca xếp tay, gối ca 30 phút, hủy hẹn vô hiệu hóa không trả lại ca, bcrypt cost 6, câu báo lỗi không dấu, chưa có màn hình nhật ký trả lương, code thừa.

## 5. Đính chính tài liệu

| Nội dung | Thực tế hiện nay |
| --- | --- |
| Phiên bản Flutter | Cần bản có Dart 3.13.7 trở lên, theo `pubspec.yaml`. README đã sửa |
| Chấm ra trong 4 giờ sau khi hết ca | Đúng với mọi ca, kể cả ca tối qua nửa đêm |
| Đổi lương không ảnh hưởng ca đã chấm | Đúng. Lương giờ 0 không chấm công được |
| Tuần không đi làm thì không có phụ cấp | Đúng, kể cả khi tuần đã được lưu ghi chú |
| Đổi phụ cấp | Áp dụng từ tuần này, tuần cũ giữ mức cũ |
| Quản lý đặt giờ tối đa mỗi tuần | Áp dụng ở mọi cách xếp ca, để trống thì dùng mức chung 48 giờ |
| Đổi giờ ca | Không làm đổi giờ công của ca cũ; áp dụng đúng từ tuần hiệu lực |
| Sau khi chốt, muốn đổi thì dùng pass ca | Đúng với nhân viên. Quản lý vẫn thêm, bỏ được ca chưa bắt đầu, và nhân viên được báo khi bị bỏ ca |
| Server yêu cầu các ca phủ kín giờ mở cửa | Đúng, mã ca trùng bị từ chối |

## 6. Thiết kế hệ thống

### 6.1. Kiến trúc

```mermaid
flowchart LR
  A["App Flutter<br/>web và Android"] -- "Gọi hàm: số điện thoại + mã phiên" --> B["Hàm PostgreSQL<br/>kiểm tra phiên, vai trò, nghiệp vụ"]
  B --> C[("20 bảng<br/>bật RLS")]
  D["pg_cron<br/>tác vụ hẹn giờ"] --> B
  B -- "pg_net" --> E["ElasticEmail"]
```

App không đọc, ghi bảng trực tiếp. RLS bật nhưng không có policy, nên khóa công khai không đọc được dòng nào; mọi truy cập đi qua hàm `SECURITY DEFINER` có kiểm tra quyền.

### 6.2. Use case

| Vai trò | Việc làm được |
| --- | --- |
| Nhân viên | Đăng ký ca tuần sau, xem lịch, chấm công, xem phiếu lương, xin nghỉ phép, pass ca, sửa hồ sơ |
| Quản lý | Phân công và chốt lịch, đặt quy định xếp lịch, duyệt nghỉ phép, xem và sửa công, đặt lương, bảng lương, thống kê, gửi thông báo, yêu cầu xóa nhân viên |
| Admin | Tạo và vô hiệu hóa tài khoản, duyệt yêu cầu xóa, đổi vai trò, cấp lại mật khẩu, cài đặt ca, sửa công, bảng lương, mở lại tuần đã trả, thống kê |
| Hệ thống | Nhắc đăng ký, tự xếp ca thiếu người, áp dụng thay đổi ca, vô hiệu hóa tài khoản đến hạn |

### 6.3. ERD phần nghiệp vụ chính

```mermaid
erDiagram
  nhansu ||--o{ dangkycalam : "làm"
  calam ||--o{ dangkycalam : "thuộc ca"
  dangkycalam ||--o| chamcong : "được chấm"
  dangkycalam ||--o{ chamcong_sua : "lần sửa công"
  dangkycalam ||--o{ yeucaudoica : "được pass"
  nhansu ||--o{ luongtuan : "lương tuần"
  nhansu ||--o{ luongtuan_nhatky : "nhật ký trả"
  nhansu ||--o{ nghiphep : "xin nghỉ"
  nhansu ||--o| quydinh_xeplich : "quy định riêng"
  nhansu |o--o{ chotlich : "chốt"
  nhansu ||--o{ phucap_theo_tuan : "phụ cấp theo tuần"

  nhansu {
    int manhansu PK
    varchar sdt UK
    varchar tennhansu
    varchar vaitro
    numeric luongtheogio
    numeric phucap
    varchar trangthai
  }
  calam {
    varchar maca PK
    time giobatdau
    time gioketthuc
    numeric hesoca
    int so_nguoi_toi_thieu
  }
  dangkycalam {
    int madangky PK
    int manhansu FK
    varchar maca FK
    date ngaylam
    varchar trangthai
    boolean tu_dong
    time ca_batdau
    time ca_ketthuc
    numeric ca_heso
  }
  chamcong {
    int machamcong PK
    int madangky FK
    time giovao
    time giora
    numeric sogiolam
    numeric luonggio_luc_lam
    numeric hesoca_luc_lam
  }
  luongtuan {
    bigint maluongtuan PK
    int manhansu FK
    date tuan_tu_ngay
    numeric phucap
    numeric thuong
    numeric phat
    varchar trangthai
    jsonb chot_luong
  }
  phucap_theo_tuan {
    int manhansu PK
    date tu_tuan PK
    numeric phucap
  }
  chotlich {
    date tuan_tu_ngay PK
    int manhansu_chot FK
    timestamptz ngaychot
  }
```

Các bảng còn lại:

| Nhóm | Bảng |
| --- | --- |
| Đăng nhập | `phien_dangnhap`, `dangnhap_that_bai`, `maxacnhan` |
| Yêu cầu | `yeucaumatkhau`, `yeucauxoa`, `yeucauchinhsua` |
| Cài đặt | `cauhinh`, `calam_dexuat` |
| Thông báo | `thongbao` |

### 6.4. Luồng từ đăng ký ca đến trả lương

```mermaid
flowchart TD
  A["Nhân viên đăng ký ca tuần sau"] --> B["17:00 thứ Năm<br/>hệ thống xếp bù ca thiếu người"]
  B --> C["Quản lý xem lại, thêm hoặc bỏ người"]
  C --> D["Quản lý chốt lịch<br/>(nhắc lại 20:00 Chủ nhật)"]
  D -. "Quên chốt" .-> Q["Sáng thứ Hai: chốt ca chưa bắt đầu<br/>ca đã qua thì sửa công"]
  Q --> E
  D --> E["Nhân viên chấm vào<br/>sớm tối đa 15 phút"]
  E --> F{"Chấm ra trong 4 giờ<br/>sau khi hết ca?"}
  F -- "Có" --> G["Tính giờ trong khung ca"]
  F -- "Không" --> H["Quản lý sửa công, ghi lý do"]
  H --> G
  M["Quản lý giảm tiền phạt"] --> J
  G --> I["Tiền ca = giờ × lương giờ × hệ số"]
  I --> J["Lương tuần = tiền ca + phụ cấp + thưởng − phạt"]
  J --> K{"Đánh dấu đã trả"}
  K -- "Còn ca thiếu giờ ra" --> H
  K -- "Tổng âm" --> M
  K -- "Hợp lệ" --> L["Khóa tuần, lưu số liệu, ghi nhật ký"]
```

### 6.5. Luồng đăng nhập

```mermaid
sequenceDiagram
  participant A as App
  participant S as Hàm login_staff
  participant D as Database
  A->>S: Số điện thoại, mật khẩu
  S->>D: Tài khoản có đang bị khóa tạm?
  alt Sai mật khẩu
    S->>D: Cộng số lần sai, đủ 5 lần thì khóa 15 phút
    S-->>A: Từ chối
  else Đúng mật khẩu
    S->>D: Tạo mã phiên ngẫu nhiên, hạn 30 ngày
    S-->>A: Mã phiên
    Note over A: Không lưu mật khẩu.<br/>Tài khoản mới phải đổi mật khẩu trước
  end
  A->>D: Các lần gọi sau gửi số điện thoại + mã phiên
```

### 6.6. Giữ đúng dữ liệu quá khứ

Đây là câu hỏi phản biện số 10 của phiếu chấm.

| Thay đổi | Lưu ở đâu | Dữ liệu cũ |
| --- | --- | --- |
| Giờ và hệ số ca | `dangkycalam.ca_batdau`, `ca_ketthuc`, `ca_heso`. Trigger `trg_gan_gio_ca` điền khi tạo dòng, theo giờ ca áp dụng cho ngày đó | Sửa công, lương dự kiến và tự xếp lịch đều đọc giờ đã lưu, không đọc bảng `calam` |
| Lương giờ | `chamcong.luonggio_luc_lam` lúc chấm vào | Không còn lấy mức hiện tại khi lương lúc chấm là 0, vì lương 0 không chấm được nữa |
| Phụ cấp mặc định | `phucap_theo_tuan`, mỗi dòng áp dụng từ một thứ Hai | Tuần cũ dùng mức của tuần đó. `luongtuan.phucap` để trống nghĩa là quản lý không sửa tay |

Chuyển dữ liệu đang chạy (file 17): điền giờ ca cho các dòng cũ theo bảng `calam` hiện tại, dòng nào thuộc tuần mà đề xuất đổi ca đã có hiệu lực thì lấy giờ mới, rồi mới đặt `not null`. Phụ cấp hiện tại của mỗi người được ghi là mức áp dụng từ 03/01/2000. Cả file chạy trong một giao dịch, lỗi thì không đổi gì.

## 7. Hạn chế

- Chấm công bằng nút bấm, chưa xác minh nhân viên có mặt ở quán. Hướng phát triển: mã QR đổi liên tục tại quầy.
- Mật khẩu mặc định `123456` còn yếu cho đến khi nhân viên đổi.
- Giao diện mới có kiểm thử cho các hàm định dạng, chưa có kiểm thử màn hình.
- Thuật toán xếp lịch là tham lam: nhanh, dễ giải thích, nhưng không bảo đảm tìm được cách xếp tốt nhất.
