-- ====================================================================
-- 09_cham_cong_va_sua_cong.sql
-- Chấm công vào, ra và sửa công
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Ca hôm nay của mình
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
             'giobatdau', d.ca_batdau,
             'gioketthuc', d.ca_ketthuc,
             'machamcong', ch.machamcong,
             'giovao', ch.giovao,
             'giora', ch.giora,
             'sogiolam', ch.sogiolam,
             'trangthai', ch.trangthai)
           order by d.ngaylam, d.ca_batdau)
    from public.dangkycalam d
    left join public.chamcong ch on ch.madangky = d.madangky
    where d.manhansu = u.manhansu
      and d.trangthai = 'da_chot'
      and (d.ngaylam = v_hom_nay
           -- Ca toi hom qua da vao ma chua ra, con trong han 4 gio sau khi het ca
           or (d.ngaylam = v_hom_nay - 1 and ch.giovao is not null and ch.giora is null
               and v_bay_gio <= d.ngaylam + d.ca_ketthuc + interval '4 hours'))
  ), '[]'::jsonb);
end;
$function$;

-- Chấm vào, sớm tối đa 15 phút
CREATE OR REPLACE FUNCTION public.nv_cham_cong_vao(p_sdt text, p_password text, p_madangky integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; d public.dangkycalam; c public.calam;
  v_hom_nay date; v_gio_now time; v_tt text; v_moi boolean;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;

  if u.luongtheogio <= 0 then
    raise exception 'Ban chua co luong gio, hay bao quan ly truoc khi cham cong';
  end if;
  v_hom_nay := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_gio_now := (now() at time zone 'Asia/Ho_Chi_Minh')::time;

  select * into d from public.dangkycalam where madangky = p_madangky;
  if not found or d.manhansu <> u.manhansu then
    raise exception 'Khong tim thay ca lam cua ban';
  end if;
  if d.trangthai <> 'da_chot' then
    raise exception 'Ca nay chua duoc chot lich, khong the cham cong';
  end if;
  if d.ngaylam <> v_hom_nay then
    raise exception 'Chi cham cong duoc dung ngay lam viec';
  end if;

  c.giobatdau := d.ca_batdau; c.gioketthuc := d.ca_ketthuc;  -- gio ca luc xep
  -- Chi cho vao ca som toi da 15 phut (doi so nay neu quan muon khac)
  if (v_hom_nay + v_gio_now) < (d.ngaylam + c.giobatdau - interval '15 minutes') then
    raise exception 'Chua den gio cham cong, chi duoc vao ca som toi da 15 phut';
  end if;
  -- Ca da ket thuc thi khong cham vao duoc nua
  if v_gio_now >= c.gioketthuc then
    raise exception 'Ca nay da ket thuc, hay nho quan ly sua cong';
  end if;
  v_tt := case when v_gio_now > (c.giobatdau + interval '15 minutes')
               then 'di_muon' else 'dung_gio' end;

  insert into public.chamcong (madangky, giovao, trangthai)
  values (p_madangky, v_gio_now, v_tt)
  on conflict (madangky) do nothing;
  v_moi := found;

  if not v_moi then
    raise exception 'Ban da cham cong vao ca nay roi';
  end if;

  return jsonb_build_object('ok', true, 'trangthai', v_tt, 'giovao', v_gio_now);
end;
$function$;

-- Chấm ra, muộn nhất 4 giờ sau khi hết ca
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

  c.giobatdau := d.ca_batdau; c.gioketthuc := d.ca_ketthuc;  -- gio ca luc xep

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

-- Bảng chấm công theo ngày
CREATE OR REPLACE FUNCTION public.ql_cham_cong_ngay(p_sdt text, p_password text, p_ngay date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare u public.nhansu; v_ngay date; v_hom_nay date;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then
    raise exception 'Chi quan ly hoac admin moi duoc xem';
  end if;

  v_hom_nay := (now() at time zone 'Asia/Ho_Chi_Minh')::date;
  v_ngay := coalesce(p_ngay, v_hom_nay);

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'madangky', d.madangky,
             'manhansu', n.manhansu,
             'ten', n.tennhansu,
             'maca', d.maca,
             'giobatdau', d.ca_batdau,
             'gioketthuc', d.ca_ketthuc,
             'giovao', ch.giovao,
             'giora', ch.giora,
             'sogiolam', ch.sogiolam,
             'chua_chot', d.trangthai = 'da_dang_ky',
             'da_tra', exists (select 1 from public.luongtuan l where l.manhansu = d.manhansu
                and l.tuan_tu_ngay = date_trunc('week', d.ngaylam::timestamp)::date and l.trangthai = 'da_tra'),
             'sua', (select jsonb_build_object('nguoi', m.tennhansu, 'lydo', s.lydo, 'luc', s.sua_luc)
                     from public.chamcong_sua s left join public.nhansu m on m.manhansu = s.manhansu_sua
                     where s.madangky = d.madangky order by s.masua desc limit 1),
             'trangthai', coalesce(ch.trangthai,
               case when v_ngay < v_hom_nay then 'vang' else null end))
           order by d.ca_batdau, n.tennhansu)
    from public.dangkycalam d
    join public.nhansu n on n.manhansu = d.manhansu
    left join public.chamcong ch on ch.madangky = d.madangky
    where d.ngaylam = v_ngay
      and (d.trangthai = 'da_chot'
           -- ca quen chot da qua: hien de quan ly sua cong
           or (d.trangthai = 'da_dang_ky' and d.ngaylam + d.ca_batdau <= (now() at time zone 'Asia/Ho_Chi_Minh')))
  ), '[]'::jsonb);
