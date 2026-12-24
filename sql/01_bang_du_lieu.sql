-- ====================================================================
-- 01_bang_du_lieu.sql
-- Bảng, khóa, chỉ mục và RLS
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

create extension if not exists pgcrypto with schema extensions;  -- băm mật khẩu
create extension if not exists pg_net;   -- gửi email
create extension if not exists pg_cron;  -- tác vụ hẹn giờ

-- Ca làm đang dùng
create table public.calam (
  maca character varying(20) not null,
  giobatdau time without time zone not null,
  gioketthuc time without time zone not null,
  hesoca numeric(3,2) default 1.00 not null,
  hoat_dong boolean default true not null,
  so_nguoi_toi_thieu integer default 1 not null
);

-- Đề xuất đổi ca, chờ ngày áp dụng
create table public.calam_dexuat (
  mathaydoi bigint generated always as identity not null,
  dot integer not null,
  maca character varying(20) not null,
  xoa boolean default false not null,
  giobatdau time without time zone,
  gioketthuc time without time zone,
  hesoca numeric(3,2),
  hieuluc_tu date not null,
  da_ap_dung boolean default false not null,
  manhansu_tao integer,
  ngay_tao timestamp with time zone default now() not null
);

-- Cấu hình: giờ mở cửa, email, giới hạn xếp lịch
create table public.cauhinh (
  khoa text not null,
  giatri text default ''::text not null
);

-- Giờ vào, giờ ra từng ca
create table public.chamcong (
  machamcong integer generated always as identity not null,
  madangky integer not null,
  giovao time without time zone,
  giora time without time zone,
  sogiolam numeric(4,2),
  trangthai character varying(20),
  luonggio_luc_lam numeric(10,0),
  hesoca_luc_lam numeric(3,2)
);

-- Nhật ký sửa công
create table public.chamcong_sua (
  masua bigint generated always as identity not null,
  madangky integer not null,
  manhansu_sua integer,
  giovao_cu time without time zone,
  giora_cu time without time zone,
  giovao_moi time without time zone not null,
  giora_moi time without time zone not null,
  lydo character varying(300) not null,
  sua_luc timestamp with time zone default now() not null
);

-- Các tuần đã chốt lịch
create table public.chotlich (
  tuan_tu_ngay date not null,
  ngaychot timestamp with time zone default now() not null,
  manhansu_chot integer
);

-- Ca đã đăng ký hoặc được xếp
create table public.dangkycalam (
  madangky integer generated always as identity not null,
  manhansu integer not null,
  maca character varying(20) not null,
  ngaydangky timestamp with time zone default now() not null,
  ngaylam date not null,
  trangthai character varying(20) default 'da_dang_ky'::character varying not null,
  tu_dong boolean default false not null,
  ca_batdau time without time zone not null,   -- giờ ca lúc xếp, trigger tự điền
  ca_ketthuc time without time zone not null,
  ca_heso numeric(3,2) not null
);

-- Đếm số lần đăng nhập sai
create table public.dangnhap_that_bai (
  sdt text not null,
  so_lan_sai integer default 0 not null,
  lan_sai_cuoi timestamp with time zone,
  khoa_den timestamp with time zone
);

-- Phụ cấp, thưởng, phạt theo tuần
create table public.luongtuan (
  maluongtuan bigint generated always as identity not null,
  manhansu integer not null,
  tuan_tu_ngay date not null,
  phucap numeric(10,0),  -- null: dùng phụ cấp mặc định của tuần
  thuong numeric(10,0) default 0 not null,
  phat numeric(10,0) default 0 not null,
  ghichu character varying(255),
  trangthai character varying(20) default 'chua_tra'::character varying not null,
  chot_luong jsonb  -- số liệu lương lưu lại lúc trả, null nếu chưa trả
);

-- Mã xác nhận gửi qua email
create table public.maxacnhan (
  id bigint generated always as identity not null,
  loai character varying(20) not null,
  manhansu integer not null,
  email character varying(120) not null,
  mahash text not null,
  hethan timestamp with time zone not null,
  solan_sai integer default 0 not null,
  dadung boolean default false not null,
  ngaytao timestamp with time zone default now() not null
);

