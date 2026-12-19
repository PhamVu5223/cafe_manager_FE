-- ====================================================================
-- 07_tu_dong_xep_lich.sql
-- Quy định xếp lịch từng người và tự xếp lịch
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Xem quy định xếp lịch từng người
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
    where n.vaitro in ('nhan_vien', 'quan_ly') and n.trangthai = 'hoat_dong'
  ), '[]'::jsonb);
end;
$function$;

-- Đặt số giờ tối đa, ca gãy, ca xuyên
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
  if v.manhansu is null or v.vaitro not in ('nhan_vien', 'quan_ly') then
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

-- Tác vụ: xếp đủ số người tối thiểu, ưu tiên người ít giờ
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
        where n.vaitro in ('nhan_vien', 'quan_ly')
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

-- Tổng giờ đã xếp của một người trong tuần
CREATE OR REPLACE FUNCTION public._gio_du_kien_tuan(p_nhansu integer, p_t0 date)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select coalesce(sum(public._gio_ca(d.maca)), 0)
  from public.dangkycalam d
  where d.manhansu = p_nhansu and d.trangthai <> 'da_huy'
    and d.ngaylam between p_t0 and p_t0 + 6;
$function$;

-- Giới hạn giờ tự xếp; để trống thì dùng 10 giờ/ngày và 48 giờ/tuần
insert into public.cauhinh (khoa, giatri) values ('xeplich_gio_toi_da_ngay', '');
insert into public.cauhinh (khoa, giatri) values ('xeplich_gio_toi_da_tuan', '');
