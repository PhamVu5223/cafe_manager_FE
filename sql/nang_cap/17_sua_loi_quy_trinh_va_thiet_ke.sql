-- ====================================================================
-- 17_sua_loi_quy_trinh_va_thiet_ke.sql
-- NÂNG CẤP database ĐANG DÙNG. Chạy sau file 16, cả file một lần.
-- Sửa theo phiếu chấm ngày 21/12/2026:
--   N1  Quên chốt lịch: chốt và xếp ca chưa bắt đầu của tuần đang chạy,
--       sửa công được ca đã qua chưa chốt, nhắc lần hai tối Chủ nhật
--   V1  Không pass ca đã chấm công vào
--   V2  Lương giờ phải lớn hơn 0 mới chốt, xếp, chấm công; mức lúc chấm giữ nguyên
--   V3  Phụ cấp mặc định lưu theo tuần, đổi phụ cấp không làm đổi tuần cũ
--   V4  Giờ và hệ số ca lưu vào từng dòng đăng ký; đổi giờ ca không làm sai
--       công cũ, và tuần bắt đầu áp dụng dùng đúng ca mới
--   V7  Giờ tối đa mỗi ngày, mỗi tuần áp dụng cả khi đăng ký, xếp tay, nhận pass ca
--   V9  Không duyệt đơn nghỉ đã qua ngày bắt đầu
--   V11 Từ chối mã ca trùng trong một đề xuất
-- Có đổi bảng và chuyển dữ liệu. Lỗi giữa chừng thì không có gì thay đổi.
-- Dựng database MỚI thì không cần file này.
-- ====================================================================
begin;
set local search_path = public, extensions;
set local check_function_bodies = off;

-- ---------- BẢNG ----------
-- V4: giờ ca lúc xếp. Dòng cũ lấy theo bảng ca hiện tại (giờ cũ hơn không còn lưu),
-- hệ số lấy theo lúc chấm công nếu có
alter table public.dangkycalam add column if not exists ca_batdau time without time zone;
alter table public.dangkycalam add column if not exists ca_ketthuc time without time zone;
alter table public.dangkycalam add column if not exists ca_heso numeric(3,2);
update public.dangkycalam d
   set ca_batdau = c.giobatdau, ca_ketthuc = c.gioketthuc,
       ca_heso = coalesce((select ch.hesoca_luc_lam from public.chamcong ch where ch.madangky = d.madangky), c.hesoca)
  from public.calam c
 where c.maca = d.maca and d.ca_batdau is null;
-- Tuần từ ngày đề xuất đổi ca có hiệu lực: dùng giờ mới
update public.dangkycalam d
   set ca_batdau = x.giobatdau, ca_ketthuc = x.gioketthuc, ca_heso = x.hesoca
  from public.calam_dexuat x
 where not x.da_ap_dung and not x.xoa and x.maca = d.maca and d.ngaylam >= x.hieuluc_tu
   and not exists (select 1 from public.chamcong ch where ch.madangky = d.madangky);
alter table public.dangkycalam alter column ca_batdau set not null;
alter table public.dangkycalam alter column ca_ketthuc set not null;
alter table public.dangkycalam alter column ca_heso set not null;

-- Ca mới trong đề xuất đang chờ: tạo sẵn, chưa hoạt động
insert into public.calam (maca, giobatdau, gioketthuc, hesoca, hoat_dong)
select x.maca, x.giobatdau, x.gioketthuc, x.hesoca, false
from public.calam_dexuat x
where not x.da_ap_dung and not x.xoa
  and not exists (select 1 from public.calam c where c.maca = x.maca);

-- V3: phụ cấp theo tuần. Mức hiện tại áp dụng cho mọi tuần trước đây
create table if not exists public.phucap_theo_tuan (
  manhansu integer not null references public.nhansu(manhansu) on delete cascade,
  tu_tuan date not null check (extract(isodow from tu_tuan) = 1),
  phucap numeric(10,0) not null check (phucap >= 0),
  primary key (manhansu, tu_tuan)
);
alter table public.phucap_theo_tuan enable row level security;
revoke all on public.phucap_theo_tuan from anon, authenticated;
insert into public.phucap_theo_tuan (manhansu, tu_tuan, phucap)
select manhansu, date '2000-01-03', phucap from public.nhansu
on conflict do nothing;
-- Tuần chưa trả mà phụ cấp đang bằng mức mặc định: coi như quản lý chưa sửa tay
alter table public.luongtuan alter column phucap drop not null;
alter table public.luongtuan alter column phucap drop default;
update public.luongtuan l set phucap = null
  from public.nhansu n
 where n.manhansu = l.manhansu and l.trangthai = 'chua_tra' and l.phucap = n.phucap;

-- V2: ca đã chấm với lương giờ 0 (tuần chưa trả) lấy mức lương hiện tại một lần
update public.chamcong c set luonggio_luc_lam = n.luongtheogio
  from public.dangkycalam d, public.nhansu n
 where d.madangky = c.madangky and n.manhansu = d.manhansu
   and coalesce(c.luonggio_luc_lam, 0) = 0 and n.luongtheogio > 0
   and not exists (select 1 from public.luongtuan l where l.manhansu = d.manhansu and l.trangthai = 'da_tra'
                     and l.tuan_tu_ngay = date_trunc('week', d.ngaylam::timestamp)::date);
update public.chamcong c set hesoca_luc_lam = d.ca_heso
  from public.dangkycalam d where d.madangky = c.madangky and c.hesoca_luc_lam is null;

-- ---------- HÀM ----------
-- Hai hàm đổi tham số: bỏ bản cũ để app không gọi nhầm
drop function if exists public.ql_lich_tuan_sau(text, text);
drop function if exists public.ql_chot_lich(text, text);

