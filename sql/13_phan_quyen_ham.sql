-- ====================================================================
-- 13_phan_quyen_ham.sql
-- Quyền gọi hàm. LUÔN CHẠY CUỐI CÙNG
-- Supabase tự cấp quyền cho hàm mới tạo, nên phải thu hồi ở bước này.
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- ---------- 33 HÀM NỘI BỘ: app không được gọi ----------
revoke all on function _ds_ca_ngay(date) from public, anon, authenticated;
revoke all on function _ca_theo_ngay(text,date) from public, anon, authenticated;
revoke all on function _ca_cua_tuan(date) from public, anon, authenticated;
revoke all on function _gan_gio_ca() from public, anon, authenticated;
revoke all on function _kiem_tra_gio_toi_da(integer,date) from public, anon, authenticated;
revoke all on function _phucap_mac_dinh(integer,date) from public, anon, authenticated;
revoke all on function _auth_nhansu(text,text) from public, anon, authenticated;
revoke all on function _auth_nhansu_any(text,text) from public, anon, authenticated;
revoke all on function _chan_dk_khi_nghi() from public, anon, authenticated;
revoke all on function _chan_dk_sau_ngay_cuoi() from public, anon, authenticated;
revoke all on function _che_email(text) from public, anon, authenticated;
revoke all on function _chot_muc_luong_cham_cong() from public, anon, authenticated;
revoke all on function _dang_nghi(integer,date) from public, anon, authenticated;
revoke all on function _ghi_nhan_dangnhap_sai(text) from public, anon, authenticated;
revoke all on function _gio_ca(text) from public, anon, authenticated;
revoke all on function _gio_du_kien_tuan(integer,date) from public, anon, authenticated;
revoke all on function _gui_email(text,text,text) from public, anon, authenticated;
revoke all on function _job_ap_dung_thaydoi_calam() from public, anon, authenticated;
revoke all on function _job_xep_lich_tu_dong() from public, anon, authenticated;
revoke all on function _job_dang_ky_lich_co_dinh() from public, anon, authenticated;
revoke all on function _ten_thu(integer) from public, anon, authenticated;
revoke all on function _khoa_dangnhap_con_hieu_luc(text) from public, anon, authenticated;
revoke all on function _kiem_tra_ma(text,integer,text) from public, anon, authenticated;
revoke all on function _ly_do_ma(text) from public, anon, authenticated;
revoke all on function _tao_ma_xacnhan(text,integer,text) from public, anon, authenticated;
revoke all on function _tao_phien(integer) from public, anon, authenticated;
revoke all on function _ten_ca(text) from public, anon, authenticated;
revoke all on function _tinh_luong_tuan(integer,date) from public, anon, authenticated;
revoke all on function _trung_ca(integer,date,text) from public, anon, authenticated;
revoke all on function _vohieu_nhansu(integer,integer) from public, anon, authenticated;
revoke all on function _xoa_dem_dangnhap_sai(text) from public, anon, authenticated;
revoke all on function job_nhac_lich(text) from public, anon, authenticated;
revoke all on function job_vohieu_den_han() from public, anon, authenticated;
revoke all on function _gio_trong_ca(time,time,time,time) from public, anon, authenticated;
revoke all on function _co_luong(integer,date,date) from public, anon, authenticated;

-- ---------- 69 HÀM CHO APP GỌI ----------
-- Mỗi hàm tự kiểm tra mã phiên và vai trò bên trong.
revoke all on function ad_dat_so_nguoi_ca(text,text,text,integer) from public, anon, authenticated;
grant execute on function ad_dat_so_nguoi_ca(text,text,text,integer) to anon;
grant execute on function ad_dat_so_nguoi_ca(text,text,text,integer) to authenticated;

revoke all on function ad_de_xuat_doi_ca(text,text,jsonb,date) from public, anon, authenticated;
grant execute on function ad_de_xuat_doi_ca(text,text,jsonb,date) to anon;
grant execute on function ad_de_xuat_doi_ca(text,text,jsonb,date) to authenticated;

revoke all on function ad_doi_vaitro(text,text,integer,text) from public, anon, authenticated;
grant execute on function ad_doi_vaitro(text,text,integer,text) to anon;
grant execute on function ad_doi_vaitro(text,text,integer,text) to authenticated;