-- Đơn nghỉ phép
create table public.nghiphep (
  manghiphep bigint generated always as identity not null,
  manhansu integer not null,
  tungay date not null,
  denngay date not null,
  lydo character varying(300) not null,
  trangthai character varying(20) default 'cho_duyet'::character varying not null,
  ngaygui timestamp with time zone default now() not null,
  ngayxuly timestamp with time zone,
  manhansu_xuly integer,
  ghichu_xuly character varying(300)
);

-- Nhân sự và tài khoản
create table public.nhansu (
  manhansu integer generated always as identity not null,
  tennhansu character varying(100) not null,
  gioitinh character varying(10),
  sdt character varying(11) not null,
  hashpassword character varying(255) not null,
  vaitro character varying(20) default 'nhan_vien'::character varying not null,
  luongtheogio numeric(10,0) not null,
  phucap numeric(10,0) default 0 not null,
  ngayvaolam date not null,
  ngaybonhiem date,
  phaidoimk boolean default false not null,
  trangthai character varying(10) default 'hoat_dong'::character varying not null,
  ngayvohieu timestamp with time zone,
  email character varying(120),
  ngay_cuoi_lam date
);

-- Mã phiên đăng nhập
create table public.phien_dangnhap (
  token text not null,
  manhansu integer not null,
  tao_luc timestamp with time zone default now() not null,
  het_han timestamp with time zone not null
);

-- Quy định xếp lịch từng người
create table public.quydinh_xeplich (
  manhansu integer not null,
  gio_toi_da_tuan numeric(5,2),
  cho_phep_ca_gay boolean default true not null,
  cho_phep_xuyen_ca boolean default true not null,
  cap_nhat_luc timestamp with time zone default now() not null
);

-- [19] Lịch cố định của nhân viên: các (thứ, ca) muốn làm mỗi tuần.
-- bat = true thì sáng thứ Hai hệ thống tự đăng ký tuần sau theo lịch này.
create table public.lichcodinh (
  manhansu integer not null,
  ca jsonb default '[]'::jsonb not null,
  bat boolean default true not null,
  cap_nhat_luc timestamp with time zone default now() not null
);

-- Thông báo trong app
create table public.thongbao (
  mathongbao bigint generated always as identity not null,
  manhansu_nhan integer not null,
  manhansu_gui integer,
  loai character varying(30) not null,
  tieude character varying(150) not null,
  noidung text,
  tuan_tu_ngay date,
  ngaytao timestamp with time zone default now() not null,
  dadoc boolean default false not null
);

-- Yêu cầu sửa lịch
create table public.yeucauchinhsua (
  mayeucau bigint generated always as identity not null,
  manhansu integer not null,
  tuan_tu_ngay date not null,
  noidung text not null,
  trangthai character varying(20) default 'cho_xu_ly'::character varying not null,
  ngaygui timestamp with time zone default now() not null
);

-- Yêu cầu pass ca
create table public.yeucaudoica (
  mayeucau integer generated always as identity not null,
  madangky integer not null,
  mansyeucau integer not null,
  mansthaythe integer not null,
  ngaygui timestamp with time zone default now() not null,
  ngaydoi date not null,
  lydo character varying(255),
  trangthai character varying(20) default 'cho_nguoi_nhan'::character varying not null,
  ngayphanhoi timestamp with time zone
);

-- Yêu cầu cấp lại mật khẩu
create table public.yeucaumatkhau (
  mayeucau bigint generated always as identity not null,
  manhansu integer not null,
  ghichu character varying(200),
  trangthai character varying(20) default 'cho_xu_ly'::character varying not null,
  ngaygui timestamp with time zone default now() not null,
  ngayxuly timestamp with time zone,
  manhansu_xuly integer
);

-- Yêu cầu xóa tài khoản
create table public.yeucauxoa (
  mayeucau bigint generated always as identity not null,
  manhansu_muctieu integer,
  ten_muctieu character varying(100) not null,
  sdt_muctieu character varying(11) not null,
  manhansu_gui integer,
  lydo character varying(300) not null,
  trangthai character varying(20) default 'cho_xu_ly'::character varying not null,
  ngaygui timestamp with time zone default now() not null,
  ngayxuly timestamp with time zone,
  manhansu_xuly integer,
  ghichu_xuly character varying(300)
);

