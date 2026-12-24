-- Kiểm thử các lỗi trong phiếu chấm 21/12/2026: N1, V1, V2, V3, V4, V7, V9, V11.
-- Chạy sau 02_kiem_thu.sql, dùng tuần 04/01 đến 24/01/2027 và nhân sự riêng.
\set ON_ERROR_STOP on
\set QUIET on
set client_min_messages = notice;
set search_path = public, extensions, thu;

-- Ca làm có sẵn: sáng 06:30-11:00, trưa 11:00-14:00, chiều 14:00-18:00, tối 18:00-22:30
insert into nhansu (tennhansu, sdt, hashpassword, vaitro, luongtheogio, phucap, ngayvaolam) values
  ('QL Hai', '0910000001', crypt('x', gen_salt('bf')), 'quan_ly', 0, 0, '2026-01-01'),
  ('Em', '0910000002', crypt('x', gen_salt('bf')), 'nhan_vien', 30000, 100000, '2026-01-01'),
  ('Phu', '0910000003', crypt('x', gen_salt('bf')), 'nhan_vien', 30000, 0, '2026-01-01'),
  ('Giang', '0910000004', crypt('x', gen_salt('bf')), 'nhan_vien', 0, 0, '2026-01-01');
insert into phucap_theo_tuan (manhansu, tu_tuan, phucap)
select manhansu, date '2000-01-03', phucap from nhansu where sdt like '091%';

create function thu.ma(p_sdt text) returns int language sql as $$ select manhansu from nhansu where sdt = p_sdt $$;
create function thu.dk(p_sdt text, p_ngay date, p_ca text) returns int language sql as
$$ select madangky from dangkycalam where manhansu = thu.ma(p_sdt) and ngaylam = p_ngay and maca = p_ca and trangthai <> 'da_huy' $$;
create function thu.ql() returns text language sql as $$ select thu.phien('0910000001') $$;
create function thu.luong(p_sdt text, p_tuan date) returns jsonb language sql as
$$ select x from jsonb_array_elements(public.ql_bang_luong_tuan('0910000001', thu.ql(), p_tuan)->'ds') x
   where (x->>'manhansu')::int = thu.ma(p_sdt) $$;

-- ================= N1: quên chốt lịch =================
set thu.bay_gio = '2027-01-04 08:00+07';   -- sáng thứ Hai, tuần chưa chốt
insert into dangkycalam (manhansu, maca, ngaylam, trangthai) values
  (ma('0910000002'), 'ca_sang', '2027-01-04', 'da_dang_ky'),
  (ma('0910000002'), 'ca_sang', '2027-01-05', 'da_dang_ky');
select kt('xem duoc lich tuan dang chay',
  ql_lich_tuan_sau('0910000001', ql(), 0)->>'tu_ngay' = '2027-01-04');
select kt('chot tuan dang chay: chi chot ca chua bat dau',
  (ql_chot_lich('0910000001', ql(), 0)->>'so_ca_chot')::int = 1);
select kt('ca da qua van chua chot', (select trangthai from dangkycalam where madangky = dk('0910000002', '2027-01-04', 'ca_sang')) = 'da_dang_ky');
set thu.bay_gio = '2027-01-04 12:00+07';
select kt('bang cham cong hien ca quen chot de sua',
  (select (x->>'chua_chot')::boolean from jsonb_array_elements(ql_cham_cong_ngay('0910000001', ql(), '2027-01-04')) x) is true);
select kt('sua cong ca quen chot: 4,5 gio',
  (ql_sua_cham_cong('0910000001', ql(), dk('0910000002', '2027-01-04', 'ca_sang'), '06:30', '11:00', 'quen chot lich')->>'sogiolam')::numeric = 4.5);
select kt('sua cong xong thi ca thanh da chot', (select trangthai from dangkycalam where madangky = dk('0910000002', '2027-01-04', 'ca_sang')) = 'da_chot');
select kt_loi('khong xep them vao ca da bat dau',
  $$select ql_gan_ca('0910000001', thu.ql(), thu.ma('0910000003'), 'ca_sang', '2027-01-04')$$, 'da bat dau');
