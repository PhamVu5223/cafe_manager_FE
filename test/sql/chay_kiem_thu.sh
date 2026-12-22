#!/usr/bin/env bash
# Dựng một database tạm từ sql/01..13 rồi chạy kiểm thử. KHÔNG dùng với Supabase.
# Cần PostgreSQL trên máy và các biến PGHOST, PGUSER, PGPASSWORD nếu có.
set -euo pipefail
cd "$(dirname "$0")/../.."
db=cafe_kiem_thu
export PGOPTIONS='-c client_min_messages=warning'
chay() { psql -X -q -v ON_ERROR_STOP=1 -d "$db" "$@"; }

psql -X -q -d postgres -c "drop database if exists $db" -c "create database $db"
chay -f test/sql/01_mo_phong_supabase.sql
for f in sql/[01][0-9]_*.sql; do
  # Bỏ hai extension chỉ có trên Supabase, thay now() bằng đồng hồ giả
  sed -E -e '/create extension.*(pg_net|pg_cron)/d' -e 's/\bnow\(\)/thu.bay_gio()/g' "$f" | chay > /dev/null
done
chay -f test/sql/02_kiem_thu.sql > /dev/null
chay -f test/sql/03_kiem_thu_quy_trinh.sql > /dev/null
chay -f test/sql/04_kiem_thu_bao_mat.sql > /dev/null
echo "TAT CA DEU DAT"
psql -X -q -d postgres -c "drop database $db"
