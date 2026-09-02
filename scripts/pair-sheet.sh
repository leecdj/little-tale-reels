#!/usr/bin/env bash
# pair-sheet.sh — 컷마다 **시작 그림과 끝 그림을 나란히** 굽는다 → pairs/cutN.png
#
# 🔴 왜 생겼나 (2026-09-01 실측 · K75). 깜깜한방 컷1 은 시작 그림에 이불이 있고 끝 그림에
#    **없었다**(카메라 거리도 달랐다). Kling 은 두 프레임을 잇는 일을 하므로 5초 안에
#    **이불이 증발하고 카메라가 계속 패닝했다** — 「camera is locked off」를 프롬프트에
#    쓰고도 안 지켜졌다. 변화중앙이 0.46 으로 **높게** 찍혀서 숫자로는 «잘 움직인» 클립이었다.
#    그림 2장 + 클립 4.5크레딧을 갚았고, **짝을 나란히 놨으면 0원에 잡혔다.**
#
# 🔴 왜 «픽셀이 몇 % 다른가»가 아닌가. `check-pair-motion.py` 머리말이 그 실측을 이미
#    적어 뒀다 — 제일 적게 다른 컷이 성공했고 더 많이 다른 컷이 실패했다. 문턱을 %로 두면
#    멀쩡한 것을 막고 사고를 통과시킨다(이 레포는 오탐으로 검사기를 한 번 버렸다).
#    컷1 의 실패는 «전체가 너무 다르다»가 아니라 **«이름 붙인 물건이 한쪽에만 있다»**였고,
#    그건 비율로 못 잡는다. 사람이 두 장을 나란히 보면 0.5초에 잡는다.
#
# 🔴 그래서 «보라»는 지시가 아니라 **파일**로 낸다 — `face-sheet.sh`(삽질방지 ⑨)와 같은
#    처방이다. 「확인하라」로 적힌 규칙은 이 레포에서 이미 두 번 안 지켜졌다.
#
# 무엇을 보나 (두 장을 나란히 놓고 묻는다):
#   · 한쪽에만 있는 물건이 있나 — 이불·컵·가방. 있으면 클립에서 **증발하거나 튀어나온다**
#   · 카메라 거리가 같나 — 다르면 5초 내내 **밀리거나 당겨진다**
#   · 배우가 같은 사람인가 · 옷이 같은가
#   · 달라야 할 것(자세·시선·표정)이 **실제로 다른가** — 같으면 클립이 정지가 된다(K73)
#
# 사용:  ./scripts/pair-sheet.sh output/drafts/{슬러그} [--cut N]
# 종료:  0 = 정상(짝이 없어도 0 — 정지 전용 편은 짝이 없는 게 형식이다) · 1 = 입력 오류
# 🔴 2026-09-02: `gate-clips.sh` ④-6 에 걸면서 «짝 없음»을 0 으로 바꿨다. `step()` 은
#    0 이 아닌 값을 전부 실패로 세므로, 옛 `exit 2` 를 두면 **정지 전용 편이 관문에 걸린다** —
#    있지도 않은 문제로 게이트를 붉게 두면 사람이 검사기를 안 믿는다(A6 주석과 같은 조항).
set -euo pipefail

D="${1:?폴더를 주세요 — 예: output/drafts/2026-09-01-슬러그}"
D="$(cd "$D" && pwd)"                 # 🔴 절대경로 — 한글 폴더에서 상대경로는 조용히 어긋난다
ONLY=""
[ "${2:-}" = "--cut" ] && ONLY="${3:?--cut 뒤에 번호}"

SB="$D/storyboard.json"
[ -f "$SB" ] || { echo "❌ storyboard.json 없음: $SB" >&2; exit 1; }
mkdir -p "$D/pairs"

made=0
while read -r n; do
  [ -z "$ONLY" ] || [ "$ONLY" = "$n" ] || continue
  A="$D/scenes/cut$n-a.png"; B="$D/scenes/cut$n.png"
  # 🔴 정지 컷은 시작 그림이 없다 — 짝이 없는 게 형식이라 조용히 건너뛴다
  [ -f "$A" ] || continue
  [ -f "$B" ] || { echo "  ⚠️  컷$n 끝 그림이 없다 — 건너뜁니다" >&2; continue; }
  # 🔴 두 그림은 세로 크기가 다를 수 있다 (Kling·생성기가 1076x1920 · 768x1344 등으로 낸다).
  #    `scale=540:-1` 만 쓰면 높이가 갈려 `hstack` 이 «Failed to configure output pad» 로 죽는다 —
  #    2026-09-01 첫 판이 그렇게 한 쌍도 못 굽고 조용히 넘어갔다. 둘 다 **같은 판에 앉힌다.**
  ffmpeg -nostdin -y -v error -i "$A" -i "$B" -filter_complex \
    "[0:v]scale=540:960:force_original_aspect_ratio=decrease,pad=540:960:(ow-iw)/2:(oh-ih)/2:color=0x141414[a];\
[1:v]scale=540:960:force_original_aspect_ratio=decrease,pad=540:960:(ow-iw)/2:(oh-ih)/2:color=0x141414[b];\
[a][b]hstack" "$D/pairs/cut$n.png"
  echo "  ✓ 컷$n  시작 | 끝"
  made=$((made+1))
done < <(python3 -c "
import json, sys
sb = json.load(open(sys.argv[1], encoding='utf-8'))
for c in sb.get('cuts') or []:
    if c.get('kind') == 'scene' and not c.get('rcard'):
        print(c.get('n'))" "$SB")

if [ "$made" -eq 0 ]; then
  echo "⏭  짝이 없습니다 — 정지 그림 전용 편이면 정상입니다 ($D/scenes/cutN-a.png 없음)"
  exit 0
fi
echo "✅ $D/pairs/ · $made 쌍"
echo "   👤 두 장을 나란히 보고 물어라 — **한쪽에만 있는 물건이 있나 · 카메라 거리가 같나 ·"
echo "      달라야 할 것이 실제로 다른가.** 여기서 안 잡으면 클립 크레딧으로 갚는다 (K75)"
