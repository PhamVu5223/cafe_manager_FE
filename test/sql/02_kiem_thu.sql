-- Kiểm thử lương, chấm công và phân quyền. Chạy bằng chay_kiem_thu.sh.
-- Dùng tuần 07/12 đến 13/12/2026. Một câu sai là dừng và báo lỗi.
\set ON_ERROR_STOP on
\set QUIET on
set client_min_messages = notice;
set search_path = public, extensions, thu;

-- kt: điều kiện phải đúng.  kt_loi: câu lệnh phải bị từ chối với đúng lý do.
create function thu.kt(ten text, dung boolean) returns void language plpgsql as $$
begin
  if dung is not true then raise exception 'SAI: %', ten; end if;
  raise notice 'DAT: %', ten;
end $$;
create function thu.kt_loi(ten text, cau text, mong text) returns void language plpgsql as $$
begin
  begin
    execute cau;
  exception when others then
    if sqlerrm ilike '%' || mong || '%' then raise notice 'DAT: %', ten; return; end if;
    raise exception 'SAI: % (bao loi khac: %)', ten, sqlerrm;
  end;
  raise exception 'SAI: % (khong bi chan)', ten;
end $$;
-- Mã phiên của một người, coi như vừa đăng nhập
create function thu.phien(p_sdt text) returns text language sql as
$$ select public._tao_phien(manhansu) from public.nhansu where sdt = p_sdt $$;
create function thu.bang(p_ma int) returns jsonb language sql as
$$ select x from jsonb_array_elements(public.ql_bang_luong_tuan('0900000002', thu.phien('0900000002'), '2026-12-07')->'ds') x
   where (x->>'manhansu')::int = p_ma $$;
create function thu.luu(p_ma int, p_phucap numeric, p_phat numeric, p_tra boolean) returns void language sql as
$$ select public.ql_dat_luongtuan('0900000002', thu.phien('0900000002'), p_ma, '2026-12-07', p_phucap, 0, p_phat, 'ghi chu', p_tra) $$;

-- ---------- Dữ liệu ----------
insert into nhansu (tennhansu, sdt, hashpassword, vaitro, luongtheogio, phucap, ngayvaolam) values
  ('Admin', '0900000001', crypt('admin-123', gen_salt('bf')), 'admin', 0, 0, '2026-01-01'),
  ('Quan ly', '0900000002', crypt('quanly-123', gen_salt('bf')), 'quan_ly', 0, 0, '2026-01-01'),
  ('An', '0900000003', crypt('an-123456', gen_salt('bf')), 'nhan_vien', 25000, 200000, '2026-01-01'),
  ('Binh', '0900000004', crypt('binh-123456', gen_salt('bf')), 'nhan_vien', 25000, 200000, '2026-01-01'),
  ('Chi', '0900000005', crypt('chi-123456', gen_salt('bf')), 'nhan_vien', 25000, 0, '2026-01-01');
insert into dangkycalam (manhansu, maca, ngaylam, trangthai) values
  (3, 'ca_sang', '2026-12-07', 'da_chot'),   -- 1
  (3, 'ca_sang', '2026-12-08', 'da_chot'),   -- 2
  (3, 'ca_toi',  '2026-12-13', 'da_chot'),   -- 3: tối Chủ nhật
  (4, 'ca_sang', '2026-12-09', 'da_chot'),   -- 4: Bình vắng cả tuần
  (5, 'ca_sang', '2026-12-10', 'da_chot');   -- 5
insert into chotlich (tuan_tu_ngay) values ('2026-12-07');

-- ---------- Chấm công ----------
set thu.bay_gio = '2026-12-07 06:00+07';
select kt_loi('vao ca som qua 15 phut bi chan',
  $$select nv_cham_cong_vao('0900000003', thu.phien('0900000003'), 1)$$, 'Chua den gio');
set thu.bay_gio = '2026-12-07 06:25+07';
select kt('vao som trong 15 phut la dung gio',
  nv_cham_cong_vao('0900000003', phien('0900000003'), 1)->>'trangthai' = 'dung_gio');
set thu.bay_gio = '2026-12-07 11:10+07';
select kt('chi tinh gio trong khung ca: 4,5 gio',
  (nv_cham_cong_ra('0900000003', phien('0900000003'), 1)->>'sogiolam')::numeric = 4.5);
set thu.bay_gio = '2026-12-08 07:00+07';
select kt('vao tre 30 phut la di muon',
  nv_cham_cong_vao('0900000003', phien('0900000003'), 2)->>'trangthai' = 'di_muon');
set thu.bay_gio = '2026-12-08 11:00+07';
select kt('vao tre 30 phut con 4 gio',
  (nv_cham_cong_ra('0900000003', phien('0900000003'), 2)->>'sogiolam')::numeric = 4);
select kt_loi('khong cham ra ca cua nguoi khac',
  $$select nv_cham_cong_ra('0900000004', thu.phien('0900000004'), 2)$$, 'Khong tim thay ca');

-- ---------- Lương ----------
select kt('tien ca = 8,5 gio x 25.000 = 212.500', (bang(3)->>'tien_ca')::numeric = 212500);
select ql_dat_luong('0900000002', phien('0900000002'), 3, 40000, 200000) \g /dev/null
select kt('tang luong khong lam doi ca da cham', (bang(3)->>'tien_ca')::numeric = 212500);

-- ---------- Ca tối qua nửa đêm ----------
set thu.bay_gio = '2026-12-13 17:55+07';
select nv_cham_cong_vao('0900000003', phien('0900000003'), 3) \g /dev/null
select luu(4, 200000, 0, false) \g /dev/null
set thu.bay_gio = '2026-12-14 00:20+07';
select kt('00:20 van thay ca toi hom qua chua cham ra',
  jsonb_array_length(nv_ca_hom_nay('0900000003', phien('0900000003'))) = 1);
