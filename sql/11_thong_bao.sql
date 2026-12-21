-- ====================================================================
-- 11_thong_bao.sql
-- Thông báo trong app và nhắc lịch
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Danh sách thông báo của mình
CREATE OR REPLACE FUNCTION public.tb_ds(p_sdt text, p_password text, p_gioihan integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'mathongbao', t.mathongbao, 'tieude', t.tieude, 'noidung', t.noidung,
             'loai', t.loai, 'ngaytao', t.ngaytao, 'dadoc', t.dadoc,
             'nguoigui', g.tennhansu, 'vaitro_gui', g.vaitro)
           order by t.ngaytao desc, t.mathongbao desc)
    from (
      select * from public.thongbao
      where manhansu_nhan = u.manhansu
      order by ngaytao desc, mathongbao desc
      limit greatest(1, least(coalesce(p_gioihan, 50), 100))
    ) t
    left join public.nhansu g on g.manhansu = t.manhansu_gui
  ), '[]'::jsonb);
end;
$function$;

-- Số thông báo chưa đọc
CREATE OR REPLACE FUNCTION public.tb_dem_chua_doc(p_sdt text, p_password text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; v_n int;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  select count(*) into v_n from public.thongbao
  where manhansu_nhan = u.manhansu and dadoc = false;
  return v_n;
end;
$function$;

-- Đánh dấu đã đọc
CREATE OR REPLACE FUNCTION public.tb_danh_dau_doc(p_sdt text, p_password text, p_ma bigint DEFAULT NULL::bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  update public.thongbao set dadoc = true
  where manhansu_nhan = u.manhansu and dadoc = false
    and (p_ma is null or mathongbao = p_ma);
end;
$function$;

-- Danh sách người có thể nhận
CREATE OR REPLACE FUNCTION public.tb_ds_nguoi_nhan(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then
    raise exception 'Chi quan ly hoac admin moi duoc gui thong bao';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'manhansu', n.manhansu, 'tennhansu', n.tennhansu,
             'vaitro', n.vaitro, 'sdt', n.sdt)
           order by (n.vaitro = 'admin') desc, (n.vaitro = 'quan_ly') desc, n.tennhansu)
    from public.nhansu n
    where n.manhansu <> u.manhansu and n.trangthai = 'hoat_dong'
  ), '[]'::jsonb);
end;
$function$;

-- Quản lý, admin gửi thông báo
CREATE OR REPLACE FUNCTION public.tb_gui(p_sdt text, p_password text, p_tieude text, p_noidung text, p_nguoinhan integer[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; v_n int;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then
    raise exception 'Chi quan ly hoac admin moi duoc gui thong bao';
  end if;
  if length(trim(coalesce(p_tieude, ''))) < 2 then
    raise exception 'Tieu de phai tu 2 ky tu';
  end if;
  if length(trim(p_tieude)) > 150 then
    raise exception 'Tieu de toi da 150 ky tu';
  end if;
  if length(coalesce(p_noidung, '')) > 1000 then
    raise exception 'Noi dung toi da 1000 ky tu';
  end if;
  if p_nguoinhan is null or coalesce(array_length(p_nguoinhan, 1), 0) = 0 then
    raise exception 'Chua chon nguoi nhan';
  end if;
  if array_length(p_nguoinhan, 1) > 500 then
    raise exception 'Toi da 500 nguoi nhan moi lan gui';
  end if;

  insert into public.thongbao
    (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
  select x.manhansu, u.manhansu, 'thong_bao',
         trim(p_tieude), nullif(trim(coalesce(p_noidung, '')), '')
  from public.nhansu x
  where x.manhansu = any(p_nguoinhan) and x.manhansu <> u.manhansu;
  get diagnostics v_n = row_count;

  if v_n = 0 then raise exception 'Khong co nguoi nhan hop le'; end if;
  return jsonb_build_object('so_nguoi', v_n);
end;
$function$;

-- Tác vụ: nhắc đăng ký và chốt lịch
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
