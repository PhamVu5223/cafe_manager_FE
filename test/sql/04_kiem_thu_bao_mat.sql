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

-- ---------- Đổi mật khẩu chỉ cho tài khoản đã có email ----------
select kt_loi('chua co email thi khong doi mat khau duoc',
  $$select tk_doi_matkhau('0910000003', thu.phien('0910000003'), 'matkhaumoi1')$$, 'them email');
update nhansu set email = 'phu@example.com' where sdt = '0910000003';
select tk_doi_matkhau('0910000003', thu.phien('0910000003'), 'matkhaumoi1');
select kt('co email thi doi mat khau duoc',
  (select hashpassword = crypt('matkhaumoi1', hashpassword) from nhansu where sdt = '0910000003'));
-- ---------- Lịch cố định: tự đăng ký tuần sau ----------
set thu.bay_gio = '2027-03-01 08:05+07';   -- thứ Hai, tuần sau bắt đầu 08/03
insert into nhansu (tennhansu, sdt, hashpassword, vaitro, luongtheogio, phucap, ngayvaolam) values
  ('LCD A', '0930000001', crypt('x', gen_salt('bf')), 'nhan_vien', 30000, 0, '2026-01-01'),
  ('LCD B', '0930000002', crypt('x', gen_salt('bf')), 'nhan_vien', 30000, 0, '2026-01-01'),
  ('LCD C', '0930000003', crypt('x', gen_salt('bf')), 'nhan_vien', 30000, 0, '2026-01-01');
insert into calam (maca, giobatdau, gioketthuc, hesoca, hoat_dong, so_nguoi_toi_thieu)
  values ('ca_giua', '10:00', '13:00', 1, true, 1);
create function thu.dk(p_sdt text) returns bigint language sql as
$$ select count(*) from dangkycalam d join nhansu n using (manhansu)
   where n.sdt = p_sdt and d.ngaylam between '2027-03-08' and '2027-03-14' and d.trangthai <> 'da_huy' $$;

select kt('luu lich co dinh thu Hai ca sang, thu Tu ca khuya',
  (nv_luu_lich_co_dinh('0930000001', thu.phien('0930000001'),
     '[{"thu":1,"maca":"ca_sang"},{"thu":3,"maca":"ca_khuya"},{"thu":1,"maca":"ca_sang"}]')->>'so_ca')::int = 2);
select kt('xem lai thay dang bat',
  (nv_xem_lich_co_dinh('0930000001', thu.phien('0930000001'))->>'bat')::boolean);
select kt_loi('hai ca trung gio cung mot thu bi chan',
  $$select nv_luu_lich_co_dinh('0930000002', thu.phien('0930000002'), '[{"thu":2,"maca":"ca_sang"},{"thu":2,"maca":"ca_giua"}]')$$,
  'trung gio');
select kt_loi('quan ly khong luu lich co dinh',
  $$select nv_luu_lich_co_dinh('0910000001', thu.phien('0910000001'), '[{"thu":1,"maca":"ca_sang"}]')$$,
  'Chi nhan vien');

-- D: lịch cố định quá 10 giờ một ngày vẫn lưu và vẫn được đăng ký đủ
insert into nhansu (tennhansu, sdt, hashpassword, vaitro, luongtheogio, phucap, ngayvaolam) values
  ('LCD D', '0930000004', crypt('x', gen_salt('bf')), 'nhan_vien', 30000, 0, '2026-01-01');
insert into calam (maca, giobatdau, gioketthuc, hesoca, hoat_dong, so_nguoi_toi_thieu)
  values ('ca_dai', '12:00', '18:00', 1, true, 1);
select nv_luu_lich_co_dinh('0930000004', thu.phien('0930000004'), '[{"thu":5,"maca":"ca_sang"},{"thu":5,"maca":"ca_dai"},{"thu":5,"maca":"ca_khuya"}]');

-- B: lưu rồi tắt -> không được tự đăng ký
select nv_luu_lich_co_dinh('0930000002', thu.phien('0930000002'), '[{"thu":2,"maca":"ca_sang"}]');
select nv_bat_lich_co_dinh('0930000002', thu.phien('0930000002'), false);
-- C: có nghỉ phép đã duyệt 10-12/03 -> ca thứ Tư bị bỏ qua, ca thứ Hai vẫn đăng ký
select nv_luu_lich_co_dinh('0930000003', thu.phien('0930000003'), '[{"thu":1,"maca":"ca_sang"},{"thu":3,"maca":"ca_sang"}]');
insert into nghiphep (manhansu, tungay, denngay, lydo, trangthai)
  select manhansu, '2027-03-10', '2027-03-12', 'nghi co viec', 'da_duyet' from nhansu where sdt = '0930000003';

select _job_dang_ky_lich_co_dinh();
select kt('bat lich co dinh thi duoc dang ky dung 2 ca', thu.dk('0930000001') = 2);
select kt('dang ky dung ngay va ca',
  exists (select 1 from dangkycalam d join nhansu n using (manhansu)
          where n.sdt = '0930000001' and d.ngaylam = '2027-03-10' and d.maca = 'ca_khuya' and d.trangthai = 'da_dang_ky'));
select kt('da tat thi khong tu dang ky', thu.dk('0930000002') = 0);
select kt('ngay nghi phep bi bo qua, ngay khac van dang ky', thu.dk('0930000003') = 1);
select kt('nhan vien nhan thong bao da dang ky san',
  exists (select 1 from thongbao t join nhansu n on n.manhansu = t.manhansu_nhan
          where n.sdt = '0930000001' and t.loai = 'lich_co_dinh'));

select kt('lich co dinh qua 10 gio mot ngay van dang ky du',
  thu.dk('0930000004') = 3 and _gio_du_kien_tuan(thu.ma('0930000004'), '2027-03-08') > 10);

-- Chạy lại không đè, không nhân đôi
select _job_dang_ky_lich_co_dinh();
select kt('chay lai khong dang ky trung', thu.dk('0930000001') = 2);
select kt_loi('bat lai khi chua luu lich thi bao loi',
  $$select nv_bat_lich_co_dinh('0910000004', thu.phien('0910000004'), true)$$, 'chua luu');