select kt_loi('con ca chua cham ra thi khong danh dau da tra',
  $$select thu.luu(3, 200000, 0, true)$$, 'chua cham cong ra');
select kt('cham ra luc 00:20 tinh den het ca: 4,5 gio',
  (nv_cham_cong_ra('0900000003', phien('0900000003'), 3)->>'sogiolam')::numeric = 4.5);
select kt('cham ra xong thi ca hom qua khong con hien',
  jsonb_array_length(nv_ca_hom_nay('0900000003', phien('0900000003'))) = 0);

-- ---------- Phụ cấp ----------
select kt('vang ca tuan thi khong co phu cap, du tuan da luu', (bang(4)->>'tong')::numeric = 0);
select luu(4, 0, 0, false) \g /dev/null
select ql_sua_cham_cong('0900000002', phien('0900000002'), 4, '06:30', '11:00', 'quen cham cong') \g /dev/null
select kt('sua cong xong thi co lai phu cap: 112.500 + 200.000', (bang(4)->>'tong')::numeric = 312500);
select luu(4, 50000, 0, false) \g /dev/null
select kt('sua tay phu cap tuan thanh 50.000', (bang(4)->>'tong')::numeric = 162500);
select kt_loi('khong cho phu cap nguoi khong di lam',
  $$select thu.luu(5, 100000, 0, false)$$, 'khong di lam');

-- ---------- Trả lương ----------
select kt_loi('tong am thi khong tra duoc', $$select thu.luu(4, 50000, 900000, true)$$, 'dang am');
select kt('bi tu choi thi du lieu giu nguyen', (bang(4)->>'tong')::numeric = 162500);
select luu(3, 200000, 0, true) \g /dev/null
select kt('tra luong: 212.500 + 180.000 + 200.000', (bang(3)->>'tong')::numeric = 592500);
select kt_loi('tuan da tra thi khong sua cong',
  $$select ql_sua_cham_cong('0900000002', thu.phien('0900000002'), 1, '07:00', '11:00', 'thu sua lai')$$, 'da tra luong');
select kt_loi('tuan da tra thi quan ly khong sua luong', $$select thu.luu(3, 0, 0, false)$$, 'da khoa');
update chamcong set giora = null where madangky = 3;
select kt_loi('tuan da tra thi khong cham ra nua',
  $$select nv_cham_cong_ra('0900000003', thu.phien('0900000003'), 3)$$, 'da tra luong');

-- ---------- Lịch ----------
insert into dangkycalam (manhansu, maca, ngaylam, trangthai) values
  (5, 'ca_sang', '2026-12-22', 'da_chot'), (5, 'ca_sang', '2026-12-23', 'da_dang_ky');  -- 6, 7
select ql_luu_xoa_ca('0900000002', phien('0900000002'), array[6, 7]) \g /dev/null
select kt('bo ca da chot thi bao nhan vien, ca chua chot thi khong',
  (select count(*) from thongbao where manhansu_nhan = 5 and tieude like '%bị hủy%') = 1);

-- ---------- Tài khoản ----------
select kt('dung mat khau thi co ma phien', login_staff('0900000003', 'an-123456')->>'phien_token' is not null);
select kt('sai mat khau thi khong vao duoc', login_staff('0900000003', 'sai') is null);
select kt('SQL Injection o o mat khau khong vao duoc', login_staff('0900000003', $$' OR '1'='1$$) is null);
do $$ begin for i in 1..3 loop perform login_staff('0900000003', 'sai'); end loop; end $$;
select kt_loi('sai 5 lan thi khoa', $$select login_staff('0900000003', 'an-123456')$$, 'tam khoa');
update nhansu set email = 'an@vidu.vn' where manhansu = 3;
insert into maxacnhan (loai, manhansu, email, mahash, hethan, ngaytao)
values ('quen_mk', 3, 'an@vidu.vn', crypt('111111', gen_salt('bf')), bay_gio() + interval '9 minutes', bay_gio());
select kt_loi('dat lai mat khau khong nhan 123456',
  $$select quenmk_xacnhan('0900000003', '111111', '123456')$$, 'mac dinh');
select kt('dat lai mat khau bang ma', (quenmk_xacnhan('0900000003', '111111', 'an-moi-123')->>'ok')::boolean);
select kt('dat lai xong thi dang nhap duoc ngay', login_staff('0900000003', 'an-moi-123') is not null);

insert into phien_dangnhap (token, manhansu, tao_luc, het_han)
values ('phien-cu', 1, bay_gio() - interval '13 days', bay_gio() + interval '17 days');
select kt_loi('ma phien cu khong doi duoc email',
  $$select tk_gui_ma_email('0900000001', 'phien-cu', 'ke-gian@vidu.vn')$$, 'dang nhap lai');

-- ---------- Phân quyền ----------
select kt_loi('nhan vien khong xem duoc bang luong',
  $$select ql_bang_luong_tuan('0900000004', thu.phien('0900000004'), '2026-12-07')$$, 'Chi quan ly');
select kt_loi('quan ly khong them duoc tai khoan',
  $$select ad_them_nhansu('0900000002', thu.phien('0900000002'), 'X Y', '0911111111')$$, 'Chi admin');
set role anon;
select kt('khoa cong khai khong doc duoc bang nhansu', (select count(*) from nhansu) = 0);
select kt_loi('khoa cong khai khong goi duoc ham noi bo', $$select public._tao_phien(1)$$, 'permission denied');
reset role;