revoke all on function ad_ds_yeucau_matkhau(text,text) from public, anon, authenticated;
grant execute on function ad_ds_yeucau_matkhau(text,text) to anon;
grant execute on function ad_ds_yeucau_matkhau(text,text) to authenticated;

revoke all on function ad_ds_yeucau_xoa(text,text) from public, anon, authenticated;
grant execute on function ad_ds_yeucau_xoa(text,text) to anon;
grant execute on function ad_ds_yeucau_xoa(text,text) to authenticated;

revoke all on function ad_huy_dexuat_ca(text,text) from public, anon, authenticated;
grant execute on function ad_huy_dexuat_ca(text,text) to anon;
grant execute on function ad_huy_dexuat_ca(text,text) to authenticated;

revoke all on function ad_huy_hen_vohieu(text,text,integer) from public, anon, authenticated;
grant execute on function ad_huy_hen_vohieu(text,text,integer) to anon;
grant execute on function ad_huy_hen_vohieu(text,text,integer) to authenticated;

revoke all on function ad_kichhoat_nhansu(text,text,integer) from public, anon, authenticated;
grant execute on function ad_kichhoat_nhansu(text,text,integer) to anon;
grant execute on function ad_kichhoat_nhansu(text,text,integer) to authenticated;

revoke all on function ad_luu_gio_hoatdong(text,text,time without time zone,time without time zone) from public, anon, authenticated;
grant execute on function ad_luu_gio_hoatdong(text,text,time without time zone,time without time zone) to anon;
grant execute on function ad_luu_gio_hoatdong(text,text,time without time zone,time without time zone) to authenticated;

revoke all on function ad_them_nhansu(text,text,text,text,numeric,numeric) from public, anon, authenticated;
grant execute on function ad_them_nhansu(text,text,text,text,numeric,numeric) to anon;
grant execute on function ad_them_nhansu(text,text,text,text,numeric,numeric) to authenticated;

revoke all on function ad_vohieu_nhansu(text,text,integer,date) from public, anon, authenticated;
grant execute on function ad_vohieu_nhansu(text,text,integer,date) to anon;
grant execute on function ad_vohieu_nhansu(text,text,integer,date) to authenticated;

revoke all on function ad_xem_calam(text,text) from public, anon, authenticated;
grant execute on function ad_xem_calam(text,text) to anon;
grant execute on function ad_xem_calam(text,text) to authenticated;

revoke all on function ad_xoa_nhansu(text,text,integer) from public, anon, authenticated;

revoke all on function ad_xuly_yeucau_matkhau(text,text,bigint,boolean) from public, anon, authenticated;
grant execute on function ad_xuly_yeucau_matkhau(text,text,bigint,boolean) to anon;
grant execute on function ad_xuly_yeucau_matkhau(text,text,bigint,boolean) to authenticated;

revoke all on function ad_xuly_yeucau_xoa(text,text,bigint,boolean,text,date) from public, anon, authenticated;
grant execute on function ad_xuly_yeucau_xoa(text,text,bigint,boolean,text,date) to anon;
grant execute on function ad_xuly_yeucau_xoa(text,text,bigint,boolean,text,date) to authenticated;

revoke all on function dang_xuat(text,text) from public, anon, authenticated;
grant execute on function dang_xuat(text,text) to anon;
grant execute on function dang_xuat(text,text) to authenticated;

revoke all on function gui_yeucau_quen_matkhau(text,text) from public, anon, authenticated;

revoke all on function login_staff(text,text) from public, anon, authenticated;
grant execute on function login_staff(text,text) to anon;
grant execute on function login_staff(text,text) to authenticated;

revoke all on function nv_ca_co_the_pass(text,text) from public, anon, authenticated;
grant execute on function nv_ca_co_the_pass(text,text) to anon;
grant execute on function nv_ca_co_the_pass(text,text) to authenticated;

revoke all on function nv_ca_hom_nay(text,text) from public, anon, authenticated;
grant execute on function nv_ca_hom_nay(text,text) to anon;
grant execute on function nv_ca_hom_nay(text,text) to authenticated;

revoke all on function nv_cham_cong_ra(text,text,integer) from public, anon, authenticated;
grant execute on function nv_cham_cong_ra(text,text,integer) to anon;
grant execute on function nv_cham_cong_ra(text,text,integer) to authenticated;

revoke all on function nv_cham_cong_vao(text,text,integer) from public, anon, authenticated;
grant execute on function nv_cham_cong_vao(text,text,integer) to anon;
grant execute on function nv_cham_cong_vao(text,text,integer) to authenticated;

