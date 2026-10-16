#!/usr/bin/env bash
# 게이트 ① — «대본 승인» 기록. 사장님이 대본을 봤다는 흔적을 폴더에 남긴다 (approve-scenes.sh 와 같은 꼴).
#
# 🔴 왜 (2026-10-16 · P2 Task 2 · 설계서 §3-1): 지금은 대본 승인의 흔적이 커밋 메시지·채팅에만 있다. 조종간이
#    「대본 승인」을 누르면 러너가 **이 기록을 남긴 뒤** gen-scenes 를 돈다. 승인 뒤 대본이 바뀌면 해시가 깨져
#    다시 묻는다 — 「한 줄만 고쳤으니 괜찮겠지」가 그림을 다시 굽게 하는 자리다.
#
# 사용법:
#   ./scripts/approve-script.sh <편 폴더>            # 기록 (storyboard.json 의 sha256 + 시각)
#   ./scripts/approve-script.sh <편 폴더> --check    # 기록이 있고 지금 대본과 같은가 (러너 script 단계가 부른다)
# 종료코드: 0 · 1 승인 없음/대본 바뀜 · 2 storyboard.json 없음
set -euo pipefail
D="${1:?편 폴더}"; MODE="${2:-set}"
SB="$D/storyboard.json"
A="$D/.approved-script"   # 🔴 한 줄에 하나 — check-harness 의 손잡이 탐지가 줄머리 대입만 본다 (CONTRACTS · 2026-10-16)
[ -f "$SB" ] || { echo "❌ $SB 가 없다 — 대본부터" >&2; exit 2; }
# macOS 기본엔 shasum 이 있고 sha256sum 은 없을 수 있다 — 둘 중 있는 것으로
_hash() { if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$SB" | cut -d' ' -f1; else sha256sum "$SB" | cut -d' ' -f1; fi; }
H="$(_hash)"
if [ "$MODE" = "--check" ]; then
  [ -s "$A" ] || {
    echo "❌ 대본 승인이 없다 — 조종간 「대본 승인」 또는 사장님 말로 승인한 뒤:  ./scripts/approve-script.sh $D" >&2
    exit 1; }
  OLD="$(head -1 "$A")"
  [ "$OLD" = "$H" ] || {
    echo "❌ 승인 뒤에 대본이 바뀌었다 — 승인이 깨졌다. 다시 보여주고:  ./scripts/approve-script.sh $D" >&2
    echo "   승인 당시 $OLD" >&2; echo "   지금    $H" >&2
    exit 1; }
  echo "✓ 대본 승인 유효 ($(sed -n 2p "$A"))"; exit 0
fi
printf '%s\n%s\n' "$H" "$(date '+%Y-%m-%dT%H:%M%z')" > "$A"
echo "✅ 대본 승인 기록 — $D/.approved-script ($H)"
