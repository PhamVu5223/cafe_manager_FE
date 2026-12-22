-- ====================================================================
-- 08_nghi_phep_va_pass_ca.sql
-- Nghỉ phép và pass ca
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Đơn nghỉ phép của mình
CREATE OR REPLACE FUNCTION public.nv_ds_nghiphep(p_sdt text, p_password text)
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
    'tuan_sau_tu', t0, 'tuan_sau_den', t0 + 6,
    'ds', coalesce((
      select jsonb_agg(jsonb_build_object(
        'manghiphep', x.manghiphep, 'tungay', x.tungay, 'denngay', x.denngay,
        'songay', x.denngay - x.tungay + 1, 'lydo', x.lydo,
        'trangthai', x.trangthai, 'ngaygui', x.ngaygui, 'ngayxuly', x.ngayxuly,
        'ghichu_xuly', x.ghichu_xuly)
        order by x.tungay desc, x.manghiphep desc)
      from public.nghiphep x where x.manhansu = u.manhansu), '[]'::jsonb));
end;
$function$;

-- Xin nghỉ từ 3 đến 30 ngày, không rơi vào tuần sau
CREATE OR REPLACE FUNCTION public.nv_xin_nghiphep(p_sdt text, p_password text, p_tungay date, p_denngay date, p_lydo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  v_id bigint; n_ngay int; q record; v_tieude text; v_tuan_chot date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'nhan_vien' then raise exception 'Chi nhan vien moi xin nghi phep'; end if;
  if p_tungay is null or p_denngay is null then raise exception 'Chua chon ngay nghi'; end if;
  if p_denngay < p_tungay then raise exception 'Ngay ket thuc phai sau ngay bat dau'; end if;
  if p_tungay < homnay then raise exception 'Khong xin nghi phep cho ngay da qua'; end if;

  n_ngay := p_denngay - p_tungay + 1;
  if n_ngay < 3 then raise exception 'Nghi phep phai tu 3 ngay lien tiep tro len'; end if;
  if n_ngay > 30 then raise exception 'Moi don nghi phep toi da 30 ngay'; end if;

    -- Chi xin nghi cho nhung tuan quan ly CHUA chot lich
    select c.tuan_tu_ngay into v_tuan_chot
    from public.chotlich c
    where c.tuan_tu_ngay between date_trunc('week', p_tungay)::date
                             and date_trunc('week', p_denngay)::date
    order by c.tuan_tu_ngay limit 1;
    if v_tuan_chot is not null then
      raise exception 'Lich tuan % - % da chot, khong xin nghi duoc. Hay dung Pass ca hoac bao quan ly',
        to_char(v_tuan_chot, 'DD/MM'), to_char(v_tuan_chot + 6, 'DD/MM');
    end if;

  if length(trim(coalesce(p_lydo, ''))) < 5 then
    raise exception 'Ly do qua ngan (it nhat 5 ky tu)';
  end if;

  if exists (select 1 from public.nghiphep
             where manhansu = u.manhansu and trangthai in ('cho_duyet', 'da_duyet')
               and tungay <= p_denngay and denngay >= p_tungay) then
    raise exception 'Ban da co don nghi phep trung thoi gian nay';
  end if;
  if (select count(*) from public.nghiphep
      where manhansu = u.manhansu and trangthai = 'cho_duyet') >= 3 then
    raise exception 'Ban dang co 3 don cho duyet, vui long doi quan ly xu ly';
  end if;

  insert into public.nghiphep (manhansu, tungay, denngay, lydo)
  values (u.manhansu, p_tungay, p_denngay, left(trim(p_lydo), 300))
  returning manghiphep into v_id;

  v_tieude := 'Xin nghỉ phép ' || to_char(p_tungay, 'DD/MM') || ' - ' || to_char(p_denngay, 'DD/MM');
  for q in select manhansu from public.nhansu where vaitro = 'quan_ly' loop
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
    values (q.manhansu, u.manhansu, 'xin_nghi_phep', v_tieude,
            u.tennhansu || ' xin nghỉ ' || n_ngay || ' ngày. Lý do: ' || left(trim(p_lydo), 150));
  end loop;

  return jsonb_build_object('ok', true, 'manghiphep', v_id, 'songay', n_ngay);
end;
$function$;

-- Hủy đơn đang chờ
CREATE OR REPLACE FUNCTION public.nv_huy_nghiphep(p_sdt text, p_password text, p_ma bigint)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; x public.nghiphep;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  select * into x from public.nghiphep where manghiphep = p_ma for update;
  if not found or x.manhansu <> u.manhansu then raise exception 'Khong tim thay don nghi phep'; end if;
  if x.trangthai <> 'cho_duyet' then raise exception 'Chi huy duoc don dang cho duyet'; end if;
  update public.nghiphep set trangthai = 'da_huy', ngayxuly = now() where manghiphep = x.manghiphep;
end;
$function$;

-- Danh sách đơn nghỉ phép
CREATE OR REPLACE FUNCTION public.ql_ds_nghiphep(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then raise exception 'Chi quan ly moi duoc xem'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'manghiphep', x.manghiphep, 'manhansu', n.manhansu, 'ten', n.tennhansu,
      'tungay', x.tungay, 'denngay', x.denngay, 'songay', x.denngay - x.tungay + 1,
      'lydo', x.lydo, 'trangthai', x.trangthai, 'ngaygui', x.ngaygui,
      'ngayxuly', x.ngayxuly, 'nguoi_xuly', m.tennhansu, 'ghichu_xuly', x.ghichu_xuly)
      order by (x.trangthai = 'cho_duyet') desc, x.ngaygui desc)
    from public.nghiphep x
    join public.nhansu n on n.manhansu = x.manhansu
    left join public.nhansu m on m.manhansu = x.manhansu_xuly
    where x.trangthai = 'cho_duyet' or x.ngaygui > now() - interval '60 days'
  ), '[]'::jsonb);
