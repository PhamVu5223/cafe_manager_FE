-- Giả lập những thứ có sẵn trên Supabase, để chạy được trên PostgreSQL thường.
do $$ begin
  if not exists (select 1 from pg_roles where rolname = 'anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role') then create role service_role nologin bypassrls; end if;
end $$;
create schema if not exists extensions;
grant usage on schema public, extensions to anon, authenticated, service_role;
create extension if not exists pgcrypto with schema extensions;
alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;
alter default privileges in schema public grant all on tables to anon, authenticated, service_role;
create schema if not exists cron;
create or replace function cron.schedule(text, text, text) returns bigint language sql as 'select 1::bigint';
-- Đồng hồ giả: mặc định là giờ thật, đổi bằng  set thu.bay_gio = '...'
create schema if not exists thu;
grant usage on schema thu to anon, authenticated;
create or replace function thu.bay_gio() returns timestamptz language sql stable
as $$ select coalesce(nullif(current_setting('thu.bay_gio', true), '')::timestamptz, now()) $$;