-- ---------- KHÓA CHÍNH, RÀNG BUỘC ----------
alter table public.calam add constraint calam_hesoca_check CHECK ((hesoca > (0)::numeric));
alter table public.calam add constraint calam_pkey PRIMARY KEY (maca);
alter table public.calam add constraint calam_so_nguoi_toi_thieu_check CHECK ((so_nguoi_toi_thieu > 0));
alter table public.calam_dexuat add constraint calam_dexuat_du_lieu CHECK ((xoa OR ((giobatdau IS NOT NULL) AND (gioketthuc IS NOT NULL) AND (hesoca IS NOT NULL) AND (hesoca > (0)::numeric) AND (giobatdau < gioketthuc))));
alter table public.calam_dexuat add constraint calam_dexuat_hieuluc_thuhai CHECK ((EXTRACT(isodow FROM hieuluc_tu) = (1)::numeric));
alter table public.calam_dexuat add constraint calam_dexuat_pkey PRIMARY KEY (mathaydoi);
alter table public.cauhinh add constraint cauhinh_pkey PRIMARY KEY (khoa);
alter table public.chamcong add constraint chamcong_pkey PRIMARY KEY (machamcong);
alter table public.chamcong add constraint chamcong_sogiolam_check CHECK ((sogiolam >= (0)::numeric));
alter table public.chamcong add constraint chamcong_trangthai_check CHECK (((trangthai)::text = ANY ((ARRAY['dung_gio'::character varying, 'di_muon'::character varying, 've_som'::character varying, 'vang'::character varying])::text[])));
alter table public.chamcong add constraint uq_chamcong_madangky UNIQUE (madangky);
alter table public.chamcong_sua add constraint chamcong_sua_pkey PRIMARY KEY (masua);
alter table public.chotlich add constraint chotlich_pkey PRIMARY KEY (tuan_tu_ngay);
alter table public.dangkycalam add constraint dangkycalam_pkey PRIMARY KEY (madangky);
alter table public.dangkycalam add constraint dangkycalam_trangthai_check CHECK (((trangthai)::text = ANY ((ARRAY['da_dang_ky'::character varying, 'da_chot'::character varying, 'da_huy'::character varying])::text[])));
alter table public.dangnhap_that_bai add constraint dangnhap_that_bai_pkey PRIMARY KEY (sdt);
alter table public.luongtuan add constraint luongtuan_manhansu_tuan_tu_ngay_key UNIQUE (manhansu, tuan_tu_ngay);
alter table public.luongtuan add constraint luongtuan_phat_check CHECK ((phat >= (0)::numeric));
alter table public.luongtuan add constraint luongtuan_phucap_check CHECK ((phucap >= (0)::numeric));
alter table public.luongtuan add constraint luongtuan_pkey PRIMARY KEY (maluongtuan);
alter table public.luongtuan add constraint luongtuan_thuong_check CHECK ((thuong >= (0)::numeric));
alter table public.luongtuan add constraint luongtuan_trangthai_check CHECK (((trangthai)::text = ANY ((ARRAY['chua_tra'::character varying, 'da_tra'::character varying])::text[])));
alter table public.luongtuan add constraint luongtuan_tuan_tu_ngay_check CHECK ((EXTRACT(isodow FROM tuan_tu_ngay) = (1)::numeric));
alter table public.maxacnhan add constraint maxacnhan_loai_check CHECK (((loai)::text = ANY ((ARRAY['quen_mk'::character varying, 'dang_ky_email'::character varying])::text[])));
alter table public.maxacnhan add constraint maxacnhan_pkey PRIMARY KEY (id);
alter table public.nghiphep add constraint nghiphep_check CHECK ((denngay >= (tungay + 2)));
alter table public.nghiphep add constraint nghiphep_pkey PRIMARY KEY (manghiphep);
alter table public.nghiphep add constraint nghiphep_trangthai_check CHECK (((trangthai)::text = ANY ((ARRAY['cho_duyet'::character varying, 'da_duyet'::character varying, 'tu_choi'::character varying, 'da_huy'::character varying])::text[])));
alter table public.nhansu add constraint nhansu_email_check CHECK (((email IS NULL) OR ((email)::text ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'::text)));
alter table public.nhansu add constraint nhansu_luongtheogio_check CHECK ((luongtheogio >= (0)::numeric));
alter table public.nhansu add constraint nhansu_phucap_check CHECK ((phucap >= (0)::numeric));
alter table public.nhansu add constraint nhansu_pkey PRIMARY KEY (manhansu);
alter table public.nhansu add constraint nhansu_sdt_dinhdang CHECK (((sdt)::text ~ '^[0-9]{10,11}$'::text)) NOT VALID;
alter table public.nhansu add constraint nhansu_sdt_key UNIQUE (sdt);
alter table public.nhansu add constraint nhansu_trangthai_check CHECK (((trangthai)::text = ANY ((ARRAY['hoat_dong'::character varying, 'vo_hieu'::character varying])::text[])));
alter table public.nhansu add constraint nhansu_vaitro_check CHECK (((vaitro)::text = ANY ((ARRAY['admin'::character varying, 'quan_ly'::character varying, 'nhan_vien'::character varying])::text[])));
alter table public.phien_dangnhap add constraint phien_dangnhap_pkey PRIMARY KEY (token);
alter table public.quydinh_xeplich add constraint quydinh_xeplich_gio_check CHECK (((gio_toi_da_tuan IS NULL) OR (gio_toi_da_tuan > (0)::numeric)));
alter table public.quydinh_xeplich add constraint quydinh_xeplich_pkey PRIMARY KEY (manhansu);
alter table public.lichcodinh add constraint lichcodinh_pkey PRIMARY KEY (manhansu);
alter table public.lichcodinh add constraint lichcodinh_ca_check CHECK ((jsonb_typeof(ca) = 'array'::text));
alter table public.thongbao add constraint thongbao_pkey PRIMARY KEY (mathongbao);
alter table public.yeucauchinhsua add constraint yeucauchinhsua_noidung_check CHECK ((length(TRIM(BOTH FROM noidung)) >= 5));
alter table public.yeucauchinhsua add constraint yeucauchinhsua_pkey PRIMARY KEY (mayeucau);
alter table public.yeucauchinhsua add constraint yeucauchinhsua_trangthai_check CHECK (((trangthai)::text = ANY ((ARRAY['cho_xu_ly'::character varying, 'da_xu_ly'::character varying, 'tu_choi'::character varying])::text[])));
alter table public.yeucaudoica add constraint yeucaudoica_check CHECK ((mansyeucau <> mansthaythe));
alter table public.yeucaudoica add constraint yeucaudoica_pkey PRIMARY KEY (mayeucau);
alter table public.yeucaudoica add constraint yeucaudoica_trangthai_check CHECK (((trangthai)::text = ANY ((ARRAY['cho_nguoi_nhan'::character varying, 'cho_duyet'::character varying, 'hoan_tat'::character varying, 'tu_choi'::character varying, 'da_huy'::character varying])::text[])));
alter table public.yeucaumatkhau add constraint yeucaumatkhau_pkey PRIMARY KEY (mayeucau);
alter table public.yeucaumatkhau add constraint yeucaumatkhau_trangthai_check CHECK (((trangthai)::text = ANY ((ARRAY['cho_xu_ly'::character varying, 'da_xu_ly'::character varying, 'tu_choi'::character varying])::text[])));
alter table public.yeucauxoa add constraint yeucauxoa_pkey PRIMARY KEY (mayeucau);
alter table public.yeucauxoa add constraint yeucauxoa_trangthai_check CHECK (((trangthai)::text = ANY ((ARRAY['cho_xu_ly'::character varying, 'da_xoa'::character varying, 'tu_choi'::character varying])::text[])));

-- ---------- KHÓA NGOẠI ----------
alter table public.calam_dexuat add constraint calam_dexuat_manhansu_tao_fkey FOREIGN KEY (manhansu_tao) REFERENCES nhansu(manhansu) ON DELETE SET NULL;
alter table public.chamcong add constraint chamcong_madangky_fkey FOREIGN KEY (madangky) REFERENCES dangkycalam(madangky);
alter table public.chamcong_sua add constraint chamcong_sua_madangky_fkey FOREIGN KEY (madangky) REFERENCES dangkycalam(madangky);
alter table public.chamcong_sua add constraint chamcong_sua_manhansu_sua_fkey FOREIGN KEY (manhansu_sua) REFERENCES nhansu(manhansu) ON DELETE SET NULL;
alter table public.chotlich add constraint chotlich_manhansu_chot_fkey FOREIGN KEY (manhansu_chot) REFERENCES nhansu(manhansu) ON DELETE SET NULL;
alter table public.dangkycalam add constraint dangkycalam_maca_fkey FOREIGN KEY (maca) REFERENCES calam(maca);
alter table public.dangkycalam add constraint dangkycalam_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu);
alter table public.luongtuan add constraint luongtuan_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
alter table public.maxacnhan add constraint maxacnhan_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
alter table public.nghiphep add constraint nghiphep_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
alter table public.nghiphep add constraint nghiphep_manhansu_xuly_fkey FOREIGN KEY (manhansu_xuly) REFERENCES nhansu(manhansu) ON DELETE SET NULL;
alter table public.phien_dangnhap add constraint phien_dangnhap_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
alter table public.quydinh_xeplich add constraint quydinh_xeplich_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
alter table public.lichcodinh add constraint lichcodinh_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
alter table public.thongbao add constraint thongbao_manhansu_gui_fkey FOREIGN KEY (manhansu_gui) REFERENCES nhansu(manhansu) ON DELETE SET NULL;
alter table public.thongbao add constraint thongbao_manhansu_nhan_fkey FOREIGN KEY (manhansu_nhan) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
alter table public.yeucauchinhsua add constraint yeucauchinhsua_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
alter table public.yeucaudoica add constraint yeucaudoica_madangky_fkey FOREIGN KEY (madangky) REFERENCES dangkycalam(madangky);
alter table public.yeucaudoica add constraint yeucaudoica_mansthaythe_fkey FOREIGN KEY (mansthaythe) REFERENCES nhansu(manhansu);
alter table public.yeucaudoica add constraint yeucaudoica_mansyeucau_fkey FOREIGN KEY (mansyeucau) REFERENCES nhansu(manhansu);
alter table public.yeucaumatkhau add constraint yeucaumatkhau_manhansu_fkey FOREIGN KEY (manhansu) REFERENCES nhansu(manhansu) ON DELETE CASCADE;
alter table public.yeucaumatkhau add constraint yeucaumatkhau_manhansu_xuly_fkey FOREIGN KEY (manhansu_xuly) REFERENCES nhansu(manhansu) ON DELETE SET NULL;
alter table public.yeucauxoa add constraint yeucauxoa_manhansu_gui_fkey FOREIGN KEY (manhansu_gui) REFERENCES nhansu(manhansu) ON DELETE SET NULL;
alter table public.yeucauxoa add constraint yeucauxoa_manhansu_muctieu_fkey FOREIGN KEY (manhansu_muctieu) REFERENCES nhansu(manhansu) ON DELETE SET NULL;
alter table public.yeucauxoa add constraint yeucauxoa_manhansu_xuly_fkey FOREIGN KEY (manhansu_xuly) REFERENCES nhansu(manhansu) ON DELETE SET NULL;

-- ---------- CHỈ MỤC ----------
CREATE INDEX idx_calam_dexuat_cho ON public.calam_dexuat USING btree (hieuluc_tu) WHERE (NOT da_ap_dung);
CREATE INDEX idx_chamcong_sua_dk ON public.chamcong_sua USING btree (madangky, masua DESC);
CREATE INDEX idx_dangky_ngaylam ON public.dangkycalam USING btree (ngaylam);
CREATE INDEX idx_dangky_nhansu ON public.dangkycalam USING btree (manhansu);
CREATE INDEX idx_doica_gui ON public.yeucaudoica USING btree (mansyeucau, trangthai);
CREATE INDEX idx_doica_nhan ON public.yeucaudoica USING btree (mansthaythe, trangthai);
CREATE INDEX idx_nghiphep_ns ON public.nghiphep USING btree (manhansu, tungay);
CREATE INDEX idx_nghiphep_tt ON public.nghiphep USING btree (trangthai, ngaygui DESC);
CREATE INDEX idx_phien_dangnhap_manhansu ON public.phien_dangnhap USING btree (manhansu);
CREATE INDEX idx_thongbao_nhan ON public.thongbao USING btree (manhansu_nhan, dadoc, ngaytao DESC);
CREATE INDEX idx_ycsl_nhansu ON public.yeucauchinhsua USING btree (manhansu, tuan_tu_ngay);
CREATE INDEX idx_yeucau_dk ON public.yeucaudoica USING btree (madangky);
CREATE INDEX idx_yeucauxoa_tt ON public.yeucauxoa USING btree (trangthai, ngaygui DESC);
CREATE INDEX ix_maxacnhan ON public.maxacnhan USING btree (manhansu, loai, ngaytao DESC);
CREATE UNIQUE INDEX uq_dangky_hieuluc ON public.dangkycalam USING btree (manhansu, maca, ngaylam) WHERE ((trangthai)::text <> 'da_huy'::text);
CREATE UNIQUE INDEX uq_doica_cho ON public.yeucaudoica USING btree (madangky) WHERE ((trangthai)::text = 'cho_nguoi_nhan'::text);
CREATE UNIQUE INDEX uq_nhansu_email ON public.nhansu USING btree (lower((email)::text)) WHERE (email IS NOT NULL);
CREATE UNIQUE INDEX uq_ycmk_cho ON public.yeucaumatkhau USING btree (manhansu) WHERE ((trangthai)::text = 'cho_xu_ly'::text);
CREATE UNIQUE INDEX uq_yeucauxoa_cho ON public.yeucauxoa USING btree (manhansu_muctieu) WHERE ((trangthai)::text = 'cho_xu_ly'::text);

-- ---------- RLS: bật trên mọi bảng, không có policy, app chỉ đi qua hàm ----------
alter table public.calam enable row level security;
alter table public.calam_dexuat enable row level security;
alter table public.cauhinh enable row level security;
alter table public.chamcong enable row level security;
alter table public.chamcong_sua enable row level security;
alter table public.chotlich enable row level security;
alter table public.dangkycalam enable row level security;
alter table public.dangnhap_that_bai enable row level security;
alter table public.luongtuan enable row level security;
alter table public.maxacnhan enable row level security;
alter table public.nghiphep enable row level security;
alter table public.nhansu enable row level security;
alter table public.phien_dangnhap enable row level security;
alter table public.quydinh_xeplich enable row level security;
alter table public.lichcodinh enable row level security;
alter table public.thongbao enable row level security;
alter table public.yeucauchinhsua enable row level security;
alter table public.yeucaudoica enable row level security;
alter table public.yeucaumatkhau enable row level security;
alter table public.yeucauxoa enable row level security;

-- Nhật ký trả lương: ai đánh dấu đã trả, ai mở lại, vì sao
create table public.luongtuan_nhatky (
  manhatky bigint generated always as identity primary key,
  manhansu integer not null references public.nhansu(manhansu) on delete cascade,
  tuan_tu_ngay date not null,
  hanhdong character varying(10) not null check (hanhdong in ('da_tra', 'mo_lai')),
  manhansu_lam integer references public.nhansu(manhansu) on delete set null,
  tong numeric(12,0),
  lydo character varying(300),
  luc timestamp with time zone default now() not null
);
alter table public.luongtuan_nhatky enable row level security;

-- Phụ cấp mặc định theo từng tuần: đổi phụ cấp không làm đổi tuần cũ
create table public.phucap_theo_tuan (
  manhansu integer not null references public.nhansu(manhansu) on delete cascade,
  tu_tuan date not null check (extract(isodow from tu_tuan) = 1),
  phucap numeric(10,0) not null check (phucap >= 0),
  primary key (manhansu, tu_tuan)
);
alter table public.phucap_theo_tuan enable row level security;