revoke all on function nv_ds_nghiphep(text,text) from public, anon, authenticated;
grant execute on function nv_ds_nghiphep(text,text) to anon;
grant execute on function nv_ds_nghiphep(text,text) to authenticated;

revoke all on function nv_ds_nguoi_nhan_pass(text,text,integer) from public, anon, authenticated;
grant execute on function nv_ds_nguoi_nhan_pass(text,text,integer) to anon;
grant execute on function nv_ds_nguoi_nhan_pass(text,text,integer) to authenticated;

revoke all on function nv_ds_pass_ca(text,text) from public, anon, authenticated;
grant execute on function nv_ds_pass_ca(text,text) to anon;
grant execute on function nv_ds_pass_ca(text,text) to authenticated;

revoke all on function nv_gui_pass_ca(text,text,integer,integer,text) from public, anon, authenticated;
grant execute on function nv_gui_pass_ca(text,text,integer,integer,text) to anon;
grant execute on function nv_gui_pass_ca(text,text,integer,integer,text) to authenticated;

revoke all on function nv_gui_yeucau_sua_lich(text,text,date,text) from public, anon, authenticated;
grant execute on function nv_gui_yeucau_sua_lich(text,text,date,text) to anon;
grant execute on function nv_gui_yeucau_sua_lich(text,text,date,text) to authenticated;

revoke all on function nv_huy_nghiphep(text,text,bigint) from public, anon, authenticated;
grant execute on function nv_huy_nghiphep(text,text,bigint) to anon;
grant execute on function nv_huy_nghiphep(text,text,bigint) to authenticated;

revoke all on function nv_huy_pass_ca(text,text,integer) from public, anon, authenticated;
grant execute on function nv_huy_pass_ca(text,text,integer) to anon;
grant execute on function nv_huy_pass_ca(text,text,integer) to authenticated;

revoke all on function nv_lich_quan(text,text,integer) from public, anon, authenticated;
grant execute on function nv_lich_quan(text,text,integer) to anon;
grant execute on function nv_lich_quan(text,text,integer) to authenticated;

revoke all on function nv_lich_tuan_sau(text,text) from public, anon, authenticated;

revoke all on function nv_luong_thang(text,text,integer) from public, anon, authenticated;
grant execute on function nv_luong_thang(text,text,integer) to anon;
grant execute on function nv_luong_thang(text,text,integer) to authenticated;

revoke all on function nv_luong_tuan(text,text,integer) from public, anon, authenticated;
grant execute on function nv_luong_tuan(text,text,integer) to anon;
grant execute on function nv_luong_tuan(text,text,integer) to authenticated;

revoke all on function nv_luu_lich_tuan_sau(text,text,jsonb) from public, anon, authenticated;
grant execute on function nv_luu_lich_tuan_sau(text,text,jsonb) to anon;
grant execute on function nv_luu_lich_tuan_sau(text,text,jsonb) to authenticated;
revoke all on function nv_xem_lich_co_dinh(text,text) from public, anon, authenticated;
grant execute on function nv_xem_lich_co_dinh(text,text) to anon;
grant execute on function nv_xem_lich_co_dinh(text,text) to authenticated;
revoke all on function nv_luu_lich_co_dinh(text,text,jsonb) from public, anon, authenticated;
grant execute on function nv_luu_lich_co_dinh(text,text,jsonb) to anon;
grant execute on function nv_luu_lich_co_dinh(text,text,jsonb) to authenticated;
revoke all on function nv_bat_lich_co_dinh(text,text,boolean) from public, anon, authenticated;
grant execute on function nv_bat_lich_co_dinh(text,text,boolean) to anon;
grant execute on function nv_bat_lich_co_dinh(text,text,boolean) to authenticated;

revoke all on function nv_tra_loi_pass_ca(text,text,integer,boolean) from public, anon, authenticated;
grant execute on function nv_tra_loi_pass_ca(text,text,integer,boolean) to anon;
grant execute on function nv_tra_loi_pass_ca(text,text,integer,boolean) to authenticated;

revoke all on function nv_xin_nghiphep(text,text,date,date,text) from public, anon, authenticated;
grant execute on function nv_xin_nghiphep(text,text,date,date,text) to anon;
grant execute on function nv_xin_nghiphep(text,text,date,date,text) to authenticated;

