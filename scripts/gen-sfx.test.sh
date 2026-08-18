#!/usr/bin/env bash
# gen-sfx.py 검증 — 효과음이 «실제로 소리가 나는 파일»인지 본다.
#
# 🔴 파일이 생겼는지만 보면 **무음 wav 도 통과한다.** 이 레포에서 하루에 두 번 겪은
#    «성공처럼 보이는 실패»와 같은 형태라(exit 0 ≠ 성공), 볼륨을 실제로 잰다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

echo "▶ 효과음 합성 (ADR-0034 ③)"
python3 scripts/gen-sfx.py --out "$TMP" >/dev/null 2>&1
for n in tick soft pop; do
  t "$n.wav 이 생긴다" "$([ -f "$TMP/$n.wav" ] && echo yes)" "^yes$"
  D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$TMP/$n.wav" 2>/dev/null)
  t "$n 길이가 0.05~0.40초" \
    "$(python3 -c "print('ok' if 0.05<=float('${D:-0}')<=0.40 else '${D:-없음}')")" "^ok$"
  # 🔴 무음이 아닌지 — 평균 볼륨이 -60dB 보다 커야 한다
  V=$(ffmpeg -hide_banner -nostdin -i "$TMP/$n.wav" -af volumedetect -f null - 2>&1 \
      | grep -oE 'mean_volume: -?[0-9.]+' | grep -oE '\-?[0-9.]+$')
  t "$n 이 무음이 아니다" \
    "$(python3 -c "print('ok' if float('${V:--99}') > -60 else '${V:-없음}')")" "^ok$"
  # 🔴 클리핑이 없는지 — 대사 위에 깔리므로 0dB 를 치면 말이 찌그러진다
  M=$(ffmpeg -hide_banner -nostdin -i "$TMP/$n.wav" -af volumedetect -f null - 2>&1 \
      | grep -oE 'max_volume: -?[0-9.]+' | grep -oE '\-?[0-9.]+$')
  t "$n 이 클리핑하지 않는다" \
    "$(python3 -c "print('ok' if float('${M:-0}') < -0.5 else '${M:-없음}')")" "^ok$"
done

echo "▶ 재실행"
BEFORE=$(stat -f %m "$TMP/tick.wav" 2>/dev/null || stat -c %Y "$TMP/tick.wav")
python3 scripts/gen-sfx.py --out "$TMP" >/dev/null 2>&1
AFTER=$(stat -f %m "$TMP/tick.wav" 2>/dev/null || stat -c %Y "$TMP/tick.wav")
t "있으면 다시 안 굽는다" "$([ "$BEFORE" = "$AFTER" ] && echo same)" "^same$"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
