-- ====================================================================
-- 14_sua_cong_va_luong.sql
-- NÂNG CẤP database ĐANG DÙNG. Chạy cả file một lần trong SQL Editor.
--   1. Giờ công chỉ tính trong khung giờ của ca; hết ca thì không chấm vào được
--   2. Tuần đã trả lương thì lưu cứng số liệu và khóa; admin mở lại phải ghi lý do
--   3. Bảng lương, thống kê không bỏ sót người đã đổi vai trò
--   4. Tuần đã qua mà không đi làm ca nào thì không có phụ cấp mặc định
--   5. Quản lý không đi ca: không xếp ca, không đăng ký, không nhận pass ca
-- Không xóa dữ liệu. Giờ công đã ghi trước đây giữ nguyên.
-- Lỗi giữa chừng thì không có gì thay đổi. Chạy lại lần nữa cũng không sao.
-- Dựng database MỚI thì không cần file này, vì file 01 đến 13 đã gồm sẵn.
-- ====================================================================
begin;
set local search_path = public, extensions;

-- ---------- SAO LƯU hai bảng liên quan tới tiền ----------
create schema if not exists saoluu_dot1;
revoke all on schema saoluu_dot1 from public, anon, authenticated;
create table if not exists saoluu_dot1.luongtuan as select * from public.luongtuan;
create table if not exists saoluu_dot1.chamcong as select * from public.chamcong;

-- ---------- BẢNG ----------
-- Số liệu lương lưu lại lúc trả, null nếu chưa trả
alter table public.luongtuan add column if not exists chot_luong jsonb;

-- Nhật ký trả lương: ai đánh dấu đã trả, ai mở lại, vì sao
create table if not exists public.luongtuan_nhatky (
  manhatky bigint generated always as identity primary key,
  manhansu integer not null references public.nhansu(manhansu) on delete cascade,
  tuan_tu_ngay date not null,
  hanhdong character varying(10) not null check (hanhdong in ('da_tra', 'mo_lai')),
  manhansu_lam integer references public.nhansu(manhansu) on delete set null,
  tong numeric(12,0),
  lydo character varying(300),
  luc timestamp with time zone default now() not null
);
alter table public.luongtuan_nhatky enable row level security;

-- ---------- HÀM ----------
CREATE OR REPLACE FUNCTION public._gio_trong_ca(p_vao time, p_ra time, p_batdau time, p_ketthuc time)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'extensions'
AS $function$
  select round(greatest(0, extract(epoch from (least(p_ra, p_ketthuc) - greatest(p_vao, p_batdau))) / 3600.0), 2);
$function$;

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
  select coalesce(sum(extract(epoch from (ca.gioketthuc - ca.giobatdau)) / 3600.0), 0),
         coalesce(sum(round(extract(epoch from (ca.gioketthuc - ca.giobatdau)) / 3600.0
                             * coalesce(nullif(cc.luonggio_luc_lam, 0), n.luongtheogio)
                             * coalesce(cc.hesoca_luc_lam, ca.hesoca))), 0),
         count(*)
    into gio_dukien, tien_dukien, so_ca_dukien
  from public.dangkycalam d
  join public.calam ca on ca.maca = d.maca
  left join public.chamcong cc on cc.madangky = d.madangky
  where d.manhansu = p_manhansu
    and d.ngaylam between t0 and t0 + 6
    and d.trangthai = 'da_chot';

  -- LUONG THUC TE: tinh theo gio cham cong that.
  select coalesce(sum(c.sogiolam), 0),
         coalesce(sum(round(c.sogiolam * coalesce(nullif(c.luonggio_luc_lam, 0), n.luongtheogio)
                             * coalesce(c.hesoca_luc_lam, ca.hesoca))), 0),
         count(*) filter (where c.sogiolam > 0),
         count(distinct d.ngaylam) filter (where c.sogiolam > 0)
    into gio, tien_ca, so_ca, so_ngay
  from public.dangkycalam d
  join public.calam ca on ca.maca = d.maca
  join public.chamcong c on c.madangky = d.madangky
  where d.manhansu = p_manhansu
    and d.ngaylam between t0 and t0 + 6
    and d.trangthai <> 'da_huy';

  select * into l from public.luongtuan
  where manhansu = p_manhansu and tuan_tu_ngay = t0;

  if found then
    phucap := l.phucap; thuong := l.thuong; phat := l.phat;
    trangthai := l.trangthai; ghichu := l.ghichu;
  else
    -- Phu cap mac dinh: co di lam thi moi co. Tuan chua het thi tam tinh theo lich da chot
    phucap := case when so_ca > 0 or (so_ca_dukien > 0 and t0 + 6 >= homnay)
                   then n.phucap else 0 end;
    thuong := 0; phat := 0; trangthai := null; ghichu := null;
  end if;

  tong_dukien := tien_dukien + phucap + thuong - phat;
  tong := tien_ca + phucap + thuong - phat;
