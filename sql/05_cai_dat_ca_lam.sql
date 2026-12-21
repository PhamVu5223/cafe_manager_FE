-- ====================================================================
-- 05_cai_dat_ca_lam.sql
-- Ca làm, giờ mở cửa và đề xuất đổi ca
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Xem ca, giờ hoạt động và đề xuất đang chờ
CREATE OR REPLACE FUNCTION public.ad_xem_calam(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; mo text; dong text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc xem cai dat ca lam'; end if;

  select giatri into mo from public.cauhinh where khoa = 'gio_mo_cua';
  select giatri into dong from public.cauhinh where khoa = 'gio_dong_cua';

  return jsonb_build_object(
    'gio_mo_cua', mo, 'gio_dong_cua', dong,
    'ca', coalesce((
      select jsonb_agg(jsonb_build_object(
               'maca', c.maca, 'giobatdau', c.giobatdau, 'gioketthuc', c.gioketthuc,
               'hesoca', c.hesoca, 'so_nguoi_toi_thieu', c.so_nguoi_toi_thieu,
               'da_dung', exists(select 1 from public.dangkycalam d where d.maca = c.maca))
             order by c.giobatdau)
      from public.calam c where c.hoat_dong), '[]'::jsonb),
    'dexuat', (
      select jsonb_build_object(
               'hieuluc_tu', x.hieuluc_tu,
               'items', jsonb_agg(jsonb_build_object(
                          'maca', x.maca, 'xoa', x.xoa,
                          'giobatdau', x.giobatdau, 'gioketthuc', x.gioketthuc,
                          'hesoca', x.hesoca) order by x.giobatdau nulls last))
      from public.calam_dexuat x
      where not x.da_ap_dung
      group by x.hieuluc_tu
      limit 1
    )
  );
end;
$function$;

-- Lưu giờ mở cửa, đóng cửa
CREATE OR REPLACE FUNCTION public.ad_luu_gio_hoatdong(p_sdt text, p_password text, p_mo time without time zone, p_dong time without time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc sua gio hoat dong'; end if;
  if p_mo is null or p_dong is null or p_mo >= p_dong then
    raise exception 'Gio mo cua phai truoc gio dong cua';
  end if;
  if exists (select 1 from public.calam_dexuat where not da_ap_dung) then
    raise exception 'Dang co mot bo thay doi ca lam cho ap dung, hay huy hoac doi den khi ap dung xong roi moi doi gio hoat dong';
  end if;

  update public.cauhinh set giatri = p_mo::text where khoa = 'gio_mo_cua';
  update public.cauhinh set giatri = p_dong::text where khoa = 'gio_dong_cua';
end;
$function$;

-- Đặt số người tối thiểu mỗi ca
CREATE OR REPLACE FUNCTION public.ad_dat_so_nguoi_ca(p_sdt text, p_password text, p_maca text, p_so_nguoi_toi_thieu integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc sua ca lam'; end if;
  if p_so_nguoi_toi_thieu is null or p_so_nguoi_toi_thieu <= 0 then
    raise exception 'So nguoi toi thieu phai lon hon 0';
  end if;
  if not exists (select 1 from public.calam where maca = p_maca) then
    raise exception 'Ca khong ton tai';
  end if;

  update public.calam set so_nguoi_toi_thieu = p_so_nguoi_toi_thieu
  where maca = p_maca;
end;
$function$;

-- Đề xuất đổi ca từ một thứ Hai, sớm nhất sau tuần sau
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

-- Hủy đề xuất chưa áp dụng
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

-- Tác vụ: áp dụng đề xuất khi đến ngày
CREATE OR REPLACE FUNCTION public._job_ap_dung_thaydoi_calam()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date; r record;
begin
  for r in
    select * from public.calam_dexuat where not da_ap_dung and hieuluc_tu <= homnay
  loop
    if r.xoa then
      update public.calam set hoat_dong = false where maca = r.maca;
    else
      insert into public.calam (maca, giobatdau, gioketthuc, hesoca, hoat_dong)
      values (r.maca, r.giobatdau, r.gioketthuc, r.hesoca, true)
      on conflict (maca) do update
        set giobatdau = excluded.giobatdau, gioketthuc = excluded.gioketthuc,
            hesoca = excluded.hesoca, hoat_dong = true;
    end if;
    update public.calam_dexuat set da_ap_dung = true where mathaydoi = r.mathaydoi;
  end loop;
end;
$function$;

-- Đổi mã ca thành tên hiển thị
CREATE OR REPLACE FUNCTION public._ten_ca(p_maca text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'extensions'
AS $function$
  select case p_maca
    when 'ca_sang'  then 'Ca sáng'
    when 'ca_trua'  then 'Ca trưa'
    when 'ca_chieu' then 'Ca chiều'
    when 'ca_toi'   then 'Ca tối'
    else initcap(replace(p_maca, '_', ' ')) end;
$function$;

-- Số giờ của một ca
CREATE OR REPLACE FUNCTION public._gio_ca(p_maca text)
 RETURNS numeric
 LANGUAGE sql
 STABLE
 SET search_path TO 'public', 'extensions'
AS $function$
  select extract(epoch from (c.gioketthuc - c.giobatdau)) / 3600.0
  from public.calam c where c.maca = p_maca;
$function$;

-- Ca làm ban đầu
insert into public.calam select * from jsonb_populate_recordset(null::public.calam, '[{"maca": "ca_chieu", "hesoca": 1.00, "giobatdau": "14:00:00", "hoat_dong": true, "gioketthuc": "18:00:00", "so_nguoi_toi_thieu": 1}, {"maca": "ca_sang", "hesoca": 1.00, "giobatdau": "06:30:00", "hoat_dong": true, "gioketthuc": "11:00:00", "so_nguoi_toi_thieu": 1}, {"maca": "ca_toi", "hesoca": 1.00, "giobatdau": "18:00:00", "hoat_dong": true, "gioketthuc": "22:30:00", "so_nguoi_toi_thieu": 1}, {"maca": "ca_trua", "hesoca": 1.00, "giobatdau": "11:00:00", "hoat_dong": true, "gioketthuc": "14:00:00", "so_nguoi_toi_thieu": 1}]');

-- Giờ hoạt động
insert into public.cauhinh (khoa, giatri) values ('gio_dong_cua', '22:30:00');
insert into public.cauhinh (khoa, giatri) values ('gio_mo_cua', '06:30:00');

-- Danh sách ca áp dụng cho một ngày, tính cả đề xuất đổi ca đã đến hạn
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

-- Giờ của một ca vào một ngày
CREATE OR REPLACE FUNCTION public._ca_theo_ngay(p_maca text, p_ngay date)
 RETURNS TABLE(giobatdau time without time zone, gioketthuc time without time zone, hesoca numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select k.giobatdau, k.gioketthuc, k.hesoca from public._ds_ca_ngay(p_ngay) k where k.maca = p_maca;
$function$;

-- Các ca hiện trên bảng lịch của một tuần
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
