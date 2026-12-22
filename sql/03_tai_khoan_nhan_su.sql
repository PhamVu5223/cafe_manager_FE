-- ====================================================================
-- 03_tai_khoan_nhan_su.sql
-- Tạo tài khoản, đổi vai trò, vô hiệu hóa, yêu cầu xóa, hồ sơ cá nhân
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Danh sách nhân sự cho quản lý và admin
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

-- [18] So dien thoai cua mot nhan su, quan ly/admin goi khi mo chi tiet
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

-- Admin tạo tài khoản nhân viên, mật khẩu mặc định 123456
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

-- Admin đổi vai trò giữa nhân viên và quản lý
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

-- Vô hiệu hóa ngay, hoặc hẹn đến hết một ngày
CREATE OR REPLACE FUNCTION public.ad_vohieu_nhansu(p_sdt text, p_password text, p_manhansu integer, p_ngay_cuoi date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; t public.nhansu; q record; n_ca int := 0;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc vo hieu hoa tai khoan'; end if;

  select * into t from public.nhansu where manhansu = p_manhansu for update;
  if not found then raise exception 'Khong tim thay tai khoan'; end if;
  if t.manhansu = u.manhansu then raise exception 'Khong the tu vo hieu hoa tai khoan cua minh'; end if;
  if t.vaitro = 'admin' then
    raise exception 'Khong vo hieu hoa duoc tai khoan admin (hay doi vai tro truoc)';
  end if;
  if t.trangthai = 'vo_hieu' then raise exception 'Tai khoan nay da bi vo hieu hoa'; end if;

  -- Khong chon ngay: vo hieu ngay
  if p_ngay_cuoi is null then
    return public._vohieu_nhansu(t.manhansu, u.manhansu);
  end if;

  if p_ngay_cuoi < homnay then raise exception 'Ngay lam viec cuoi cung khong duoc nam trong qua khu'; end if;
  if p_ngay_cuoi > homnay + 90 then raise exception 'Chi hen toi da 90 ngay'; end if;

  update public.nhansu set ngay_cuoi_lam = p_ngay_cuoi where manhansu = t.manhansu;

  -- huy cac ca sau ngay cuoi (chua cham cong) va pass ca / nghi phep lien quan
  update public.dangkycalam d set trangthai = 'da_huy'
  where d.manhansu = t.manhansu and d.ngaylam > p_ngay_cuoi and d.trangthai <> 'da_huy'
    and not exists (select 1 from public.chamcong c where c.madangky = d.madangky);
  get diagnostics n_ca = row_count;
  update public.yeucaudoica set trangthai = 'da_huy', ngayphanhoi = now()
  where trangthai in ('cho_nguoi_nhan', 'cho_duyet')
    and madangky in (select madangky from public.dangkycalam
                     where manhansu = t.manhansu and trangthai = 'da_huy');
  update public.nghiphep set trangthai = 'da_huy'
  where manhansu = t.manhansu and trangthai = 'cho_duyet' and tungay > p_ngay_cuoi;
  update public.yeucauxoa set trangthai = 'da_xoa', ngayxuly = now(), manhansu_xuly = u.manhansu
  where manhansu_muctieu = t.manhansu and trangthai = 'cho_xu_ly';

  for q in select manhansu from public.nhansu where vaitro = 'quan_ly' and trangthai = 'hoat_dong' loop
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
    values (q.manhansu, u.manhansu, 'thong_bao', 'Hẹn vô hiệu hóa tài khoản',
            t.tennhansu || ' (' || t.sdt || ') làm việc đến hết ' || to_char(p_ngay_cuoi, 'DD/MM/YYYY')
            || ', sau đó tài khoản tự vô hiệu hóa.'
            || case when n_ca > 0 then ' Đã hủy ' || n_ca || ' ca sau ngày này.' else '' end);
  end loop;
  return jsonb_build_object('ok', true, 'ten', t.tennhansu, 'hen', true,
                            'ngay_cuoi', p_ngay_cuoi, 'so_ca_huy', n_ca, 'so_ca_xoa', n_ca);
end;
$function$;

-- Hủy lịch hẹn vô hiệu hóa
CREATE OR REPLACE FUNCTION public.ad_huy_hen_vohieu(p_sdt text, p_password text, p_manhansu integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; t public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc huy hen'; end if;
  select * into t from public.nhansu where manhansu = p_manhansu for update;
  if not found then raise exception 'Khong tim thay tai khoan'; end if;
  if t.ngay_cuoi_lam is null or t.trangthai = 'vo_hieu' then
    raise exception 'Tai khoan nay khong co hen vo hieu hoa';
  end if;
  update public.nhansu set ngay_cuoi_lam = null where manhansu = t.manhansu;
  return jsonb_build_object('ok', true, 'ten', t.tennhansu);
end;
$function$;

-- Kích hoạt lại tài khoản đã vô hiệu
CREATE OR REPLACE FUNCTION public.ad_kichhoat_nhansu(p_sdt text, p_password text, p_manhansu integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; t public.nhansu; q record;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc kich hoat tai khoan'; end if;

  select * into t from public.nhansu where manhansu = p_manhansu for update;
  if not found then raise exception 'Khong tim thay tai khoan'; end if;
  if t.trangthai <> 'vo_hieu' then raise exception 'Tai khoan nay dang hoat dong'; end if;

  update public.nhansu set trangthai = 'hoat_dong', ngayvohieu = null, ngay_cuoi_lam = null
  where manhansu = t.manhansu;

  for q in select manhansu from public.nhansu where vaitro = 'quan_ly' and trangthai = 'hoat_dong' loop
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
    values (q.manhansu, u.manhansu, 'thong_bao', 'Đã kích hoạt lại tài khoản',
            'Admin đã kích hoạt lại tài khoản ' || t.tennhansu || ' (' || t.sdt || ').');
  end loop;
  return jsonb_build_object('ok', true, 'ten', t.tennhansu);
end;
$function$;

-- Tên gọi cũ của ad_vohieu_nhansu, app hiện không gọi
CREATE OR REPLACE FUNCTION public.ad_xoa_nhansu(p_sdt text, p_password text, p_manhansu integer)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$ select public.ad_vohieu_nhansu(p_sdt, p_password, p_manhansu, null); $function$;

-- Quản lý gửi yêu cầu xóa nhân viên
CREATE OR REPLACE FUNCTION public.ql_gui_yeucau_xoa(p_sdt text, p_password text, p_manhansu integer, p_lydo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; t public.nhansu; q record; v_ly text; v_id bigint;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi gui duoc yeu cau xoa'; end if;

  select * into t from public.nhansu where manhansu = p_manhansu;
  if not found then raise exception 'Khong tim thay nhan vien'; end if;
  if t.vaitro <> 'nhan_vien' then raise exception 'Chi gui yeu cau xoa cho tai khoan nhan vien'; end if;
  if t.trangthai = 'vo_hieu' then raise exception 'Tai khoan nay da bi vo hieu hoa'; end if;

  v_ly := trim(coalesce(p_lydo, ''));
  if length(v_ly) < 5 then raise exception 'Ly do qua ngan (it nhat 5 ky tu)'; end if;
  if length(v_ly) > 300 then raise exception 'Ly do toi da 300 ky tu'; end if;

  if exists (select 1 from public.yeucauxoa
             where manhansu_muctieu = t.manhansu and trangthai = 'cho_xu_ly') then
    raise exception 'Da co yeu cau xoa tai khoan nay dang cho admin xu ly';
  end if;

  insert into public.yeucauxoa (manhansu_muctieu, ten_muctieu, sdt_muctieu, manhansu_gui, lydo)
  values (t.manhansu, t.tennhansu, t.sdt, u.manhansu, v_ly)
  returning mayeucau into v_id;

  for q in select manhansu from public.nhansu where vaitro = 'admin' loop
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
    values (q.manhansu, u.manhansu, 'yeu_cau_xoa', 'Yêu cầu xóa tài khoản',
            u.tennhansu || ' đề nghị xóa tài khoản ' || t.tennhansu || ' (' || t.sdt || '). Lý do: '
            || left(v_ly, 150));
  end loop;

  return jsonb_build_object('ok', true, 'mayeucau', v_id);
end;
$function$;

-- Danh sách yêu cầu xóa
CREATE OR REPLACE FUNCTION public.ad_ds_yeucau_xoa(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc xem'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'mayeucau', y.mayeucau, 'ten', y.ten_muctieu, 'sdt', y.sdt_muctieu,
      'nguoi_gui', g.tennhansu, 'lydo', y.lydo, 'trangthai', y.trangthai,
      'ngaygui', y.ngaygui, 'ngayxuly', y.ngayxuly, 'ghichu_xuly', y.ghichu_xuly,
      'con_tai_khoan', (y.manhansu_muctieu is not null),
      -- co du lieu cham cong / luong / doi ca da xong => khong xoa duoc
      'co_du_lieu', (y.manhansu_muctieu is not null and (
         exists (select 1 from public.chamcong c
                 join public.dangkycalam d on d.madangky = c.madangky
                 where d.manhansu = y.manhansu_muctieu)
         or exists (select 1 from public.luongtuan l where l.manhansu = y.manhansu_muctieu)
         or exists (select 1 from public.yeucaudoica z
                    where z.trangthai = 'hoan_tat'
                      and (z.mansyeucau = y.manhansu_muctieu or z.mansthaythe = y.manhansu_muctieu)))))
      order by (y.trangthai = 'cho_xu_ly') desc, y.ngaygui desc)
    from public.yeucauxoa y
    left join public.nhansu g on g.manhansu = y.manhansu_gui
    where y.trangthai = 'cho_xu_ly' or y.ngaygui > now() - interval '60 days'
  ), '[]'::jsonb);
end;
$function$;

-- Admin đồng ý hoặc từ chối yêu cầu xóa
CREATE OR REPLACE FUNCTION public.ad_xuly_yeucau_xoa(p_sdt text, p_password text, p_mayeucau bigint, p_dongy boolean, p_ghichu text, p_ngay_cuoi date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; y public.yeucauxoa; v_note text; v_res jsonb;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc xu ly'; end if;

  select * into y from public.yeucauxoa where mayeucau = p_mayeucau for update;
  if not found then raise exception 'Khong tim thay yeu cau'; end if;
  if y.trangthai <> 'cho_xu_ly' then raise exception 'Yeu cau nay da duoc xu ly'; end if;

  v_note := nullif(left(trim(coalesce(p_ghichu, '')), 300), '');

  if coalesce(p_dongy, false) then
    if y.manhansu_muctieu is null then
      -- tai khoan da bi xoa tu truoc: chi dong yeu cau
      update public.yeucauxoa
      set trangthai = 'da_xoa', ngayxuly = now(), manhansu_xuly = u.manhansu, ghichu_xuly = v_note
      where mayeucau = y.mayeucau;
      return jsonb_build_object('ok', true, 'dongy', true, 'da_xoa_tu_truoc', true);
    end if;
    -- vo hieu hoa (ngay hoac hen den het p_ngay_cuoi); ham nay tu dong dong yeu cau va bao quan ly
    v_res := public.ad_vohieu_nhansu(p_sdt, p_password, y.manhansu_muctieu, p_ngay_cuoi);
    return jsonb_build_object('ok', true, 'dongy', true) || v_res;
  end if;

  update public.yeucauxoa
  set trangthai = 'tu_choi', ngayxuly = now(), manhansu_xuly = u.manhansu, ghichu_xuly = v_note
  where mayeucau = y.mayeucau;

  if y.manhansu_gui is not null then
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
    values (y.manhansu_gui, u.manhansu, 'thong_bao', 'Yêu cầu xóa bị từ chối',
            'Admin từ chối xóa tài khoản ' || y.ten_muctieu || ' (' || y.sdt_muctieu || ').'
            || coalesce(' Ghi chú: ' || v_note, ''));
  end if;
  return jsonb_build_object('ok', true, 'dongy', false);
end;
$function$;

-- Tự sửa họ tên, giới tính
CREATE OR REPLACE FUNCTION public.tk_sua_thongtin(p_sdt text, p_password text, p_ten text, p_gioitinh text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; r public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if length(trim(coalesce(p_ten, ''))) < 2 then
    raise exception 'Ho ten phai tu 2 ky tu';
  end if;
  if length(trim(p_ten)) > 100 then
    raise exception 'Ho ten toi da 100 ky tu';
  end if;
  if coalesce(p_gioitinh, '') not in ('', 'Nam', 'Nữ') then
    raise exception 'Gioi tinh khong hop le';
  end if;

  update public.nhansu
  set tennhansu = trim(p_ten),
      gioitinh  = nullif(trim(coalesce(p_gioitinh, '')), '')
  where manhansu = u.manhansu
  returning * into r;

  return to_jsonb(r) - 'hashpassword';
end;
$function$;

-- Phần việc chung khi vô hiệu hóa: hủy ca, đóng yêu cầu, báo quản lý
CREATE OR REPLACE FUNCTION public._vohieu_nhansu(p_manhansu integer, p_nguoi integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  t public.nhansu; q record; n_ca int := 0;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  select * into t from public.nhansu where manhansu = p_manhansu for update;
  if not found then raise exception 'Khong tim thay tai khoan'; end if;
  if t.trangthai = 'vo_hieu' then raise exception 'Tai khoan nay da bi vo hieu hoa'; end if;

  update public.nhansu set trangthai = 'vo_hieu', ngayvohieu = now() where manhansu = t.manhansu;

  -- huy cac ca tu hom nay tro di chua cham cong (ca da qua va du lieu luong giu nguyen)
  update public.dangkycalam d set trangthai = 'da_huy'
  where d.manhansu = t.manhansu and d.ngaylam >= homnay and d.trangthai <> 'da_huy'
    and not exists (select 1 from public.chamcong c where c.madangky = d.madangky);
  get diagnostics n_ca = row_count;

  update public.yeucaudoica set trangthai = 'da_huy', ngayphanhoi = now()
  where trangthai in ('cho_nguoi_nhan', 'cho_duyet')
    and (mansyeucau = t.manhansu or mansthaythe = t.manhansu
         or madangky in (select madangky from public.dangkycalam
                         where manhansu = t.manhansu and trangthai = 'da_huy'));
  update public.nghiphep set trangthai = 'da_huy' where manhansu = t.manhansu and trangthai = 'cho_duyet';
  update public.yeucauxoa set trangthai = 'da_xoa', ngayxuly = now(), manhansu_xuly = p_nguoi
  where manhansu_muctieu = t.manhansu and trangthai = 'cho_xu_ly';
  update public.yeucaumatkhau set trangthai = 'tu_choi' where manhansu = t.manhansu and trangthai = 'cho_xu_ly';

  for q in select manhansu from public.nhansu where vaitro = 'quan_ly' and trangthai = 'hoat_dong' loop
    insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
    values (q.manhansu, p_nguoi, 'thong_bao', 'Đã vô hiệu hóa tài khoản',
            'Tài khoản ' || t.tennhansu || ' (' || t.sdt || ') đã bị vô hiệu hóa'
            || case when n_ca > 0 then ', hủy ' || n_ca || ' ca sắp tới.' else '.' end
            || ' Tài khoản này chỉ còn xem được phiếu lương.');
  end loop;
  return jsonb_build_object('ok', true, 'ten', t.tennhansu, 'so_ca_huy', n_ca, 'so_ca_xoa', n_ca);
end;
$function$;

-- Trigger: không cho xếp ca sau ngày làm cuối
CREATE OR REPLACE FUNCTION public._chan_dk_sau_ngay_cuoi()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare d date;
begin
  if new.trangthai = 'da_huy' then return new; end if;
  select ngay_cuoi_lam into d from public.nhansu where manhansu = new.manhansu;
  if d is not null and new.ngaylam > d then
    raise exception 'Nhan su nay chi lam viec den het ngay %', to_char(d, 'DD/MM/YYYY');
  end if;
  return new;
end;
$function$;

-- Tác vụ: vô hiệu hóa tài khoản đã đến hạn
CREATE OR REPLACE FUNCTION public.job_vohieu_den_han()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare r record; n int := 0;
begin
  for r in select manhansu from public.nhansu
           where trangthai = 'hoat_dong'
             and ngay_cuoi_lam < (now() at time zone 'Asia/Ho_Chi_Minh')::date
  loop
    perform public._vohieu_nhansu(r.manhansu, null);
    n := n + 1;
  end loop;
  return n;
end;
$function$;

-- Gắn trigger
CREATE TRIGGER trg_chan_dk_sau_ngay_cuoi BEFORE INSERT OR UPDATE OF manhansu ON public.dangkycalam FOR EACH ROW EXECUTE FUNCTION _chan_dk_sau_ngay_cuoi();