select ql_gan_ca('0910000001', ql(), ma('0910000003'), 'ca_chieu', '2027-01-06') \g /dev/null
select kt('xep nguoi thay cho ca chua bat dau cua tuan nay',
  (select trangthai from dangkycalam where madangky = dk('0910000003', '2027-01-06', 'ca_chieu')) = 'da_chot');
select ql_luu_xoa_ca('0910000001', ql(), array[dk('0910000003', '2027-01-06', 'ca_chieu')]) \g /dev/null
select kt('bo ca chua bat dau cua tuan nay', dk('0910000003', '2027-01-06', 'ca_chieu') is null);
select kt_loi('khong bo ca da bat dau',
  $$select ql_luu_xoa_ca('0910000001', thu.ql(), array[thu.dk('0910000002', '2027-01-04', 'ca_sang')])$$, 'chua bat dau');

set thu.bay_gio = '2027-01-10 20:00+07';   -- tối Chủ nhật, tuần sau có đăng ký nhưng chưa chốt
insert into dangkycalam (manhansu, maca, ngaylam, trangthai) values (ma('0910000003'), 'ca_sang', '2027-01-12', 'da_dang_ky');
select kt('toi Chu nhat nhac quan ly chot lich', job_nhac_lich('nhac_chot_gap') >= 1);
select kt('chi nhac mot lan', job_nhac_lich('nhac_chot_gap') = 0);

-- ================= V1: pass ca đã chấm vào =================
set thu.bay_gio = '2027-01-05 06:20+07';
select nv_cham_cong_vao('0910000002', phien('0910000002'), dk('0910000002', '2027-01-05', 'ca_sang')) \g /dev/null
select kt_loi('khong pass ca da cham vao',
  $$select nv_gui_pass_ca('0910000002', thu.phien('0910000002'), thu.dk('0910000002', '2027-01-05', 'ca_sang'), thu.ma('0910000003'), 'ban')$$,
  'da cham cong');
select kt('ca da cham vao khong hien trong danh sach pass',
  jsonb_array_length(nv_ca_co_the_pass('0910000002', phien('0910000002'))->'ca') = 0);
set thu.bay_gio = '2027-01-05 11:00+07';
select nv_cham_cong_ra('0910000002', phien('0910000002'), dk('0910000002', '2027-01-05', 'ca_sang')) \g /dev/null
set thu.bay_gio = '2027-01-05 18:00+07';
select ql_gan_ca('0910000001', ql(), ma('0910000002'), 'ca_sang', '2027-01-07') \g /dev/null
select nv_gui_pass_ca('0910000002', phien('0910000002'), dk('0910000002', '2027-01-07', 'ca_sang'), ma('0910000003'), 'ban') \g /dev/null
set thu.bay_gio = '2027-01-07 06:20+07';
select nv_cham_cong_vao('0910000002', phien('0910000002'), dk('0910000002', '2027-01-07', 'ca_sang')) \g /dev/null
select kt('nguoi gui da cham vao thi khong nhan pass duoc',
  (nv_tra_loi_pass_ca('0910000003', phien('0910000003'),
     (select max(mayeucau) from yeucaudoica), true)->>'ok')::boolean is false);

-- ================= V2: lương giờ 0 =================
set thu.bay_gio = '2027-01-05 18:00+07';
select kt_loi('khong xep ca cho nguoi chua co luong',
  $$select ql_gan_ca('0910000001', thu.ql(), thu.ma('0910000004'), 'ca_sang', '2027-01-08')$$, 'chua co luong');
insert into dangkycalam (manhansu, maca, ngaylam, trangthai) values (ma('0910000004'), 'ca_sang', '2027-01-08', 'da_dang_ky');
select kt_loi('khong chot lich khi con nguoi chua co luong',
  $$select ql_chot_lich('0910000001', thu.ql(), 0)$$, 'Giang');