revoke all on function ql_bang_luong_tuan(text,text,date) from public, anon, authenticated;
grant execute on function ql_bang_luong_tuan(text,text,date) to anon;
grant execute on function ql_bang_luong_tuan(text,text,date) to authenticated;

revoke all on function ql_cham_cong_ngay(text,text,date) from public, anon, authenticated;
grant execute on function ql_cham_cong_ngay(text,text,date) to anon;
grant execute on function ql_cham_cong_ngay(text,text,date) to authenticated;

revoke all on function ql_chot_lich(text,text,integer) from public, anon, authenticated;
grant execute on function ql_chot_lich(text,text,integer) to anon;
grant execute on function ql_chot_lich(text,text,integer) to authenticated;

revoke all on function ql_dat_luong(text,text,integer,numeric,numeric) from public, anon, authenticated;
grant execute on function ql_dat_luong(text,text,integer,numeric,numeric) to anon;
grant execute on function ql_dat_luong(text,text,integer,numeric,numeric) to authenticated;

revoke all on function ql_dat_luongtuan(text,text,integer,date,numeric,numeric,numeric,text,boolean) from public, anon, authenticated;
grant execute on function ql_dat_luongtuan(text,text,integer,date,numeric,numeric,numeric,text,boolean) to anon;
grant execute on function ql_dat_luongtuan(text,text,integer,date,numeric,numeric,numeric,text,boolean) to authenticated;

revoke all on function ql_dat_quydinh_xeplich(text,text,integer,numeric,boolean,boolean) from public, anon, authenticated;
grant execute on function ql_dat_quydinh_xeplich(text,text,integer,numeric,boolean,boolean) to anon;
grant execute on function ql_dat_quydinh_xeplich(text,text,integer,numeric,boolean,boolean) to authenticated;

revoke all on function ql_ds_nghiphep(text,text) from public, anon, authenticated;
grant execute on function ql_ds_nghiphep(text,text) to anon;
grant execute on function ql_ds_nghiphep(text,text) to authenticated;

revoke all on function ql_ds_nhansu(text,text) from public, anon, authenticated;
grant execute on function ql_ds_nhansu(text,text) to anon;
grant execute on function ql_ds_nhansu(text,text) to authenticated;
revoke all on function ql_sdt_nhansu(text,text,integer) from public, anon, authenticated;
grant execute on function ql_sdt_nhansu(text,text,integer) to anon;
grant execute on function ql_sdt_nhansu(text,text,integer) to authenticated;

revoke all on function ql_ds_pass_ca(text,text) from public, anon, authenticated;
grant execute on function ql_ds_pass_ca(text,text) to anon;
grant execute on function ql_ds_pass_ca(text,text) to authenticated;

revoke all on function ql_ds_quen_cham_ra(text,text) from public, anon, authenticated;
grant execute on function ql_ds_quen_cham_ra(text,text) to anon;
grant execute on function ql_ds_quen_cham_ra(text,text) to authenticated;

revoke all on function ql_ds_quydinh_xeplich(text,text) from public, anon, authenticated;
grant execute on function ql_ds_quydinh_xeplich(text,text) to anon;
grant execute on function ql_ds_quydinh_xeplich(text,text) to authenticated;

revoke all on function ql_gan_ca(text,text,integer,text,date) from public, anon, authenticated;
grant execute on function ql_gan_ca(text,text,integer,text,date) to anon;
grant execute on function ql_gan_ca(text,text,integer,text,date) to authenticated;

revoke all on function ql_gui_yeucau_xoa(text,text,integer,text) from public, anon, authenticated;
grant execute on function ql_gui_yeucau_xoa(text,text,integer,text) to anon;
grant execute on function ql_gui_yeucau_xoa(text,text,integer,text) to authenticated;

revoke all on function ql_lich_tuan_sau(text,text,integer) from public, anon, authenticated;
grant execute on function ql_lich_tuan_sau(text,text,integer) to anon;
grant execute on function ql_lich_tuan_sau(text,text,integer) to authenticated;

revoke all on function ql_luu_xoa_ca(text,text,integer[]) from public, anon, authenticated;
grant execute on function ql_luu_xoa_ca(text,text,integer[]) to anon;
grant execute on function ql_luu_xoa_ca(text,text,integer[]) to authenticated;