end;
$function$;

CREATE OR REPLACE FUNCTION public.nv_cham_cong_vao(p_sdt text, p_password text, p_madangky integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; d public.dangkycalam; c public.calam;
  v_hom_nay date; v_gio_now time; v_tt text; v_moi boolean;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;

  v_hom_nay := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_gio_now := (now() at time zone 'Asia/Ho_Chi_Minh')::time;

  select * into d from public.dangkycalam where madangky = p_madangky;
  if not found or d.manhansu <> u.manhansu then
    raise exception 'Khong tim thay ca lam cua ban';
  end if;
  if d.trangthai <> 'da_chot' then
    raise exception 'Ca nay chua duoc chot lich, khong the cham cong';
  end if;
  if d.ngaylam <> v_hom_nay then
    raise exception 'Chi cham cong duoc dung ngay lam viec';
  end if;

  select * into c from public.calam where maca = d.maca;
  -- Chi cho vao ca som toi da 15 phut (doi so nay neu quan muon khac)
  if (v_hom_nay + v_gio_now) < (d.ngaylam + c.giobatdau - interval '15 minutes') then
    raise exception 'Chua den gio cham cong, chi duoc vao ca som toi da 15 phut';
  end if;
  -- Ca da ket thuc thi khong cham vao duoc nua
  if v_gio_now >= c.gioketthuc then
    raise exception 'Ca nay da ket thuc, hay nho quan ly sua cong';
  end if;
  v_tt := case when v_gio_now > (c.giobatdau + interval '15 minutes')
               then 'di_muon' else 'dung_gio' end;

  insert into public.chamcong (madangky, giovao, trangthai)
  values (p_madangky, v_gio_now, v_tt)
  on conflict (madangky) do nothing;
  v_moi := found;

  if not v_moi then
    raise exception 'Ban da cham cong vao ca nay roi';
  end if;

  return jsonb_build_object('ok', true, 'trangthai', v_tt, 'giovao', v_gio_now);
end;
$function$;

CREATE OR REPLACE FUNCTION public.nv_cham_cong_ra(p_sdt text, p_password text, p_madangky integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; d public.dangkycalam; c public.calam; ch public.chamcong;
  v_gio_now time; v_tt text; v_sogio numeric(4,2);
  v_ra_tinh time;  -- gio ra dung de tinh cong
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;

  v_gio_now := (now() at time zone 'Asia/Ho_Chi_Minh')::time;

  select * into d from public.dangkycalam where madangky = p_madangky;
  if not found or d.manhansu <> u.manhansu then
    raise exception 'Khong tim thay ca lam cua ban';
  end if;

  select * into ch from public.chamcong where madangky = p_madangky for update;
  if not found or ch.giovao is null then
    raise exception 'Ban chua cham cong vao ca nay';
  end if;
  if ch.giora is not null then
    raise exception 'Ban da cham cong ra ca nay roi';
  end if;

  select * into c from public.calam where maca = d.maca;

  -- Qua 4 gio sau khi het ca thi gio ra khong con dang tin, phai nho quan ly sua
  if (now() at time zone 'Asia/Ho_Chi_Minh') > d.ngaylam + c.gioketthuc + interval '4 hours' then
    raise exception 'Da qua han cham cong ra, hay nho quan ly sua cong';
  end if;

  -- Cham ra sau nua dem thi coi nhu o lai den het ca
  v_ra_tinh := case when (now() at time zone 'Asia/Ho_Chi_Minh')::date > d.ngaylam
                    then c.gioketthuc else v_gio_now end;
  -- Chi tinh gio trong khung ca: den som hay ve tre khong cong them tien,
  -- va hai ca lien nhau khong bi tinh trung gio
  v_sogio := public._gio_trong_ca(ch.giovao, v_ra_tinh, c.giobatdau, c.gioketthuc);

  -- Da di muon tu luc vao thi giu nguyen; chi ha thanh ve_som neu dang dung_gio
  v_tt := ch.trangthai;
  if v_tt = 'dung_gio' and v_ra_tinh < (c.gioketthuc - interval '15 minutes') then
    v_tt := 've_som';
  end if;

  update public.chamcong
  set giora = v_gio_now, sogiolam = v_sogio, trangthai = v_tt
  where madangky = p_madangky;

  return jsonb_build_object('ok', true, 'trangthai', v_tt,
                             'giora', v_gio_now, 'sogiolam', v_sogio);
end;
$function$;

CREATE OR REPLACE FUNCTION public.ql_sua_cham_cong(p_sdt text, p_password text, p_madangky integer, p_giovao time without time zone, p_giora time without time zone, p_lydo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; d public.dangkycalam; c public.calam; cu public.chamcong;
  v_ly text := trim(coalesce(p_lydo, ''));
  v_bay_gio timestamp := now() at time zone 'Asia/Ho_Chi_Minh';
  v_gio numeric(4,2); v_tt text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then
    raise exception 'Chi quan ly hoac admin moi duoc sua cong';
  end if;

  select * into d from public.dangkycalam where madangky = p_madangky for update;
  if not found or d.trangthai <> 'da_chot' then raise exception 'Khong tim thay ca da chot nay'; end if;
  if d.manhansu = u.manhansu then
    raise exception 'Khong duoc tu sua cong cua minh, hay nho nguoi khac';
  end if;
  if p_giovao is null or p_giora is null then raise exception 'Phai nhap du gio vao va gio ra'; end if;
  if p_giora <= p_giovao then raise exception 'Gio ra phai sau gio vao'; end if;
  if d.ngaylam + p_giora > v_bay_gio then raise exception 'Gio ra khong duoc o tuong lai'; end if;
  if length(v_ly) < 5 then raise exception 'Hay ghi ly do (it nhat 5 ky tu)'; end if;
  if length(v_ly) > 300 then raise exception 'Ly do toi da 300 ky tu'; end if;
  if exists (select 1 from public.luongtuan
             where manhansu = d.manhansu and trangthai = 'da_tra'
               and tuan_tu_ngay = date_trunc('week', d.ngaylam::timestamp)::date) then
    raise exception 'Tuan nay da tra luong, khong sua cong duoc nua';
  end if;

  select * into c from public.calam where maca = d.maca;
  select * into cu from public.chamcong where madangky = d.madangky for update;

  v_gio := public._gio_trong_ca(p_giovao, p_giora, c.giobatdau, c.gioketthuc);
  if v_gio <= 0 then raise exception 'Gio vao va gio ra phai nam trong khung gio cua ca'; end if;
  v_tt := case when p_giovao > c.giobatdau + interval '15 minutes' then 'di_muon'
               when p_giora < c.gioketthuc - interval '15 minutes' then 've_som'
               else 'dung_gio' end;

  insert into public.chamcong (madangky, giovao, giora, sogiolam, trangthai)
  values (d.madangky, p_giovao, p_giora, v_gio, v_tt)
  on conflict (madangky) do update
    set giovao = excluded.giovao, giora = excluded.giora,
        sogiolam = excluded.sogiolam, trangthai = excluded.trangthai;

  insert into public.chamcong_sua
    (madangky, manhansu_sua, giovao_cu, giora_cu, giovao_moi, giora_moi, lydo)
  values (d.madangky, u.manhansu, cu.giovao, cu.giora, p_giovao, p_giora, v_ly);

  insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
  values (d.manhansu, u.manhansu, 'thong_bao', 'Công của bạn đã được sửa',
          public._ten_ca(d.maca) || ' ngày ' || to_char(d.ngaylam, 'DD/MM') || ': '
          || to_char(p_giovao, 'HH24:MI') || ' - ' || to_char(p_giora, 'HH24:MI')
          || ' (' || v_gio || ' giờ). Lý do: ' || v_ly);

  return jsonb_build_object('ok', true, 'sogiolam', v_gio, 'trangthai', v_tt);
end;
$function$;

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
      'phucap_macdinh', n.phucap,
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
    -- som/vang: cong don theo TUNG TUAN TRON VEN chong len thang nay (cung
    -- quy uoc "thang = cac tuan co it nhat 1 ngay trong thang" nhu man hinh
    -- phieu luong theo thang da co - nv_luong_thang), de 2 nhom con so nay
    -- LUON khop voi nhau va khop voi bang luong, khong lech ranh gioi tuan.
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

CREATE OR REPLACE FUNCTION public.ql_dat_luongtuan(p_sdt text, p_password text, p_manhansu integer, p_tuan_tu_ngay date, p_phucap numeric DEFAULT NULL::numeric, p_thuong numeric DEFAULT NULL::numeric, p_phat numeric DEFAULT NULL::numeric, p_ghichu text DEFAULT NULL::text, p_da_tra boolean DEFAULT NULL::boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; t public.nhansu; t0 date; cu public.luongtuan;
  v_phucap numeric; v_thuong numeric; v_phat numeric; v_ghichu text; v_trangthai text;
  r record;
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

  if cu.maluongtuan is not null then
    v_phucap := coalesce(p_phucap, cu.phucap);
    v_thuong := coalesce(p_thuong, cu.thuong);
    v_phat := coalesce(p_phat, cu.phat);
    v_ghichu := coalesce(p_ghichu, cu.ghichu);
    v_trangthai := coalesce(case when p_da_tra is null then null
                                  when p_da_tra then 'da_tra' else 'chua_tra' end,
                             cu.trangthai);
  else
    v_phucap := coalesce(p_phucap, t.phucap);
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
    select * into r from public._tinh_luong_tuan(p_manhansu, t0);
    update public.luongtuan set chot_luong = to_jsonb(r)
    where manhansu = p_manhansu and tuan_tu_ngay = t0;
    insert into public.luongtuan_nhatky (manhansu, tuan_tu_ngay, hanhdong, manhansu_lam, tong, lydo)
    values (p_manhansu, t0, 'da_tra', u.manhansu, r.tong, v_ghichu);
  end if;
end;
$function$;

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

CREATE OR REPLACE FUNCTION public.ql_lich_tuan_sau(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  tt text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc phan cong ca'; end if;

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
    'tu_ngay', t0, 'den_ngay', t0 + 6, 'trangthai', tt,
    'da_chot_luc', (select ngaychot from public.chotlich where tuan_tu_ngay = t0),
    'ca', coalesce((select jsonb_agg(jsonb_build_object(
            'maca', c.maca, 'giobatdau', c.giobatdau, 'gioketthuc', c.gioketthuc,
            'so_nguoi_toi_thieu', c.so_nguoi_toi_thieu)
            order by c.giobatdau) from public.calam c
            where c.hoat_dong or exists (select 1 from public.dangkycalam x
                   where x.maca = c.maca and x.trangthai <> 'da_huy'
                     and x.ngaylam between t0 and t0 + 6)), '[]'::jsonb),
    'nhansu', coalesce((select jsonb_agg(jsonb_build_object(
            'manhansu', n.manhansu, 'ten', n.tennhansu, 'vaitro', n.vaitro)
            order by n.tennhansu)
            from public.nhansu n where n.vaitro = 'nhan_vien' and n.trangthai = 'hoat_dong'), '[]'::jsonb),
    'dang_ky', coalesce((select jsonb_agg(jsonb_build_object(
            'madangky', d.madangky, 'ngaylam', d.ngaylam, 'maca', d.maca,
            'manhansu', d.manhansu, 'ten', n.tennhansu, 'trangthai', d.trangthai,
            'tu_dong', d.tu_dong)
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

CREATE OR REPLACE FUNCTION public.ql_gan_ca(p_sdt text, p_password text, p_manhansu integer, p_maca text, p_ngaylam date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; v public.nhansu;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc phan cong ca'; end if;
  if p_ngaylam is null or p_ngaylam < t0 or p_ngaylam > t0 + 6 then
    raise exception 'Chi phan cong duoc cho tuan sau';
  end if;
  if not exists (select 1 from public.calam where maca = p_maca and hoat_dong) then
    raise exception 'Ca khong ton tai hoac da ngung dung';
  end if;
  select * into v from public.nhansu where manhansu = p_manhansu;
  if v.vaitro = 'quan_ly' then raise exception 'Chi xep ca cho nhan vien, quan ly khong di ca'; end if;
  if v.manhansu is null or v.vaitro <> 'nhan_vien' or v.trangthai <> 'hoat_dong' then
    raise exception 'Nhan su khong hop le';
  end if;
  if public._dang_nghi(v.manhansu, p_ngaylam) then
    raise exception '% dang nghi phep vao ngay nay', v.tennhansu;
  end if;
  if public._trung_ca(v.manhansu, p_ngaylam, p_maca) then
    raise exception '% da co ca trung gio vao ngay nay', v.tennhansu;
  end if;

  insert into public.dangkycalam (manhansu, maca, ngaylam, trangthai)
  values (v.manhansu, p_maca, p_ngaylam, 'da_chot');

  if v.manhansu <> u.manhansu then
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung, tuan_tu_ngay)
    values (v.manhansu, u.manhansu, 'phan_cong_ca', 'Bạn được xếp thêm ca',
            u.tennhansu || ' xếp bạn vào ' || lower(public._ten_ca(p_maca)) || ' ngày '
            || to_char(p_ngaylam, 'DD/MM') || '.', t0);
  end if;
  return jsonb_build_object('ok', true);
end;
$function$;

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
  tuan text; v_tieude text; v_noidung text; q record;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'nhan_vien' then raise exception 'Chi nhan vien moi dang ky ca'; end if;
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
    if not exists (select 1 from public.calam where maca = m and hoat_dong) then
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

CREATE OR REPLACE FUNCTION public.ql_ds_quydinh_xeplich(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc xem quy dinh xep lich'; end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'manhansu', n.manhansu, 'ten', n.tennhansu,
             'gio_toi_da_tuan', q.gio_toi_da_tuan,
             'cho_phep_ca_gay', coalesce(q.cho_phep_ca_gay, true),
             'cho_phep_xuyen_ca', coalesce(q.cho_phep_xuyen_ca, true))
           order by n.tennhansu)
    from public.nhansu n
    left join public.quydinh_xeplich q on q.manhansu = n.manhansu
    where n.vaitro = 'nhan_vien' and n.trangthai = 'hoat_dong'
  ), '[]'::jsonb);
end;
$function$;

CREATE OR REPLACE FUNCTION public.ql_dat_quydinh_xeplich(p_sdt text, p_password text, p_manhansu integer, p_gio_toi_da_tuan numeric, p_cho_phep_ca_gay boolean, p_cho_phep_xuyen_ca boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; v public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc sua quy dinh xep lich'; end if;

  select * into v from public.nhansu where manhansu = p_manhansu;
  if v.manhansu is null or v.vaitro <> 'nhan_vien' then
    raise exception 'Nhan su khong hop le';
  end if;
  if p_gio_toi_da_tuan is not null and p_gio_toi_da_tuan <= 0 then
    raise exception 'Gio toi da/tuan phai lon hon 0 (de trong neu khong gioi han)';
  end if;

  insert into public.quydinh_xeplich
    (manhansu, gio_toi_da_tuan, cho_phep_ca_gay, cho_phep_xuyen_ca, cap_nhat_luc)
  values
    (p_manhansu, p_gio_toi_da_tuan, coalesce(p_cho_phep_ca_gay, true),
     coalesce(p_cho_phep_xuyen_ca, true), now())
  on conflict (manhansu) do update
    set gio_toi_da_tuan = excluded.gio_toi_da_tuan,
        cho_phep_ca_gay = excluded.cho_phep_ca_gay,
        cho_phep_xuyen_ca = excluded.cho_phep_xuyen_ca,
        cap_nhat_luc = now();
end;
$function$;

CREATE OR REPLACE FUNCTION public._job_xep_lich_tu_dong()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  v_ca record;
  v_ngay date;
  v_con_thieu int;
  v_ung_vien record;
  v_gio_ca numeric;
  v_so_xep int := 0;
  v_max_ngay numeric;  -- tran gio 1 ngay, ap dung cho moi nguoi
  v_max_tuan numeric;  -- tran gio 1 tuan cho ai chua co quy dinh rieng
begin
  -- Quan ly da chot tuan sau thi khong chen them ca nhap nua
  if exists (select 1 from public.chotlich where tuan_tu_ngay = t0) then return 0; end if;

  select coalesce((select nullif(giatri, '')::numeric from public.cauhinh where khoa = 'xeplich_gio_toi_da_ngay'), 10),
         coalesce((select nullif(giatri, '')::numeric from public.cauhinh where khoa = 'xeplich_gio_toi_da_tuan'), 48)
    into v_max_ngay, v_max_tuan;

  for v_ca in select maca, giobatdau, gioketthuc, so_nguoi_toi_thieu
              from public.calam where hoat_dong order by giobatdau
  loop
    v_gio_ca := extract(epoch from (v_ca.gioketthuc - v_ca.giobatdau)) / 3600.0;

    for v_ngay in select d::date from generate_series(t0, t0 + 6, interval '1 day') d
    loop
      select v_ca.so_nguoi_toi_thieu - count(*) into v_con_thieu
      from public.dangkycalam
      where maca = v_ca.maca and ngaylam = v_ngay and trangthai <> 'da_huy';

      while v_con_thieu > 0 loop
        -- Tim 1 ung vien hop le, uu tien nguoi dang co it gio du kien
        -- nhat trong tuan (chia deu). Tinh lai moi vong lap vi vua gan
        -- xong 1 nguoi se lam thay doi thu tu uu tien.
        select n.manhansu into v_ung_vien
        from public.nhansu n
        where n.vaitro = 'nhan_vien'
          and n.trangthai = 'hoat_dong'
          and (n.ngay_cuoi_lam is null or n.ngay_cuoi_lam >= v_ngay)
          and not public._dang_nghi(n.manhansu, v_ngay)
          and not public._trung_ca(n.manhansu, v_ngay, v_ca.maca)
          -- Chi xep nguoi da co it nhat 1 ca trong tuan do (tu dang ky hoac
          -- quan ly xep tay). Khong tu keo nguoi khong dang ky vao lam.
          and exists (select 1 from public.dangkycalam k
                      where k.manhansu = n.manhansu and k.ngaylam between t0 and t0 + 6
                        and k.trangthai <> 'da_huy' and not k.tu_dong)
          -- Gio toi da / tuan: quy dinh rieng, khong co thi dung muc chung
          and public._gio_du_kien_tuan(n.manhansu, t0) + v_gio_ca
              <= coalesce((select q.gio_toi_da_tuan from public.quydinh_xeplich q
                           where q.manhansu = n.manhansu), v_max_tuan)
          -- Gio toi da / ngay
          and v_gio_ca + coalesce((select sum(public._gio_ca(h.maca)) from public.dangkycalam h
                                   where h.manhansu = n.manhansu and h.ngaylam = v_ngay
                                     and h.trangthai <> 'da_huy'), 0) <= v_max_ngay
          -- Ca gay / xuyen ca, xet voi cac ca KHAC (khong trung gio, da
          -- loai o tren) cua chinh nguoi nay trong CUNG NGAY.
          and not exists (
            select 1
            from public.dangkycalam d2
            join public.calam c2 on c2.maca = d2.maca
            where d2.manhansu = n.manhansu and d2.ngaylam = v_ngay and d2.trangthai <> 'da_huy'
              and (
                   ( (c2.gioketthuc = v_ca.giobatdau or v_ca.gioketthuc = c2.giobatdau)
                     and not coalesce((select cho_phep_xuyen_ca from public.quydinh_xeplich
                                       where manhansu = n.manhansu), true) )
                or ( c2.gioketthuc <> v_ca.giobatdau and v_ca.gioketthuc <> c2.giobatdau
                     and not coalesce((select cho_phep_ca_gay from public.quydinh_xeplich
                                       where manhansu = n.manhansu), true) )
              )
          )
        order by public._gio_du_kien_tuan(n.manhansu, t0) asc, n.manhansu asc
        limit 1;

        if not found then
          exit; -- khong con ai hop le, danh thieu, de quan ly tu xu ly
        end if;

        insert into public.dangkycalam (manhansu, maca, ngaylam, trangthai, tu_dong)
        values (v_ung_vien.manhansu, v_ca.maca, v_ngay, 'da_dang_ky', true);

        v_so_xep := v_so_xep + 1;
        v_con_thieu := v_con_thieu - 1;
      end loop;
    end loop;
  end loop;

  return v_so_xep;
end;
$function$;

CREATE OR REPLACE FUNCTION public.nv_ds_nguoi_nhan_pass(p_sdt text, p_password text, p_madangky integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; d public.dangkycalam;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  select * into d from public.dangkycalam where madangky = p_madangky;
  if not found or d.manhansu <> u.manhansu then raise exception 'Khong tim thay ca cua ban'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'manhansu', n.manhansu, 'ten', n.tennhansu, 'vaitro', n.vaitro,
      'trung', public._trung_ca(n.manhansu, d.ngaylam, d.maca),
      'dang_nghi', public._dang_nghi(n.manhansu, d.ngaylam))
      order by n.tennhansu)
    from public.nhansu n
    where n.manhansu <> u.manhansu and n.vaitro = 'nhan_vien' and n.trangthai = 'hoat_dong'), '[]'::jsonb);
end;
$function$;

CREATE OR REPLACE FUNCTION public.nv_gui_pass_ca(p_sdt text, p_password text, p_madangky integer, p_nguoinhan integer, p_lydo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; d public.dangkycalam; r public.nhansu; v_id int;
  bay_gio timestamp := (now() at time zone 'Asia/Ho_Chi_Minh');
  v_ca text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('nhan_vien', 'quan_ly') then raise exception 'Tai khoan nay khong pass ca duoc'; end if;

  select * into d from public.dangkycalam where madangky = p_madangky for update;
  if not found or d.manhansu <> u.manhansu then raise exception 'Khong tim thay ca cua ban'; end if;
  if d.trangthai <> 'da_chot' then raise exception 'Chi pass duoc ca da chot lich'; end if;
  if (d.ngaylam + (select giobatdau from public.calam where maca = d.maca)) <= bay_gio then
    raise exception 'Ca nay da bat dau hoac da qua, khong pass duoc nua';
  end if;
  if exists (select 1 from public.yeucaudoica where madangky = d.madangky and trangthai = 'cho_nguoi_nhan') then
    raise exception 'Ca nay dang co yeu cau pass cho nguoi nhan tra loi';
  end if;

  select * into r from public.nhansu where manhansu = p_nguoinhan;
  if not found or r.manhansu = u.manhansu or r.vaitro <> 'nhan_vien' or r.trangthai <> 'hoat_dong' then
    raise exception 'Nguoi nhan khong hop le';
  end if;
  if public._dang_nghi(r.manhansu, d.ngaylam) then
    raise exception '% dang nghi phep vao ngay nay', r.tennhansu;
  end if;
  if public._trung_ca(r.manhansu, d.ngaylam, d.maca) then
    raise exception '% da co ca trung gio vao ngay nay', r.tennhansu;
  end if;

  insert into public.yeucaudoica (madangky, mansyeucau, mansthaythe, ngaydoi, lydo)
  values (d.madangky, u.manhansu, r.manhansu, d.ngaylam,
          nullif(left(trim(coalesce(p_lydo, '')), 255), ''))
  returning mayeucau into v_id;

  v_ca := public._ten_ca(d.maca) || ' ngày ' || to_char(d.ngaylam, 'DD/MM');
  insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung, tuan_tu_ngay)
  values (r.manhansu, u.manhansu, 'pass_ca', 'Có người nhờ nhận ca',
          u.tennhansu || ' nhờ bạn nhận ca ' || v_ca ||
          case when nullif(trim(coalesce(p_lydo, '')), '') is not null
               then ' (lý do: ' || trim(p_lydo) || ')' else '' end,
          d.ngaylam);

  return jsonb_build_object('mayeucau', v_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.nv_tra_loi_pass_ca(p_sdt text, p_password text, p_mayeucau integer, p_nhan boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; y public.yeucaudoica; d public.dangkycalam; g public.nhansu; q record;
  bay_gio timestamp := (now() at time zone 'Asia/Ho_Chi_Minh');
  v_ca text; v_ly text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;

  select * into y from public.yeucaudoica where mayeucau = p_mayeucau for update;
  if not found or y.mansthaythe <> u.manhansu then
    raise exception 'Khong tim thay yeu cau gui cho ban';
  end if;
  if y.trangthai <> 'cho_nguoi_nhan' then
    raise exception 'Yeu cau nay da duoc xu ly hoac da bi huy';
  end if;

  select * into d from public.dangkycalam where madangky = y.madangky for update;
  select * into g from public.nhansu where manhansu = y.mansyeucau;
  v_ca := public._ten_ca(d.maca) || ' ngày ' || to_char(d.ngaylam, 'DD/MM');

  -- Tu choi
  if not coalesce(p_nhan, false) then
    update public.yeucaudoica set trangthai = 'tu_choi', ngayphanhoi = now()
    where mayeucau = y.mayeucau;
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
    values (y.mansyeucau, u.manhansu, 'pass_ca_ketqua', 'Pass ca bị từ chối',
            u.tennhansu || ' đã từ chối nhận ' || v_ca || '. Ca vẫn là của bạn.');
    return jsonb_build_object('ok', true, 'nhan', false);
  end if;

  -- Nhan: kiem tra lai moi dieu kien vi tu luc gui den nay co the da doi
  if d.manhansu <> y.mansyeucau or d.trangthai <> 'da_chot' then
    v_ly := 'Ca nay da thay doi nen yeu cau khong con hieu luc';
  elsif (d.ngaylam + (select giobatdau from public.calam where maca = d.maca)) <= bay_gio then
    v_ly := 'Ca nay da bat dau, khong nhan duoc nua';
  end if;
  if v_ly is not null then
    update public.yeucaudoica set trangthai = 'da_huy', ngayphanhoi = now()
    where mayeucau = y.mayeucau;
    return jsonb_build_object('ok', false, 'ly_do', v_ly);
  end if;

  if u.vaitro <> 'nhan_vien' then raise exception 'Chi nhan vien moi nhan ca duoc'; end if;
  if public._dang_nghi(u.manhansu, d.ngaylam) then
    raise exception 'Ban dang nghi phep vao ngay nay, khong nhan ca duoc';
  end if;
  if public._trung_ca(u.manhansu, d.ngaylam, d.maca) then
    raise exception 'Ban da co ca trung gio vao ngay nay, khong nhan ca duoc';
  end if;

  -- Chuyen ca sang nguoi nhan (giu nguyen trang thai da_chot)
  update public.dangkycalam set manhansu = u.manhansu where madangky = d.madangky;
  update public.yeucaudoica set trangthai = 'hoan_tat', ngayphanhoi = now()
  where mayeucau = y.mayeucau;

  insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
  values (y.mansyeucau, u.manhansu, 'pass_ca_ketqua', 'Pass ca được nhận',
          u.tennhansu || ' đã nhận ' || v_ca || '. Lịch làm đã tự cập nhật.');

  for q in select manhansu from public.nhansu where vaitro = 'quan_ly' loop
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
    values (q.manhansu, u.manhansu, 'pass_ca_ketqua', 'Đổi ca đã hoàn tất',
            g.tennhansu || ' pass ' || v_ca || ' cho ' || u.tennhansu || '.');
  end loop;

  return jsonb_build_object('ok', true, 'nhan', true);
end;
$function$;

CREATE OR REPLACE FUNCTION public.ad_doi_vaitro(p_sdt text, p_password text, p_manhansu integer, p_vaitro text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; muc_tieu public.nhansu; n_ca int := 0;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc doi vai tro'; end if;

  if p_vaitro not in ('quan_ly', 'nhan_vien') then
    raise exception 'He thong chi co 1 admin, khong the doi vai tro thanh admin';
  end if;
  if p_manhansu = u.manhansu then
    raise exception 'Khong the tu doi vai tro cua chinh minh';
  end if;

  select * into muc_tieu from public.nhansu where manhansu = p_manhansu;
  if not found then raise exception 'Khong tim thay nhan su'; end if;
  if muc_tieu.vaitro = 'admin' then
    raise exception 'Khong the doi vai tro cua tai khoan admin';
  end if;

  -- Len quan ly thi khong di ca nua: huy cac ca sap toi chua cham cong
  if p_vaitro = 'quan_ly' and muc_tieu.vaitro = 'nhan_vien' then
    update public.dangkycalam d set trangthai = 'da_huy'
    where d.manhansu = p_manhansu and d.ngaylam >= homnay and d.trangthai <> 'da_huy'
      and not exists (select 1 from public.chamcong c where c.madangky = d.madangky);
    get diagnostics n_ca = row_count;
    update public.yeucaudoica y set trangthai = 'da_huy', ngayphanhoi = now()
    where y.trangthai = 'cho_nguoi_nhan'
      and (y.mansthaythe = p_manhansu or y.mansyeucau = p_manhansu);
    if n_ca > 0 then
      insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
      select q.manhansu, u.manhansu, 'thong_bao', 'Có ca cần xếp lại người',
             muc_tieu.tennhansu || ' được đổi sang quản lý nên ' || n_ca || ' ca sắp tới đã hủy.'
      from public.nhansu q where q.vaitro = 'quan_ly' and q.trangthai = 'hoat_dong';
    end if;
  end if;

  update public.nhansu set vaitro = p_vaitro where manhansu = p_manhansu;
end;
$function$;

-- ---------- QUYỀN cho hàm mới ----------
revoke all on function _gio_trong_ca(time,time,time,time) from public, anon, authenticated;
revoke all on function _co_luong(integer,date,date) from public, anon, authenticated;
revoke all on function ad_mo_lai_luong(text,text,integer,date,text) from public, anon, authenticated;
grant execute on function ad_mo_lai_luong(text,text,integer,date,text) to anon;
grant execute on function ad_mo_lai_luong(text,text,integer,date,text) to authenticated;

-- ---------- Các tuần ĐÃ TRẢ từ trước: lưu số liệu để khóa luôn ----------
update public.luongtuan l
set chot_luong = (select to_jsonb(r) from public._tinh_luong_tuan(l.manhansu, l.tuan_tu_ngay) r)
where l.trangthai = 'da_tra' and l.chot_luong is null
  and l.tuan_tu_ngay + 6 < (now() at time zone 'Asia/Ho_Chi_Minh')::date;

commit;

-- Kết quả: phải hiện "Xong"
select 'Xong' as ket_qua,
       (select count(*) from public.luongtuan where chot_luong is not null) as so_tuan_da_khoa,
       (select count(*) from public.dangkycalam d join public.nhansu n on n.manhansu = d.manhansu
        where n.vaitro = 'quan_ly' and d.trangthai <> 'da_huy'
          and d.ngaylam >= (now() at time zone 'Asia/Ho_Chi_Minh')::date) as ca_sap_toi_cua_quan_ly;