end;
$function$;

-- Các ca quên chấm ra trong 60 ngày
CREATE OR REPLACE FUNCTION public.ql_ds_quen_cham_ra(p_sdt text, p_password text)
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
  return coalesce((
    select jsonb_agg(jsonb_build_object('madangky', d.madangky, 'ten', n.tennhansu,
             'ngaylam', d.ngaylam, 'maca', d.maca, 'giovao', ch.giovao)
           order by d.ngaylam desc, n.tennhansu)
    from public.chamcong ch
    join public.dangkycalam d on d.madangky = ch.madangky
    join public.nhansu n on n.manhansu = d.manhansu
    where ch.giora is null and d.trangthai = 'da_chot'
      and d.ngaylam < (now() at time zone 'Asia/Ho_Chi_Minh')::date
      and d.ngaylam > (now() at time zone 'Asia/Ho_Chi_Minh')::date - 60
  ), '[]'::jsonb);
end;
$function$;

-- Sửa công có lý do và nhật ký, chặn tuần đã trả lương
CREATE OR REPLACE FUNCTION public.ql_sua_cham_cong(p_sdt text, p_password text, p_madangky integer, p_giovao time without time zone, p_giora time without time zone, p_lydo text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
declare
  u public.nhansu; d public.dangkycalam; c public.calam; cu public.chamcong;
  v_ly text := trim(coalesce(p_lydo, ''));
  v_bay_gio timestamp := now() at time zone 'Asia/Ho_Chi_Minh';
  v_gio numeric(4,2); v_tt text;
begin
  u := public._auth_nhansu(p_sdt, p_password);
  if u.manhansu is null then raise exception 'Sai thong tin dang nhap'; end if;
  if u.vaitro not in ('quan_ly', 'admin') then
    raise exception 'Chi quan ly hoac admin moi duoc sua cong';
  end if;

  select * into d from public.dangkycalam where madangky = p_madangky for update;
  -- Ca chua chot nhung da qua (quan ly quen chot) van sua cong duoc, sua xong thi coi nhu da chot
  if not found or d.trangthai = 'da_huy'
     or (d.trangthai = 'da_dang_ky' and d.ngaylam + d.ca_batdau > v_bay_gio) then
    raise exception 'Khong tim thay ca nay, hoac ca chua chot va chua bat dau';
  end if;
  if d.manhansu = u.manhansu then
    raise exception 'Khong duoc tu sua cong cua minh, hay nho nguoi khac';
  end if;
  if p_giovao is null or p_giora is null then raise exception 'Phai nhap du gio vao va gio ra'; end if;
  if p_giora <= p_giovao then raise exception 'Gio ra phai sau gio vao'; end if;
  if d.ngaylam + p_giora > v_bay_gio then raise exception 'Gio ra khong duoc o tuong lai'; end if;
  if length(v_ly) < 5 then raise exception 'Hay ghi ly do (it nhat 5 ky tu)'; end if;
  if length(v_ly) > 300 then raise exception 'Ly do toi da 300 ky tu'; end if;
  if exists (select 1 from public.luongtuan
             where manhansu = d.manhansu and trangthai = 'da_tra'
               and tuan_tu_ngay = date_trunc('week', d.ngaylam::timestamp)::date) then
    raise exception 'Tuan nay da tra luong, khong sua cong duoc nua';
  end if;

  c.giobatdau := d.ca_batdau; c.gioketthuc := d.ca_ketthuc;  -- gio ca luc xep
  select * into cu from public.chamcong where madangky = d.madangky for update;
  if cu.machamcong is null and (select luongtheogio from public.nhansu where manhansu = d.manhansu) <= 0 then
    raise exception 'Nhan vien nay chua co luong gio, hay dat luong truoc khi sua cong';
  end if;

  v_gio := public._gio_trong_ca(p_giovao, p_giora, c.giobatdau, c.gioketthuc);
  if v_gio <= 0 then raise exception 'Gio vao va gio ra phai nam trong khung gio cua ca'; end if;
  v_tt := case when p_giovao > c.giobatdau + interval '15 minutes' then 'di_muon'
               when p_giora < c.gioketthuc - interval '15 minutes' then 've_som'
               else 'dung_gio' end;

  insert into public.chamcong (madangky, giovao, giora, sogiolam, trangthai)
  values (d.madangky, p_giovao, p_giora, v_gio, v_tt)
  on conflict (madangky) do update
    set giovao = excluded.giovao, giora = excluded.giora,
        sogiolam = excluded.sogiolam, trangthai = excluded.trangthai;

  update public.dangkycalam set trangthai = 'da_chot' where madangky = d.madangky and trangthai = 'da_dang_ky';

  insert into public.chamcong_sua
    (madangky, manhansu_sua, giovao_cu, giora_cu, giovao_moi, giora_moi, lydo)
  values (d.madangky, u.manhansu, cu.giovao, cu.giora, p_giovao, p_giora, v_ly);

  insert into public.thongbao (manhansu_nhan, manhansu_gui, loai, tieude, noidung)
  values (d.manhansu, u.manhansu, 'thong_bao', 'Công của bạn đã được sửa',
          public._ten_ca(d.maca) || ' ngày ' || to_char(d.ngaylam, 'DD/MM') || ': '
          || to_char(p_giovao, 'HH24:MI') || ' - ' || to_char(p_giora, 'HH24:MI')
          || ' (' || v_gio || ' giờ). Lý do: ' || v_ly);

  return jsonb_build_object('ok', true, 'sogiolam', v_gio, 'trangthai', v_tt);
end;
$function$;

-- Trigger: lưu lương giờ và hệ số tại lúc chấm công
CREATE OR REPLACE FUNCTION public._chot_muc_luong_cham_cong()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
begin
  select n.luongtheogio, d.ca_heso into new.luonggio_luc_lam, new.hesoca_luc_lam
  from public.dangkycalam d
  join public.nhansu n on n.manhansu = d.manhansu
  where d.madangky = new.madangky;
  return new;
end;
$function$;

-- Số giờ được tính công: chỉ phần nằm trong khung giờ của ca
CREATE OR REPLACE FUNCTION public._gio_trong_ca(p_vao time, p_ra time, p_batdau time, p_ketthuc time)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public', 'extensions'
AS $function$
  select round(greatest(0, extract(epoch from (least(p_ra, p_ketthuc) - greatest(p_vao, p_batdau))) / 3600.0), 2);
$function$;

-- Gắn trigger
CREATE TRIGGER trg_chot_muc_luong BEFORE INSERT ON public.chamcong FOR EACH ROW EXECUTE FUNCTION _chot_muc_luong_cham_cong();
