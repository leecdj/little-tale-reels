#!/usr/bin/env bash
# make-caption.py 동작 검증 (실행 기반 — 이 저장소엔 테스트 프레임워크가 없다)
#
# 🔴 왜 생겼나: 릴스 1호까지 **릴스에는 캡션이 없었다.** 무음 릴스에서 캡션 첫 줄이
#    「무슨 말인지」를 전하는 유일한 문자 통로인데 그게 비어 있었다 (2026-08-17).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mk() { # mk <이름> [파이썬 변형문]
  local d="$TMP/$1"; mkdir -p "$d"
  MUT="${2:-}" python3 - "$d" <<'PY'
import json, os, sys
d = {"meta": {"insight": "«나중에»가 언제인지 몰라요",
              "takeaway": "시계 대신 손바닥에 표시해요",
              "ask": "우리 아이는 어떻게 받아들이나요?"},
     "cuts": [{"n": 0, "vo": ["그림자가 먼저 도착해 있어"]}],
     "cta": {"promise": "답할 말을 [[매일 밤 한 장]]씩 올려요.",
             "soft": "아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요."}}
mut = os.environ.get("MUT", "")
if mut:
    exec(mut)
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False)
PY
  echo "$d"
}
cap() { python3 scripts/make-caption.py "$1" --stdout 2>&1; }

echo "▶ make-caption.py"
D="$(mk ok)"
OUT="$(cap "$D")"
# 🔴 첫 줄이 한마디다 — 인스타는 캡션 두 줄만 «더 보기» 위에 보여준다
t "첫 줄이 속마음이다"       "$(echo "$OUT" | sed -n '2p')" "«나중에»가 언제인지 몰라요"
t "둘째 줄이 행동이다"       "$(echo "$OUT" | sed -n '3p')" "시계 대신 손바닥에 표시해요"
t "정기성 약속이 들어간다"    "$OUT" "매일 밤 한 장, 리틀테일"
# 🔴 맨 끝은 **North Star** 다 — 제품·링크 유도가 아니다 (ADR-0074 · 2026-08-27 사용자
#    「cta문구 바꿨잖아 … 규칙이 적용이 안 된 건가?」). 캡션 착지는 `cta.soft` 를 그대로
#    깔므로 `check-storyboard.SOFT` 를 바꾸면 여기까지 따라온다 — 그 배선을 이 줄이 지킨다.
# 🔴 픽스처 날짜(2026-08-20)가 `SOFT_SWITCH`(8/26) 이전이라 **옛 착지**가 맞다.
#    새 문구는 편 날짜로 갈린다 — 상수만 보고 단언하면 재고 편 동작을 못 지킨다.
t "맨 끝이 제품 예고다(옛 착지)" "$OUT" "프로필 링크에서 먼저 알려드려요"
# 마크업이 새어 나가면 인스타에 대괄호가 그대로 찍힌다
t "\[\[강조\]\] 마크업이 벗겨진다"   "$(echo "$OUT" | grep -c '\[\[')" "^0$"
t "== 강조 마크업이 벗겨진다"        "$(echo "$OUT" | grep -c '==')" "^0$"
t "// 는 줄바꿈이 된다"             "$(echo "$OUT" | grep -c '//')" "^0$"
t "첫 댓글은 질문 하나다"     "$OUT" "우리 아이는 어떻게 받아들이나요\?"
# CTA 가 셋이 되면 절대룰 3 위반이다 — 질문은 캡션에 넣지 않는다
t "질문이 캡션에 안 들어간다" "$(echo "$OUT" | sed -n '/caption.txt/,/comment.txt/p' | grep -c '받아들이나요')" "^0$"

t "ask 가 없으면 오류"       "$(cap "$(mk noask 'd["meta"].pop("ask")')")" "meta.ask 가 없습니다"
t "ask 없으면 exit 1"        "$(python3 scripts/make-caption.py "$(mk noask2 'd["meta"].pop("ask")')" >/dev/null 2>&1; echo $?)" "^1$"
t "storyboard 없으면 오류"    "$(python3 scripts/make-caption.py "$TMP/없음" 2>&1)" "storyboard.json 없음"

# 실제로 파일을 쓰는가 + BOM 이 없는가 (인스타 붙여넣기에서 첫 글자가 깨진다)
D2="$(mk write)"; python3 scripts/make-caption.py "$D2" >/dev/null 2>&1
t "caption.txt 를 쓴다"      "$([ -f "$D2/caption.txt" ] && echo ok)" "ok"
t "comment.txt 를 쓴다"      "$([ -f "$D2/comment.txt" ] && echo ok)" "ok"
# BOM(EF BB BF)이 붙으면 인스타 붙여넣기에서 첫 글자가 깨진다. 첫 바이트가 ef 면 안 된다.
t "BOM 없이 쓴다"            "$(head -c 1 "$D2/caption.txt" | xxd -p | grep -c '^ef$')" "^0$"

# 🔴 **사람이 쓴 것을 덮지 않는다** (2026-08-24). 2026-08-24 하루에 caption·comment 가
#    다섯 번 덮였다 — `recompose-reel.sh` 가 매번 이 스크립트를 부르는데 첫 댓글은
#    «뼈대만 깔고 사람이 채우는» 파일이라, 덮이면 사람이 쓴 고백이 «(B1 · 장면 …)»
#    골격으로 되돌아간다. 한 번은 사용자가 Buffer 에서 고친 문안까지 되밀렸다.
printf '사람이 쓴 고백입니다.\n' > "$D2/comment.txt"
printf '사람이 쓴 캡션입니다.\n' > "$D2/caption.txt"
python3 scripts/make-caption.py "$D2" >/dev/null 2>&1
t "있는 comment.txt 를 안 덮는다"  "$(cat "$D2/comment.txt")" "^사람이 쓴 고백입니다\.$"
t "있는 caption.txt 를 안 덮는다"  "$(cat "$D2/caption.txt")" "^사람이 쓴 캡션입니다\.$"
t "그대로 둔다고 알린다"          "$(python3 scripts/make-caption.py "$D2" 2>&1)"          "그대로 둡니다"
python3 scripts/make-caption.py "$D2" --force >/dev/null 2>&1
t "--force 는 덮는다"             "$(head -1 "$D2/comment.txt")" "B1 · 장면"
t "--force 는 옛 판을 남긴다"     "$(cat "$D2"/_versions/comment.txt.*.bak 2>/dev/null)" "^사람이 쓴 고백입니다\.$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