end;
$function$;

-- Duyệt hoặc từ chối, duyệt thì hủy ca trong những ngày nghỉ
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

-- Các ca đã chốt còn pass được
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

-- Những người có thể nhận ca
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

-- Gửi yêu cầu pass ca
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

-- Yêu cầu pass ca đã gửi và đã nhận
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

-- Nhận hoặc từ chối ca được pass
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
  -- [18] Khoa dong nhan su cua nguoi nhan truoc khi kiem tra trung gio
  perform 1 from public.nhansu where manhansu = u.manhansu for update;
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

-- Hủy yêu cầu pass đang chờ
CREATE OR REPLACE FUNCTION public.nv_huy_pass_ca(p_sdt text, p_password text, p_mayeucau integer)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; y public.yeucaudoica;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  select * into y from public.yeucaudoica where mayeucau = p_mayeucau for update;
  if not found or y.mansyeucau <> u.manhansu then raise exception 'Khong tim thay yeu cau'; end if;
  if y.trangthai <> 'cho_nguoi_nhan' then
    raise exception 'Chi huy duoc yeu cau dang cho nguoi nhan tra loi';
  end if;
  update public.yeucaudoica set trangthai = 'da_huy', ngayphanhoi = now()
  where mayeucau = y.mayeucau;
end;
$function$;

-- Quản lý xem các lượt pass ca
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

-- Kiểm tra một người có đang nghỉ phép không
CREATE OR REPLACE FUNCTION public._dang_nghi(p_nhansu integer, p_ngay date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select exists (
    select 1 from public.nghiphep
    where manhansu = p_nhansu and trangthai = 'da_duyet'
      and p_ngay between tungay and denngay);
$function$;

-- Trigger: không cho xếp ca vào ngày nghỉ phép
CREATE OR REPLACE FUNCTION public._chan_dk_khi_nghi()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  if new.trangthai <> 'da_huy' and public._dang_nghi(new.manhansu, new.ngaylam) then
    raise exception 'Ban dang nghi phep vao ngay %, khong dang ky ca duoc',
      to_char(new.ngaylam, 'DD/MM');
  end if;
  return new;
end;
$function$;

-- Gắn trigger
CREATE TRIGGER trg_chan_dk_khi_nghi BEFORE INSERT OR UPDATE OF manhansu ON public.dangkycalam FOR EACH ROW EXECUTE FUNCTION _chan_dk_khi_nghi();
