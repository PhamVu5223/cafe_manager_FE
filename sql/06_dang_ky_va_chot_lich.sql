-- ====================================================================
-- 06_dang_ky_va_chot_lich.sql
-- Đăng ký lịch, phân công ca, chốt lịch, yêu cầu sửa lịch
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Xem lịch cả quán theo tuần
CREATE OR REPLACE FUNCTION public.nv_lich_quan(p_sdt text, p_password text, p_tuan integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  t0 date;
  tt text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if p_tuan is null or p_tuan < -3 or p_tuan > 1 then
    raise exception 'Chi xem duoc tu 3 tuan truoc den tuan sau';
  end if;

  t0 := date_trunc('week', homnay::timestamp)::date + 7 * p_tuan;

  select case
           when exists (select 1 from public.chotlich where tuan_tu_ngay = t0)
             then 'da_chot'
           when not exists (select 1 from public.dangkycalam
                            where ngaylam between t0 and t0 + 6 and trangthai <> 'da_huy')
             then 'trong'
           when exists (select 1 from public.dangkycalam
                        where ngaylam between t0 and t0 + 6 and trangthai = 'da_dang_ky')
             then 'du_kien'
           when p_tuan = 1 then 'du_kien'   -- co ca quan ly xep truoc nhung CHUA chot tuan
           else 'da_chot'
         end into tt;

  return jsonb_build_object(
    'tu_ngay', t0,
    'den_ngay', t0 + 6,
    'hom_nay', homnay,
    'toi', u.manhansu,
    'trangthai', tt,
    'ca', coalesce((select jsonb_agg(jsonb_build_object(
            'maca', k.maca, 'giobatdau', k.giobatdau, 'gioketthuc', k.gioketthuc)
            order by k.giobatdau) from public._ca_cua_tuan(t0) k), '[]'::jsonb),
    'dang_ky', coalesce((select jsonb_agg(jsonb_build_object(
            'ngaylam', d.ngaylam, 'maca', d.maca, 'manhansu', d.manhansu,
            'ten', n.tennhansu, 'trangthai', d.trangthai)
            order by d.ngaylam, d.maca, n.tennhansu)
            from public.dangkycalam d
            join public.nhansu n on n.manhansu = d.manhansu
            where d.ngaylam between t0 and t0 + 6 and d.trangthai <> 'da_huy'), '[]'::jsonb),
    'yeu_cau', coalesce((select jsonb_agg(jsonb_build_object(
            'noidung', y.noidung, 'trangthai', y.trangthai, 'ngaygui', y.ngaygui)
            order by y.ngaygui desc)
            from public.yeucauchinhsua y
            where y.manhansu = u.manhansu and y.tuan_tu_ngay = t0), '[]'::jsonb)
  );
end;
$function$;

-- Bản cũ của màn hình đăng ký, app hiện không gọi
CREATE OR REPLACE FUNCTION public.nv_lich_tuan_sau(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  return jsonb_build_object(
    'tu_ngay', t0,
    'ca', coalesce((select jsonb_agg(jsonb_build_object(
            'maca', c.maca, 'giobatdau', c.giobatdau, 'gioketthuc', c.gioketthuc)
            order by c.giobatdau) from public.calam c), '[]'::jsonb),
    'dang_ky', coalesce((select jsonb_agg(jsonb_build_object(
            'ngaylam', d.ngaylam, 'maca', d.maca, 'trangthai', d.trangthai))
            from public.dangkycalam d
            where d.manhansu = u.manhansu
              and d.ngaylam between t0 and t0 + 6
              and d.trangthai <> 'da_huy'), '[]'::jsonb)
  );
end;
$function$;

-- Nhân viên lưu lịch đăng ký tuần sau
CREATE OR REPLACE FUNCTION public.nv_luu_lich_tuan_sau(p_sdt text, p_password text, p_ca jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  e jsonb; d date; m text;
  n_them int := 0; n_huy int := 0; n_tong int := 0;
  tuan text; v_tieude text; v_noidung text; q record; v_trung text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'nhan_vien' then raise exception 'Chi nhan vien moi dang ky ca'; end if;
  -- [18] Khoa dong nhan su: moi thao tac xep ca cho nguoi nay chay lan luot
  perform 1 from public.nhansu where manhansu = u.manhansu for update;
  if p_ca is null or jsonb_typeof(p_ca) <> 'array' then
    raise exception 'Du lieu lich khong hop le';
  end if;
  -- [16] Quan ly da chot tuan sau -> nhan vien khong tu sua lich nua
  if exists (select 1 from public.chotlich where tuan_tu_ngay = t0) then
    raise exception 'Lich tuan sau da duoc quan ly chot, ban khong the tu sua. Hay dung Pass ca hoac nho quan ly';
  end if;

  -- kiem tra tung ca gui len
  for e in select * from jsonb_array_elements(p_ca) loop
    d := (e->>'ngaylam')::date;
    m := e->>'maca';
    if d < t0 or d > t0 + 6 then raise exception 'Chi duoc dang ky ca cua tuan sau'; end if;
    if not exists (select 1 from public._ca_theo_ngay(m, d)) then
      raise exception 'Ca khong ton tai hoac da ngung dung';
    end if;
  end loop;

  -- bo cac ca da dang ky nhung khong con duoc chon (ca da chot thi giu nguyen)
  update public.dangkycalam x set trangthai = 'da_huy'
  where x.manhansu = u.manhansu
    and x.ngaylam between t0 and t0 + 6
    and x.trangthai = 'da_dang_ky'
    and not exists (
      select 1 from jsonb_array_elements(p_ca) c
      where (c->>'ngaylam')::date = x.ngaylam and c->>'maca' = x.maca);
  get diagnostics n_huy = row_count;

  -- them cac ca moi chon
  insert into public.dangkycalam (manhansu, maca, ngaylam, trangthai)
  select distinct u.manhansu, c->>'maca', (c->>'ngaylam')::date, 'da_dang_ky'
  from jsonb_array_elements(p_ca) c
  where not exists (
    select 1 from public.dangkycalam x
    where x.manhansu = u.manhansu and x.maca = c->>'maca'
      and x.ngaylam = (c->>'ngaylam')::date and x.trangthai <> 'da_huy');
  get diagnostics n_them = row_count;

  -- Khong cho mot nguoi dang ky hai ca trung gio trong cung ngay
  select to_char(a.ngaylam, 'DD/MM') into v_trung
  from public.dangkycalam a
  join public.dangkycalam b on b.manhansu = a.manhansu and b.ngaylam = a.ngaylam and b.madangky > a.madangky
  where a.manhansu = u.manhansu and a.ngaylam between t0 and t0 + 6
    and a.trangthai <> 'da_huy' and b.trangthai <> 'da_huy'
    and a.ca_batdau < b.ca_ketthuc and b.ca_batdau < a.ca_ketthuc
  order by a.ngaylam limit 1;
  if v_trung is not null then
    raise exception 'Ngay % co hai ca trung gio, hay bo bot mot ca', v_trung;
  end if;

  -- [19] Dang ky la lich CO THE lam nen khong gioi han gio; gio toi da kiem tra luc quan ly chot

  select count(*) into n_tong from public.dangkycalam
  where manhansu = u.manhansu and ngaylam between t0 and t0 + 6 and trangthai <> 'da_huy';

  if n_them = 0 and n_huy = 0 then
    return jsonb_build_object('them', 0, 'huy', 0, 'tong', n_tong, 'thongbao', false);
  end if;

  tuan := to_char(t0, 'DD/MM') || ' - ' || to_char(t0 + 6, 'DD/MM');
  v_tieude := 'Lịch tuần ' || tuan || ' chờ chốt';
  v_noidung := u.tennhansu || ' đã lưu lịch tuần ' || tuan || ': ' || n_tong || ' ca đăng ký.';

  for q in select manhansu from public.nhansu where vaitro = 'quan_ly' loop
    update public.thongbao
    set tieude = v_tieude, noidung = v_noidung, ngaytao = now()
    where manhansu_nhan = q.manhansu and manhansu_gui = u.manhansu
      and loai = 'dang_ky_lich' and tuan_tu_ngay = t0 and dadoc = false;
    if not found then
      insert into public.thongbao
        (manhansu_nhan, manhansu_gui, loai, tieude, noidung, tuan_tu_ngay)
      values (q.manhansu, u.manhansu, 'dang_ky_lich', v_tieude, v_noidung, t0);
    end if;
  end loop;

  return jsonb_build_object('them', n_them, 'huy', n_huy, 'tong', n_tong, 'thongbao', true);
end;
$function$;

-- Nhân viên gửi yêu cầu sửa lịch, chỉ trước khi chốt
CREATE OR REPLACE FUNCTION public.nv_gui_yeucau_sua_lich(p_sdt text, p_password text, p_tuan_tu_ngay date, p_noidung text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  v_tuan text; v_tieude text; v_noidung text; q record; n_cho int;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'nhan_vien' then raise exception 'Chi nhan vien moi gui yeu cau chinh sua'; end if;
  if p_tuan_tu_ngay is distinct from t0 then
    raise exception 'Chi gui yeu cau chinh sua cho lich tuan sau';
  end if;
  if length(trim(coalesce(p_noidung, ''))) < 5 then
    raise exception 'Noi dung yeu cau qua ngan (it nhat 5 ky tu)';
  end if;
  if not exists (select 1 from public.dangkycalam
                 where ngaylam between t0 and t0 + 6 and trangthai = 'da_dang_ky') then
    raise exception 'Lich tuan nay da duoc chot, khong the gui yeu cau chinh sua';
  end if;
  select count(*) into n_cho from public.yeucauchinhsua
  where manhansu = u.manhansu and tuan_tu_ngay = t0 and trangthai = 'cho_xu_ly';
  if n_cho >= 3 then
    raise exception 'Ban da co 3 yeu cau dang cho xu ly, vui long doi quan ly xu ly';
  end if;

  insert into public.yeucauchinhsua (manhansu, tuan_tu_ngay, noidung)
  values (u.manhansu, t0, trim(p_noidung));

  v_tuan := to_char(t0, 'DD/MM') || ' - ' || to_char(t0 + 6, 'DD/MM');
  v_tieude := 'Yêu cầu chỉnh sửa lịch tuần ' || v_tuan;
  v_noidung := u.tennhansu || ': ' || trim(p_noidung);

  for q in select manhansu from public.nhansu where vaitro = 'quan_ly' loop
    insert into public.thongbao
      (manhansu_nhan, manhansu_gui, loai, tieude, noidung, tuan_tu_ngay)
    values (q.manhansu, u.manhansu, 'yeu_cau_sua_lich', v_tieude, v_noidung, t0);
  end loop;

  return jsonb_build_object('ok', true);
end;
$function$;

-- Dữ liệu trang Phân công ca
CREATE OR REPLACE FUNCTION public.ql_lich_tuan_sau(p_sdt text, p_password text, p_tuan integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  bay_gio timestamp := now() at time zone 'Asia/Ho_Chi_Minh';
  t0 date;
  tt text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc phan cong ca'; end if;
  -- 0: tuan dang chay (khi quen chot), 1: tuan sau
  if p_tuan is null or p_tuan not in (0, 1) then raise exception 'Chi xem duoc tuan nay va tuan sau'; end if;
  t0 := date_trunc('week', bay_gio)::date + 7 * p_tuan;

  select case
           when exists (select 1 from public.chotlich where tuan_tu_ngay = t0)
             then 'da_chot'
           when not exists (select 1 from public.dangkycalam
                            where ngaylam between t0 and t0 + 6 and trangthai <> 'da_huy')
             then 'trong'
           when exists (select 1 from public.dangkycalam
                        where ngaylam between t0 and t0 + 6 and trangthai = 'da_dang_ky')
             then 'du_kien'
           else 'du_kien' end into tt;

  return jsonb_build_object(
    'tu_ngay', t0, 'den_ngay', t0 + 6, 'trangthai', tt, 'tuan', p_tuan, 'bay_gio', bay_gio,
    'da_chot_luc', (select ngaychot from public.chotlich where tuan_tu_ngay = t0),
    'ca', coalesce((select jsonb_agg(jsonb_build_object(
            'maca', k.maca, 'giobatdau', k.giobatdau, 'gioketthuc', k.gioketthuc,
            'so_nguoi_toi_thieu', k.so_nguoi_toi_thieu)
            order by k.giobatdau) from public._ca_cua_tuan(t0) k), '[]'::jsonb),
    'nhansu', coalesce((select jsonb_agg(jsonb_build_object(
            'manhansu', n.manhansu, 'ten', n.tennhansu, 'vaitro', n.vaitro)
            order by n.tennhansu)
            from public.nhansu n where n.vaitro = 'nhan_vien' and n.trangthai = 'hoat_dong'), '[]'::jsonb),
    'dang_ky', coalesce((select jsonb_agg(jsonb_build_object(
            'madangky', d.madangky, 'ngaylam', d.ngaylam, 'maca', d.maca,
            'manhansu', d.manhansu, 'ten', n.tennhansu, 'trangthai', d.trangthai,
            'tu_dong', d.tu_dong, 'da_bat_dau', (d.ngaylam + d.ca_batdau) <= bay_gio)
            order by d.ngaylam, d.maca, n.tennhansu)
            from public.dangkycalam d
            join public.nhansu n on n.manhansu = d.manhansu
            where d.ngaylam between t0 and t0 + 6 and d.trangthai <> 'da_huy'), '[]'::jsonb),
    'nghi', coalesce((select jsonb_agg(jsonb_build_object(
            'manhansu', p.manhansu, 'tungay', p.tungay, 'denngay', p.denngay))
            from public.nghiphep p
            where p.trangthai = 'da_duyet' and p.tungay <= t0 + 6 and p.denngay >= t0), '[]'::jsonb),
    'yeu_cau', coalesce((select jsonb_agg(jsonb_build_object(
            'mayeucau', y.mayeucau, 'manhansu', y.manhansu, 'ten', n.tennhansu,
            'noidung', y.noidung, 'trangthai', y.trangthai, 'ngaygui', y.ngaygui)
            order by (y.trangthai = 'cho_xu_ly') desc, y.ngaygui desc)
            from public.yeucauchinhsua y
            join public.nhansu n on n.manhansu = y.manhansu
            where y.tuan_tu_ngay = t0), '[]'::jsonb)
  );
end;
$function$;

-- Quản lý xếp một người vào ca
CREATE OR REPLACE FUNCTION public.ql_gan_ca(p_sdt text, p_password text, p_manhansu integer, p_maca text, p_ngaylam date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; v public.nhansu;
  bay_gio timestamp := now() at time zone 'Asia/Ho_Chi_Minh';
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;  -- thu Hai tuan sau
  v_bd time;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc phan cong ca'; end if;
  if p_ngaylam is null or p_ngaylam < t0 - 7 or p_ngaylam > t0 + 6 then
    raise exception 'Chi phan cong duoc cho tuan nay va tuan sau';
  end if;
  select k.giobatdau into v_bd from public._ca_theo_ngay(p_maca, p_ngaylam) k;
  if not found then raise exception 'Ca khong ton tai hoac da ngung dung'; end if;
  if p_ngaylam + v_bd <= bay_gio then
    raise exception 'Ca nay da bat dau, khong xep them nguoi duoc. Neu ho da lam, hay sua cong';
  end if;
  -- [18] for update: hai nguoi cung xep ca cho mot nhan vien thi chay lan luot
  select * into v from public.nhansu where manhansu = p_manhansu for update;
  if v.vaitro = 'quan_ly' then raise exception 'Chi xep ca cho nhan vien, quan ly khong di ca'; end if;
  if v.manhansu is null or v.vaitro <> 'nhan_vien' or v.trangthai <> 'hoat_dong' then
    raise exception 'Nhan su khong hop le';
  end if;
  if v.luongtheogio <= 0 then
    raise exception '% chua co luong gio, hay dat luong truoc khi xep ca', v.tennhansu;
  end if;
  if public._dang_nghi(v.manhansu, p_ngaylam) then
    raise exception '% dang nghi phep vao ngay nay', v.tennhansu;
  end if;
  if public._trung_ca(v.manhansu, p_ngaylam, p_maca) then
    raise exception '% da co ca trung gio vao ngay nay', v.tennhansu;
  end if;

  insert into public.dangkycalam (manhansu, maca, ngaylam, trangthai)
  values (v.manhansu, p_maca, p_ngaylam, 'da_chot');
  perform public._kiem_tra_gio_toi_da(v.manhansu, p_ngaylam);  -- [V7]

  if v.manhansu <> u.manhansu then
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung, tuan_tu_ngay)
    values (v.manhansu, u.manhansu, 'phan_cong_ca', 'Bạn được xếp thêm ca',
            u.tennhansu || ' xếp bạn vào ' || lower(public._ten_ca(p_maca)) || ' ngày '
            || to_char(p_ngaylam, 'DD/MM') || '.', date_trunc('week', p_ngaylam::timestamp)::date);
  end if;
  return jsonb_build_object('ok', true);
end;
$function$;

-- Quản lý xóa các ca đã đánh dấu
CREATE OR REPLACE FUNCTION public.ql_luu_xoa_ca(p_sdt text, p_password text, p_ds integer[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; d public.dangkycalam; id int; n int := 0;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc phan cong ca'; end if;

  foreach id in array coalesce(p_ds, '{}') loop
    select * into d from public.dangkycalam where madangky = id for update;
    if d.madangky is null or d.trangthai = 'da_huy' then continue; end if;  -- da bi xoa truoc do
    if d.ngaylam > t0 + 6 or d.ngaylam + d.ca_batdau <= (now() at time zone 'Asia/Ho_Chi_Minh') then
      raise exception 'Chi bo duoc ca chua bat dau cua tuan nay va tuan sau';
    end if;
    if exists (select 1 from public.chamcong where madangky = d.madangky) then
      raise exception 'Ca nay da co cham cong, khong the bo';
    end if;
    update public.dangkycalam set trangthai = 'da_huy' where madangky = d.madangky;
    update public.yeucaudoica set trangthai = 'tu_choi', ngayphanhoi = now()
    where madangky = d.madangky and trangthai in ('cho_nguoi_nhan', 'cho_duyet');
    if d.trangthai = 'da_chot' then   -- nhan vien da thay lich chot nen phai bao
      insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
      values (d.manhansu, u.manhansu, 'thong_bao', 'Ca làm của bạn đã bị hủy',
              public._ten_ca(d.maca) || ' ngày ' || to_char(d.ngaylam, 'DD/MM')
              || ' đã được quản lý bỏ khỏi lịch.');
    end if;
    n := n + 1;
  end loop;
  return jsonb_build_object('ok', true, 'so_ca_xoa', n);
end;
$function$;

-- Chốt lịch tuần sau và báo nhân viên
CREATE OR REPLACE FUNCTION public.ql_chot_lich(p_sdt text, p_password text, p_tuan integer DEFAULT 1)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  bay_gio timestamp := now() at time zone 'Asia/Ho_Chi_Minh';
  t0 date;
  n int; r record; tuan text; v_ten text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc chot lich'; end if;
  -- 0: tuan dang chay, dung khi quen chot. Ca da bat dau thi khong chot bu, phai sua cong
  if p_tuan is null or p_tuan not in (0, 1) then raise exception 'Chi chot duoc tuan nay va tuan sau'; end if;
  t0 := date_trunc('week', bay_gio)::date + 7 * p_tuan;

  -- [V2] Chua co luong gio thi khong chot, tranh cham cong voi muc 0 dong
  select string_agg(distinct n0.tennhansu, ', ') into v_ten
  from public.dangkycalam d join public.nhansu n0 on n0.manhansu = d.manhansu
  where d.ngaylam between t0 and t0 + 6 and d.trangthai = 'da_dang_ky'
    and d.ngaylam + d.ca_batdau > bay_gio and n0.luongtheogio <= 0;
  if v_ten is not null then
    raise exception 'Chua dat luong gio cho: %. Hay dat luong o danh sach nhan vien truoc khi chot', v_ten;
  end if;

  -- [19] Nhan vien duoc dang ky qua gio, nen luc chot moi chan: ai con vuot gio toi da
  -- moi ngay / moi tuan thi quan ly phai bo bot ca truoc
  with ca as (  -- ca se nam trong lich sau khi chot
    select d.manhansu, d.ngaylam, d.trangthai = 'da_dang_ky' as moi,
           extract(epoch from (d.ca_ketthuc - d.ca_batdau)) / 3600.0 as gio
    from public.dangkycalam d
    where d.ngaylam between t0 and t0 + 6
      and (d.trangthai = 'da_chot'
           or (d.trangthai = 'da_dang_ky' and d.ngaylam + d.ca_batdau > bay_gio))
  ), muc as (
    select coalesce((select nullif(giatri, '')::numeric from public.cauhinh where khoa = 'xeplich_gio_toi_da_ngay'), 10) as ngay,
           coalesce((select nullif(giatri, '')::numeric from public.cauhinh where khoa = 'xeplich_gio_toi_da_tuan'), 48) as tuan
  ), qua as (
    select c.manhansu, c.ngaylam, round(sum(c.gio), 1) || ' gio ngay ' || to_char(c.ngaylam, 'DD/MM')
           || ', toi da ' || (select m.ngay from muc m) as mota
    from ca c group by c.manhansu, c.ngaylam
    having bool_or(c.moi) and sum(c.gio) > (select m.ngay from muc m)
    union all
    select c.manhansu, null, round(sum(c.gio), 1) || ' gio trong tuan, toi da ' || coalesce(q.gio_toi_da_tuan, (select m.tuan from muc m))
    from ca c left join public.quydinh_xeplich q on q.manhansu = c.manhansu
    group by c.manhansu, q.gio_toi_da_tuan
    having bool_or(c.moi) and sum(c.gio) > coalesce(q.gio_toi_da_tuan, (select m.tuan from muc m))
  )
  select string_agg(n0.tennhansu || ' (' || qua.mota || ')', '; ' order by n0.tennhansu, qua.ngaylam) into v_ten
  from qua join public.nhansu n0 on n0.manhansu = qua.manhansu;
  if v_ten is not null then
    raise exception 'Vuot gio toi da, hay bo bot ca truoc khi chot: %', v_ten;
  end if;

  update public.dangkycalam set trangthai = 'da_chot'
  where ngaylam between t0 and t0 + 6 and trangthai = 'da_dang_ky'
    and ngaylam + ca_batdau > bay_gio;
  get diagnostics n = row_count;

  if n = 0 and not exists (select 1 from public.dangkycalam
                           where ngaylam between t0 and t0 + 6 and trangthai = 'da_chot') then
    raise exception 'Tuan nay chua co ca nao chua bat dau de chot';
  end if;

  insert into public.chotlich (tuan_tu_ngay, manhansu_chot) values (t0, u.manhansu)
  on conflict (tuan_tu_ngay) do update set ngaychot = now(), manhansu_chot = u.manhansu;

  -- bao tung nguoi co ca trong tuan (tru nguoi bam chot)
  tuan := to_char(t0, 'DD/MM') || ' - ' || to_char(t0 + 6, 'DD/MM');
  for r in
    select d.manhansu, count(*) as so_ca
    from public.dangkycalam d
    where d.ngaylam between t0 and t0 + 6 and d.trangthai = 'da_chot' and d.manhansu <> u.manhansu
    group by d.manhansu
  loop
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung, tuan_tu_ngay)
    values (r.manhansu, u.manhansu, 'chot_lich', 'Lịch tuần ' || tuan || ' đã chốt',
            'Bạn có ' || r.so_ca || ' ca trong tuần. Vào "Lịch làm việc" để xem chi tiết.', t0);
  end loop;

  return jsonb_build_object('ok', true, 'so_ca_chot', n);
end;
$function$;

-- Xử lý yêu cầu sửa lịch
CREATE OR REPLACE FUNCTION public.ql_xuly_yeucau_sua(p_sdt text, p_password text, p_mayeucau integer, p_tuchoi boolean, p_ghichu text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; y public.yeucauchinhsua; tuan text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc xu ly'; end if;

  select * into y from public.yeucauchinhsua where mayeucau = p_mayeucau for update;
  if y.mayeucau is null then raise exception 'Yeu cau khong ton tai'; end if;
  if y.trangthai <> 'cho_xu_ly' then raise exception 'Yeu cau nay da duoc xu ly'; end if;

  update public.yeucauchinhsua
  set trangthai = case when coalesce(p_tuchoi, false) then 'tu_choi' else 'da_xu_ly' end
  where mayeucau = y.mayeucau;

  tuan := to_char(y.tuan_tu_ngay, 'DD/MM') || ' - ' || to_char(y.tuan_tu_ngay + 6, 'DD/MM');
  insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung, tuan_tu_ngay)
  values (y.manhansu, u.manhansu, 'thong_bao',
          case when coalesce(p_tuchoi, false) then 'Yêu cầu chỉnh sửa lịch bị từ chối'
               else 'Yêu cầu chỉnh sửa lịch đã được xử lý' end,
          'Lịch tuần ' || tuan || '.' ||
          case when length(trim(coalesce(p_ghichu, ''))) > 0 then ' Ghi chú: ' || trim(p_ghichu) else '' end,
          y.tuan_tu_ngay);
  return jsonb_build_object('ok', true);
end;
$function$;

-- Kiểm tra trùng giờ với ca khác trong ngày
CREATE OR REPLACE FUNCTION public._trung_ca(p_nhansu integer, p_ngay date, p_maca text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (
    select 1
    from public.dangkycalam d, public._ca_theo_ngay(p_maca, p_ngay) c0
    where d.manhansu = p_nhansu and d.ngaylam = p_ngay and d.trangthai <> 'da_huy'
      and d.ca_batdau < c0.gioketthuc and c0.giobatdau < d.ca_ketthuc);
$function$;

-- Trigger: lưu giờ và hệ số của ca vào dòng đăng ký, để đổi ca sau này không làm sai dữ liệu cũ
CREATE OR REPLACE FUNCTION public._gan_gio_ca()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if new.ca_batdau is null then
    select k.giobatdau, k.gioketthuc, k.hesoca into new.ca_batdau, new.ca_ketthuc, new.ca_heso
    from public._ca_theo_ngay(new.maca, new.ngaylam) k;
    if not found then
      raise exception 'Ca % khong co vao ngay %', new.maca, to_char(new.ngaylam, 'DD/MM/YYYY');
    end if;
  end if;
  return new;
end;
$function$;

-- [19] Xem lịch cố định của chính mình
CREATE OR REPLACE FUNCTION public.nv_xem_lich_co_dinh(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; l public.lichcodinh;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  select * into l from public.lichcodinh where manhansu = u.manhansu;
  if not found then
    return jsonb_build_object('co_lich', false, 'bat', false, 'ca', '[]'::jsonb);
  end if;
  return jsonb_build_object('co_lich', jsonb_array_length(l.ca) > 0, 'bat', l.bat,
                            'ca', l.ca, 'cap_nhat_luc', l.cap_nhat_luc);
end;
$function$;

-- [19] Lưu lịch cố định: p_ca = [{"thu": 1..7 (1 = thứ Hai), "maca": "..."}].
-- Lưu xong thì bật tự đăng ký. Gửi danh sách rỗng là xóa lịch cố định.
CREATE OR REPLACE FUNCTION public.nv_luu_lich_co_dinh(p_sdt text, p_password text, p_ca jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  e jsonb; v_thu int; v_ca jsonb := '[]'::jsonb; v_trung text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'nhan_vien' then raise exception 'Chi nhan vien moi luu lich co dinh'; end if;
  if p_ca is null or jsonb_typeof(p_ca) <> 'array' then
    raise exception 'Du lieu lich khong hop le';
  end if;

  if jsonb_array_length(p_ca) = 0 then
    delete from public.lichcodinh where manhansu = u.manhansu;
    return jsonb_build_object('ok', true, 'so_ca', 0, 'bat', false);
  end if;

  -- Kiem tra tung ca: thu 1-7, ca co trong lich tuan sau; bo trung lap
  for e in select * from jsonb_array_elements(p_ca) loop
    v_thu := (e->>'thu')::int;
    if v_thu is null or v_thu < 1 or v_thu > 7 then raise exception 'Thu trong tuan khong hop le'; end if;
    if not exists (select 1 from public._ca_cua_tuan(t0) k where k.maca = e->>'maca') then
      raise exception 'Ca % khong ton tai hoac da ngung dung', e->>'maca';
    end if;
    if not v_ca @> jsonb_build_array(jsonb_build_object('thu', v_thu, 'maca', e->>'maca')) then
      v_ca := v_ca || jsonb_build_array(jsonb_build_object('thu', v_thu, 'maca', e->>'maca'));
    end if;
  end loop;

  -- Hai ca cung mot thu khong duoc trung gio
  select a.x->>'thu' into v_trung
  from jsonb_array_elements(v_ca) a(x)
  join jsonb_array_elements(v_ca) b(x) on b.x->>'thu' = a.x->>'thu' and b.x->>'maca' > a.x->>'maca'
  join public._ca_cua_tuan(t0) ka on ka.maca = a.x->>'maca'
  join public._ca_cua_tuan(t0) kb on kb.maca = b.x->>'maca'
  where ka.giobatdau < kb.gioketthuc and kb.giobatdau < ka.gioketthuc
  limit 1;
  if v_trung is not null then
    raise exception 'Thu % co hai ca trung gio, hay bo bot mot ca', public._ten_thu(v_trung::int);
  end if;

  insert into public.lichcodinh (manhansu, ca, bat, cap_nhat_luc)
  values (u.manhansu, v_ca, true, now())
  on conflict (manhansu) do update set ca = excluded.ca, bat = true, cap_nhat_luc = now();

  return jsonb_build_object('ok', true, 'so_ca', jsonb_array_length(v_ca), 'bat', true);
end;
$function$;

-- [19] Bật / tắt tự đăng ký theo lịch cố định (giữ nguyên lịch đã lưu)
CREATE OR REPLACE FUNCTION public.nv_bat_lich_co_dinh(p_sdt text, p_password text, p_bat boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; l public.lichcodinh;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  select * into l from public.lichcodinh where manhansu = u.manhansu for update;
  if coalesce(p_bat, false) and (not found or jsonb_array_length(l.ca) = 0) then
    raise exception 'Ban chua luu lich co dinh nao';
  end if;
  if found then
    update public.lichcodinh set bat = coalesce(p_bat, false), cap_nhat_luc = now()
    where manhansu = u.manhansu;
  end if;
  return jsonb_build_object('ok', true, 'bat', coalesce(p_bat, false) and found);
end;
$function$;

-- [19] Tên thứ cho câu báo lỗi: 1 -> 'Hai', 7 -> 'Chu nhat'
CREATE OR REPLACE FUNCTION public._ten_thu(p_thu integer)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when p_thu = 7 then 'Chu nhat'
              else (array['Hai','Ba','Tu','Nam','Sau','Bay'])[p_thu] end;
$function$;

-- [19] Thứ Hai 08:05: đăng ký sẵn tuần sau cho nhân viên đang bật lịch cố định.
-- Chỉ làm với người CHƯA có ca nào ở tuần sau (không đè lên lịch tự đăng ký).
-- Ca nào vướng nghỉ phép, ngày làm cuối hay trùng giờ thì bỏ qua.
CREATE OR REPLACE FUNCTION public._job_dang_ky_lich_co_dinh()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  r record; e jsonb; d date; m text; q record;
  n_them int; n_bo int; n_nguoi int := 0; tuan text; v_tieude text; v_noidung text;
begin
  if exists (select 1 from public.chotlich where tuan_tu_ngay = t0) then return 0; end if;
  tuan := to_char(t0, 'DD/MM') || ' - ' || to_char(t0 + 6, 'DD/MM');

  for r in select l.manhansu, l.ca, n.tennhansu
           from public.lichcodinh l join public.nhansu n on n.manhansu = l.manhansu
           where l.bat and jsonb_array_length(l.ca) > 0
             and n.vaitro = 'nhan_vien' and n.trangthai = 'hoat_dong' and n.luongtheogio > 0
           order by l.manhansu loop
    -- khoa dong nhan su nhu cac cach xep ca khac
    perform 1 from public.nhansu where manhansu = r.manhansu for update;
    if exists (select 1 from public.dangkycalam
               where manhansu = r.manhansu and ngaylam between t0 and t0 + 6
                 and trangthai <> 'da_huy') then
      continue;
    end if;

    n_them := 0; n_bo := 0;
    for e in select x from jsonb_array_elements(r.ca) x
             order by (x->>'thu')::int, x->>'maca' loop
      d := t0 + (e->>'thu')::int - 1;
      m := e->>'maca';
      if not exists (select 1 from public._ca_theo_ngay(m, d))
         or public._trung_ca(r.manhansu, d, m) then
        n_bo := n_bo + 1;
        continue;
      end if;
      begin
        -- trigger chan ngay nghi phep / sau ngay lam cuoi
        insert into public.dangkycalam (manhansu, maca, ngaylam, trangthai)
        values (r.manhansu, m, d, 'da_dang_ky');
        n_them := n_them + 1;
      exception when others then
        n_bo := n_bo + 1;  -- huy rieng ca nay, cac ca khac van giu
      end;
    end loop;

    if n_them > 0 then
      n_nguoi := n_nguoi + 1;
      insert into public.thongbao (manhansu_nhan, loai, tieude, noidung, tuan_tu_ngay)
      values (r.manhansu, 'lich_co_dinh', 'Đã đăng ký sẵn lịch tuần ' || tuan,
              'Hệ thống đã đăng ký ' || n_them || ' ca theo lịch cố định của bạn'
              || case when n_bo > 0 then ', bỏ qua ' || n_bo || ' ca (nghỉ phép hoặc trùng giờ)' else '' end
              || '. Bạn vẫn sửa được trước khi quản lý chốt lịch.', t0);
      v_tieude := 'Lịch tuần ' || tuan || ' chờ chốt';
      v_noidung := r.tennhansu || ' đã có ' || n_them || ' ca đăng ký tuần ' || tuan || ' (tự động theo lịch cố định).';
      for q in select manhansu from public.nhansu where vaitro = 'quan_ly' loop
        insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung, tuan_tu_ngay)
        values (q.manhansu, r.manhansu, 'dang_ky_lich', v_tieude, v_noidung, t0);
      end loop;
    elsif n_bo > 0 then
      insert into public.thongbao (manhansu_nhan, loai, tieude, noidung, tuan_tu_ngay)
      values (r.manhansu, 'lich_co_dinh', 'Chưa đăng ký được lịch tuần ' || tuan,
              'Không ca nào trong lịch cố định đăng ký được (nghỉ phép hoặc trùng giờ). Hãy tự đăng ký tuần này.', t0);
    end if;
  end loop;
  return n_nguoi;
end;
$function$;

-- Gắn trigger
CREATE TRIGGER trg_gan_gio_ca BEFORE INSERT ON public.dangkycalam FOR EACH ROW EXECUTE FUNCTION _gan_gio_ca();
