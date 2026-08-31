#!/usr/bin/env bash
# recompose-reel.sh 동작 검증 (2026-08-29 신설 · ADR-0138)
#
# 🔴 이 테스트가 증명해야 하는 것: **텍스트 수정 루프가 «만들 때와 같은 체인»으로 굽는가.**
#    2026-08-29 까지 ⑦ 이 v1(`compose-reel.sh`)을 불렀고 커버 단계는 아예 없었다.
#    v1 은 `cuts[].clipTail` 을 모른다 — 또읽어줘 컷9 가 그 필드로 피하던 «빨간 장화»
#    구간이 재합성 뒤에 다시 화면에 나왔는데, **스크립트는 성공으로 끝났다.**
#    안 터지는 결함이라 «돌려 보고 확인»으로는 절대 안 잡힌다 (CLAUDE.md §9).
#
# 여기서 «돌려서» 보는 것은 조기 관문뿐이다 — 전체 실행은 Kling 클립·TTS·Chrome 렌더가
# 있어야 해서 테스트가 아니라 제작이 된다. 체인 자체는 check-harness.py ⑤ 가 본다.
set -uo pipefail
cd "$(cd "$(dirname "$0")/.." && pwd)"
FAIL=0
TMPD="$(mktemp -d "${TMPDIR:-/tmp}/lt-recompose-test.$$.XXXXXX")"   # 🔴 $$ (CLAUDE.md §4)
trap 'rm -rf "$TMPD"' EXIT
t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
nt() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는 것이 있다: '$3'"; FAIL=1; else echo "  ✓ $1"; fi; }

# ── ① 합성 체인 — 주석이 아니라 «실제로 부르는 줄»을 본다 ────────────────────
# 주석에 v2 를 적어두고 코드는 v1 을 부르는 것이 정확히 2026-08-29 이전의 상태였다.
CALLS="$(grep -nE '^[[:space:]]*\./scripts/' scripts/recompose-reel.sh)"
echo "▶ 합성 체인 (부르는 줄만)"
t  "compose-reel-v2.sh 를 부른다"        "$CALLS" "compose-reel-v2\.sh"
t  "prepend-cover.sh 를 부른다 (커버)"   "$CALLS" "prepend-cover\.sh"
nt "v1(compose-reel.sh)은 안 부른다"     "$CALLS" "scripts/compose-reel\.sh"
ORDER="$(printf '%s\n' "$CALLS" | grep -oE 'compose-reel-v2\.sh|prepend-cover\.sh' | tr '\n' ' ')"
t  "커버가 합성 «뒤»다"                  "$ORDER" "^compose-reel-v2\.sh prepend-cover\.sh $"

echo "▶ v1 은 경로에서 치워졌나 (ADR-0138)"
[ -f scripts/compose-reel.sh ] && { echo "  ✗ scripts/compose-reel.sh 가 아직 있다"; FAIL=1; } \
  || echo "  ✓ scripts/ 에 없다"
[ -f scripts/_archive/compose-reel.sh ] && echo "  ✓ _archive/ 에 보관돼 있다" \
  || { echo "  ✗ _archive/compose-reel.sh 가 없다 — 지우지 말고 보관한다"; FAIL=1; }

# ── ② 무음 편 조기 관문 — 실제로 돌려서 본다 ─────────────────────────────────
# 🔴 v2 는 줄마다 voice/v-{컷}-{줄}.mp3 를 요구한다. voice/ 가 없으면 옛 코드는
#    「무음 편으로 간다」고 **말하고 계속 갔다** — 거짓말이다. 합성기가 한참 뒤에
#    「조각 없음」으로 죽는다. 여기서 먼저, 무엇을 하라고까지 말하고 멈춰야 한다.
echo "▶ voice/ 없는 폴더 — 아무것도 굽기 전에 멈추는가"
D="$TMPD/무음편"; mkdir -p "$D"
cat > "$D/storyboard.json" <<'JSON'
{"meta": {"title": "테스트"}, "cuts": [{"n": 1, "vo": ["한 줄이에요"]}]}
JSON
OUT="$(./scripts/recompose-reel.sh "$D" 2>&1)"; RC=$?
t  "실패로 끝난다"                        "$RC"  "^1$"
t  "voice/ 가 없다고 말한다"              "$OUT" "voice 가 없습니다"
t  "목소리 편이면 무엇을 할지 알려준다"    "$OUT" "gen-voice\.sh"
t  "무음 편이면 다른 경로라고 알려준다"    "$OUT" "compose-silent-reel\.sh"
nt "옛 거짓말(«무음 편으로 간다»)이 없다" "$OUT" "무음 편으로 간다"
[ -f "$D/texts.edit.txt" ] && { echo "  ✗ 멈춘다면서 시트를 뽑았다"; FAIL=1; } \
  || echo "  ✓ 되박기·렌더까지 가지 않았다"

echo "▶ storyboard.json 없는 폴더 — 그대로 반려"
D2="$TMPD/빈폴더"; mkdir -p "$D2"
OUT="$(./scripts/recompose-reel.sh "$D2" 2>&1)"; RC=$?
t "실패로 끝난다"           "$RC"  "^1$"
t "storyboard 를 지목한다"  "$OUT" "storyboard\.json 없음"

# ── ③ 커버 관문 — 커버 없이 내보내지 않는다 ─────────────────────────────────
# 전체 실행 없이 그 분기만 본다. 「없으면 경고만 하고 지나간다」로 되돌아가면 여기서 걸린다.
echo "▶ 커버가 없으면 실패인가 (경고로 지나가면 안 된다)"
COVBLK="$(sed -n '/if \[ -f "\$DIR\/cover\.png" \]/,/^fi$/p' scripts/recompose-reel.sh)"
t  "cover.png 로 가른다"        "$COVBLK" "cover\.png"
t  "없으면 exit 1"              "$COVBLK" "exit 1"
nt "🔺 경고로 넘어가지 않는다"  "$COVBLK" "🔺"

[ "$FAIL" = "0" ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
