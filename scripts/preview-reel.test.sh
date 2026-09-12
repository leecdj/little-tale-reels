#!/usr/bin/env bash
# preview-reel.sh · _preview_placeholders.py 검증 (2026-09-13 · ADR-0377)
#
# 🔴 왜 있나: 애니매틱은 «클립 전»에 돌아야 하므로 그림이 한 장도 없어도 서야 한다. 자리
#    그림을 만드는 쪽이 깨지면 렌더가 «에셋 없음»으로 죽거나 — 더 나쁘게 — 검은 화면으로
#    조용히 지나간다(LESSONS 2026-08-27). 여기서 못 박는 것 넷:
#      ① 대본이 가리키는 png 가 전부 생긴다 (cuts[].img · cta.img · bustBg · cutN.png)
#      ② 진짜 그림은 덮어쓰지 않는다
#      ③ 생긴 PNG 가 1080×1920 이고 ffmpeg 이 읽는다 (zlib 손수 쓴 PNG 라 규격을 잰다)
#      ④ preview-reel.sh 가 모르는 옵션을 거부한다 · --preview 가 recompose 에 붙어 있다
#    TTS·렌더·합성은 여기서 안 돈다 — 키와 시간이 든다. 그건 실제 편이 잰다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
     else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-preview-test.$$.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

mkdir -p "$TMP/ep/scenes"
cat > "$TMP/ep/storyboard.json" <<'JSON'
{ "meta": { "title": "자리그림" },
  "cuts": [
    { "n": 0, "kind": "scene", "img": "cut0.png", "vo": ["첫 줄"] },
    { "n": 1, "kind": "scene", "img": "cut1.png", "vo": ["둘째 줄"] },
    { "n": 2, "kind": "scene", "rcard": true, "bustBg": "cut1.png", "vo": ["선생님 줄"] }
  ],
  "cta": { "img": "cut1.png" } }
JSON
# 진짜 그림 하나 — 덮어쓰면 안 된다
ffmpeg -y -loglevel error -f lavfi -i "color=c=red:s=1080x1920" -frames:v 1 "$TMP/ep/scenes/cut1.png"
REAL_SUM="$(shasum "$TMP/ep/scenes/cut1.png" | cut -c1-16)"

O="$(python3 scripts/_preview_placeholders.py "$TMP/ep" 2>&1)"
t "자리 그림 수를 말한다" "$O" '자리 그림 [0-9]+장'
t "없던 cut0.png 가 생긴다" "$(ls "$TMP/ep/scenes")" 'cut0\.png'
t "cut2.png (연구 컷) 도 생긴다" "$(ls "$TMP/ep/scenes")" 'cut2\.png'
t "진짜 그림은 그대로다" "$(shasum "$TMP/ep/scenes/cut1.png" | cut -c1-16)" "^$REAL_SUM$"
t "PNG 규격이 1080×1920 이고 ffmpeg 이 읽는다" \
  "$(ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$TMP/ep/scenes/cut0.png" 2>&1)" '^1080,1920$'
t "다시 돌려도 새로 만들지 않는다 (있는 건 둔다)" "$(python3 scripts/_preview_placeholders.py "$TMP/ep" 2>&1)" '자리 그림 0장'

O="$(./scripts/preview-reel.sh "$TMP/ep" --bogus 2>&1)"; RC=$?
t "모르는 옵션은 거부한다 (exit 2)" "$RC" '^2$'
t "recompose-reel.sh 가 --preview 를 안다" "$(grep -c -- '--preview' scripts/recompose-reel.sh)" '^[1-9]'
t "recompose 는 클립 뒤 대사 수정에 리롤 경고를 낸다" "$(grep -c '모든 줄\*\*이 새 테이크' scripts/recompose-reel.sh)" '^[1-9]'

[ "$FAIL" = 0 ] && echo "✅ preview-reel 통과" || { echo "❌ 실패"; exit 1; }
