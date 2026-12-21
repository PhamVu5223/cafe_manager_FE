-- Chạy sau file 17. Mọi dòng phải là true.
select 'cot gio ca' as muc, count(*) = 3 as dat from information_schema.columns
 where table_schema = 'public' and table_name = 'dangkycalam' and column_name in ('ca_batdau', 'ca_ketthuc', 'ca_heso') and is_nullable = 'NO'
union all select 'bang phu cap theo tuan', to_regclass('public.phucap_theo_tuan') is not null
union all select 'moi nguoi co phu cap goc', not exists (select 1 from public.nhansu n where not exists (select 1 from public.phucap_theo_tuan p where p.manhansu = n.manhansu))
union all select 'trigger gan gio ca', exists (select 1 from pg_trigger where tgname = 'trg_gan_gio_ca')
union all select 'ham chot lich moi', to_regprocedure('public.ql_chot_lich(text,text,integer)') is not null
union all select 'da bo ham chot lich cu', to_regprocedure('public.ql_chot_lich(text,text)') is null
union all select 'ham noi bo khong goi duoc tu app', not has_function_privilege('anon', 'public._kiem_tra_gio_toi_da(integer,date)', 'execute')
union all select 'nhac chot toi chu nhat', exists (select 1 from cron.job where jobname = 'nhac_chot_gap_cn')
union all select 'khong ai luong gio 0 (de demo)', not exists (select 1 from public.nhansu where vaitro = 'nhan_vien' and trangthai = 'hoat_dong' and luongtheogio <= 0);