revoke all on function ql_sua_cham_cong(text,text,integer,time without time zone,time without time zone,text) from public, anon, authenticated;
grant execute on function ql_sua_cham_cong(text,text,integer,time without time zone,time without time zone,text) to anon;
grant execute on function ql_sua_cham_cong(text,text,integer,time without time zone,time without time zone,text) to authenticated;

revoke all on function ql_thongke_quyluong(text,text,integer) from public, anon, authenticated;
grant execute on function ql_thongke_quyluong(text,text,integer) to anon;
grant execute on function ql_thongke_quyluong(text,text,integer) to authenticated;

revoke all on function ql_thongke_thang(text,text,integer) from public, anon, authenticated;
grant execute on function ql_thongke_thang(text,text,integer) to anon;
grant execute on function ql_thongke_thang(text,text,integer) to authenticated;

revoke all on function ql_xuly_nghiphep(text,text,bigint,boolean,text) from public, anon, authenticated;
grant execute on function ql_xuly_nghiphep(text,text,bigint,boolean,text) to anon;
grant execute on function ql_xuly_nghiphep(text,text,bigint,boolean,text) to authenticated;

revoke all on function ql_xuly_yeucau_sua(text,text,integer,boolean,text) from public, anon, authenticated;
grant execute on function ql_xuly_yeucau_sua(text,text,integer,boolean,text) to anon;
grant execute on function ql_xuly_yeucau_sua(text,text,integer,boolean,text) to authenticated;

revoke all on function quenmk_bat_dau(text,text) from public, anon, authenticated;
grant execute on function quenmk_bat_dau(text,text) to anon;
grant execute on function quenmk_bat_dau(text,text) to authenticated;

revoke all on function quenmk_xacnhan(text,text,text) from public, anon, authenticated;
grant execute on function quenmk_xacnhan(text,text,text) to anon;
grant execute on function quenmk_xacnhan(text,text,text) to authenticated;

revoke all on function tb_danh_dau_doc(text,text,bigint) from public, anon, authenticated;
grant execute on function tb_danh_dau_doc(text,text,bigint) to anon;
grant execute on function tb_danh_dau_doc(text,text,bigint) to authenticated;

revoke all on function tb_dem_chua_doc(text,text) from public, anon, authenticated;
grant execute on function tb_dem_chua_doc(text,text) to anon;
grant execute on function tb_dem_chua_doc(text,text) to authenticated;

revoke all on function tb_ds(text,text,integer) from public, anon, authenticated;
grant execute on function tb_ds(text,text,integer) to anon;
grant execute on function tb_ds(text,text,integer) to authenticated;

revoke all on function tb_ds_nguoi_nhan(text,text) from public, anon, authenticated;
grant execute on function tb_ds_nguoi_nhan(text,text) to anon;
grant execute on function tb_ds_nguoi_nhan(text,text) to authenticated;

revoke all on function tb_gui(text,text,text,text,integer[]) from public, anon, authenticated;
grant execute on function tb_gui(text,text,text,text,integer[]) to anon;
grant execute on function tb_gui(text,text,text,text,integer[]) to authenticated;

revoke all on function tk_doi_matkhau(text,text,text) from public, anon, authenticated;
grant execute on function tk_doi_matkhau(text,text,text) to anon;
grant execute on function tk_doi_matkhau(text,text,text) to authenticated;

revoke all on function tk_gui_ma_email(text,text,text) from public, anon, authenticated;
grant execute on function tk_gui_ma_email(text,text,text) to anon;
grant execute on function tk_gui_ma_email(text,text,text) to authenticated;

revoke all on function tk_sua_thongtin(text,text,text,text) from public, anon, authenticated;
grant execute on function tk_sua_thongtin(text,text,text,text) to anon;
grant execute on function tk_sua_thongtin(text,text,text,text) to authenticated;

revoke all on function tk_thong_tin_hientai(text,text) from public, anon, authenticated;
grant execute on function tk_thong_tin_hientai(text,text) to anon;
grant execute on function tk_thong_tin_hientai(text,text) to authenticated;

revoke all on function tk_xacnhan_email(text,text,text) from public, anon, authenticated;
grant execute on function tk_xacnhan_email(text,text,text) to anon;
grant execute on function tk_xacnhan_email(text,text,text) to authenticated;

revoke all on function ad_mo_lai_luong(text,text,integer,date,text) from public, anon, authenticated;
grant execute on function ad_mo_lai_luong(text,text,integer,date,text) to anon;
grant execute on function ad_mo_lai_luong(text,text,integer,date,text) to authenticated;