CREATE OR REPLACE FUNCTION public._ds_ca_ngay(p_ngay date)
 RETURNS TABLE(maca character varying, giobatdau time without time zone, gioketthuc time without time zone, hesoca numeric, so_nguoi_toi_thieu integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  -- De xuat dang cho da den ngay hieu luc thi dung gio moi, con lai dung bang calam
  select x.maca, x.giobatdau, x.gioketthuc, x.hesoca, coalesce(c.so_nguoi_toi_thieu, 1)
  from public.calam_dexuat x left join public.calam c on c.maca = x.maca
  where not x.da_ap_dung and x.hieuluc_tu <= p_ngay and not x.xoa
  union all
  select c.maca, c.giobatdau, c.gioketthuc, c.hesoca, c.so_nguoi_toi_thieu
  from public.calam c
  where c.hoat_dong
    and not exists (select 1 from public.calam_dexuat x
                    where not x.da_ap_dung and x.hieuluc_tu <= p_ngay and x.maca = c.maca);
$function$;

CREATE OR REPLACE FUNCTION public._ca_theo_ngay(p_maca text, p_ngay date)
 RETURNS TABLE(giobatdau time without time zone, gioketthuc time without time zone, hesoca numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select k.giobatdau, k.gioketthuc, k.hesoca from public._ds_ca_ngay(p_ngay) k where k.maca = p_maca;
$function$;

CREATE OR REPLACE FUNCTION public._ca_cua_tuan(p_t0 date)
 RETURNS TABLE(maca character varying, giobatdau time without time zone, gioketthuc time without time zone, hesoca numeric, so_nguoi_toi_thieu integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select * from public._ds_ca_ngay(p_t0)
  union all
  -- Ca da ngung dung nhung tuan nay van con nguoi lam
  select distinct on (d.maca) d.maca, d.ca_batdau, d.ca_ketthuc, d.ca_heso, coalesce(c.so_nguoi_toi_thieu, 1)
  from public.dangkycalam d left join public.calam c on c.maca = d.maca
  where d.ngaylam between p_t0 and p_t0 + 6 and d.trangthai <> 'da_huy'
    and d.maca not in (select k.maca from public._ds_ca_ngay(p_t0) k)
  order by 1, 2;
$function$;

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

CREATE OR REPLACE FUNCTION public._kiem_tra_gio_toi_da(p_nhansu integer, p_ngay date)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  t0 date := date_trunc('week', p_ngay::timestamp)::date;
  v_max_ngay numeric; v_max_tuan numeric; g_ngay numeric; g_tuan numeric; v_ten text;
begin
  select coalesce((select nullif(giatri, '')::numeric from public.cauhinh where khoa = 'xeplich_gio_toi_da_ngay'), 10),
         coalesce((select q.gio_toi_da_tuan from public.quydinh_xeplich q where q.manhansu = p_nhansu),
                  (select nullif(giatri, '')::numeric from public.cauhinh where khoa = 'xeplich_gio_toi_da_tuan'), 48)
    into v_max_ngay, v_max_tuan;

  select coalesce(sum(extract(epoch from (ca_ketthuc - ca_batdau)) / 3600.0) filter (where ngaylam = p_ngay), 0),
         coalesce(sum(extract(epoch from (ca_ketthuc - ca_batdau)) / 3600.0), 0)
    into g_ngay, g_tuan
  from public.dangkycalam
  where manhansu = p_nhansu and ngaylam between t0 and t0 + 6 and trangthai <> 'da_huy';

  select tennhansu into v_ten from public.nhansu where manhansu = p_nhansu;
  if g_ngay > v_max_ngay then
    raise exception '% se lam % gio ngay %, vuot muc toi da % gio moi ngay',
      v_ten, round(g_ngay, 1), to_char(p_ngay, 'DD/MM'), v_max_ngay;
  end if;
  if g_tuan > v_max_tuan then
    raise exception '% se lam % gio trong tuan, vuot muc toi da % gio moi tuan',
      v_ten, round(g_tuan, 1), v_max_tuan;
  end if;
end;
$function$;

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

CREATE OR REPLACE FUNCTION public._gio_du_kien_tuan(p_nhansu integer, p_t0 date)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select coalesce(sum(extract(epoch from (d.ca_ketthuc - d.ca_batdau)) / 3600.0), 0)
  from public.dangkycalam d
  where d.manhansu = p_nhansu and d.trangthai <> 'da_huy'
    and d.ngaylam between p_t0 and p_t0 + 6;
$function$;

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

CREATE OR REPLACE FUNCTION public.nv_ca_hom_nay(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; v_hom_nay date; v_bay_gio timestamp := now() at time zone 'Asia/Ho_Chi_Minh';
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  v_hom_nay := (now() at time zone 'Asia/Ho_Chi_Minh')::date;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'madangky', d.madangky,
             'maca', d.maca,
             'ngaylam', d.ngaylam,
             'giobatdau', d.ca_batdau,
             'gioketthuc', d.ca_ketthuc,
             'machamcong', ch.machamcong,
             'giovao', ch.giovao,
             'giora', ch.giora,
             'sogiolam', ch.sogiolam,
             'trangthai', ch.trangthai)
           order by d.ngaylam, d.ca_batdau)
    from public.dangkycalam d
    left join public.chamcong ch on ch.madangky = d.madangky
    where d.manhansu = u.manhansu
      and d.trangthai = 'da_chot'
      and (d.ngaylam = v_hom_nay
           -- Ca toi hom qua da vao ma chua ra, con trong han 4 gio sau khi het ca
           or (d.ngaylam = v_hom_nay - 1 and ch.giovao is not null and ch.giora is null
               and v_bay_gio <= d.ngaylam + d.ca_ketthuc + interval '4 hours'))
  ), '[]'::jsonb);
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

  if u.luongtheogio <= 0 then
    raise exception 'Ban chua co luong gio, hay bao quan ly truoc khi cham cong';
  end if;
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

  c.giobatdau := d.ca_batdau; c.gioketthuc := d.ca_ketthuc;  -- gio ca luc xep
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

  if exists (select 1 from public.luongtuan
             where manhansu = d.manhansu and trangthai = 'da_tra'
               and tuan_tu_ngay = date_trunc('week', d.ngaylam::timestamp)::date) then
    raise exception 'Tuan nay da tra luong, hay nho quan ly kiem tra lai';
  end if;

  c.giobatdau := d.ca_batdau; c.gioketthuc := d.ca_ketthuc;  -- gio ca luc xep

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
  -- Ca chua chot nhung da qua (quan ly quen chot) van sua cong duoc, sua xong thi coi nhu da chot
  if not found or d.trangthai = 'da_huy'
     or (d.trangthai = 'da_dang_ky' and d.ngaylam + d.ca_batdau > v_bay_gio) then
    raise exception 'Khong tim thay ca nay, hoac ca chua chot va chua bat dau';
  end if;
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

  c.giobatdau := d.ca_batdau; c.gioketthuc := d.ca_ketthuc;  -- gio ca luc xep
  select * into cu from public.chamcong where madangky = d.madangky for update;
  if cu.machamcong is null and (select luongtheogio from public.nhansu where manhansu = d.manhansu) <= 0 then
    raise exception 'Nhan vien nay chua co luong gio, hay dat luong truoc khi sua cong';
  end if;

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

  update public.dangkycalam set trangthai = 'da_chot' where madangky = d.madangky and trangthai = 'da_dang_ky';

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

