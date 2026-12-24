-- Nâng cấp 19 (24/12/2026)
-- Chạy MỘT lần trên Supabase đang dùng, sau file 18. Chạy lại cũng không sao.
-- Nội dung đã có sẵn trong sql/01-13, database dựng mới không cần chạy file này.
--
-- 1. tk_doi_matkhau: đổi mật khẩu chủ động chỉ cho tài khoản đã có email
--    (lần đổi bắt buộc khi đăng nhập lần đầu vẫn được).
-- 2. Lịch cố định: bảng lichcodinh, hàm nv_xem_lich_co_dinh, nv_luu_lich_co_dinh,
--    nv_bat_lich_co_dinh (bật/tắt), _job_dang_ky_lich_co_dinh chạy 08:05 thứ Hai
--    để đăng ký sẵn tuần sau cho nhân viên đang bật lịch cố định.

set search_path = public, extensions;

-- ===== Bảng lichcodinh =====
create table if not exists public.lichcodinh (
  manhansu integer not null,
  ca jsonb default '[]'::jsonb not null,
  bat boolean default true not null,
  cap_nhat_luc timestamp with time zone default now() not null
);
do $do$
begin
  if not exists (select 1 from pg_constraint where conname = 'lichcodinh_pkey') then
    alter table public.lichcodinh add constraint lichcodinh_pkey PRIMARY KEY (manhansu);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'lichcodinh_ca_check') then
    alter table public.lichcodinh add constraint lichcodinh_ca_check CHECK ((jsonb_typeof(ca) = 'array'::text));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'lichcodinh_manhansu_fkey') then
    alter table public.lichcodinh add constraint lichcodinh_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
  end if;
end
$do$;
alter table public.lichcodinh enable row level security;

-- ===== tk_doi_matkhau (04_email_va_quen_mat_khau.sql) =====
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
    -- Doi mat khau chu dong chi danh cho tai khoan da xac nhan email.
    -- Lan dau dang nhap (phaidoimk = true) van doi duoc du chua co email.
    if not u.phaidoimk and u.email is null then
      raise exception 'Hay them email truoc khi doi mat khau (Thong tin ca nhan > Them email)';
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

-- ===== _ten_thu (06_dang_ky_va_chot_lich.sql) =====
-- Đăng ký ca không giới hạn giờ (đây là lịch có thể làm)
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

  -- [19] Dang ky la lich CO THE lam nen khong gioi han gio; gio toi da kiem tra luc quan ly chot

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

-- Chốt lịch: chặn nếu còn người vượt giờ tối đa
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

  -- [19] Nhan vien duoc dang ky qua gio, nen luc chot moi chan: ai con vuot gio toi da
  -- moi ngay / moi tuan thi quan ly phai bo bot ca truoc
  with ca as (  -- ca se nam trong lich sau khi chot
    select d.manhansu, d.ngaylam, d.trangthai = 'da_dang_ky' as moi,
           extract(epoch from (d.ca_ketthuc - d.ca_batdau)) / 3600.0 as gio
    from public.dangkycalam d
    where d.ngaylam between t0 and t0 + 6
      and (d.trangthai = 'da_chot'
           or (d.trangthai = 'da_dang_ky' and d.ngaylam + d.ca_batdau > bay_gio))
  ), muc as (
    select coalesce((select nullif(giatri, '')::numeric from public.cauhinh where khoa = 'xeplich_gio_toi_da_ngay'), 10) as ngay,
           coalesce((select nullif(giatri, '')::numeric from public.cauhinh where khoa = 'xeplich_gio_toi_da_tuan'), 48) as tuan
  ), qua as (
    select c.manhansu, c.ngaylam, round(sum(c.gio), 1) || ' gio ngay ' || to_char(c.ngaylam, 'DD/MM')
           || ', toi da ' || (select m.ngay from muc m) as mota
    from ca c group by c.manhansu, c.ngaylam
    having bool_or(c.moi) and sum(c.gio) > (select m.ngay from muc m)
    union all
    select c.manhansu, null, round(sum(c.gio), 1) || ' gio trong tuan, toi da ' || coalesce(q.gio_toi_da_tuan, (select m.tuan from muc m))
    from ca c left join public.quydinh_xeplich q on q.manhansu = c.manhansu
    group by c.manhansu, q.gio_toi_da_tuan
    having bool_or(c.moi) and sum(c.gio) > coalesce(q.gio_toi_da_tuan, (select m.tuan from muc m))
  )
  select string_agg(n0.tennhansu || ' (' || qua.mota || ')', '; ' order by n0.tennhansu, qua.ngaylam) into v_ten
  from qua join public.nhansu n0 on n0.manhansu = qua.manhansu;
  if v_ten is not null then
    raise exception 'Vuot gio toi da, hay bo bot ca truoc khi chot: %', v_ten;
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

-- [19] Tên thứ cho câu báo lỗi: 1 -> 'Hai', 7 -> 'Chu nhat'
CREATE OR REPLACE FUNCTION public._ten_thu(p_thu integer)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select case when p_thu = 7 then 'Chu nhat'
              else (array['Hai','Ba','Tu','Nam','Sau','Bay'])[p_thu] end;
