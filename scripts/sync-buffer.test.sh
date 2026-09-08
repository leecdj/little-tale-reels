#!/usr/bin/env bash
# sync-buffer.sh 의 «문안을 만지는 부분»만 검사한다 (2026-09-02 신설 · ADR-0206).
#
# 🔴 왜 이 함수만 보나: 나머지는 전부 Buffer API 왕복이라 여기서 못 돈다. 그런데
#   **위험한 건 왕복이 아니라 문자열이다** — `editPost` 는 병합이 아니라 **교체**라,
#   보내는 문자열이 틀리면 큐에 있는 편이 그 자리에서 망가진다(2026-08-20 에 릴스
#   2편의 영상이 그렇게 날아갔다).
#
# 🔴 그리고 실제로 그 사고가 날 뻔했다. `--fix-line` 초판은 캡션을 **파이프로** 넘겼는데
#   `python3 - <<HEREDOC` 는 stdin 으로 «프로그램»을 받으므로 인터프리터가 캡션을 먹었다.
#   결과는 **캡션 0자** — dry-run 이 「498자 → 0자」로 잡아서 안 나갔다. 그 회귀를 여기서 얼린다.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; echo "      받음: $(printf '%s' "$2" | tr '\n' '|')"; FAIL=$((FAIL+1)); }
t(){ # t <이름> <받은 것> <있어야 하는 조각>
  if printf '%s' "$2" | grep -qF -- "$3"; then ok "$1"; else ng "$1" "$2"; fi
}
tno(){ # tno <이름> <받은 것> <없어야 하는 조각>
  if printf '%s' "$2" | grep -qF -- "$3"; then ng "$1" "$2"; else ok "$1"; fi
}

# 🔴 함수만 떼어 온다 — 스크립트를 통째로 source 하면 `.env` 검사에서 죽는다(API 키가 필요하다).
eval "$(sed -n '/^fix_tail_line()/,/^}/p' scripts/sync-buffer.sh)"

WANT="$(python3 -c 'import sys; sys.path.insert(0,"scripts"); import _locale_ko as k; print(k.WHAT_WE_DO)')"
# 🔴 편 슬러그의 **날짜가 기대값을 정한다** — `fix_tail_line` 은 `WHAT_WE_DO_HISTORY` 에서
#    «편 날짜로» 고르지, 늘 오늘 값을 쓰지 않는다(sync-buffer.sh 머리말 · ADR-0206).
#    초판은 슬러그를 `2026-09-02-편` 으로 주면서 기대값은 `WHAT_WE_DO`(오늘 값 = 2026-09-04
#    이후 문구)를 썼다 — 그래서 **코드가 규격대로 도는데 시험이 빨갛게** 떴다(2026-09-08 실측:
#    origin/main 에서도 2갈래 실패). 아래 슬러그는 오늘 값이 옳은 답이 되는 날짜여야 한다.
EPD="2026-09-08-편"
OLD="해외 아동발달 연구를 기반으로, 아이 말을 부모 말로 통역해요."

CAP="$(printf '%s\n' \
  "부모님들은 아이가 그럴 때 어떻게 하세요?" "" "—" \
  "리틀테일 (@littletale_official)" "$OLD" "다음 편이 궁금하면 팔로우해 두세요." "" \
  "동화를 읽는 아이에서," "동화를 만드는 아이로." "" "#육아 #아이마음")"

echo "▶ fix_tail_line — 고정 꼬리의 «하는 일» 한 줄만 간다"
GOT="$(fix_tail_line "$EPD" "$CAP")"
# 🔴 이 단언이 초판을 잡는다 — 빈 문자열이면 큐의 캡션이 통째로 지워진다.
if [ -n "$GOT" ]; then ok "빈 문자열을 안 돌려준다 (캡션 0자 회귀)"; else ng "빈 문자열을 안 돌려준다" "$GOT"; fi
t   "새 문구로 갈았다"        "$GOT" "$WANT"
tno "옛 문구가 안 남았다"      "$GOT" "$OLD"
t   "훅부는 그대로"           "$GOT" "부모님들은 아이가 그럴 때 어떻게 하세요?"
t   "팔로우 한 줄은 그대로"    "$GOT" "다음 편이 궁금하면 팔로우해 두세요."
t   "해시태그는 그대로"        "$GOT" "#육아 #아이마음"
# 줄 수가 같아야 한다 — 한 줄을 «갈아끼운» 것이지 넣거나 뺀 게 아니다.
N1="$(printf '%s\n' "$CAP" | wc -l | tr -d ' ')"; N2="$(printf '%s\n' "$GOT" | wc -l | tr -d ' ')"
if [ "$N1" = "$N2" ]; then ok "줄 수가 그대로 ($N1)"; else ng "줄 수가 그대로" "$N1 → $N2"; fi

echo "▶ 이미 새 문구면 그대로 돌려준다 (두 번 돌려도 같다)"
GOT2="$(fix_tail_line "$EPD" "$GOT")"
if [ "$GOT2" = "$GOT" ]; then ok "멱등이다"; else ng "멱등이다" "$GOT2"; fi

echo "▶ 구분선 위(훅부)는 안 만진다"
# 🔴 훅부에 같은 낱말이 있어도 건드리면 안 된다 — 고치는 건 «편마다 안 바뀌는 꼬리»뿐이다.
HOOK_CAP="$(printf '%s\n' "$OLD" "" "—" "리틀테일 (@littletale_official)" "$OLD")"
GOT3="$(fix_tail_line "$EPD" "$HOOK_CAP")"
if [ "$(printf '%s\n' "$GOT3" | head -1)" = "$OLD" ]; then ok "훅부의 같은 줄은 안 바꾼다"; else ng "훅부의 같은 줄은 안 바꾼다" "$GOT3"; fi
t "꼬리 쪽은 바꿨다" "$GOT3" "$WANT"

echo "▶ 구분선이 없으면 아무것도 안 바꾼다"
NOSEP="$(printf '%s\n' "질문 한 줄?" "$OLD")"
GOT4="$(fix_tail_line "$EPD" "$NOSEP")"
if [ "$GOT4" = "$NOSEP" ]; then ok "서명 블록이 없으면 손대지 않는다"; else ng "서명 블록이 없으면 손대지 않는다" "$GOT4"; fi

echo
[ "$FAIL" -eq 0 ] && echo "✅ $PASS 통과" || { echo "❌ $FAIL 실패 · $PASS 통과"; exit 1; }
