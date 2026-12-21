-- ====================================================================
-- 16_sua_loi_luong_va_cham_cong.sql
-- NÂNG CẤP database ĐANG DÙNG. Chạy sau file 15, cả file một lần.
--   1. Không đánh dấu đã trả khi còn ca chưa chấm ra
--   2. Vắng cả tuần thì không có phụ cấp, kể cả khi tuần đã lưu
--   3. Không trả lương khi tổng bị âm
--   4. Ca tối chấm ra được sau nửa đêm (vẫn trong hạn 4 giờ)
--   5. Không chấm ra được khi tuần đã trả lương
--   6. Đổi email phải vừa đăng nhập trong 10 phút
--   7. Đặt lại mật khẩu: chặn 123456, mở khóa đăng nhập ngay
--   8. Bỏ ca đã chốt thì báo cho nhân viên
-- Chỉ thay nội dung 7 hàm, không đổi bảng, không xóa dữ liệu. Tuần đã trả
-- lương giữ nguyên số. Chạy lại vẫn an toàn.
-- Dựng database MỚI thì không cần file này.
-- ====================================================================
begin;
set local search_path = public, extensions;

CREATE OR REPLACE FUNCTION public._tinh_luong_tuan(p_manhansu integer, t0 date, OUT gio_dukien numeric, OUT tien_dukien numeric, OUT so_ca_dukien integer, OUT gio numeric, OUT tien_ca numeric, OUT so_ca integer, OUT so_ngay integer, OUT phucap numeric, OUT thuong numeric, OUT phat numeric, OUT tong_dukien numeric, OUT tong numeric, OUT trangthai text, OUT ghichu text)
 RETURNS record
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  l public.luongtuan; n public.nhansu;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  -- TUAN DA TRA: dung dung so lieu da luu luc tra, khong tinh lai
  select * into l from public.luongtuan
  where manhansu = p_manhansu and tuan_tu_ngay = t0;
  if found and l.trangthai = 'da_tra' and l.chot_luong is not null then
    select x.gio_dukien, x.tien_dukien, x.so_ca_dukien, x.gio, x.tien_ca, x.so_ca, x.so_ngay,
           x.phucap, x.thuong, x.phat, x.tong_dukien, x.tong, x.trangthai, x.ghichu
      into gio_dukien, tien_dukien, so_ca_dukien, gio, tien_ca, so_ca, so_ngay,
           phucap, thuong, phat, tong_dukien, tong, trangthai, ghichu
    from jsonb_to_record(l.chot_luong) as x(
      gio_dukien numeric, tien_dukien numeric, so_ca_dukien int, gio numeric, tien_ca numeric,
      so_ca int, so_ngay int, phucap numeric, thuong numeric, phat numeric,
      tong_dukien numeric, tong numeric, trangthai text, ghichu text);
    return;
  end if;

  select * into n from public.nhansu where manhansu = p_manhansu;

  -- LUONG DU KIEN: tinh theo lich lam DA CHOT trong tuan (chotlich).
  select coalesce(sum(extract(epoch from (ca.gioketthuc - ca.giobatdau)) / 3600.0), 0),
         coalesce(sum(round(extract(epoch from (ca.gioketthuc - ca.giobatdau)) / 3600.0
                             * coalesce(nullif(cc.luonggio_luc_lam, 0), n.luongtheogio)
                             * coalesce(cc.hesoca_luc_lam, ca.hesoca))), 0),
         count(*)
    into gio_dukien, tien_dukien, so_ca_dukien
  from public.dangkycalam d
  join public.calam ca on ca.maca = d.maca
  left join public.chamcong cc on cc.madangky = d.madangky
  where d.manhansu = p_manhansu
    and d.ngaylam between t0 and t0 + 6
    and d.trangthai = 'da_chot';

  -- LUONG THUC TE: tinh theo gio cham cong that.
  select coalesce(sum(c.sogiolam), 0),
         coalesce(sum(round(c.sogiolam * coalesce(nullif(c.luonggio_luc_lam, 0), n.luongtheogio)
                             * coalesce(c.hesoca_luc_lam, ca.hesoca))), 0),
         count(*) filter (where c.sogiolam > 0),
         count(distinct d.ngaylam) filter (where c.sogiolam > 0)
    into gio, tien_ca, so_ca, so_ngay
  from public.dangkycalam d
  join public.calam ca on ca.maca = d.maca
  join public.chamcong c on c.madangky = d.madangky
  where d.manhansu = p_manhansu
    and d.ngaylam between t0 and t0 + 6
    and d.trangthai <> 'da_huy';

  select * into l from public.luongtuan
  where manhansu = p_manhansu and tuan_tu_ngay = t0;

  if found then
    phucap := l.phucap; thuong := l.thuong; phat := l.phat;
    trangthai := l.trangthai; ghichu := l.ghichu;
  else
    phucap := n.phucap;
    thuong := 0; phat := 0; trangthai := null; ghichu := null;
  end if;

  -- Phu cap (mac dinh hay sua tay): co di lam thi moi co.
  -- Tuan chua het thi tam tinh theo lich da chot
  if not (so_ca > 0 or (so_ca_dukien > 0 and t0 + 6 >= homnay)) then
    phucap := 0;
  end if;

  tong_dukien := tien_dukien + phucap + thuong - phat;
  tong := tien_ca + phucap + thuong - phat;
