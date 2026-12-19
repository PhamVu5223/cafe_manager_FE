-- ====================================================================
-- 02_dang_nhap_va_phien.sql
-- Đăng nhập, mã phiên và khóa tạm khi nhập sai nhiều lần
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Đăng nhập bằng số điện thoại và mật khẩu, trả về thông tin kèm mã phiên
CREATE OR REPLACE FUNCTION public.login_staff(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  r public.nhansu;
  v_token text;
  v_khoa_den timestamptz;
  v_phut integer;
begin
  v_khoa_den := public._khoa_dangnhap_con_hieu_luc(p_sdt);
  if v_khoa_den is not null then
    v_phut := greatest(1, ceil(extract(epoch from (v_khoa_den - now())) / 60.0));
    raise exception 'Sai qua nhieu lan, tai khoan tam khoa dang nhap. Thu lai sau % phut', v_phut;
  end if;

  select * into r from public.nhansu where sdt = trim(p_sdt);
  if not found then
    perform public._ghi_nhan_dangnhap_sai(p_sdt);
    return null;
  end if;
  if r.hashpassword <> crypt(p_password, r.hashpassword) then
    perform public._ghi_nhan_dangnhap_sai(p_sdt);
    return null;
  end if;

  perform public._xoa_dem_dangnhap_sai(p_sdt);
  v_token := public._tao_phien(r.manhansu);

  return (to_jsonb(r) - 'hashpassword') || jsonb_build_object(
    'trangthai',
    case when r.trangthai = 'vo_hieu'
           or r.ngay_cuoi_lam < (now() at time zone 'Asia/Ho_Chi_Minh')::date
         then 'vo_hieu' else r.trangthai end,
    'phien_token', v_token);
end;
$function$;

-- Thu hồi mã phiên đang dùng
CREATE OR REPLACE FUNCTION public.dang_xuat(p_sdt text, p_password text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  delete from public.phien_dangnhap p
  using public.nhansu n
  where p.manhansu = n.manhansu
    and n.sdt = trim(coalesce(p_sdt, ''))
    and p.token = p_password;
$function$;

-- Lấy lại thông tin tài khoản từ mã phiên (khi tải lại trang)
CREATE OR REPLACE FUNCTION public.tk_thong_tin_hientai(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare r public.nhansu;
begin
  r := public._auth_nhansu_any(p_sdt, p_password);
  if r.manhansu is null then
    return null;
  end if;

  return (to_jsonb(r) - 'hashpassword') || jsonb_build_object(
    'trangthai',
    case when r.trangthai = 'vo_hieu'
           or r.ngay_cuoi_lam < (now() at time zone 'Asia/Ho_Chi_Minh')::date
         then 'vo_hieu' else r.trangthai end);
end;
$function$;

-- Kiểm tra mã phiên; chặn tài khoản vô hiệu và người chưa đổi mật khẩu mặc định
CREATE OR REPLACE FUNCTION public._auth_nhansu(p_sdt text, p_password text)
 RETURNS nhansu
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare r public.nhansu;
begin
  r := public._auth_nhansu_any(p_sdt, p_password);
  if r.manhansu is null then return r; end if;
  if r.trangthai = 'vo_hieu'
     or r.ngay_cuoi_lam < (now() at time zone 'Asia/Ho_Chi_Minh')::date then
    raise exception 'Tai khoan da bi vo hieu hoa, ban chi con xem duoc phieu luong';
  end if;
  if r.phaidoimk then
    raise exception 'Ban phai doi mat khau mac dinh truoc khi su dung';
  end if;
  return r;
end;
$function$;

-- Kiểm tra mã phiên, cho cả tài khoản vô hiệu (dùng cho phiếu lương)
CREATE OR REPLACE FUNCTION public._auth_nhansu_any(p_sdt text, p_password text)
 RETURNS nhansu
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare r public.nhansu;
begin
  select n.* into r
  from public.phien_dangnhap p
  join public.nhansu n on n.manhansu = p.manhansu
  where p.token = p_password and n.sdt = trim(coalesce(p_sdt, '')) and p.het_han > now()
  limit 1;
  return r;
end;
$function$;

-- Tạo mã phiên mới, hạn 30 ngày
CREATE OR REPLACE FUNCTION public._tao_phien(p_manhansu integer)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare v_token text;
begin
  delete from public.phien_dangnhap
  where manhansu = p_manhansu and het_han < now();

  v_token := encode(gen_random_bytes(32), 'hex');
  insert into public.phien_dangnhap (token, manhansu, het_han)
  values (v_token, p_manhansu, now() + interval '30 days');

  return v_token;
end;
$function$;

-- Đếm số lần sai, đủ 5 lần thì khóa 15 phút
CREATE OR REPLACE FUNCTION public._ghi_nhan_dangnhap_sai(p_sdt text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  v_sdt text := trim(coalesce(p_sdt, ''));
  v_so  integer;
  NGUONG_SAI constant integer := 5;
begin
  insert into public.dangnhap_that_bai (sdt, so_lan_sai, lan_sai_cuoi)
  values (v_sdt, 1, now())
  on conflict (sdt) do update
    set so_lan_sai = public.dangnhap_that_bai.so_lan_sai + 1,
        lan_sai_cuoi = now()
  returning so_lan_sai into v_so;

  if v_so >= NGUONG_SAI then
    update public.dangnhap_that_bai
    set khoa_den = now() + interval '15 minutes', so_lan_sai = 0
    where sdt = v_sdt;
  end if;
end;
$function$;

-- Xem số điện thoại có đang bị khóa không
CREATE OR REPLACE FUNCTION public._khoa_dangnhap_con_hieu_luc(p_sdt text)
 RETURNS timestamp with time zone
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  select khoa_den from public.dangnhap_that_bai
  where sdt = trim(coalesce(p_sdt, '')) and khoa_den > now();
$function$;

-- Xóa bộ đếm sau khi đăng nhập đúng
CREATE OR REPLACE FUNCTION public._xoa_dem_dangnhap_sai(p_sdt text)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  delete from public.dangnhap_that_bai where sdt = trim(coalesce(p_sdt, ''));
$function$;