$function$;

-- ===== nv_xem_lich_co_dinh (06_dang_ky_va_chot_lich.sql) =====
-- [19] Xem lịch cố định của chính mình
CREATE OR REPLACE FUNCTION public.nv_xem_lich_co_dinh(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; l public.lichcodinh;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  select * into l from public.lichcodinh where manhansu = u.manhansu;
  if not found then
    return jsonb_build_object('co_lich', false, 'bat', false, 'ca', '[]'::jsonb);
  end if;
  return jsonb_build_object('co_lich', jsonb_array_length(l.ca) > 0, 'bat', l.bat,
                            'ca', l.ca, 'cap_nhat_luc', l.cap_nhat_luc);
end;
$function$;

-- ===== nv_luu_lich_co_dinh (06_dang_ky_va_chot_lich.sql) =====
-- [19] Lưu lịch cố định: p_ca = [{"thu": 1..7 (1 = thứ Hai), "maca": "..."}].
-- Lưu xong thì bật tự đăng ký. Gửi danh sách rỗng là xóa lịch cố định.
CREATE OR REPLACE FUNCTION public.nv_luu_lich_co_dinh(p_sdt text, p_password text, p_ca jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  e jsonb; v_thu int; v_ca jsonb := '[]'::jsonb; v_trung text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'nhan_vien' then raise exception 'Chi nhan vien moi luu lich co dinh'; end if;
  if p_ca is null or jsonb_typeof(p_ca) <> 'array' then
    raise exception 'Du lieu lich khong hop le';
  end if;

  if jsonb_array_length(p_ca) = 0 then
    delete from public.lichcodinh where manhansu = u.manhansu;
    return jsonb_build_object('ok', true, 'so_ca', 0, 'bat', false);
  end if;

  -- Kiem tra tung ca: thu 1-7, ca co trong lich tuan sau; bo trung lap
  for e in select * from jsonb_array_elements(p_ca) loop
    v_thu := (e->>'thu')::int;
    if v_thu is null or v_thu < 1 or v_thu > 7 then raise exception 'Thu trong tuan khong hop le'; end if;
    if not exists (select 1 from public._ca_cua_tuan(t0) k where k.maca = e->>'maca') then
      raise exception 'Ca % khong ton tai hoac da ngung dung', e->>'maca';
    end if;
    if not v_ca @> jsonb_build_array(jsonb_build_object('thu', v_thu, 'maca', e->>'maca')) then
      v_ca := v_ca || jsonb_build_array(jsonb_build_object('thu', v_thu, 'maca', e->>'maca'));
    end if;
  end loop;

  -- Hai ca cung mot thu khong duoc trung gio
  select a.x->>'thu' into v_trung
  from jsonb_array_elements(v_ca) a(x)
  join jsonb_array_elements(v_ca) b(x) on b.x->>'thu' = a.x->>'thu' and b.x->>'maca' > a.x->>'maca'
  join public._ca_cua_tuan(t0) ka on ka.maca = a.x->>'maca'
  join public._ca_cua_tuan(t0) kb on kb.maca = b.x->>'maca'
  where ka.giobatdau < kb.gioketthuc and kb.giobatdau < ka.gioketthuc
  limit 1;
  if v_trung is not null then
    raise exception 'Thu % co hai ca trung gio, hay bo bot mot ca', public._ten_thu(v_trung::int);
  end if;

  insert into public.lichcodinh (manhansu, ca, bat, cap_nhat_luc)
  values (u.manhansu, v_ca, true, now())
  on conflict (manhansu) do update set ca = excluded.ca, bat = true, cap_nhat_luc = now();

  return jsonb_build_object('ok', true, 'so_ca', jsonb_array_length(v_ca), 'bat', true);
end;
$function$;

-- ===== nv_bat_lich_co_dinh (06_dang_ky_va_chot_lich.sql) =====
-- [19] Bật / tắt tự đăng ký theo lịch cố định (giữ nguyên lịch đã lưu)
CREATE OR REPLACE FUNCTION public.nv_bat_lich_co_dinh(p_sdt text, p_password text, p_bat boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; l public.lichcodinh;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  select * into l from public.lichcodinh where manhansu = u.manhansu for update;
  if coalesce(p_bat, false) and (not found or jsonb_array_length(l.ca) = 0) then
    raise exception 'Ban chua luu lich co dinh nao';
  end if;
  if found then
    update public.lichcodinh set bat = coalesce(p_bat, false), cap_nhat_luc = now()
    where manhansu = u.manhansu;
  end if;
  return jsonb_build_object('ok', true, 'bat', coalesce(p_bat, false) and found);
end;
$function$;

-- ===== _job_dang_ky_lich_co_dinh (06_dang_ky_va_chot_lich.sql) =====
-- [19] Thứ Hai 08:05: đăng ký sẵn tuần sau cho nhân viên đang bật lịch cố định.
-- Chỉ làm với người CHƯA có ca nào ở tuần sau (không đè lên lịch tự đăng ký).
-- Ca nào vướng nghỉ phép, ngày làm cuối hay trùng giờ thì bỏ qua.
CREATE OR REPLACE FUNCTION public._job_dang_ky_lich_co_dinh()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
  r record; e jsonb; d date; m text; q record;
  n_them int; n_bo int; n_nguoi int := 0; tuan text; v_tieude text; v_noidung text;
begin
  if exists (select 1 from public.chotlich where tuan_tu_ngay = t0) then return 0; end if;
  tuan := to_char(t0, 'DD/MM') || ' - ' || to_char(t0 + 6, 'DD/MM');

  for r in select l.manhansu, l.ca, n.tennhansu
           from public.lichcodinh l join public.nhansu n on n.manhansu = l.manhansu
           where l.bat and jsonb_array_length(l.ca) > 0
             and n.vaitro = 'nhan_vien' and n.trangthai = 'hoat_dong' and n.luongtheogio > 0
           order by l.manhansu loop
    -- khoa dong nhan su nhu cac cach xep ca khac
    perform 1 from public.nhansu where manhansu = r.manhansu for update;
    if exists (select 1 from public.dangkycalam
               where manhansu = r.manhansu and ngaylam between t0 and t0 + 6
                 and trangthai <> 'da_huy') then
      continue;
    end if;

    n_them := 0; n_bo := 0;
    for e in select x from jsonb_array_elements(r.ca) x
             order by (x->>'thu')::int, x->>'maca' loop
      d := t0 + (e->>'thu')::int - 1;
      m := e->>'maca';
      if not exists (select 1 from public._ca_theo_ngay(m, d))
         or public._trung_ca(r.manhansu, d, m) then
        n_bo := n_bo + 1;
        continue;
      end if;
      begin
        -- trigger chan ngay nghi phep / sau ngay lam cuoi
        insert into public.dangkycalam (manhansu, maca, ngaylam, trangthai)
        values (r.manhansu, m, d, 'da_dang_ky');
        n_them := n_them + 1;
      exception when others then
        n_bo := n_bo + 1;  -- huy rieng ca nay, cac ca khac van giu
      end;
    end loop;

    if n_them > 0 then
      n_nguoi := n_nguoi + 1;
      insert into public.thongbao (manhansu_nhan, loai, tieude, noidung, tuan_tu_ngay)
      values (r.manhansu, 'lich_co_dinh', 'Đã đăng ký sẵn lịch tuần ' || tuan,
              'Hệ thống đã đăng ký ' || n_them || ' ca theo lịch cố định của bạn'
              || case when n_bo > 0 then ', bỏ qua ' || n_bo || ' ca (nghỉ phép hoặc trùng giờ)' else '' end
              || '. Bạn vẫn sửa được trước khi quản lý chốt lịch.', t0);
      v_tieude := 'Lịch tuần ' || tuan || ' chờ chốt';
      v_noidung := r.tennhansu || ' đã có ' || n_them || ' ca đăng ký tuần ' || tuan || ' (tự động theo lịch cố định).';
      for q in select manhansu from public.nhansu where vaitro = 'quan_ly' loop
        insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung, tuan_tu_ngay)
        values (q.manhansu, r.manhansu, 'dang_ky_lich', v_tieude, v_noidung, t0);
      end loop;
    elsif n_bo > 0 then
      insert into public.thongbao (manhansu_nhan, loai, tieude, noidung, tuan_tu_ngay)
      values (r.manhansu, 'lich_co_dinh', 'Chưa đăng ký được lịch tuần ' || tuan,
              'Không ca nào trong lịch cố định đăng ký được (nghỉ phép hoặc trùng giờ). Hãy tự đăng ký tuần này.', t0);
    end if;
  end loop;
  return n_nguoi;
end;
$function$;

-- ===== Tác vụ hẹn giờ: thứ Hai 08:05 giờ Việt Nam (01:05 UTC) =====
select cron.schedule('dang_ky_lich_co_dinh', '5 1 * * 1', 'select public._job_dang_ky_lich_co_dinh()');

-- ===== Phân quyền =====
revoke all on function _job_dang_ky_lich_co_dinh() from public, anon, authenticated;
revoke all on function _ten_thu(integer) from public, anon, authenticated;
revoke all on function nv_xem_lich_co_dinh(text,text) from public, anon, authenticated;
grant execute on function nv_xem_lich_co_dinh(text,text) to anon;
grant execute on function nv_xem_lich_co_dinh(text,text) to authenticated;
revoke all on function nv_luu_lich_co_dinh(text,text,jsonb) from public, anon, authenticated;
grant execute on function nv_luu_lich_co_dinh(text,text,jsonb) to anon;
grant execute on function nv_luu_lich_co_dinh(text,text,jsonb) to authenticated;
revoke all on function nv_bat_lich_co_dinh(text,text,boolean) from public, anon, authenticated;
grant execute on function nv_bat_lich_co_dinh(text,text,boolean) to anon;
grant execute on function nv_bat_lich_co_dinh(text,text,boolean) to authenticated;