update dangkycalam set trangthai = 'da_chot' where madangky = dk('0910000004', '2027-01-08', 'ca_sang');
set thu.bay_gio = '2027-01-08 06:30+07';
select kt_loi('khong cham cong voi luong 0',
  $$select nv_cham_cong_vao('0910000004', thu.phien('0910000004'), thu.dk('0910000004', '2027-01-08', 'ca_sang'))$$, 'chua co luong');
select kt_loi('khong dat luong gio bang 0',
  $$select ql_dat_luong('0910000001', thu.ql(), thu.ma('0910000003'), 0, 0)$$, 'lon hon 0');
select kt_loi('khong tao tai khoan voi luong 0',
  $$select ad_them_nhansu('0900000001', thu.phien('0900000001'), 'Moi', '0910000099', 0, 0)$$, 'lon hon 0');

-- ================= V3: phụ cấp theo tuần =================
set thu.bay_gio = '2027-01-07 11:00+07';
select nv_cham_cong_ra('0910000002', phien('0910000002'), dk('0910000002', '2027-01-07', 'ca_sang')) \g /dev/null
set thu.bay_gio = '2027-01-12 09:00+07';
select kt('tuan 04/01: 3 ca x 4,5 gio x 30.000 + 100.000', (luong('0910000002', '2027-01-04')->>'tong')::numeric = 505000);
select ql_dat_luong('0910000001', ql(), ma('0910000002'), 30000, 500000) \g /dev/null
select kt('tang phu cap khong lam doi tuan cu chua tra', (luong('0910000002', '2027-01-04')->>'phucap')::numeric = 100000);
select kt('phu cap moi ap dung tu tuan nay', (luong('0910000002', '2027-01-11')->>'phucap_macdinh')::numeric = 500000);

