#!/usr/bin/env bash
# 🔴 **이미 구워진 마스터**에 클로징 노래를 얹는다 — 다시 굽지 않는다 (2026-09-21 신설).
#
# 왜 있나:
#   규격은 `compose-reel-v2.sh` 가 굽는 자리에서 노래를 깐다(REEL-GRAMMAR §2-0). 그런데
#   **이미 나간·예약된 편**은 다시 못 굽는 게 있다 — 그 편을 구운 워크트리가 지워져 폴더의
#   음성·클립계획이 예약본과 갈렸거나(ADR-0236), 컷 하나가 음성 예산을 넘어 막혀 있다.
#   그런 편을 다시 구우면 **승인된 본편이 바뀐다**(memory: edit-master-not-pipeline).
#   👉 그림은 그대로 두고 **소리만** 얹는다.
#
# 🔴 손 ffmpeg 으로 하지 않는 이유: 2026-09-21 에 한 편을 손으로 섞었더니 그 단계가
#    **사람 기억에만** 남았다 — 다음 편에서 아무도 모른다. 같은 자를 파일로 둔다.
#
# 사용법:
#   ./scripts/add-closing-song.sh output/drafts/{슬러그}            # {폴더}/closing.mp3 를 쓴다
#   LT_CLOSING_VOL=0.5 ./scripts/add-closing-song.sh <폴더>         # 음량 조절(기본 0.45)
#
# 하는 일:
#   ① 닫는 커튼 + CTA 구간 길이를 대본에서 구한다
#   ② 그 구간에만 노래를 페이드로 얹는다 (본편은 무음 그대로 — ADR-0117 과 안 부딪힌다)
#   ③ 천장을 지킨다 (`alimiter` −1.5 dBFS · `linear=true` loudnorm 이 못 지키는 자리)
#   ④ 영상 스트림은 **복사**다 — 한 프레임도 안 바뀐다
set -euo pipefail
D="${1:?편 폴더가 필요합니다}"
D="$(cd "$D" && pwd)"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
V="$D/reel.mp4"
SONG="$D/closing.mp3"
[ -f "$V" ]    || { echo "❌ $V 없음"; exit 1; }
[ -f "$SONG" ] || { echo "❌ 클로징 노래가 없습니다: $SONG"; echo "   python3 scripts/gen-bgm.py $SONG --sec 6 --mood playful"; exit 1; }

# 🔴 닫는 커튼 길이는 `compose-reel-v2.sh` 와 **같은 기본값**을 쓴다 — 두 곳이 갈리면
#    노래가 커튼 앞에서 시작하거나 CTA 를 덜 덮는다.
CLOSE_LEN="$(python3 -c "
import json,sys
sb=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8'))
meta=sb.get('meta') or {}
cta=float((sb.get('cta') or {}).get('sec') or 0)
cur=meta.get('curtainCloseSec')
cur=1.1 if cur is None else float(cur)
print(f'{cta+cur:.2f}')" "$D")"
TOTAL="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$V")"
AT="$(python3 -c "print(f'{max(0.0, float(\"$TOTAL\") - float(\"$CLOSE_LEN\")):.3f}')")"
MS="$(python3 -c "print(int(float(\"$AT\")*1000))")"
FO="$(python3 -c "print(f'{max(0.1, float(\"$CLOSE_LEN\") - 0.7):.2f}')")"
VOL="${LT_CLOSING_VOL:-0.45}"

TMP="$D/.reel.song.$$.mp4"
trap 'rm -f "$TMP"' EXIT
ffmpeg -y -v error -i "$V" -i "$SONG" -filter_complex \
  "[1:a]atrim=0:${CLOSE_LEN},asetpts=PTS-STARTPTS,afade=t=in:st=0:d=0.35,afade=t=out:st=${FO}:d=0.7,volume=${VOL},adelay=${MS}|${MS},apad[s];[0:a][s]amix=inputs=2:duration=first:normalize=0,alimiter=limit=-1.5dB:level=disabled[a]" \
  -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 192k -movflags +faststart "$TMP"
mv "$TMP" "$V"
trap - EXIT

TP="$(ffmpeg -hide_banner -nostats -i "$V" -af loudnorm=I=-14:TP=-1.5:LRA=11:print_format=json -f null - 2>&1 \
      | awk '/^\{/,/^\}/' | python3 -c "
import json,sys
try: print(json.load(sys.stdin)['input_tp'])
except Exception: print('?')")"
echo "✅ 클로징 노래 ${AT}초부터 ${CLOSE_LEN}초 (닫는 커튼 + CTA) · 트루 피크 ${TP} dBFS"
echo "   🔺 영상은 복사했습니다 — 그림은 한 프레임도 안 바뀝니다"
