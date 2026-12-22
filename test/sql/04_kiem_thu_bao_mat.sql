-- Kiểm thử các sửa đổi bảo mật ngày 22/12/2026 (sql/nang_cap/18).
-- Chạy sau 03_kiem_thu_quy_trinh.sql, dùng lại nhân sự của 02 và 03.
\set ON_ERROR_STOP on
\set QUIET on
set client_min_messages = notice;
set search_path = public, extensions, thu;

-- ---------- Quên mật khẩu không lộ số của admin ----------
select kt('admin chua co email: tra ve giong so khong ton tai',
  quenmk_bat_dau('0900000001') = quenmk_bat_dau('0999999999'));
select kt('so khong ton tai khong tao yeu cau nao',
  (select count(*) from yeucaumatkhau y join nhansu n using (manhansu) where n.vaitro = 'admin') = 0);

-- ---------- Danh sách nhân sự không gửi số điện thoại cho quản lý ----------
select kt('quan ly khong nhan so dien thoai trong danh sach',
  not exists (select 1 from jsonb_array_elements(ql_ds_nhansu('0900000002', thu.phien('0900000002'))) x where x ? 'sdt'));
select kt('admin van nhan so dien thoai trong danh sach',
  (select bool_and(x ? 'sdt') from jsonb_array_elements(ql_ds_nhansu('0900000001', thu.phien('0900000001'))) x));
select kt('quan ly xem so cua tung nguoi khi mo chi tiet',
  ql_sdt_nhansu('0900000002', thu.phien('0900000002'), 4) = '0900000004');
select kt_loi('nhan vien khong xem duoc so nguoi khac',
  $$select ql_sdt_nhansu('0900000004', thu.phien('0900000004'), 3)$$, 'Chi quan ly');

-- ---------- Hàm app không dùng thì không gọi được từ ngoài ----------
set role anon;
select kt_loi('khoa cong khai khong goi duoc ad_xoa_nhansu',
  $$select ad_xoa_nhansu('0900000001', 'x', 3)$$, 'permission denied');
select kt_loi('khoa cong khai khong goi duoc nv_lich_tuan_sau',
  $$select nv_lich_tuan_sau('0900000003', 'x')$$, 'permission denied');
select kt_loi('khoa cong khai khong goi duoc gui_yeucau_quen_matkhau',
  $$select gui_yeucau_quen_matkhau('0900000003', 'x')$$, 'permission denied');
reset role;

-- ---------- Nghỉ phép chỉ cho tuần chưa chốt ----------
set thu.bay_gio = '2027-02-02 09:00+07';
select kt('xin nghi tuan sau khi chua chot thi duoc',
  (nv_xin_nghiphep('0910000003', thu.phien('0910000003'), '2027-02-09', '2027-02-11', 've que co viec')->>'ok')::boolean);
insert into chotlich (tuan_tu_ngay) values ('2027-02-15');
select kt_loi('xin nghi tuan da chot thi bi chan',
  $$select nv_xin_nghiphep('0910000003', thu.phien('0910000003'), '2027-02-16', '2027-02-18', 've que co viec')$$, 'da chot');