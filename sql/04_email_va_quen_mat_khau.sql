-- ====================================================================
-- 04_email_va_quen_mat_khau.sql
-- Đổi mật khẩu, quên mật khẩu, email và mã xác nhận
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Tự đổi mật khẩu, đăng xuất các thiết bị khác
CREATE OR REPLACE FUNCTION public.tk_doi_matkhau(p_sdt text, p_password text, p_matkhau_moi text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu;
begin
  u := public._auth_nhansu_any(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.trangthai = 'vo_hieu'
     or u.ngay_cuoi_lam < (now() at time zone 'Asia/Ho_Chi_Minh')::date then
    raise exception 'Tai khoan da bi vo hieu hoa, ban chi con xem duoc phieu luong';
  end if;
  if not u.phaidoimk and not exists (
       select 1 from public.phien_dangnhap
       where token = p_password and tao_luc > now() - interval '5 minutes') then
    raise exception 'Hay nhap lai mat khau hien tai de xac nhan';
  end if;
  if length(coalesce(p_matkhau_moi, '')) < 6 then
    raise exception 'Mat khau moi phai tu 6 ky tu';
  end if;
  if length(p_matkhau_moi) > 72 then
    raise exception 'Mat khau moi toi da 72 ky tu';
  end if;
  if p_matkhau_moi = '123456' then
    raise exception 'Khong duoc dung mat khau mac dinh 123456';
  end if;
  if u.hashpassword = crypt(p_matkhau_moi, u.hashpassword) then
    raise exception 'Mat khau moi phai khac mat khau hien tai';
  end if;

  update public.nhansu
  set hashpassword = crypt(p_matkhau_moi, gen_salt('bf')), phaidoimk = false
  where manhansu = u.manhansu;

  -- Dang xuat moi thiet bi khac, chi giu phien dang dung
  delete from public.phien_dangnhap where manhansu = u.manhansu and token <> p_password;
end;
$function$;

-- Gửi mã để liên kết email
CREATE OR REPLACE FUNCTION public.tk_gui_ma_email(p_sdt text, p_password text, p_email text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; e text; ma text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  -- Co ma phien cu thoi chua du: email dung de lay lai mat khau, nen phai vua dang nhap
  if not exists (select 1 from public.phien_dangnhap
                 where token = p_password and tao_luc > now() - interval '10 minutes') then
    raise exception 'De bao ve tai khoan, hay dang xuat roi dang nhap lai truoc khi doi email';
  end if;
  e := lower(trim(coalesce(p_email, '')));
  if length(e) > 120 or e !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'Email khong hop le';
  end if;
  if lower(coalesce(u.email, '')) = e then raise exception 'Day chinh la email hien tai cua ban'; end if;
  if exists (select 1 from public.nhansu where lower(email) = e) then
    raise exception 'Email nay da duoc tai khoan khac su dung';
  end if;

  ma := public._tao_ma_xacnhan('dang_ky_email', u.manhansu, e);
  perform public._gui_email(e, 'Mã xác nhận email Cafe Manager',
    '<p>Xin chào ' || u.tennhansu || ',</p>'
    || '<p>Mã xác nhận để liên kết email với tài khoản Cafe Manager là:</p>'
    || '<h2 style="letter-spacing:4px">' || ma || '</h2>'
    || '<p>Mã có hiệu lực trong <b>10 phút</b>. Nếu bạn không thực hiện, hãy bỏ qua email này.</p>');
  return jsonb_build_object('ok', true, 'email_che', public._che_email(e));
end;
$function$;

-- Nhập mã để xác nhận email
CREATE OR REPLACE FUNCTION public.tk_xacnhan_email(p_sdt text, p_password text, p_ma text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; kq text; m public.maxacnhan; r public.nhansu;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  kq := public._kiem_tra_ma('dang_ky_email', u.manhansu, p_ma);
  if kq not like 'ok:%' then
    return jsonb_build_object('ok', false, 'ly_do', public._ly_do_ma(kq));
  end if;
  select * into m from public.maxacnhan where id = substr(kq, 4)::bigint;
  begin
    update public.nhansu set email = m.email where manhansu = u.manhansu returning * into r;
  exception when unique_violation then
    return jsonb_build_object('ok', false, 'ly_do', 'Email nay da duoc tai khoan khac su dung');
  end;
  update public.maxacnhan set dadung = true where id = m.id;
  return jsonb_build_object('ok', true, 'user', to_jsonb(r) - 'hashpassword');
end;
$function$;

-- Quên mật khẩu: có email thì gửi mã, không thì báo admin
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

  -- Tai khoan admin ma chua co email: KHONG co ai xu ly duoc yeu cau
  -- (he thong chi co 1 admin duy nhat) - bao that, khong gia vo da gui.
  if found and n.vaitro = 'admin' then
    raise exception 'Tai khoan admin chua khai bao email nen khong the tu khoi phuc mat khau qua day. '
      'He thong chi co 1 tai khoan admin nen khong co ai xu ly yeu cau nay giup ban. '
      'Hay nho nguoi dang quan tri du an Supabase dat lai mat khau truc tiep trong CSDL, '
      'hoac neu van con dang nhap duoc o thiet bi khac, vao "Thong tin ca nhan" de khai bao email ngay.';
  end if;

  -- Nhan vien/quan ly chua co email: dung luong cu, gui yeu cau cho admin.
  perform public.gui_yeucau_quen_matkhau(p_sdt, p_ghichu);
  return jsonb_build_object('kieu', 'admin');
end;
$function$;

-- Nhập mã và đặt mật khẩu mới
CREATE OR REPLACE FUNCTION public.quenmk_xacnhan(p_sdt text, p_ma text, p_matkhau_moi text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare n public.nhansu; kq text;
begin
  if length(coalesce(p_matkhau_moi, '')) < 6 or length(p_matkhau_moi) > 72 then
    raise exception 'Mat khau moi phai tu 6 den 72 ky tu';
  end if;
  if p_matkhau_moi = '123456' then
    raise exception 'Khong duoc dung mat khau mac dinh 123456';
  end if;
  select * into n from public.nhansu where sdt = trim(coalesce(p_sdt, ''));
  if not found or n.email is null or n.trangthai <> 'hoat_dong' then
    return jsonb_build_object('ok', false, 'ly_do', 'Ma khong hop le hoac da het han');
  end if;
  kq := public._kiem_tra_ma('quen_mk', n.manhansu, p_ma);
  if kq not like 'ok:%' then
    return jsonb_build_object('ok', false, 'ly_do', public._ly_do_ma(kq));
  end if;

  update public.nhansu
  set hashpassword = crypt(p_matkhau_moi, gen_salt('bf')), phaidoimk = false
  where manhansu = n.manhansu;
  delete from public.phien_dangnhap where manhansu = n.manhansu;  -- dang xuat moi thiet bi
  perform public._xoa_dem_dangnhap_sai(n.sdt);  -- dat lai xong thi dang nhap duoc ngay
  update public.maxacnhan set dadung = true where id = substr(kq, 4)::bigint;
  -- yeu cau cap lai mat khau cu (neu con cho) khong con can thiet
  update public.yeucaumatkhau set trangthai = 'da_xu_ly', ngayxuly = now()
  where manhansu = n.manhansu and trangthai = 'cho_xu_ly';
  return jsonb_build_object('ok', true);
end;
$function$;

-- Gửi yêu cầu cấp lại mật khẩu cho admin
CREATE OR REPLACE FUNCTION public.gui_yeucau_quen_matkhau(p_sdt text, p_ghichu text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare n public.nhansu; q record; v_id bigint := null;
begin
  select * into n from public.nhansu where sdt = trim(coalesce(p_sdt, ''));
  if found and n.vaitro in ('nhan_vien', 'quan_ly') and n.trangthai = 'hoat_dong' and n.email is null then
    insert into public.yeucaumatkhau (manhansu, ghichu)
    values (n.manhansu, nullif(left(trim(coalesce(p_ghichu, '')), 200), ''))
    on conflict (manhansu) where trangthai = 'cho_xu_ly' do nothing
    returning mayeucau into v_id;

    if v_id is not null then
      for q in select manhansu from public.nhansu where vaitro = 'admin' loop
        insert into public.thongbao
          (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
        values (q.manhansu, n.manhansu, 'yeu_cau_mat_khau',
                'Yêu cầu cấp lại mật khẩu',
                n.tennhansu || ' (' || n.sdt || ') đã quên mật khẩu.');
      end loop;
    end if;
  end if;
  return jsonb_build_object('ok', true);
end;
$function$;

-- Danh sách yêu cầu cấp lại mật khẩu
CREATE OR REPLACE FUNCTION public.ad_ds_yeucau_matkhau(p_sdt text, p_password text)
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
             'mayeucau', y.mayeucau, 'manhansu', n.manhansu,
             'ten', n.tennhansu, 'sdt', n.sdt, 'vaitro', n.vaitro,
             'co_email', (n.email is not null), 'ghichu', y.ghichu, 'trangthai', y.trangthai,
             'ngaygui', y.ngaygui, 'ngayxuly', y.ngayxuly)
           order by (y.trangthai = 'cho_xu_ly') desc, y.ngaygui desc)
    from public.yeucaumatkhau y
    join public.nhansu n on n.manhansu = y.manhansu
    where y.trangthai = 'cho_xu_ly' or y.ngaygui > now() - interval '60 days'
  ), '[]'::jsonb);
end;
$function$;

-- Admin cấp lại 123456 hoặc từ chối
CREATE OR REPLACE FUNCTION public.ad_xuly_yeucau_matkhau(p_sdt text, p_password text, p_mayeucau bigint, p_tuchoi boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; y public.yeucaumatkhau; t public.nhansu;
  v_matkhau_macdinh constant text := '123456';
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'admin' then raise exception 'Chi admin moi duoc xu ly yeu cau'; end if;

  select * into y from public.yeucaumatkhau where mayeucau = p_mayeucau for update;
  if not found then raise exception 'Khong tim thay yeu cau'; end if;
  if y.trangthai <> 'cho_xu_ly' then raise exception 'Yeu cau nay da duoc xu ly'; end if;

  if coalesce(p_tuchoi, false) then
    update public.yeucaumatkhau
    set trangthai = 'tu_choi', ngayxuly = now(), manhansu_xuly = u.manhansu
    where mayeucau = y.mayeucau;
    return;
  end if;

  select * into t from public.nhansu where manhansu = y.manhansu;
  if t.vaitro = 'admin' then
    raise exception 'Khong cap lai mat khau cho tai khoan admin';
  end if;
  if t.email is not null then
    raise exception 'Tai khoan nay da dang ky email, nguoi dung tu dat lai mat khau qua email. Hay tu choi yeu cau';
  end if;

  update public.nhansu
  set hashpassword = crypt(v_matkhau_macdinh, gen_salt('bf')), phaidoimk = true
  where manhansu = y.manhansu;
  delete from public.phien_dangnhap where manhansu = y.manhansu;  -- dang xuat moi thiet bi

  update public.yeucaumatkhau
  set trangthai = 'da_xu_ly', ngayxuly = now(), manhansu_xuly = u.manhansu
  where mayeucau = y.mayeucau;
end;
$function$;

-- Gửi email qua ElasticEmail bằng pg_net
CREATE OR REPLACE FUNCTION public._gui_email(p_den text, p_tieude text, p_html text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare k text; tu text; ten text;
begin
  select giatri into k from public.cauhinh where khoa = 'email_api_key';
  select giatri into tu from public.cauhinh where khoa = 'email_gui_tu';
  select giatri into ten from public.cauhinh where khoa = 'email_ten_gui';
  if coalesce(k, '') = '' or coalesce(tu, '') = '' then
    raise exception 'He thong chua cau hinh gui email, hay lien he admin';
  end if;
  if not exists (select 1 from pg_extension where extname = 'pg_net') then
    raise exception 'He thong chua bat pg_net de gui email, hay lien he admin';
  end if;
  execute 'select net.http_post(url := $1, body := $2, headers := $3)'
  using 'https://api.elasticemail.com/v4/emails',
        jsonb_build_object(
          'Recipients', jsonb_build_array(jsonb_build_object('Email', p_den)),
          'Content', jsonb_build_object(
            'Body', jsonb_build_array(jsonb_build_object('ContentType', 'HTML', 'Content', p_html)),
            'Subject', p_tieude,
            'From', tu,
            'FromName', coalesce(nullif(ten, ''), 'Cafe Manager')
          )
        ),
        jsonb_build_object('X-ElasticEmail-ApiKey', k, 'Content-Type', 'application/json');
end;
$function$;

-- Tạo mã 6 số, hạn 10 phút, cách nhau 60 giây, tối đa 5 mã mỗi giờ
CREATE OR REPLACE FUNCTION public._tao_ma_xacnhan(p_loai text, p_manhansu integer, p_email text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare b bytea; ma text;
begin
  delete from public.maxacnhan where ngaytao < now() - interval '1 day';  -- don rac
  if exists (select 1 from public.maxacnhan
             where manhansu = p_manhansu and loai = p_loai and ngaytao > now() - interval '60 seconds') then
    raise exception 'Vui long doi 60 giay roi gui lai ma';
  end if;
  if (select count(*) from public.maxacnhan
      where manhansu = p_manhansu and ngaytao > now() - interval '1 hour') >= 5 then
    raise exception 'Ban da gui ma qua nhieu lan, hay thu lai sau 1 gio';
  end if;
  update public.maxacnhan set dadung = true
  where manhansu = p_manhansu and loai = p_loai and not dadung;   -- ma cu het hieu luc

  b := gen_random_bytes(3);
  ma := lpad(((get_byte(b, 0) * 65536 + get_byte(b, 1) * 256 + get_byte(b, 2)) % 1000000)::text, 6, '0');
  insert into public.maxacnhan (loai, manhansu, email, mahash, hethan)
  values (p_loai, p_manhansu, p_email, crypt(ma, gen_salt('bf')), now() + interval '10 minutes');
  return ma;
end;
$function$;

-- Kiểm tra mã, sai quá 5 lần thì hủy
CREATE OR REPLACE FUNCTION public._kiem_tra_ma(p_loai text, p_manhansu integer, p_ma text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare m public.maxacnhan;
begin
  select * into m from public.maxacnhan
  where manhansu = p_manhansu and loai = p_loai and not dadung
  order by ngaytao desc limit 1 for update;
  if not found or m.hethan < now() then return 'het_han'; end if;
  if m.solan_sai >= 5 then return 'qua_nhieu'; end if;
  if m.mahash = crypt(coalesce(trim(p_ma), ''), m.mahash) then
    return 'ok:' || m.id;
  end if;
  update public.maxacnhan set solan_sai = solan_sai + 1 where id = m.id;
  return 'sai';
end;
$function$;

-- Đổi kết quả kiểm tra mã thành câu báo lỗi
CREATE OR REPLACE FUNCTION public._ly_do_ma(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case p
    when 'sai' then 'Ma khong dung'
    when 'qua_nhieu' then 'Nhap sai qua nhieu lan, hay gui lai ma moi'
    else 'Ma da het han hoac chua duoc gui' end;
$function$;

-- Che bớt địa chỉ email khi hiển thị
CREATE OR REPLACE FUNCTION public._che_email(p text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select left(split_part(p, '@', 1), 2) || '***@' || split_part(p, '@', 2);
$function$;

-- Điền sau khi cài: khóa ElasticEmail, địa chỉ gửi, tên người gửi. KHÔNG đưa khóa thật lên Git
insert into public.cauhinh (khoa, giatri) values ('email_api_key', '');
insert into public.cauhinh (khoa, giatri) values ('email_gui_tu', '');
insert into public.cauhinh (khoa, giatri) values ('email_ten_gui', '');
