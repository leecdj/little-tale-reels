#!/usr/bin/env bash
# daily-run.sh 동작 검증 (실행 기반 — 이 저장소엔 테스트 프레임워크가 없다)
#
# 🔴 왜 생겼나 (2026-08-18): 이 파일 하나에서 «조용한 정지»가 하루에 세 번 나왔다.
#    ① 가드가 재고에 막혀 7일간 아무것도 안 만들었다 (종료코드 0, 로그만 남음)
#    ② 폰 전송이 글롭 사전순으로 11일 전 초안을 집었다
#    ③ `ls` 글롭이 빈 디렉터리에서 exit 1 → pipefail → set -e 로 **죽었다**
#    셋 다 «성공처럼 보이는 실패»다. 사람이 실행해 봐야 아는 종류라 여기서 기계로 잡는다.
#
# 🔴 실 레포의 output/drafts 를 절대 안 건드린다 — 이 레포엔 세션이 여럿 붙어 있다.
#    daily-run.sh 를 임시 샌드박스로 복사하고 외부 명령(claude·telegram·검수·osascript)을
#    전부 스텁으로 갈아끼운다.
set -uo pipefail
cd "$(dirname "$0")/.."
SRC="$PWD/scripts/daily-run.sh"
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qF -- "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 없음: '$3'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qF -- "$3"; then echo "  ✗ $1 — 있으면 안 됨: '$3'"; FAIL=1; else echo "  ✓ $1"; fi; }
tc() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 종료코드 $2 (기대 $3)"; FAIL=1; fi; }

sandbox(){ # sandbox → 샌드박스 경로 (외부 명령이 전부 스텁인 레포 껍데기)
  # 🔴 카운터를 쓰면 안 된다 — $(sandbox) 는 서브셸이라 증가가 부모에 안 남고
  #    모든 케이스가 «같은 폴더»를 재사용한다(앞 케이스의 초안이 뒤 케이스로 샌다).
  local sb; sb="$(mktemp -d "$TMP/sbXXXXXX")"
  mkdir -p "$sb/scripts" "$sb/bin" "$sb/output/drafts" "$sb/output/approved" "$sb/data"
  cp "$SRC" "$sb/scripts/daily-run.sh"
  # 텔레그램: 실제로 안 보내고 인자만 적는다
  printf '#!/bin/sh\nprintf "%%s\\n" "$*" >> "$(dirname "$0")/../telegram.log"\n' > "$sb/scripts/send-telegram.sh"
  # 검수 두 종: 통과(스텁). GATE 파일이 있으면 실패로 돈다
  printf 'import os,sys\nsys.exit(1 if os.path.exists("GATE_FAIL") else 0)\n' > "$sb/scripts/check-slides.py"
  cp "$sb/scripts/check-slides.py" "$sb/scripts/check-render.py"
  # claude: CLAUDE_MAKES 에 적힌 슬러그들을 완성본으로 만든다 (빈 값이면 아무것도 안 만든다)
  cat > "$sb/bin/claude" <<'STUB'
#!/bin/sh
for s in ${CLAUDE_MAKES:-}; do
  mkdir -p "output/drafts/$s"
  : > "output/drafts/$s/slide-0.png"; : > "output/drafts/$s/slides.json"; : > "output/drafts/$s/caption.txt"
done
exit 0
STUB
  printf '#!/bin/sh\nexit 0\n' > "$sb/bin/osascript"   # 맥 알림 — 테스트에선 무음
  chmod +x "$sb/scripts/send-telegram.sh" "$sb/bin/claude" "$sb/bin/osascript"
  echo "$sb"
}

draft(){ # draft <샌드박스> <슬러그> [meta.json 내용]
  mkdir -p "$1/output/drafts/$2"; : > "$1/output/drafts/$2/slide-0.png"
  [ -n "${3:-}" ] && printf '%s' "$3" > "$1/output/drafts/$2/meta.json"
  return 0
}
# 🔴 run 은 «전역» OUT·RC 에 담는다. $(run ...) 로 부르면 서브셸이라 RC 가 안 넘어온다.
export CLAUDE_MAKES=""
run(){ # run <샌드박스> [모드] → OUT (출력) · RC (종료코드)
  local sb="$1" mode="${2:-create}"
  OUT="$(cd "$sb" && PATH="$sb/bin:$PATH" ./scripts/daily-run.sh "$mode" 2>&1)"
  RC=$?
}

