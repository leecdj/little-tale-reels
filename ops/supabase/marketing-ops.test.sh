#!/usr/bin/env bash
# marketing-ops.sql 짝 시험 — 적용은 못 하니(남의 레인) **꼴**만 본다: 표 여덟 · RLS 여덟 · is_admin 정책 · PK 여덟 (ADR-0746 D1 · P4 Task 1)
set -uo pipefail
cd "$(dirname "$0")/../.."
F=ops/supabase/marketing-ops.sql; FAIL=0
t() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 기대 [$3] 실제 [$2]"; FAIL=1; fi; }
[ -f "$F" ] || { echo "  ✗ $F 없음"; echo "FAIL"; exit 1; }
for tb in episodes judgments account proposals approvals captures strip events; do
  t "표 mkt_$tb" "$(grep -ci "create table if not exists public.mkt_$tb\b" "$F")" "1"
done
t "RLS 여덟" "$(grep -ci "enable row level security" "$F")" "8"
t "정책이 is_admin() 으로 막는다 (표마다)" "$(grep -c "using (public.is_admin())" "$F")" "8"
t "PK 여덟" "$(grep -ci "primary key" "$F")" "8"
t "mkt_touch 는 search_path 를 고정한다 (적용본과 같게)" "$(grep -c "set search_path = ''" "$F")" "1"
t "anon·public 권한 회수" "$(grep -ci "revoke all on .* from anon, public" "$F")" "1"
t "authenticated 의 truncate·references·trigger 회수" "$(grep -ci "revoke truncate, references, trigger" "$F")" "1"
t "pgrst 스키마 리로드" "$(grep -c "notify pgrst, 'reload schema'" "$F")" "1"
t "service_role 메모 (RLS 를 넘는다 · 한 번 이상)" "$([ "$(grep -ci "service_role" "$F")" -ge 1 ] && echo yes || echo no)" "yes"
[ "$FAIL" -eq 0 ] && echo "PASS" || { echo "FAIL"; exit 1; }