end;
$function$;

CREATE OR REPLACE FUNCTION public.ql_dat_luongtuan(p_sdt text, p_password text, p_manhansu integer, p_tuan_tu_ngay date, p_phucap numeric DEFAULT NULL::numeric, p_thuong numeric DEFAULT NULL::numeric, p_phat numeric DEFAULT NULL::numeric, p_ghichu text DEFAULT NULL::text, p_da_tra boolean DEFAULT NULL::boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; t public.nhansu; t0 date; cu public.luongtuan;
  v_phucap numeric; v_thuong numeric; v_phat numeric; v_ghichu text; v_trangthai text;
  r record; n_thieu integer;
  homnay date := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('admin', 'quan_ly') then
    raise exception 'Chi quan ly hoac admin moi duoc dung chuc nang nay';
  end if;
  select * into t from public.nhansu where manhansu = p_manhansu;
  if t.manhansu is null then raise exception 'Khong tim thay nhan su'; end if;
  if t.manhansu = u.manhansu then
    raise exception 'Khong duoc tu sua luong cua minh, hay nho nguoi khac';
  end if;
  if p_tuan_tu_ngay is null then raise exception 'Thieu tuan can sua'; end if;
  t0 := date_trunc('week', p_tuan_tu_ngay::timestamp)::date;
  if t.vaitro <> 'nhan_vien' and not public._co_luong(t.manhansu, t0, t0 + 6) then
    raise exception 'Chi dieu chinh luong cho nhan vien';
  end if;

  if p_phucap is not null and p_phucap < 0 then raise exception 'Phu cap khong hop le'; end if;
  if p_thuong is not null and p_thuong < 0 then raise exception 'Thuong khong hop le'; end if;
  if p_phat is not null and p_phat < 0 then raise exception 'Phat khong hop le'; end if;

  select * into cu from public.luongtuan
  where manhansu = p_manhansu and tuan_tu_ngay = t0 for update;

  if found and cu.trangthai = 'da_tra' then
    raise exception 'Tuan nay da tra luong va da khoa, admin phai mo lai truoc khi sua';
  end if;
  if p_da_tra is true and t0 + 6 >= homnay then
    raise exception 'Tuan nay chua ket thuc, chua danh dau da tra duoc';
  end if;

  -- App luon gui lai muc phu cap dang hien. Bang muc dang hien nghia la quan ly
  -- khong sua, khi do giu muc goc (khong ghi 0 chi vi nhan vien chua di lam)
  select * into r from public._tinh_luong_tuan(p_manhansu, t0);
  if p_phucap = r.phucap then
    p_phucap := null;
  elsif p_phucap > 0 and r.so_ca = 0 and t0 + 6 < homnay then
    raise exception 'Tuan nay nhan vien khong di lam nen khong co phu cap, neu muon cho them hay ghi vao Thuong';
  end if;

  if cu.maluongtuan is not null then
    v_phucap := coalesce(p_phucap, cu.phucap);
    v_thuong := coalesce(p_thuong, cu.thuong);
    v_phat := coalesce(p_phat, cu.phat);
    v_ghichu := coalesce(p_ghichu, cu.ghichu);
    v_trangthai := coalesce(case when p_da_tra is null then null
                                  when p_da_tra then 'da_tra' else 'chua_tra' end,
                             cu.trangthai);
  else
    v_phucap := coalesce(p_phucap, t.phucap);
    v_thuong := coalesce(p_thuong, 0);
    v_phat := coalesce(p_phat, 0);
    v_ghichu := p_ghichu;
    v_trangthai := case when p_da_tra is true then 'da_tra' else 'chua_tra' end;
  end if;

  insert into public.luongtuan (manhansu, tuan_tu_ngay, phucap, thuong, phat, ghichu, trangthai)
  values (p_manhansu, t0, v_phucap, v_thuong, v_phat, v_ghichu, v_trangthai)
  on conflict (manhansu, tuan_tu_ngay) do update
    set phucap = excluded.phucap, thuong = excluded.thuong, phat = excluded.phat,
        ghichu = excluded.ghichu, trangthai = excluded.trangthai;

  -- Tra luong: luu lai toan bo so lieu cua tuan va ghi nhat ky
  if v_trangthai = 'da_tra' then
    -- Con ca quen cham ra thi ca do dang tinh 0 dong, tra luong luc nay la tra thieu
    select count(*) into n_thieu
    from public.dangkycalam d join public.chamcong c on c.madangky = d.madangky
    where d.manhansu = p_manhansu and d.ngaylam between t0 and t0 + 6
      and d.trangthai <> 'da_huy' and c.giovao is not null and c.giora is null;
    if n_thieu > 0 then
      raise exception 'Con % ca chua cham cong ra trong tuan nay, hay sua cong truoc khi tra luong', n_thieu;
    end if;

    select * into r from public._tinh_luong_tuan(p_manhansu, t0);
    if r.tong < 0 then
      raise exception 'Tong luong dang am (% dong), hay giam tien phat truoc khi tra luong', r.tong;
    end if;
    update public.luongtuan set chot_luong = to_jsonb(r)
    where manhansu = p_manhansu and tuan_tu_ngay = t0;
    insert into public.luongtuan_nhatky (manhansu, tuan_tu_ngay, hanhdong, manhansu_lam, tong, lydo)
    values (p_manhansu, t0, 'da_tra', u.manhansu, r.tong, v_ghichu);
  end if;
end;
$function$;

CREATE OR REPLACE FUNCTION public.nv_ca_hom_nay(p_sdt text, p_password text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; v_hom_nay date; v_bay_gio timestamp := now() at time zone 'Asia/Ho_Chi_Minh';
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  v_hom_nay := (now() at time zone 'Asia/Ho_Chi_Minh')::date;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'madangky', d.madangky,
             'maca', d.maca,
             'ngaylam', d.ngaylam,
             'giobatdau', c.giobatdau,
             'gioketthuc', c.gioketthuc,
             'machamcong', ch.machamcong,
             'giovao', ch.giovao,
             'giora', ch.giora,
             'sogiolam', ch.sogiolam,
             'trangthai', ch.trangthai)
           order by d.ngaylam, c.giobatdau)
    from public.dangkycalam d
    join public.calam c on c.maca = d.maca
    left join public.chamcong ch on ch.madangky = d.madangky
    where d.manhansu = u.manhansu
      and d.trangthai = 'da_chot'
      and (d.ngaylam = v_hom_nay
           -- Ca toi hom qua da vao ma chua ra, con trong han 4 gio sau khi het ca
           or (d.ngaylam = v_hom_nay - 1 and ch.giovao is not null and ch.giora is null
               and v_bay_gio <= d.ngaylam + c.gioketthuc + interval '4 hours'))
  ), '[]'::jsonb);