echo "▶ 빈 drafts — 예전엔 여기서 «죽었다» (ls 글롭 exit 1 → pipefail → set -e)"
SB="$(sandbox)"
CLAUDE_MAKES="2026-08-18-새편"; run "$SB"
tc "죽지 않고 정상 종료" "$RC" "0"
t  "생성까지 갔다"        "$OUT" "카드뉴스 자동 생성 시작"
t  "새 편을 확정 대기로 둔다" "$OUT" "확정 대기: 2026-08-18-새편"
# 🔴 ADR-0029: 초안을 폰으로 «밀지» 않는다. 상태 한 줄만 간다 — 폴더 경로가 가면 안 된다.
t  "초안을 폰으로 밀지 않는다" "$(cat "$SB/telegram.log" 2>/dev/null)" "--text"
tn "폴더 경로가 폰으로 안 간다" "$(cat "$SB/telegram.log" 2>/dev/null)" "output/drafts/2026-08-18-새편"

echo "▶ 빈 drafts + 생성이 아무것도 안 만들면"
SB="$(sandbox)"
CLAUDE_MAKES=""; run "$SB"
t  "새 폴더 없음을 알린다" "$OUT" "새 폴더가 안 생겼습니다"
tc "실패 코드로 끝난다"    "$RC" "1"

echo "▶ 재고가 있으면 — 생성을 멈추고 «폰으로» 알린다"
SB="$(sandbox)"; draft "$SB" 2026-08-07-떼쓰기; draft "$SB" 2026-08-08-자존감
CLAUDE_MAKES="2026-08-18-안만들어져야함"; run "$SB"
t  "대기 편 수를 센다"        "$OUT" "승인 대기 2편"
t  "가장 오래된 편과 나이"    "$OUT" "2026-08-07-떼쓰기"
tn "생성으로 안 넘어간다"     "$OUT" "카드뉴스 자동 생성 시작"
t  "폰으로 멈춤을 알린다"     "$(cat "$SB/telegram.log" 2>/dev/null)" "--text"
[ -d "$SB/output/drafts/2026-08-18-안만들어져야함" ] \
  && { echo "  ✗ 가드에 걸렸는데 생성됐다"; FAIL=1; } || echo "  ✓ 실제로 안 만들었다"

echo "▶ intro 는 재고로 안 센다 (ADR-0024 · 정원 3편 · 매일 리듬 밖)"
SB="$(sandbox)"
draft "$SB" 2026-08-18-intro1-무엇 '{"kind":"intro","pin":1,"axis":"무엇"}'
draft "$SB" 2026-08-18-intro2-어떻게 '{"kind":"intro","pin":2,"axis":"어떻게"}'
CLAUDE_MAKES="2026-08-18-정규편"; run "$SB"
t  "제외했다고 로그에 남긴다"  "$OUT" "intro 2편은 재고에서 제외"
t  "가드를 안 걸고 생성한다"   "$OUT" "카드뉴스 자동 생성 시작"
t  "새 정규편을 확정 대기로 둔다" "$OUT" "확정 대기: 2026-08-18-정규편"

echo "▶ intro + 정규편이 같이 있으면 — 정규편 때문에 멈춘다"
SB="$(sandbox)"
draft "$SB" 2026-08-18-intro1-무엇 '{"kind":"intro","pin":1}'
draft "$SB" 2026-08-08-자존감
CLAUDE_MAKES=""; run "$SB"
t "정규 1편만 센다" "$OUT" "승인 대기 1편"

echo "▶ 새 폴더가 둘이면 조용히 안 버린다"
SB="$(sandbox)"
CLAUDE_MAKES="2026-08-18-가 2026-08-18-나"; run "$SB"
t "몇 개인지 알린다"       "$OUT" "새 폴더가 2개입니다"
t "마지막 것을 쓴다"       "$OUT" "확정 대기: 2026-08-18-나"

echo "▶ 검수 실패면 폰으로 안 보낸다"
SB="$(sandbox)"; : > "$SB/GATE_FAIL"
CLAUDE_MAKES="2026-08-18-불합격"; run "$SB"
t  "검수 실패를 알린다"   "$OUT" "검수 실패"
tn "전송했다고 안 한다"   "$OUT" "텔레그램 전송:"

echo "▶ weekly 도 빈 drafts 에서 안 죽는다 (같은 글롭이 두 자리에 있었다)"
SB="$(sandbox)"
CLAUDE_MAKES="2026-08-18-주간편"; run "$SB" weekly
t "재고 0편에서 5편을 채우려 한다" "$OUT" "승인 대기 0편 → 5편 추가 생성"
t "배치가 끝까지 간다"             "$OUT" "주간 배치 완료"

echo
[ "$FAIL" -eq 0 ] && echo "✅ 전부 통과" || echo "❌ 실패 있음"
exit "$FAIL"