CREATE OR REPLACE FUNCTION public.ql_cham_cong_ngay(p_sdt text, p_password text, p_ngay date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; v_ngay date; v_hom_nay date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then
    raise exception 'Chi quan ly hoac admin moi duoc xem';
  end if;

  v_hom_nay := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_ngay := coalesce(p_ngay, v_hom_nay);

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'madangky', d.madangky,
             'manhansu', n.manhansu,
             'ten', n.tennhansu,
             'maca', d.maca,
             'giobatdau', d.ca_batdau,
             'gioketthuc', d.ca_ketthuc,
             'giovao', ch.giovao,
             'giora', ch.giora,
             'sogiolam', ch.sogiolam,
             'chua_chot', d.trangthai = 'da_dang_ky',
             'da_tra', exists (select 1 from public.luongtuan l where l.manhansu = d.manhansu
                and l.tuan_tu_ngay = date_trunc('week', d.ngaylam::timestamp)::date and l.trangthai = 'da_tra'),
             'sua', (select jsonb_build_object('nguoi', m.tennhansu, 'lydo', s.lydo, 'luc', s.sua_luc)
                     from public.chamcong_sua s left join public.nhansu m on m.manhansu = s.manhansu_sua
                     where s.madangky = d.madangky order by s.masua desc limit 1),
             'trangthai', coalesce(ch.trangthai,
               case when v_ngay < v_hom_nay then 'vang' else null end))
           order by d.ca_batdau, n.tennhansu)
    from public.dangkycalam d
    join public.nhansu n on n.manhansu = d.manhansu
    left join public.chamcong ch on ch.madangky = d.madangky
    where d.ngaylam = v_ngay
      and (d.trangthai = 'da_chot'
           -- ca quen chot da qua: hien de quan ly sua cong
           or (d.trangthai = 'da_dang_ky' and d.ngaylam + d.ca_batdau <= (now() at time zone 'Asia/Ho_Chi_Minh')))
  ), '[]'::jsonb);
end;
$function$;

CREATE OR REPLACE FUNCTION public._chot_muc_luong_cham_cong()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  select n.luongtheogio, d.ca_heso into new.luonggio_luc_lam, new.hesoca_luc_lam
  from public.dangkycalam d
  join public.nhansu n on n.manhansu = d.manhansu
  where d.madangky = new.madangky;
  return new;