end;
$function$;

CREATE OR REPLACE FUNCTION public.nv_cham_cong_ra(p_sdt text, p_password text, p_madangky integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; d public.dangkycalam; c public.calam; ch public.chamcong;
  v_gio_now time; v_tt text; v_sogio numeric(4,2);
  v_ra_tinh time;  -- gio ra dung de tinh cong
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;

  v_gio_now := (now() at time zone 'Asia/Ho_Chi_Minh')::time;

  select * into d from public.dangkycalam where madangky = p_madangky;
  if not found or d.manhansu <> u.manhansu then
    raise exception 'Khong tim thay ca lam cua ban';
  end if;

  select * into ch from public.chamcong where madangky = p_madangky for update;
  if not found or ch.giovao is null then
    raise exception 'Ban chua cham cong vao ca nay';
  end if;
  if ch.giora is not null then
    raise exception 'Ban da cham cong ra ca nay roi';
  end if;

  if exists (select 1 from public.luongtuan
             where manhansu = d.manhansu and trangthai = 'da_tra'
               and tuan_tu_ngay = date_trunc('week', d.ngaylam::timestamp)::date) then
    raise exception 'Tuan nay da tra luong, hay nho quan ly kiem tra lai';
  end if;

  select * into c from public.calam where maca = d.maca;

  -- Qua 4 gio sau khi het ca thi gio ra khong con dang tin, phai nho quan ly sua
  if (now() at time zone 'Asia/Ho_Chi_Minh') > d.ngaylam + c.gioketthuc + interval '4 hours' then
    raise exception 'Da qua han cham cong ra, hay nho quan ly sua cong';
  end if;

  -- Cham ra sau nua dem thi coi nhu o lai den het ca
  v_ra_tinh := case when (now() at time zone 'Asia/Ho_Chi_Minh')::date > d.ngaylam
                    then c.gioketthuc else v_gio_now end;
  -- Chi tinh gio trong khung ca: den som hay ve tre khong cong them tien,
  -- va hai ca lien nhau khong bi tinh trung gio
  v_sogio := public._gio_trong_ca(ch.giovao, v_ra_tinh, c.giobatdau, c.gioketthuc);

  -- Da di muon tu luc vao thi giu nguyen; chi ha thanh ve_som neu dang dung_gio
  v_tt := ch.trangthai;
  if v_tt = 'dung_gio' and v_ra_tinh < (c.gioketthuc - interval '15 minutes') then
    v_tt := 've_som';
  end if;

  update public.chamcong
  set giora = v_gio_now, sogiolam = v_sogio, trangthai = v_tt
  where madangky = p_madangky;

  return jsonb_build_object('ok', true, 'trangthai', v_tt,
                             'giora', v_gio_now, 'sogiolam', v_sogio);
end;
$function$;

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

CREATE OR REPLACE FUNCTION public.ql_luu_xoa_ca(p_sdt text, p_password text, p_ds integer[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; d public.dangkycalam; id int; n int := 0;
  t0 date := date_trunc('week', (now() at time zone 'Asia/Ho_Chi_Minh'))::date + 7;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro <> 'quan_ly' then raise exception 'Chi quan ly moi duoc phan cong ca'; end if;

  foreach id in array coalesce(p_ds, '{}') loop
    select * into d from public.dangkycalam where madangky = id for update;
    if d.madangky is null or d.trangthai = 'da_huy' then continue; end if;  -- da bi xoa truoc do
    if d.ngaylam < t0 or d.ngaylam > t0 + 6 then
      raise exception 'Chi sua duoc lich tuan sau';
    end if;
    if exists (select 1 from public.chamcong where madangky = d.madangky) then
      raise exception 'Ca nay da co cham cong, khong the bo';
    end if;
    update public.dangkycalam set trangthai = 'da_huy' where madangky = d.madangky;
    update public.yeucaudoica set trangthai = 'tu_choi', ngayphanhoi = now()
    where madangky = d.madangky and trangthai in ('cho_nguoi_nhan', 'cho_duyet');
    if d.trangthai = 'da_chot' then   -- nhan vien da thay lich chot nen phai bao
      insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
      values (d.manhansu, u.manhansu, 'thong_bao', 'Ca làm của bạn đã bị hủy',
              public._ten_ca(d.maca) || ' ngày ' || to_char(d.ngaylam, 'DD/MM')
              || ' đã được quản lý bỏ khỏi lịch.');
    end if;
    n := n + 1;
  end loop;
  return jsonb_build_object('ok', true, 'so_ca_xoa', n);
end;
$function$;

commit;

notify pgrst, 'reload schema';