-- ================= V4, V11: đổi giờ ca =================
set thu.bay_gio = '2027-01-05 09:00+07';
select kt_loi('tu choi hai dong trung ma ca',
  $$select ad_de_xuat_doi_ca('0900000001', thu.phien('0900000001'),
     '[{"maca":"ca_moi_1","giobatdau":"18:00","gioketthuc":"20:00","hesoca":1},
       {"maca":"ca_moi_1","giobatdau":"20:00","gioketthuc":"22:30","hesoca":1},
       {"maca":"ca_toi","xoa":true}]'::jsonb, '2027-01-18')$$, 'trung ma ca');
-- Từ 18/01: trưa 11:00-15:00, chiều 15:00-18:00, bỏ ca tối, thêm ca khuya 18:00-22:30
select ad_de_xuat_doi_ca('0900000001', phien('0900000001'),
  '[{"maca":"ca_trua","giobatdau":"11:00","gioketthuc":"15:00","hesoca":1},
    {"maca":"ca_chieu","giobatdau":"15:00","gioketthuc":"18:00","hesoca":1},
    {"maca":"ca_toi","xoa":true},
    {"maca":"ca_khuya","giobatdau":"18:00","gioketthuc":"22:30","hesoca":1.2}]'::jsonb, '2027-01-18') \g /dev/null
select kt('ca moi duoc tao san nhung chua hoat dong', (select not hoat_dong from calam where maca = 'ca_khuya'));

set thu.bay_gio = '2027-01-12 09:00+07';   -- tuần sau là tuần áp dụng
select ql_gan_ca('0910000001', ql(), ma('0910000003'), 'ca_chieu', '2027-01-13') \g /dev/null
select kt('bang lich tuan ap dung dung ca moi',
  (select string_agg(x->>'maca', ',' order by x->>'giobatdau') from jsonb_array_elements(ql_lich_tuan_sau('0910000001', ql(), 1)->'ca') x)
  = 'ca_sang,ca_trua,ca_chieu,ca_khuya');
select kt('nhan vien dang ky duoc ca moi cho tuan ap dung',
  (nv_luu_lich_tuan_sau('0910000003', phien('0910000003'), '[{"ngaylam":"2027-01-18","maca":"ca_khuya"}]'::jsonb)->>'them')::int = 1);
select kt('ca dang ky tuan ap dung luu gio va he so moi',
  (select (ca_batdau, ca_heso) = ('18:00'::time, 1.2) from dangkycalam where madangky = dk('0910000003', '2027-01-18', 'ca_khuya')));
select kt_loi('khong dang ky ca da bo cho tuan ap dung',
  $$select nv_luu_lich_tuan_sau('0910000003', thu.phien('0910000003'), '[{"ngaylam":"2027-01-19","maca":"ca_toi"}]'::jsonb)$$, 'khong ton tai');
select kt_loi('khong thay de xuat da dung cho tuan sau',
  $$select ad_huy_dexuat_ca('0900000001', thu.phien('0900000001'))$$, 'khong thay hay huy');

set thu.bay_gio = '2027-01-18 00:05+07';
select _job_ap_dung_thaydoi_calam() \g /dev/null
select kt('ap dung xong thi ca chieu la 15:00-18:00', (select giobatdau = '15:00' from calam where maca = 'ca_chieu'));
select kt('sua cong ca cu theo gio ca luc lam: 4 gio, khong phai 3',
  (ql_sua_cham_cong('0910000001', ql(), dk('0910000003', '2027-01-13', 'ca_chieu'), '14:00', '18:00', 'quen cham cong')->>'sogiolam')::numeric = 4);

-- ================= V7: giờ tối đa =================
set thu.bay_gio = '2027-01-19 09:00+07';
select kt('nhan vien duoc dang ky qua 10 gio mot ngay',
  (nv_luu_lich_tuan_sau('0910000002', phien('0910000002'),
     '[{"ngaylam":"2027-01-25","maca":"ca_sang"},{"ngaylam":"2027-01-25","maca":"ca_trua"},{"ngaylam":"2027-01-25","maca":"ca_chieu"}]'::jsonb)->>'them')::int = 3);
select kt_loi('con nguoi vuot gio trong ngay thi khong chot duoc',
  $$select ql_chot_lich('0910000001', thu.ql())$$, 'gio ngay 25/01');
select kt('chot bi chan thi ca van o trang thai cho chot',
  (select count(*) = 3 from dangkycalam where manhansu = ma('0910000002') and ngaylam = '2027-01-25' and trangthai = 'da_dang_ky'));
-- dat tran tuan 8 gio, bo bot ca de moi ngay hop le nhung ca tuan van qua
select ql_dat_quydinh_xeplich('0910000001', ql(), ma('0910000002'), 8, true, true) \g /dev/null
select nv_luu_lich_tuan_sau('0910000002', phien('0910000002'),
  '[{"ngaylam":"2027-01-25","maca":"ca_sang"},{"ngaylam":"2027-01-27","maca":"ca_sang"}]'::jsonb) \g /dev/null
select kt_loi('vuot gio toi da tuan cung khong chot duoc',
  $$select ql_chot_lich('0910000001', thu.ql())$$, 'gio trong tuan');
select nv_luu_lich_tuan_sau('0910000002', phien('0910000002'), '[]'::jsonb) \g /dev/null
select ql_dat_quydinh_xeplich('0910000001', ql(), ma('0910000002'), 8, true, true) \g /dev/null
select ql_gan_ca('0910000001', ql(), ma('0910000002'), 'ca_sang', '2027-01-26') \g /dev/null
select kt_loi('quan ly xep tay qua gio toi da tuan bi chan',
  $$select ql_gan_ca('0910000001', thu.ql(), thu.ma('0910000002'), 'ca_sang', '2027-01-27')$$, 'moi tuan');
select kt('bi chan thi khong luu ca do', dk('0910000002', '2027-01-27', 'ca_sang') is null);

-- ================= V9: đơn nghỉ quá hạn =================
insert into nghiphep (manhansu, tungay, denngay, lydo) values (ma('0910000003'), '2027-01-15', '2027-01-17', 'om');
select kt_loi('khong duyet don nghi da qua ngay bat dau',
  $$select ql_xuly_nghiphep('0910000001', thu.ql(), (select max(manghiphep) from public.nghiphep), true, null)$$, 'da qua');
