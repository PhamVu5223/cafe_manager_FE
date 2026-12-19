-- ====================================================================
-- 15_ca_trung_gio_va_pass_ca.sql
-- NÂNG CẤP database ĐANG DÙNG. Chạy sau file 14, cả file một lần.
--   1. Nhân viên không tự đăng ký được hai ca trùng giờ
--   2. Không pass ca cho người sẽ nghỉ việc trước ngày làm ca đó
--   3. Thông báo đổi ca ghi rõ giờ mới của từng ca
--   4. Thêm khóa ngoại còn thiếu, bỏ chỉ mục thừa, sửa một chú thích
-- Không xóa dữ liệu. Lỗi giữa chừng thì không có gì thay đổi.
-- Dựng database MỚI thì không cần file này.
-- ====================================================================
begin;
set local search_path = public, extensions;

-- ---------- BẢNG ----------
alter table public.calam_dexuat drop constraint if exists calam_dexuat_manhansu_tao_fkey;
update public.calam_dexuat x set manhansu_tao = null
where manhansu_tao is not null
  and not exists (select 1 from public.nhansu n where n.manhansu = x.manhansu_tao);
alter table public.calam_dexuat add constraint calam_dexuat_manhansu_tao_fkey FOREIGN KEY (manhansu_tao) REFERENCES nhansu(manhansu) ON DELETE SET NULL;
drop index if exists public.idx_chamcong_dk;  -- trùng với uq_chamcong_madangky

-- ---------- TRIGGER: kiểm tra cả khi ca đổi sang người khác (pass ca) ----------
drop trigger if exists trg_chan_dk_sau_ngay_cuoi on public.dangkycalam;
CREATE TRIGGER trg_chan_dk_sau_ngay_cuoi BEFORE INSERT OR UPDATE OF manhansu ON public.dangkycalam FOR EACH ROW EXECUTE FUNCTION _chan_dk_sau_ngay_cuoi();
drop trigger if exists trg_chan_dk_khi_nghi on public.dangkycalam;
CREATE TRIGGER trg_chan_dk_khi_nghi BEFORE INSERT OR UPDATE OF manhansu ON public.dangkycalam FOR EACH ROW EXECUTE FUNCTION _chan_dk_khi_nghi();

-- ---------- HÀM ----------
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

  -- Khong cho mot nguoi dang ky hai ca trung gio trong cung ngay
  select to_char(a.ngaylam, 'DD/MM') into v_trung
  from public.dangkycalam a join public.calam ca on ca.maca = a.maca
  join public.dangkycalam b on b.manhansu = a.manhansu and b.ngaylam = a.ngaylam and b.madangky > a.madangky
  join public.calam cb on cb.maca = b.maca
  where a.manhansu = u.manhansu and a.ngaylam between t0 and t0 + 6
    and a.trangthai <> 'da_huy' and b.trangthai <> 'da_huy'
    and ca.giobatdau < cb.gioketthuc and cb.giobatdau < ca.gioketthuc
  order by a.ngaylam limit 1;
  if v_trung is not null then
    raise exception 'Ngay % co hai ca trung gio, hay bo bot mot ca', v_trung;
  end if;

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
    where n.manhansu <> u.manhansu and n.vaitro = 'nhan_vien' and n.trangthai = 'hoat_dong'
      and (n.ngay_cuoi_lam is null or n.ngay_cuoi_lam >= d.ngaylam)), '[]'::jsonb);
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

commit;

select 'Xong' as ket_qua;
