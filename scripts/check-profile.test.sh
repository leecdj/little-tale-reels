#!/usr/bin/env bash
# 간판 검사기를 검사한다 — 「답을 아는 표본」에 대 본다 (2026-09-01 신설 · ADR-0156).
#
# 🔴 왜 있나: 이 검사기가 보는 것은 **모든 방문자가 보는 칸**이다. 편 하나는 흘러가지만
#   간판은 계속 서 있어서, 검사기가 헛돌면 틀린 간판이 몇 달을 산다.
#   그리고 이 레포의 대표 사고는 «실패» 가 아니라 **헛돎**이다(CLAUDE.md §9) —
#   그래서 규칙마다 **떨어져야 하는 표본**을 하나씩 박아 둔다.
#
# 🔴 임시 자리는 `$$` 로 가르고 `trap` 으로 치운다 (CLAUDE.md 커밋 위생 4).
set -uo pipefail
cd "$(dirname "$0")/.."

TMP="/tmp/check-profile-test.$$"
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT

PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }

# variant <이름> <want:pass|fail> <기대 문구 또는 -> <jq 식>
variant(){
  local label="$1" want="$2" needle="$3" expr="$4"
  local f="$TMP/${label// /_}.json" out rc got
  python3 - "$f" "$expr" <<'PY'
import json, sys
d = json.load(open("brand/profile.json", encoding="utf-8"))
exec(sys.argv[2], {"d": d})
json.dump(d, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
  out="$(python3 scripts/check-profile.py "$f" 2>&1)"; rc=$?
  got=pass; [ "$rc" -ne 0 ] && got=fail
  if [ "$got" != "$want" ]; then
    ng "$label — $want 이어야 하는데 $got 로 판정했습니다. 검사기가 틀렸습니다"
    printf '%s\n' "$out" | sed 's/^/      /'
    return
  fi
  if [ -n "$needle" ] && [ "$needle" != "-" ] && ! printf '%s' "$out" | grep -q "$needle"; then
    ng "$label — $got 은 맞는데 이유가 «$needle» 이 아닙니다 (다른 규칙에 걸렸을 수 있습니다)"
    printf '%s\n' "$out" | sed 's/^/      /'
    return
  fi
  ok "$label"
}

echo "── 정본이 통과하는가 ─────────────────────────────────"
out="$(python3 scripts/check-profile.py 2>&1)"; rc=$?
if [ "$rc" -eq 0 ]; then ok "brand/profile.json 통과"
else ng "brand/profile.json 이 자기 검사기에 떨어집니다"; printf '%s\n' "$out" | sed 's/^/      /'; fi

echo "── 규칙마다 «떨어져야 하는 표본» ─────────────────────"
variant "이름칸 빔 (N1)"          fail "N1 이름칸이 비었다" "d['name']=''"
variant "이름칸 30자 초과 (N1)"   fail "N1 이름칸이" "d['name']='리'*31"
variant "소개글 3줄 (N2)"         fail "N2 소개글이" "d['bio']=d['bio'][:3]; d['bio_roles']=d['bio_roles'][:3]"
variant "한 줄 30자 초과 (N2)"    fail "N2 소개글" "d['bio'][1]='아'*31"
variant "roles 짝 안 맞음 (N2)"   fail "N2 bio_roles 가" "d['bio_roles']=d['bio_roles'][:2]"
variant "합니다체 (N3)"           fail "N3" "d['bio'][1]='아이 말 읽는 법을 알려드립니다.'"
variant "가격 (N4)"               fail "N4" "d['bio'][3]='지금 9,900원에 시작해요'"
variant "할인 (N4)"               fail "N4" "d['bio'][3]='이번 주만 할인해요'"
variant "AI (N5)"                 fail "N5" "d['name']='리틀테일 · AI 동화책'"
variant "인공지능 (N5)"           fail "N5" "d['bio'][1]='인공지능이 동화를 만들어요'"
# 🔴 **N11 — 소개글 마지막 줄은 «행동»이다** (2026-10-12 신설).
#    실물이 이 자리를 「👇 by Little Tale 리틀테일」(서명)로 채운 채 올라가 있었다.
#    링크는 걸려 있는데 **누르라는 말이 한 줄도 없는** 간판이 그래서 섰다.
variant "행동 칸이 서명 (N11)"     fail "N11" "d['bio'][3]='👇 by Little Tale 리틀테일'"
variant "행동 칸이 이모지뿐 (N11)" fail "N11" "d['bio'][3]='👇'"
variant "행동 칸이 해요체면 통과"  pass "-"  "d['bio'][3]='무료로 만들어 보세요 👇'"
# 🔴 **변형문이 두 칸을 같이 움직여야 한다** (2026-10-01 고침).
#    ADR-0493 이 실물 `brand/profile.json` 을 «미확정·빈칸» → «확정·url 있음»으로
#    바꿨는데 이 두 변형문은 안 고쳤다. 그래서 표본이 이미 «확정»인 채로 url 만
#    덮어써서 **검사기의 그 가지에 닿지도 못했고**, 시험은 그 뒤로 계속 빨갰다.
#    🔴 규칙이 틀린 게 아니라 **시험이 낡았다** — 고칠 곳은 검사기가 아니다.
variant "미확정인데 url (N6)"     fail "N6 링크 state 가 «미확정» 인데 url 이 있다" "d['link']['state']='미확정'; d['link']['url']='https://example.com'"
variant "확정인데 url 없음 (N6)"  fail "N6 링크 state 가 «확정» 인데 url 이 비었다" "d['link']['state']='확정'; d['link']['url']=''"
variant "하이라이트 4개 (N7)"     fail "N7 하이라이트가" "d['highlights']=d['highlights']+[{'title':'넷째'}]"
variant "핀 2칸 (N8)"             fail "N8 고정 게시물이" "d['pinned']=d['pinned'][:2]"
variant "유령 핀 (N9)"            fail "N9 핀" "d['pinned'][2]['slug']='2099-01-01-없는편'"

echo "── 통과해야 하는 변형 (오탐 확인) ────────────────────"
variant "링크 확정 + url"     pass -   "d['link']['state']='확정'; d['link']['url']='https://littletale.kr'; d['link']['label']='오늘 밤 쓸 한마디'"
variant "핀 3칸 다 비움"      pass -   "[p.update(slug=None) for p in d['pinned']]"
variant "연결형 «합니다만»"   pass -   "d['bio'][2]='연구를 본다고 합니다만 매일 밤 한 장'"

echo "── 파일이 없을 때는 «0건 통과» 가 아니라 실패 ────────"
out="$(python3 scripts/check-profile.py "$TMP/없는파일.json" 2>&1)"; rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q "N0"; then ok "없는 파일 → N0 실패"
else ng "없는 파일을 통과시켰습니다 — 전수 검사가 조용히 아무것도 안 보는 그 병입니다"; fi

echo "── --warn-only 는 0 으로 끝난다 ──────────────────────"
python3 - "$TMP/warn.json" <<'PY' >/dev/null
import json, sys
d = json.load(open("brand/profile.json", encoding="utf-8")); d["name"] = ""
json.dump(d, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False)
PY
if python3 scripts/check-profile.py "$TMP/warn.json" --warn-only >/dev/null 2>&1; then
  ok "--warn-only → 0"
else
  ng "--warn-only 인데 0 이 아닙니다"
fi

echo
echo "합계: ✓ $PASS  ✗ $FAIL"
[ "$FAIL" -eq 0 ]
