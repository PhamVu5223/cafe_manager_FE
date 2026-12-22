-- Nâng cấp 18 (22/12/2026): sửa theo phiếu chấm 22/12.
-- Chạy MỘT lần trên Supabase đang dùng, sau các file 14-17. Chạy lại cũng không sao.
-- Nội dung đã có sẵn trong sql/01-13, database dựng mới không cần chạy file này.
--
-- 1. quenmk_bat_dau: số của admin chưa có email trả về giống số không tồn tại
--    (trước đây báo lỗi riêng, dò ra được số điện thoại admin).
-- 2. Ba hàm app không dùng (ad_xoa_nhansu, nv_lich_tuan_sau, gui_yeucau_quen_matkhau)
--    không còn gọi được từ ngoài.
-- 3. Khóa dòng nhân sự (for update) trong ql_gan_ca, nv_luu_lich_tuan_sau,
--    nv_tra_loi_pass_ca và _job_xep_lich_tu_dong: hai người xếp ca cho một nhân viên
--    cùng lúc không còn tạo được ca chồng giờ.
-- 4. ql_ds_nhansu chỉ gửi số điện thoại cho admin; quản lý xem số từng người qua
--    hàm mới ql_sdt_nhansu. Bỏ số điện thoại khỏi ql_ds_nghiphep, ql_bang_luong_tuan,
--    ql_thongke_thang, tb_ds_nguoi_nhan (app không hiển thị).
-- 5. nv_xin_nghiphep: xin nghỉ phép được cho mọi tuần CHƯA chốt lịch
--    (trước đây chặn cứng cả tuần sau).

-- ===== ql_ds_nhansu (03_tai_khoan_nhan_su.sql) =====
CREATE OR REPLACE FUNCTION public.ql_ds_nhansu(p_sdt text, p_password text)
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
    raise exception 'Chi quan ly hoac admin moi duoc xem';
  end if;
  -- [18] Chi admin nhan so dien thoai trong danh sach. Quan ly xem so cua
  -- tung nguoi qua ql_sdt_nhansu khi mo chi tiet.
  return coalesce((
    select jsonb_agg((to_jsonb(n) - 'hashpassword' - 'email'
                      - case when u.vaitro = 'admin' then '' else 'sdt' end)
                     || jsonb_build_object('co_email', n.email is not null)
                     order by (n.vaitro = 'admin') desc, (n.vaitro = 'quan_ly') desc, n.tennhansu)
    from public.nhansu n
  ), '[]'::jsonb);
end;
$function$;

-- ===== ql_sdt_nhansu (03_tai_khoan_nhan_su.sql) =====
CREATE OR REPLACE FUNCTION public.ql_sdt_nhansu(p_sdt text, p_password text, p_manhansu integer)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; v_sdt text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then
    raise exception 'Chi quan ly hoac admin moi duoc xem';
  end if;
  select sdt into v_sdt from public.nhansu where manhansu = p_manhansu;
  if not found then raise exception 'Khong tim thay nhan su'; end if;
  return v_sdt;
end;
$function$;

-- ===== quenmk_bat_dau (04_email_va_quen_mat_khau.sql) =====
CREATE OR REPLACE FUNCTION public.quenmk_bat_dau(p_sdt text, p_ghichu text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare n public.nhansu; ma text;
begin
  select * into n from public.nhansu where sdt = trim(coalesce(p_sdt, ''));
  if found and n.email is not null and n.trangthai = 'hoat_dong' then
    ma := public._tao_ma_xacnhan('quen_mk', n.manhansu, n.email);
    perform public._gui_email(n.email, 'Mã xác nhận đặt lại mật khẩu',
      '<p>Xin chào ' || n.tennhansu || ',</p>'
      || '<p>Mã xác nhận đặt lại mật khẩu Cafe Manager của bạn là:</p>'
      || '<h2 style="letter-spacing:4px">' || ma || '</h2>'
      || '<p>Mã có hiệu lực trong <b>10 phút</b>. Nếu bạn không yêu cầu, hãy bỏ qua email này '
      || 'và không chia sẻ mã cho bất kỳ ai.</p>');
    return jsonb_build_object('kieu', 'email', 'email_che', public._che_email(n.email));
  end if;

  -- [18] So khong ton tai, admin chua co email, tai khoan vo hieu: deu tra ve
  -- cung mot ket qua, de khong ai do ra duoc so nao la cua admin.
  -- Nhan vien/quan ly chua co email thi gui yeu cau cho admin.
  if found and n.vaitro in ('nhan_vien', 'quan_ly') then
    perform public.gui_yeucau_quen_matkhau(p_sdt, p_ghichu);
  end if;
  return jsonb_build_object('kieu', 'admin');
end;
$function$;

-- ===== nv_luu_lich_tuan_sau (06_dang_ky_va_chot_lich.sql) =====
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

-- ===== ql_gan_ca (06_dang_ky_va_chot_lich.sql) =====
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

-- ===== _job_xep_lich_tu_dong (07_tu_dong_xep_lich.sql) =====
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

  -- [18] Khoa dong nhan su cua moi nhan vien dang lam trong luc tu xep,
  -- de quan ly hay nhan vien khong xep chen cung luc gay trung gio.
  perform 1 from public.nhansu where vaitro = 'nhan_vien' and trangthai = 'hoat_dong'
  order by manhansu for update;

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

-- ===== ql_ds_nghiphep (08_nghi_phep_va_pass_ca.sql) =====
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

-- ===== nv_tra_loi_pass_ca (08_nghi_phep_va_pass_ca.sql) =====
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

-- ===== ql_bang_luong_tuan (10_luong_va_thong_ke.sql) =====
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
      'manhansu', n.manhansu, 'tennhansu', n.tennhansu,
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

-- ===== ql_thongke_thang (10_luong_va_thong_ke.sql) =====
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
      'manhansu', n.manhansu, 'tennhansu', n.tennhansu,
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

-- ===== tb_ds_nguoi_nhan (11_thong_bao.sql) =====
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
             'vaitro', n.vaitro)
           order by (n.vaitro = 'admin') desc, (n.vaitro = 'quan_ly') desc, n.tennhansu)
    from public.nhansu n
    where n.manhansu <> u.manhansu and n.trangthai = 'hoat_dong'
  ), '[]'::jsonb);
end;
$function$;

-- ===== nv_xin_nghiphep (08_nghi_phep_va_pass_ca.sql) =====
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

-- ===== Phân quyền =====
revoke all on function ad_xoa_nhansu(text,text,integer) from public, anon, authenticated;
revoke all on function nv_lich_tuan_sau(text,text) from public, anon, authenticated;
revoke all on function gui_yeucau_quen_matkhau(text,text) from public, anon, authenticated;
revoke all on function ql_sdt_nhansu(text,text,integer) from public, anon, authenticated;
grant execute on function ql_sdt_nhansu(text,text,integer) to anon;
grant execute on function ql_sdt_nhansu(text,text,integer) to authenticated;
