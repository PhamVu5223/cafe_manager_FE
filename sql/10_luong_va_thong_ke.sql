-- ====================================================================
-- 10_luong_va_thong_ke.sql
-- Phiếu lương, bảng lương và thống kê
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Phiếu lương tuần
CREATE OR REPLACE FUNCTION public.nv_luong_tuan(p_sdt text, p_password text, p_tuan integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  t0 date; r record; v_ca jsonb; v_pass jsonb;
begin
  u := public._auth_nhansu_any(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if p_tuan is null or p_tuan < -8 or p_tuan > 0 then
    raise exception 'Chi xem duoc phieu luong tu 8 tuan truoc den tuan nay';
  end if;
  t0 := date_trunc('week', homnay::timestamp)::date + 7 * p_tuan;

  select * into r from public._tinh_luong_tuan(u.manhansu, t0);

  select coalesce(jsonb_agg(jsonb_build_object(
           'ngaylam', d.ngaylam, 'maca', d.maca,
           'giovao', c.giovao, 'giora', c.giora,
           'sogiolam', coalesce(c.sogiolam, 0), 'hesoca', coalesce(c.hesoca_luc_lam, d.ca_heso),
           'tien', coalesce(round(c.sogiolam * coalesce(c.luonggio_luc_lam, u.luongtheogio)
                                 * coalesce(c.hesoca_luc_lam, d.ca_heso)), 0),
           'chamcong', c.trangthai, 'co_chamcong', c.machamcong is not null)
         order by d.ngaylam, d.ca_batdau), '[]'::jsonb)
    into v_ca
  from public.dangkycalam d
  left join public.chamcong c on c.madangky = d.madangky
  where d.manhansu = u.manhansu
    and d.ngaylam between t0 and t0 + 6
    and d.ngaylam <= homnay
    and d.trangthai <> 'da_huy';

  select coalesce(jsonb_agg(jsonb_build_object(
           'ngaylam', d.ngaylam, 'maca', d.maca,
           'huong', case when y.mansyeucau = u.manhansu then 'nho_lam_ho' else 'lam_thay' end,
           'doi_tac', case when y.mansyeucau = u.manhansu then n2.tennhansu else n1.tennhansu end,
           'lydo', y.lydo)
         order by d.ngaylam), '[]'::jsonb)
    into v_pass
  from public.yeucaudoica y
  join public.dangkycalam d on d.madangky = y.madangky
  join public.nhansu n1 on n1.manhansu = y.mansyeucau
  join public.nhansu n2 on n2.manhansu = y.mansthaythe
  where y.trangthai = 'hoan_tat'
    and (y.mansyeucau = u.manhansu or y.mansthaythe = u.manhansu)
    and d.ngaylam between t0 and t0 + 6;

  return jsonb_build_object(
    'tu_ngay', t0, 'den_ngay', t0 + 6,
    'tam_tinh', (t0 + 6) >= homnay,
    'trangthai', r.trangthai,
    'luongtheogio', u.luongtheogio,
    'tong_gio_dukien', r.gio_dukien, 'so_ca_dukien', r.so_ca_dukien,
    'tien_ca_dukien', r.tien_dukien, 'tong_nhan_dukien', r.tong_dukien,
    'tong_gio', r.gio, 'so_ca', r.so_ca, 'so_ngay', r.so_ngay,
    'tien_ca', r.tien_ca, 'tong_nhan', r.tong,
    'phucap', r.phucap, 'thuong', r.thuong, 'phat', r.phat, 'ghichu', r.ghichu,
    'ca', v_ca, 'pass_ca', v_pass);
end;
$function$;

-- Tổng lương tháng
CREATE OR REPLACE FUNCTION public.nv_luong_thang(p_sdt text, p_password text, p_thang integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d1 date; d2 date; m date; r record;
  tg numeric := 0; tn numeric := 0; tg_dk numeric := 0; tn_dk numeric := 0;
  n_tuan int := 0; tam boolean := false;
  thu_hai_nay date := date_trunc('week', homnay::timestamp)::date;
begin
  u := public._auth_nhansu_any(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if p_thang is null or p_thang < -5 or p_thang > 0 then
    raise exception 'Chi xem duoc tu 5 thang truoc den thang nay';
  end if;

  d1 := (date_trunc('month', homnay::timestamp) + make_interval(months => p_thang))::date;
  d2 := (d1 + interval '1 month' - interval '1 day')::date;

  for m in
    select g::date from generate_series(d1 - 6, d2 - 6, interval '1 day') g
    where extract(isodow from g) = 1
  loop
    if m > thu_hai_nay then continue; end if;      -- tuan chua bat dau
    select * into r from public._tinh_luong_tuan(u.manhansu, m);
    tg := tg + r.gio; tn := tn + r.tong;
    tg_dk := tg_dk + r.gio_dukien; tn_dk := tn_dk + r.tong_dukien;
    n_tuan := n_tuan + 1;
    if m + 6 >= homnay then tam := true; end if;   -- tuan dang chay
  end loop;

  return jsonb_build_object(
    'thang', extract(month from d1)::int, 'nam', extract(year from d1)::int,
    'tong_gio_dukien', tg_dk, 'tong_nhan_dukien', tn_dk,
    'tong_gio', tg, 'tong_nhan', tn, 'so_tuan', n_tuan, 'tam_tinh', tam);
end;
$function$;

-- Bảng lương tuần của cả quán
CREATE OR REPLACE FUNCTION public.ql_bang_luong_tuan(p_sdt text, p_password text, p_tuan_tu_ngay date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; t0 date; n record; r record; out_arr jsonb := '[]'::jsonb;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('admin', 'quan_ly') then
    raise exception 'Chi quan ly hoac admin moi duoc xem bang luong';
  end if;
  if p_tuan_tu_ngay is null then raise exception 'Thieu tuan can xem'; end if;
  t0 := date_trunc('week', p_tuan_tu_ngay::timestamp)::date;

  for n in
    -- Gom ca nguoi da doi vai tro nhung con cong hoac dong luong trong thoi gian nay
    select * from public.nhansu
    where vaitro = 'nhan_vien' or public._co_luong(manhansu, t0, t0 + 6)
    order by tennhansu
  loop
    select * into r from public._tinh_luong_tuan(n.manhansu, t0);
    out_arr := out_arr || jsonb_build_object(
      'manhansu', n.manhansu, 'tennhansu', n.tennhansu, 'sdt', n.sdt,
      'trangthai_nhansu', n.trangthai, 'luongtheogio', n.luongtheogio,
      'phucap_macdinh', public._phucap_mac_dinh(n.manhansu, t0),
      'gio_dukien', r.gio_dukien, 'so_ca_dukien', r.so_ca_dukien,
      'tien_ca_dukien', r.tien_dukien, 'tong_dukien', r.tong_dukien,
      'gio', r.gio, 'so_ca', r.so_ca, 'so_ngay', r.so_ngay,
      'tien_ca', r.tien_ca, 'tong', r.tong,
      'phucap', r.phucap, 'thuong', r.thuong, 'phat', r.phat,
      'trangthai', r.trangthai, 'ghichu', r.ghichu);
  end loop;

  return jsonb_build_object('tu_ngay', t0, 'den_ngay', t0 + 6, 'ds', out_arr);
end;
$function$;

-- Đặt lương giờ và phụ cấp mặc định
CREATE OR REPLACE FUNCTION public.ql_dat_luong(p_sdt text, p_password text, p_manhansu integer, p_luongtheogio numeric, p_phucap numeric)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; t public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('admin', 'quan_ly') then
    raise exception 'Chi quan ly hoac admin moi duoc dung chuc nang nay';
  end if;
  select * into t from public.nhansu where manhansu = p_manhansu;
  if t.manhansu is null then raise exception 'Khong tim thay nhan su'; end if;
  if t.vaitro <> 'nhan_vien' then
    raise exception 'Chi dieu chinh luong cho nhan vien';
  end if;
  if p_luongtheogio is null or p_luongtheogio <= 0 then
    raise exception 'Luong theo gio phai lon hon 0';
  end if;
  if p_phucap is null or p_phucap < 0 then
    raise exception 'Phu cap khong hop le';
  end if;

  update public.nhansu
     set luongtheogio = p_luongtheogio,
         phucap = p_phucap
   where manhansu = p_manhansu;
  -- [V3] Phu cap moi ap dung tu tuan nay, tuan cu giu muc cu
  insert into public.phucap_theo_tuan (manhansu, tu_tuan, phucap)
  values (p_manhansu, date_trunc('week', now() at time zone 'Asia/Ho_Chi_Minh')::date, p_phucap)
  on conflict (manhansu, tu_tuan) do update set phucap = excluded.phucap;
end;
$function$;

-- Phụ cấp, thưởng, phạt, đã trả của một tuần
CREATE OR REPLACE FUNCTION public.ql_dat_luongtuan(p_sdt text, p_password text, p_manhansu integer, p_tuan_tu_ngay date, p_phucap numeric DEFAULT NULL::numeric, p_thuong numeric DEFAULT NULL::numeric, p_phat numeric DEFAULT NULL::numeric, p_ghichu text DEFAULT NULL::text, p_da_tra boolean DEFAULT NULL::boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; t public.nhansu; t0 date; cu public.luongtuan;
  v_phucap numeric; v_thuong numeric; v_phat numeric; v_ghichu text; v_trangthai text;
  r record; n_thieu integer;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('admin', 'quan_ly') then
    raise exception 'Chi quan ly hoac admin moi duoc dung chuc nang nay';
  end if;
  select * into t from public.nhansu where manhansu = p_manhansu;
  if t.manhansu is null then raise exception 'Khong tim thay nhan su'; end if;
  if t.manhansu = u.manhansu then
    raise exception 'Khong duoc tu sua luong cua minh, hay nho nguoi khac';
  end if;
  if p_tuan_tu_ngay is null then raise exception 'Thieu tuan can sua'; end if;
  t0 := date_trunc('week', p_tuan_tu_ngay::timestamp)::date;
  if t.vaitro <> 'nhan_vien' and not public._co_luong(t.manhansu, t0, t0 + 6) then
    raise exception 'Chi dieu chinh luong cho nhan vien';
  end if;

  if p_phucap is not null and p_phucap < 0 then raise exception 'Phu cap khong hop le'; end if;
  if p_thuong is not null and p_thuong < 0 then raise exception 'Thuong khong hop le'; end if;
  if p_phat is not null and p_phat < 0 then raise exception 'Phat khong hop le'; end if;

  select * into cu from public.luongtuan
  where manhansu = p_manhansu and tuan_tu_ngay = t0 for update;

  if found and cu.trangthai = 'da_tra' then
    raise exception 'Tuan nay da tra luong va da khoa, admin phai mo lai truoc khi sua';
  end if;
  if p_da_tra is true and t0 + 6 >= homnay then
    raise exception 'Tuan nay chua ket thuc, chua danh dau da tra duoc';
  end if;

  -- App luon gui lai muc phu cap dang hien. Bang muc dang hien nghia la quan ly
  -- khong sua, khi do giu muc goc (khong ghi 0 chi vi nhan vien chua di lam)
  select * into r from public._tinh_luong_tuan(p_manhansu, t0);
  if p_phucap = r.phucap then
    p_phucap := null;
  elsif p_phucap > 0 and r.so_ca = 0 and t0 + 6 < homnay then
    raise exception 'Tuan nay nhan vien khong di lam nen khong co phu cap, neu muon cho them hay ghi vao Thuong';
  end if;

  if cu.maluongtuan is not null then
    v_phucap := coalesce(p_phucap, cu.phucap);
    v_thuong := coalesce(p_thuong, cu.thuong);
    v_phat := coalesce(p_phat, cu.phat);
    v_ghichu := coalesce(p_ghichu, cu.ghichu);
    v_trangthai := coalesce(case when p_da_tra is null then null
                                  when p_da_tra then 'da_tra' else 'chua_tra' end,
                             cu.trangthai);
  else
    v_phucap := p_phucap;  -- null: dung muc mac dinh cua tuan
    v_thuong := coalesce(p_thuong, 0);
    v_phat := coalesce(p_phat, 0);
    v_ghichu := p_ghichu;
    v_trangthai := case when p_da_tra is true then 'da_tra' else 'chua_tra' end;
  end if;

  insert into public.luongtuan (manhansu, tuan_tu_ngay, phucap, thuong, phat, ghichu, trangthai)
  values (p_manhansu, t0, v_phucap, v_thuong, v_phat, v_ghichu, v_trangthai)
  on conflict (manhansu, tuan_tu_ngay) do update
    set phucap = excluded.phucap, thuong = excluded.thuong, phat = excluded.phat,
        ghichu = excluded.ghichu, trangthai = excluded.trangthai;

  -- Tra luong: luu lai toan bo so lieu cua tuan va ghi nhat ky
  if v_trangthai = 'da_tra' then
    -- Con ca quen cham ra thi ca do dang tinh 0 dong, tra luong luc nay la tra thieu
    select count(*) into n_thieu
    from public.dangkycalam d join public.chamcong c on c.madangky = d.madangky
    where d.manhansu = p_manhansu and d.ngaylam between t0 and t0 + 6
      and d.trangthai <> 'da_huy' and c.giovao is not null and c.giora is null;
    if n_thieu > 0 then
      raise exception 'Con % ca chua cham cong ra trong tuan nay, hay sua cong truoc khi tra luong', n_thieu;
    end if;

    select * into r from public._tinh_luong_tuan(p_manhansu, t0);
    if r.tong < 0 then
      raise exception 'Tong luong dang am (% dong), hay giam tien phat truoc khi tra luong', r.tong;
    end if;
    update public.luongtuan set chot_luong = to_jsonb(r)
    where manhansu = p_manhansu and tuan_tu_ngay = t0;
    insert into public.luongtuan_nhatky (manhansu, tuan_tu_ngay, hanhdong, manhansu_lam, tong, lydo)
    values (p_manhansu, t0, 'da_tra', u.manhansu, r.tong, v_ghichu);
  end if;
end;
$function$;

-- Admin mở lại tuần đã trả để sửa, phải ghi lý do, có nhật ký
CREATE OR REPLACE FUNCTION public.ad_mo_lai_luong(p_sdt text, p_password text, p_manhansu integer, p_tuan_tu_ngay date, p_lydo text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; l public.luongtuan; r record; v_ly text := trim(coalesce(p_lydo, ''));
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc mo lai tuan da tra luong'; end if;
  if length(v_ly) < 5 then raise exception 'Hay ghi ly do (it nhat 5 ky tu)'; end if;
  if length(v_ly) > 300 then raise exception 'Ly do toi da 300 ky tu'; end if;

  select * into l from public.luongtuan
  where manhansu = p_manhansu
    and tuan_tu_ngay = date_trunc('week', p_tuan_tu_ngay::timestamp)::date for update;
  if not found or l.trangthai <> 'da_tra' then raise exception 'Tuan nay chua danh dau da tra'; end if;

  select * into r from public._tinh_luong_tuan(l.manhansu, l.tuan_tu_ngay);
  insert into public.luongtuan_nhatky (manhansu, tuan_tu_ngay, hanhdong, manhansu_lam, tong, lydo)
  values (l.manhansu, l.tuan_tu_ngay, 'mo_lai', u.manhansu, r.tong, v_ly);
  update public.luongtuan set trangthai = 'chua_tra', chot_luong = null
  where maluongtuan = l.maluongtuan;
end;
$function$;

-- Thống kê từng nhân viên theo tháng
CREATE OR REPLACE FUNCTION public.ql_thongke_thang(p_sdt text, p_password text, p_thang integer DEFAULT 0)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  d1 date; d2 date; m date; r record; n record;
  out_arr jsonb := '[]'::jsonb;
  v_tong_gio numeric; v_tien_co_ban numeric;
  v_tong_phucap numeric; v_tong_thuong numeric; v_tong_phat numeric;
  v_tam_tinh boolean;
  v_so_ca_tong integer; v_so_di_tre integer; v_so_ve_som integer; v_so_vang integer;
  v_them_ca integer; v_them_tre integer; v_them_som integer; v_them_vang integer;
  thu_hai_nay date := date_trunc('week', homnay::timestamp)::date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('admin', 'quan_ly') then
    raise exception 'Chi quan ly hoac admin moi duoc xem thong ke';
  end if;
  if p_thang is null or p_thang < -11 or p_thang > 0 then
    raise exception 'Chi xem duoc tu 11 thang truoc den thang nay';
  end if;

  d1 := (date_trunc('month', homnay::timestamp) + make_interval(months => p_thang))::date;
  d2 := (d1 + interval '1 month' - interval '1 day')::date;

  -- Gom ca nguoi da doi vai tro nhung con cong hoac dong luong trong thoi gian nay
  for n in select * from public.nhansu
           where vaitro = 'nhan_vien' or public._co_luong(manhansu, d1 - 6, d2)
           order by tennhansu loop
    -- Luong/thuong/phat/phu cap + tong gio thuc te, VA ca so ca di tre/ve
    -- som/vang: cong don theo TUNG TUAN TRON VEN. Thang gom cac tuan co CHU
    -- NHAT nam trong thang, cung quy uoc voi phieu luong thang (nv_luong_thang),
    -- nen cac con so luon khop voi bang luong.
    v_tong_gio := 0; v_tien_co_ban := 0;
    v_tong_phucap := 0; v_tong_thuong := 0; v_tong_phat := 0;
    v_tam_tinh := false;
    v_so_ca_tong := 0; v_so_di_tre := 0; v_so_ve_som := 0; v_so_vang := 0;
    for m in
      select g::date from generate_series(d1 - 6, d2 - 6, interval '1 day') g
      where extract(isodow from g) = 1
    loop
      if m > thu_hai_nay then continue; end if;
      select * into r from public._tinh_luong_tuan(n.manhansu, m);
      v_tong_gio := v_tong_gio + r.gio;
      v_tien_co_ban := v_tien_co_ban + r.tien_ca;
      v_tong_phucap := v_tong_phucap + r.phucap;
      v_tong_thuong := v_tong_thuong + r.thuong;
      v_tong_phat := v_tong_phat + r.phat;
      if m + 6 >= homnay then v_tam_tinh := true; end if;

      -- Di tre / ve som / vang cua chinh tuan nay (quy uoc "vang" giong
      -- man hinh Cham cong cua quan ly: ca da chot, ngay da qua, khong co
      -- ban ghi cham cong).
      select
        count(*) filter (where d.trangthai = 'da_chot'),
        count(*) filter (where ch.trangthai = 'di_muon'),
        count(*) filter (where ch.trangthai = 've_som'),
        count(*) filter (where d.trangthai = 'da_chot' and ch.machamcong is null
                                and d.ngaylam < homnay)
      into v_them_ca, v_them_tre, v_them_som, v_them_vang
      from public.dangkycalam d
      left join public.chamcong ch on ch.madangky = d.madangky
      where d.manhansu = n.manhansu and d.ngaylam between m and m + 6;

      v_so_ca_tong := v_so_ca_tong + coalesce(v_them_ca, 0);
      v_so_di_tre := v_so_di_tre + coalesce(v_them_tre, 0);
      v_so_ve_som := v_so_ve_som + coalesce(v_them_som, 0);
      v_so_vang := v_so_vang + coalesce(v_them_vang, 0);
    end loop;

    out_arr := out_arr || jsonb_build_object(
      'manhansu', n.manhansu, 'tennhansu', n.tennhansu, 'sdt', n.sdt,
      'trangthai_nhansu', n.trangthai,
      'tong_gio', round(v_tong_gio, 2),
      'so_ca_tong', v_so_ca_tong,
      'so_di_tre', v_so_di_tre,
      'so_ve_som', v_so_ve_som,
      'so_vang', v_so_vang,
      'tien_luong_co_ban', v_tien_co_ban,
      'tong_phucap', v_tong_phucap, 'tong_thuong', v_tong_thuong, 'tong_phat', v_tong_phat,
      'tong_nhan', v_tien_co_ban + v_tong_phucap + v_tong_thuong - v_tong_phat);
  end loop;

  return jsonb_build_object(
    'thang', extract(month from d1)::int, 'nam', extract(year from d1)::int,
    'tu_ngay', d1, 'den_ngay', d2, 'tam_tinh', v_tam_tinh, 'ds', out_arr);
end;
$function$;

-- Tổng quỹ lương theo tuần
CREATE OR REPLACE FUNCTION public.ql_thongke_quyluong(p_sdt text, p_password text, p_so_tuan integer DEFAULT 12)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  thu_hai_nay date := date_trunc('week', homnay::timestamp)::date;
  t0 date; n record; r record; i integer;
  v_gio numeric; v_tien_co_ban numeric; v_phucap numeric; v_thuong numeric; v_phat numeric;
  out_arr jsonb := '[]'::jsonb;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('admin', 'quan_ly') then
    raise exception 'Chi quan ly hoac admin moi duoc xem thong ke';
  end if;
  if p_so_tuan is null or p_so_tuan < 1 or p_so_tuan > 52 then
    raise exception 'So tuan phai tu 1 den 52';
  end if;

  for i in reverse (p_so_tuan - 1)..0 loop
    t0 := thu_hai_nay - (i * 7);
    v_gio := 0; v_tien_co_ban := 0; v_phucap := 0; v_thuong := 0; v_phat := 0;

    for n in select manhansu from public.nhansu
             where vaitro = 'nhan_vien' or public._co_luong(manhansu, t0, t0 + 6) loop
      select * into r from public._tinh_luong_tuan(n.manhansu, t0);
      v_gio := v_gio + r.gio;
      v_tien_co_ban := v_tien_co_ban + r.tien_ca;
      v_phucap := v_phucap + r.phucap;
      v_thuong := v_thuong + r.thuong;
      v_phat := v_phat + r.phat;
    end loop;

    out_arr := out_arr || jsonb_build_object(
      'tuan_tu_ngay', t0,
      'tong_gio', round(v_gio, 2),
      'tien_luong_co_ban', v_tien_co_ban,
      'tong_phucap', v_phucap, 'tong_thuong', v_thuong, 'tong_phat', v_phat,
      'tong_quy', v_tien_co_ban + v_phucap + v_thuong - v_phat);
  end loop;

  return jsonb_build_object('so_tuan', p_so_tuan, 'ds', out_arr);
end;
$function$;

-- Công thức lương tuần, dùng chung cho mọi màn hình
CREATE OR REPLACE FUNCTION public._tinh_luong_tuan(p_manhansu integer, t0 date, OUT gio_dukien numeric, OUT tien_dukien numeric, OUT so_ca_dukien integer, OUT gio numeric, OUT tien_ca numeric, OUT so_ca integer, OUT so_ngay integer, OUT phucap numeric, OUT thuong numeric, OUT phat numeric, OUT tong_dukien numeric, OUT tong numeric, OUT trangthai text, OUT ghichu text)
 RETURNS record
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  l public.luongtuan; n public.nhansu;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  -- TUAN DA TRA: dung dung so lieu da luu luc tra, khong tinh lai
  select * into l from public.luongtuan
  where manhansu = p_manhansu and tuan_tu_ngay = t0;
  if found and l.trangthai = 'da_tra' and l.chot_luong is not null then
    select x.gio_dukien, x.tien_dukien, x.so_ca_dukien, x.gio, x.tien_ca, x.so_ca, x.so_ngay,
           x.phucap, x.thuong, x.phat, x.tong_dukien, x.tong, x.trangthai, x.ghichu
      into gio_dukien, tien_dukien, so_ca_dukien, gio, tien_ca, so_ca, so_ngay,
           phucap, thuong, phat, tong_dukien, tong, trangthai, ghichu
    from jsonb_to_record(l.chot_luong) as x(
      gio_dukien numeric, tien_dukien numeric, so_ca_dukien int, gio numeric, tien_ca numeric,
      so_ca int, so_ngay int, phucap numeric, thuong numeric, phat numeric,
      tong_dukien numeric, tong numeric, trangthai text, ghichu text);
    return;
  end if;

  select * into n from public.nhansu where manhansu = p_manhansu;

  -- LUONG DU KIEN: tinh theo lich lam DA CHOT trong tuan (chotlich).
  select coalesce(sum(extract(epoch from (d.ca_ketthuc - d.ca_batdau)) / 3600.0), 0),
         coalesce(sum(round(extract(epoch from (d.ca_ketthuc - d.ca_batdau)) / 3600.0
                             * coalesce(cc.luonggio_luc_lam, n.luongtheogio)
                             * coalesce(cc.hesoca_luc_lam, d.ca_heso))), 0),
         count(*)
    into gio_dukien, tien_dukien, so_ca_dukien
  from public.dangkycalam d
  left join public.chamcong cc on cc.madangky = d.madangky
  where d.manhansu = p_manhansu
    and d.ngaylam between t0 and t0 + 6
    and d.trangthai = 'da_chot';

  -- LUONG THUC TE: tinh theo gio cham cong that.
  select coalesce(sum(c.sogiolam), 0),
         coalesce(sum(round(c.sogiolam * coalesce(c.luonggio_luc_lam, n.luongtheogio)
                             * coalesce(c.hesoca_luc_lam, d.ca_heso))), 0),
         count(*) filter (where c.sogiolam > 0),
         count(distinct d.ngaylam) filter (where c.sogiolam > 0)
    into gio, tien_ca, so_ca, so_ngay
  from public.dangkycalam d
  join public.chamcong c on c.madangky = d.madangky
  where d.manhansu = p_manhansu
    and d.ngaylam between t0 and t0 + 6
    and d.trangthai <> 'da_huy';

  select * into l from public.luongtuan
  where manhansu = p_manhansu and tuan_tu_ngay = t0;

  if found then
    -- null: quan ly khong sua, dung muc mac dinh cua tuan
    phucap := coalesce(l.phucap, public._phucap_mac_dinh(p_manhansu, t0)); thuong := l.thuong; phat := l.phat;
    trangthai := l.trangthai; ghichu := l.ghichu;
  else
    phucap := public._phucap_mac_dinh(p_manhansu, t0);
    thuong := 0; phat := 0; trangthai := null; ghichu := null;
  end if;

  -- Phu cap (mac dinh hay sua tay): co di lam thi moi co.
  -- Tuan chua het thi tam tinh theo lich da chot
  if not (so_ca > 0 or (so_ca_dukien > 0 and t0 + 6 >= homnay)) then
    phucap := 0;
  end if;

  tong_dukien := tien_dukien + phucap + thuong - phat;
  tong := tien_ca + phucap + thuong - phat;
end;
$function$;

-- Một người có công hoặc có dòng lương trong khoảng ngày không
CREATE OR REPLACE FUNCTION public._co_luong(p_manhansu integer, p_tu date, p_den date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (select 1 from public.chamcong c join public.dangkycalam d on d.madangky = c.madangky
                 where d.manhansu = p_manhansu and d.ngaylam between p_tu and p_den and d.trangthai <> 'da_huy')
      or exists (select 1 from public.luongtuan l
                 where l.manhansu = p_manhansu and l.tuan_tu_ngay between p_tu and p_den - 6);
$function$;

-- Phụ cấp mặc định áp dụng cho một tuần
CREATE OR REPLACE FUNCTION public._phucap_mac_dinh(p_manhansu integer, p_t0 date)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select coalesce(
    (select p.phucap from public.phucap_theo_tuan p
     where p.manhansu = p_manhansu and p.tu_tuan <= p_t0 order by p.tu_tuan desc limit 1),
    (select n.phucap from public.nhansu n where n.manhansu = p_manhansu));
$function$;
