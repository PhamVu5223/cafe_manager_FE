-- ====================================================================
-- 12_tac_vu_hen_gio.sql
-- Các tác vụ tự chạy (pg_cron)
-- Giờ trong lệnh là giờ UTC, giờ Việt Nam = UTC + 7.
-- Chạy theo thứ tự số, trên database MỚI. Xem README.md.
-- ====================================================================
set search_path = public, extensions;
set check_function_bodies = off;  -- hàm có thể gọi hàm nằm ở file sau

-- Mỗi ngày 00:05: áp dụng thay đổi ca
select cron.schedule('ap_dung_thaydoi_calam', '5 17 * * *', 'select public._job_ap_dung_thaydoi_calam()');

-- Mỗi ngày 00:05: vô hiệu hóa tài khoản đến hạn
select cron.schedule('vohieu_den_han', '5 17 * * *', 'select public.job_vohieu_den_han()');

-- Thứ Hai 08:00: mở đăng ký lịch
select cron.schedule('nhac_lich_mo_t2', '0 1 * * 1', 'select public.job_nhac_lich(''mo'')');

-- Thứ Hai 08:05: đăng ký sẵn tuần sau theo lịch cố định của nhân viên
select cron.schedule('dang_ky_lich_co_dinh', '5 1 * * 1', 'select public._job_dang_ky_lich_co_dinh()');

-- Thứ Tư 18:00: nhắc người chưa đăng ký
select cron.schedule('nhac_lich_nv_t4', '0 11 * * 3', 'select public.job_nhac_lich(''nhac_nv'')');

-- Thứ Năm 17:00: tự xếp lịch
select cron.schedule('xep_lich_tu_dong', '0 10 * * 4', 'select public._job_xep_lich_tu_dong()');

-- Thứ Năm 18:00: nhắc quản lý chốt lịch
select cron.schedule('nhac_lich_chot_t5', '0 11 * * 4', 'select public.job_nhac_lich(''nhac_chot'')');

-- Chủ nhật 20:00: nhắc lần hai nếu tuần sau chưa chốt
select cron.schedule('nhac_chot_gap_cn', '0 13 * * 0', 'select public.job_nhac_lich(''nhac_chot_gap'')');