end;
$function$;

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
              from public._ds_ca_ngay(t0) order by giobatdau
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
          and n.luongtheogio > 0   -- chua co luong gio thi khong xep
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
          and v_gio_ca + coalesce((select sum(extract(epoch from (h.ca_ketthuc - h.ca_batdau)) / 3600.0) from public.dangkycalam h
                                   where h.manhansu = n.manhansu and h.ngaylam = v_ngay
                                     and h.trangthai <> 'da_huy'), 0) <= v_max_ngay
          -- Ca gay / xuyen ca, xet voi cac ca KHAC (khong trung gio, da
          -- loai o tren) cua chinh nguoi nay trong CUNG NGAY.
          and not exists (
            select 1
            from public.dangkycalam d2
            where d2.manhansu = n.manhansu and d2.ngaylam = v_ngay and d2.trangthai <> 'da_huy'
              and (
                   ( (d2.ca_ketthuc = v_ca.giobatdau or v_ca.gioketthuc = d2.ca_batdau)
                     and not coalesce((select cho_phep_xuyen_ca from public.quydinh_xeplich
                                       where manhansu = n.manhansu), true) )
                or ( d2.ca_ketthuc <> v_ca.giobatdau and v_ca.gioketthuc <> d2.ca_batdau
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

CREATE OR REPLACE FUNCTION public.nv_ds_pass_ca(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  bay_gio timestamp := (now() at time zone 'Asia/Ho_Chi_Minh');
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  return jsonb_build_object(
    'gui', coalesce((
      select jsonb_agg(jsonb_build_object(
        'mayeucau', y.mayeucau, 'ngaylam', d.ngaylam, 'maca', d.maca,
        'giobatdau', d.ca_batdau, 'gioketthuc', d.ca_ketthuc,
        'doi_tac', n.tennhansu, 'lydo', y.lydo, 'trangthai', y.trangthai,
        'het_han', (y.trangthai = 'cho_nguoi_nhan' and (d.ngaylam + d.ca_batdau) <= bay_gio),
        'ngaygui', y.ngaygui, 'ngayphanhoi', y.ngayphanhoi)
        order by (y.trangthai = 'cho_nguoi_nhan') desc, y.ngaygui desc)
      from public.yeucaudoica y
      join public.dangkycalam d on d.madangky = y.madangky
      join public.nhansu n on n.manhansu = y.mansthaythe
      where y.mansyeucau = u.manhansu
        and (y.trangthai = 'cho_nguoi_nhan' or y.ngaygui > now() - interval '60 days')), '[]'::jsonb),
    'nhan', coalesce((
      select jsonb_agg(jsonb_build_object(
        'mayeucau', y.mayeucau, 'ngaylam', d.ngaylam, 'maca', d.maca,
        'giobatdau', d.ca_batdau, 'gioketthuc', d.ca_ketthuc,
        'doi_tac', n.tennhansu, 'lydo', y.lydo, 'trangthai', y.trangthai,
        'het_han', (y.trangthai = 'cho_nguoi_nhan' and (d.ngaylam + d.ca_batdau) <= bay_gio),
        'ngaygui', y.ngaygui, 'ngayphanhoi', y.ngayphanhoi)
        order by (y.trangthai = 'cho_nguoi_nhan') desc, y.ngaygui desc)
      from public.yeucaudoica y
      join public.dangkycalam d on d.madangky = y.madangky
      join public.nhansu n on n.manhansu = y.mansyeucau
      where y.mansthaythe = u.manhansu
        and (y.trangthai = 'cho_nguoi_nhan' or y.ngaygui > now() - interval '60 days')), '[]'::jsonb));
end;
$function$;

CREATE OR REPLACE FUNCTION public.ql_ds_pass_ca(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  bay_gio timestamp := (now() at time zone 'Asia/Ho_Chi_Minh');
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then raise exception 'Chi quan ly moi duoc xem'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'mayeucau', y.mayeucau, 'ngaylam', d.ngaylam, 'maca', d.maca,
      'giobatdau', d.ca_batdau, 'gioketthuc', d.ca_ketthuc,
      'nguoi_gui', g.tennhansu, 'nguoi_nhan', r.tennhansu,
      'lydo', y.lydo, 'trangthai', y.trangthai,
      'het_han', (y.trangthai = 'cho_nguoi_nhan' and (d.ngaylam + d.ca_batdau) <= bay_gio),
      'ngaygui', y.ngaygui, 'ngayphanhoi', y.ngayphanhoi)
      order by (y.trangthai = 'cho_nguoi_nhan') desc, y.ngaygui desc)
    from public.yeucaudoica y
    join public.dangkycalam d on d.madangky = y.madangky
    join public.nhansu g on g.manhansu = y.mansyeucau
    join public.nhansu r on r.manhansu = y.mansthaythe
    where y.trangthai = 'cho_nguoi_nhan' or y.ngaygui > now() - interval '60 days'
  ), '[]'::jsonb);
end;
$function$;

CREATE OR REPLACE FUNCTION public.nv_ca_co_the_pass(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  bay_gio timestamp := (now() at time zone 'Asia/Ho_Chi_Minh');
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  return jsonb_build_object(
    'ca', coalesce((
      select jsonb_agg(jsonb_build_object(
        'madangky', d.madangky, 'ngaylam', d.ngaylam, 'maca', d.maca,
        'giobatdau', d.ca_batdau, 'gioketthuc', d.ca_ketthuc,
        'dang_cho', exists (select 1 from public.yeucaudoica y
                            where y.madangky = d.madangky and y.trangthai = 'cho_nguoi_nhan'))
        order by d.ngaylam, d.ca_batdau)
      from public.dangkycalam d
      where d.manhansu = u.manhansu and d.trangthai = 'da_chot'
        and (d.ngaylam + d.ca_batdau) > bay_gio
        and not exists (select 1 from public.chamcong ch where ch.madangky = d.madangky)), '[]'::jsonb));
end;
$function$;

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

  -- [V7] Khong vuot so gio toi da moi ngay, moi tuan
  for d in select distinct x.ngaylam from public.dangkycalam x
           where x.manhansu = u.manhansu and x.ngaylam between t0 and t0 + 6
             and x.trangthai <> 'da_huy' loop
    perform public._kiem_tra_gio_toi_da(u.manhansu, d);
  end loop;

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
  select * into v from public.nhansu where manhansu = p_manhansu;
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

CREATE OR REPLACE FUNCTION public.job_nhac_lich(p_loai text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  tuan text := to_char(t0, 'DD/MM') || ' - ' || to_char(t0 + 6, 'DD/MM');
  n int := 0;
  r record;
  v_loai text; v_tieude text; v_noidung text;
  n_du_kien int; n_chua int;
begin
  -- Tuan sau da duoc chot thi khong nhac nua
  if exists (select 1 from public.chotlich where tuan_tu_ngay = t0) then
    return 0;
  end if;

  if p_loai in ('mo', 'nhac_nv') then
    v_loai := 'nhac_dang_ky_lich';
    v_tieude := case p_loai
      when 'mo' then 'Mở đăng ký lịch tuần ' || tuan
      else 'Bạn chưa đăng ký lịch tuần ' || tuan end;
    v_noidung := case p_loai
      when 'mo' then 'Hãy đăng ký ca làm cho tuần sau. Quản lý sẽ chốt lịch vào tối thứ Năm.'
      else 'Bạn chưa chọn ca nào cho tuần sau. Hãy đăng ký trước tối thứ Năm để quản lý chốt lịch.' end;

    for r in
      select n0.manhansu from public.nhansu n0
      where n0.vaitro = 'nhan_vien' and n0.trangthai = 'hoat_dong'
        -- thu 4: chi nhac nguoi CHUA co ca nao
        and (p_loai = 'mo' or not exists (
              select 1 from public.dangkycalam d
              where d.manhansu = n0.manhansu and d.ngaylam between t0 and t0 + 6
                and d.trangthai <> 'da_huy'))
        -- nguoi nghi phep tron ca tuan sau thi khong can nhac
        and not exists (
              select 1 from public.nghiphep p
              where p.manhansu = n0.manhansu and p.trangthai = 'da_duyet'
                and p.tungay <= t0 and p.denngay >= t0 + 6)
        -- moi (loai, tuan, nguoi nhan, tieu de) chi gui 1 lan
        and not exists (
              select 1 from public.thongbao b
              where b.manhansu_nhan = n0.manhansu and b.loai = v_loai
                and b.tuan_tu_ngay = t0 and b.tieude = v_tieude)
    loop
      insert into public.thongbao (manhansu_nhan, loai, tieude, noidung, tuan_tu_ngay)
      values (r.manhansu, v_loai, v_tieude, v_noidung, t0);
      n := n + 1;
    end loop;

  elsif p_loai = 'nhac_chot' then
    v_loai := 'nhac_chot_lich';
    select count(*) into n_du_kien from public.dangkycalam
    where ngaylam between t0 and t0 + 6 and trangthai = 'da_dang_ky';
    select count(*) into n_chua from public.nhansu n0
    where n0.vaitro = 'nhan_vien' and n0.trangthai = 'hoat_dong'
      and not exists (select 1 from public.dangkycalam d
                      where d.manhansu = n0.manhansu and d.ngaylam between t0 and t0 + 6
                        and d.trangthai <> 'da_huy');
    v_tieude := 'Đến hạn chốt lịch tuần ' || tuan;
    v_noidung := 'Có ' || n_du_kien || ' ca dự kiến chờ chốt, ' || n_chua
                 || ' nhân viên chưa đăng ký. Hãy vào Phân công ca để chốt lịch.';

    for r in
      select q.manhansu from public.nhansu q
      where q.vaitro = 'quan_ly' and q.trangthai = 'hoat_dong'
        and not exists (
              select 1 from public.thongbao b
              where b.manhansu_nhan = q.manhansu and b.loai = v_loai
                and b.tuan_tu_ngay = t0)
    loop
      insert into public.thongbao (manhansu_nhan, loai, tieude, noidung, tuan_tu_ngay)
      values (r.manhansu, v_loai, v_tieude, v_noidung, t0);
      n := n + 1;
    end loop;
  elsif p_loai = 'nhac_chot_gap' then
    -- Toi Chu nhat ma tuan sau chua chot: nhac lan hai
    v_loai := 'nhac_chot_gap';
    if not exists (select 1 from public.dangkycalam where ngaylam between t0 and t0 + 6
                   and trangthai <> 'da_huy') then
      return 0;
    end if;
    for r in
      select q.manhansu from public.nhansu q
      where q.vaitro = 'quan_ly' and q.trangthai = 'hoat_dong'
        and not exists (select 1 from public.thongbao b
                        where b.manhansu_nhan = q.manhansu and b.loai = v_loai and b.tuan_tu_ngay = t0)
    loop
      insert into public.thongbao (manhansu_nhan, loai, tieude, noidung, tuan_tu_ngay)
      values (r.manhansu, v_loai, 'Lịch tuần ' || tuan || ' chưa chốt',
              'Ngày mai đã sang tuần mới. Chưa chốt thì nhân viên không chấm công được. '
              || 'Hãy vào Phân công ca để chốt ngay.', t0);
      n := n + 1;
    end loop;
  else
    raise exception 'Loai nhac khong hop le';
  end if;

  return n;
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
  if exists (select 1 from public.chamcong where madangky = d.madangky) then
    raise exception 'Ban da cham cong ca nay, khong pass duoc nua';
  end if;
  if (d.ngaylam + d.ca_batdau) <= bay_gio then
    raise exception 'Ca nay da bat dau hoac da qua, khong pass duoc nua';
  end if;
  if exists (select 1 from public.yeucaudoica where madangky = d.madangky and trangthai = 'cho_nguoi_nhan') then
    raise exception 'Ca nay dang co yeu cau pass cho nguoi nhan tra loi';
  end if;

  select * into r from public.nhansu where manhansu = p_nguoinhan;
  if not found or r.manhansu = u.manhansu or r.vaitro <> 'nhan_vien' or r.trangthai <> 'hoat_dong' then
    raise exception 'Nguoi nhan khong hop le';
  end if;
  if r.ngay_cuoi_lam < d.ngaylam then
    raise exception '% chi lam viec den het ngay %', r.tennhansu, to_char(r.ngay_cuoi_lam, 'DD/MM/YYYY');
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
  elsif exists (select 1 from public.chamcong where madangky = d.madangky) then
    v_ly := 'Nguoi gui da cham cong ca nay, khong nhan duoc nua';
  elsif (d.ngaylam + d.ca_batdau) <= bay_gio then
    v_ly := 'Ca nay da bat dau, khong nhan duoc nua';
  end if;
  if v_ly is not null then
    update public.yeucaudoica set trangthai = 'da_huy', ngayphanhoi = now()
    where mayeucau = y.mayeucau;
    return jsonb_build_object('ok', false, 'ly_do', v_ly);
  end if;

  if u.vaitro <> 'nhan_vien' then raise exception 'Chi nhan vien moi nhan ca duoc'; end if;
  if u.luongtheogio <= 0 then raise exception 'Ban chua co luong gio, hay bao quan ly truoc khi nhan ca'; end if;
  if public._dang_nghi(u.manhansu, d.ngaylam) then
    raise exception 'Ban dang nghi phep vao ngay nay, khong nhan ca duoc';
  end if;
  if public._trung_ca(u.manhansu, d.ngaylam, d.maca) then
    raise exception 'Ban da co ca trung gio vao ngay nay, khong nhan ca duoc';
  end if;

  -- Chuyen ca sang nguoi nhan (giu nguyen trang thai da_chot)
  update public.dangkycalam set manhansu = u.manhansu where madangky = d.madangky;
  perform public._kiem_tra_gio_toi_da(u.manhansu, d.ngaylam);  -- [V7]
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

CREATE OR REPLACE FUNCTION public.ad_them_nhansu(p_sdt text, p_password text, p_ten text, p_sdt_moi text, p_luongtheogio numeric DEFAULT 0, p_phucap numeric DEFAULT 0)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; new_id int; v_sdt text := trim(coalesce(p_sdt_moi, ''));
  v_matkhau_macdinh constant text := '123456';
  v_luong numeric := coalesce(p_luongtheogio, 0);
  v_phucap numeric := coalesce(p_phucap, 0);
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc them tai khoan'; end if;
  if length(trim(coalesce(p_ten, ''))) < 2 then raise exception 'Chua nhap ho ten'; end if;
  if length(trim(p_ten)) > 100 then raise exception 'Ho ten toi da 100 ky tu'; end if;
  if v_sdt !~ '^[0-9]{10,11}$' then raise exception 'So dien thoai phai gom 10 hoac 11 chu so'; end if;
  if exists (select 1 from public.nhansu where sdt = v_sdt) then
    raise exception 'So dien thoai nay da co tai khoan';
  end if;
  if v_luong <= 0 then raise exception 'Luong theo gio phai lon hon 0'; end if;
  if v_phucap < 0 then raise exception 'Phu cap khong duoc am'; end if;

  insert into public.nhansu
    (tennhansu, sdt, hashpassword, vaitro, luongtheogio, phucap, ngayvaolam, phaidoimk)
  values
    (trim(p_ten), v_sdt, crypt(v_matkhau_macdinh, gen_salt('bf')),
     'nhan_vien', v_luong, v_phucap, (now() at time zone 'Asia/Ho_Chi_Minh')::date, true)
  returning manhansu into new_id;
  insert into public.phucap_theo_tuan (manhansu, tu_tuan, phucap) values (new_id, date '2000-01-03', v_phucap);
  return new_id;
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

CREATE OR REPLACE FUNCTION public.ql_xuly_nghiphep(p_sdt text, p_password text, p_ma bigint, p_duyet boolean, p_ghichu text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; x public.nghiphep; n_ca int := 0; v_tieude text; v_nd text;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then raise exception 'Chi quan ly moi duoc xu ly'; end if;

  select * into x from public.nghiphep where manghiphep = p_ma for update;
  if not found then raise exception 'Khong tim thay don nghi phep'; end if;
  if x.trangthai <> 'cho_duyet' then raise exception 'Don nay da duoc xu ly hoac da huy'; end if;

  if coalesce(p_duyet, false) and x.tungay < homnay then
    raise exception 'Don nghi tu % da qua ngay bat dau nen khong duyet duoc. Hay tu choi; neu can, sua cong cac ca do', to_char(x.tungay, 'DD/MM');
  end if;

  if coalesce(p_duyet, false) then
    -- huy pass ca dang cho cua cac ca se bi huy
    update public.yeucaudoica y
    set trangthai = 'da_huy', ngayphanhoi = now()
    from public.dangkycalam d
    where y.madangky = d.madangky and y.trangthai = 'cho_nguoi_nhan'
      and d.manhansu = x.manhansu and d.ngaylam between x.tungay and x.denngay;

    update public.dangkycalam d set trangthai = 'da_huy'
    where d.manhansu = x.manhansu and d.ngaylam between x.tungay and x.denngay
      and d.trangthai <> 'da_huy'
      and not exists (select 1 from public.chamcong c where c.madangky = d.madangky);
    get diagnostics n_ca = row_count;

    update public.nghiphep
    set trangthai = 'da_duyet', ngayxuly = now(), manhansu_xuly = u.manhansu,
        ghichu_xuly = nullif(left(trim(coalesce(p_ghichu, '')), 300), '')
    where manghiphep = x.manghiphep;
    v_tieude := 'Đơn nghỉ phép được duyệt';
    v_nd := 'Nghỉ phép ' || to_char(x.tungay, 'DD/MM') || ' - ' || to_char(x.denngay, 'DD/MM')
            || ' đã được ' || u.tennhansu || ' duyệt.';
  else
    update public.nghiphep
    set trangthai = 'tu_choi', ngayxuly = now(), manhansu_xuly = u.manhansu,
        ghichu_xuly = nullif(left(trim(coalesce(p_ghichu, '')), 300), '')
    where manghiphep = x.manghiphep;
    v_tieude := 'Đơn nghỉ phép bị từ chối';
    v_nd := 'Nghỉ phép ' || to_char(x.tungay, 'DD/MM') || ' - ' || to_char(x.denngay, 'DD/MM')
            || ' bị ' || u.tennhansu || ' từ chối.';
  end if;

  if nullif(trim(coalesce(p_ghichu, '')), '') is not null then
    v_nd := v_nd || ' Ghi chú: ' || left(trim(p_ghichu), 150);
  end if;
  insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
  values (x.manhansu, u.manhansu, 'duyet_nghi_phep', v_tieude, v_nd);

  return jsonb_build_object('ok', true, 'duyet', coalesce(p_duyet, false), 'so_ca_huy', n_ca);
end;
$function$;

CREATE OR REPLACE FUNCTION public.ad_de_xuat_doi_ca(p_sdt text, p_password text, p_thaydoi jsonb, p_hieuluc_tu date)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  mo time; dong time;
  e jsonb; v_maca text; v_xoa boolean; v_gbd time; v_gkt time; v_heso numeric;
  v_dot int;
  r record; v_first boolean := true; prev_maca text; prev_gkt time;
  v_tieude text; v_noidung text;
  som_nhat date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc sua ca lam'; end if;
  if exists (select 1 from public.calam_dexuat where not da_ap_dung
             and hieuluc_tu <= date_trunc('week', now() at time zone 'Asia/Ho_Chi_Minh')::date + 7) then
    raise exception 'De xuat dang cho ap dung tu tuan sau va lich tuan do da dang ky theo de xuat nay, khong thay hay huy duoc nua';
  end if;

  if p_thaydoi is null or jsonb_typeof(p_thaydoi) <> 'array' or jsonb_array_length(p_thaydoi) = 0 then
    raise exception 'Chua co thay doi nao de luu';
  end if;

  som_nhat := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 14;
  if p_hieuluc_tu is null or extract(isodow from p_hieuluc_tu) <> 1 then
    raise exception 'Ngay hieu luc phai la mot thu Hai (dau tuan)';
  end if;
  if p_hieuluc_tu < som_nhat then
    raise exception 'Ngay hieu luc phai tu thu Hai % tro di (sau ca tuan sau), vi tuan sau nhan su da dang ky lich lam roi, doi tu tuan ke tiep de khong xao tron lich da dang ky', som_nhat;
  end if;

  select giatri::time into mo from public.cauhinh where khoa = 'gio_mo_cua';
  select giatri::time into dong from public.cauhinh where khoa = 'gio_dong_cua';
  if mo is null or dong is null or mo >= dong then
    raise exception 'Chua cau hinh gio mo cua/dong cua hop le, hay dat truoc o muc Cai dat';
  end if;

  -- kiem tra tung dong gui len
  for e in select * from jsonb_array_elements(p_thaydoi) loop
    v_maca := lower(trim(coalesce(e->>'maca', '')));
    v_xoa := coalesce((e->>'xoa')::boolean, false);
    if v_maca !~ '^[a-z][a-z0-9_]{1,19}$' then
      raise exception 'Ma ca "%" khong hop le (chu thuong/so/gach duoi, bat dau bang chu)', v_maca;
    end if;
    if not v_xoa then
      if e->>'giobatdau' is null or e->>'gioketthuc' is null or e->>'hesoca' is null then
        raise exception 'Thieu gio hoac he so cho ca "%"', v_maca;
      end if;
      v_gbd := (e->>'giobatdau')::time;
      v_gkt := (e->>'gioketthuc')::time;
      v_heso := (e->>'hesoca')::numeric;
      if v_gbd >= v_gkt then
        raise exception 'Ca "%": gio bat dau phai truoc gio ket thuc (chua ho tro ca qua dem)', v_maca;
      end if;
      if v_heso <= 0 then
        raise exception 'Ca "%": he so phai lon hon 0', v_maca;
      end if;
    end if;
  end loop;

  -- [V11] Moi ma ca chi xuat hien mot lan
  if (select count(*) from jsonb_array_elements(p_thaydoi))
     <> (select count(distinct lower(trim(x->>'maca'))) from jsonb_array_elements(p_thaydoi) x) then
    raise exception 'Co hai dong trung ma ca, hay doi ma cho ca moi';
  end if;

  -- bo ca SAU KHI AP DUNG thay doi nay (ca con hoat dong, tru nhung ma ca bi
  -- de cap trong bo thay doi, cong them cac dong moi/da sua khong bi xoa)
  create temporary table tmp_calam_moi on commit drop as
  select maca, giobatdau, gioketthuc from public.calam
  where hoat_dong
    and maca not in (select lower(trim(x->>'maca')) from jsonb_array_elements(p_thaydoi) x)
  union all
  select lower(trim(x->>'maca')), (x->>'giobatdau')::time, (x->>'gioketthuc')::time
  from jsonb_array_elements(p_thaydoi) x
  where not coalesce((x->>'xoa')::boolean, false);

  if not exists (select 1 from tmp_calam_moi) then
    raise exception 'Phai con lai it nhat 1 ca lam sau khi luu';
  end if;
  if exists (select 1 from tmp_calam_moi group by giobatdau having count(*) > 1) then
    raise exception 'Co 2 ca cung bat dau mot gio, khong xac dinh duoc thu tu ban giao';
  end if;

  for r in select * from tmp_calam_moi order by giobatdau loop
    if v_first then
      if r.giobatdau <> mo then
        raise exception 'Ca dau tien ("%", bat dau %) phai bat dau dung gio mo cua (%) - khong duoc de trong dau ngay', r.maca, r.giobatdau, mo;
      end if;
      v_first := false;
    else
      if r.giobatdau > prev_gkt then
        raise exception 'Co khoang trong giua ca "%" (ket thuc %) va ca "%" (bat dau %) - moi gio mo cua phai co ca lam', prev_maca, prev_gkt, r.maca, r.giobatdau;
      end if;
      if prev_gkt - r.giobatdau > interval '30 minutes' then
        raise exception 'Ca "%" va ca "%" de len nhau qua 30 phut - chi cho phep de toi da 30 phut de ban giao ca', prev_maca, r.maca;
      end if;
    end if;
    prev_maca := r.maca; prev_gkt := r.gioketthuc;
  end loop;
  if prev_gkt <> dong then
    raise exception 'Ca cuoi cung ("%", ket thuc %) phai ket thuc dung gio dong cua (%) - khong duoc de trong cuoi ngay', prev_maca, prev_gkt, dong;
  end if;

  -- hop le het: thay the bo de xuat dang cho (neu co) bang bo moi nay
  delete from public.calam_dexuat where not da_ap_dung;
  select coalesce(max(dot), 0) + 1 into v_dot from public.calam_dexuat;

  insert into public.calam_dexuat (dot, maca, xoa, giobatdau, gioketthuc, hesoca, hieuluc_tu, manhansu_tao)
  select v_dot, lower(trim(x->>'maca')), coalesce((x->>'xoa')::boolean, false),
         (x->>'giobatdau')::time, (x->>'gioketthuc')::time, (x->>'hesoca')::numeric,
         p_hieuluc_tu, u.manhansu
  from jsonb_array_elements(p_thaydoi) x;

  -- Ca moi chua co trong bang calam: tao san (chua hoat dong) de nhan vien dang ky duoc
  -- cho tuan bat dau ap dung
  insert into public.calam (maca, giobatdau, gioketthuc, hesoca, hoat_dong)
  select x.maca, x.giobatdau, x.gioketthuc, x.hesoca, false
  from public.calam_dexuat x
  where not x.da_ap_dung and not x.xoa
    and not exists (select 1 from public.calam c where c.maca = x.maca);
  -- Bo ca tam tao cho de xuat (chua ap dung, chua ai dang ky) khong con trong de xuat dang cho
  delete from public.calam c
  where not c.hoat_dong
    and not exists (select 1 from public.dangkycalam d where d.maca = c.maca)
    and not exists (select 1 from public.calam_dexuat x where x.maca = c.maca and (x.da_ap_dung or not x.xoa));

  -- bao truoc cho moi nhan vien + quan ly dang hoat dong
  v_tieude := 'Thay đổi ca làm từ thứ Hai ' || to_char(p_hieuluc_tu, 'DD/MM/YYYY');
  v_noidung := 'Quán sẽ đổi giờ/ca làm kể từ thứ Hai ' || to_char(p_hieuluc_tu, 'DD/MM/YYYY') ||
               ': ' || (
                 select string_agg(public._ten_ca(lower(trim(x->>'maca'))) || case
                          when coalesce((x->>'xoa')::boolean, false) then ' ngừng dùng'
                          else ' ' || to_char((x->>'giobatdau')::time, 'HH24:MI') || ' - '
                               || to_char((x->>'gioketthuc')::time, 'HH24:MI') end, '; '
                          order by (x->>'giobatdau')::time nulls last)
                 from jsonb_array_elements(p_thaydoi) x)
               || '. Nhắn quản lý/admin nếu có thắc mắc.';
  insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
  select n.manhansu, u.manhansu, 'ca_lam_thay_doi', v_tieude, v_noidung
  from public.nhansu n
  where n.vaitro in ('nhan_vien', 'quan_ly') and n.trangthai = 'hoat_dong';
end;
$function$;

CREATE OR REPLACE FUNCTION public.ad_huy_dexuat_ca(p_sdt text, p_password text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; n int;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc huy de xuat ca lam'; end if;
  if exists (select 1 from public.calam_dexuat where not da_ap_dung
             and hieuluc_tu <= date_trunc('week', now() at time zone 'Asia/Ho_Chi_Minh')::date + 7) then
    raise exception 'De xuat dang cho ap dung tu tuan sau va lich tuan do da dang ky theo de xuat nay, khong thay hay huy duoc nua';
  end if;

  delete from public.calam_dexuat where not da_ap_dung;
  get diagnostics n = row_count;
  if n = 0 then raise exception 'Khong co de xuat nao dang cho de huy'; end if;
  -- Bo ca tam tao cho de xuat (chua ap dung, chua ai dang ky) khong con trong de xuat dang cho
  delete from public.calam c
  where not c.hoat_dong
    and not exists (select 1 from public.dangkycalam d where d.maca = c.maca)
    and not exists (select 1 from public.calam_dexuat x where x.maca = c.maca and (x.da_ap_dung or not x.xoa));
end;
$function$;

drop trigger if exists trg_gan_gio_ca on public.dangkycalam;
CREATE TRIGGER trg_gan_gio_ca BEFORE INSERT ON public.dangkycalam FOR EACH ROW EXECUTE FUNCTION _gan_gio_ca();

-- ---------- PHÂN QUYỀN ----------
revoke all on function public._ds_ca_ngay(date) from public, anon, authenticated;
revoke all on function public._ca_theo_ngay(text,date) from public, anon, authenticated;
revoke all on function public._ca_cua_tuan(date) from public, anon, authenticated;
revoke all on function public._gan_gio_ca() from public, anon, authenticated;
revoke all on function public._kiem_tra_gio_toi_da(integer,date) from public, anon, authenticated;
revoke all on function public._phucap_mac_dinh(integer,date) from public, anon, authenticated;
revoke all on function public.ql_chot_lich(text,text,integer) from public, anon, authenticated;
grant execute on function public.ql_chot_lich(text,text,integer) to anon, authenticated;
revoke all on function public.ql_lich_tuan_sau(text,text,integer) from public, anon, authenticated;
grant execute on function public.ql_lich_tuan_sau(text,text,integer) to anon, authenticated;

commit;

-- ---------- TÁC VỤ HẸN GIỜ (ngoài giao dịch) ----------
-- Chủ nhật 20:00 giờ Việt Nam: nhắc lần hai nếu tuần sau chưa chốt
select cron.schedule('nhac_chot_gap_cn', '0 13 * * 0', 'select public.job_nhac_lich(''nhac_chot_gap'')');

notify pgrst, 'reload schema';
