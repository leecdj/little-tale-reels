#!/usr/bin/env bash
# 카드뉴스 모션판에 BGM 을 입힌다 (2026-08-25 · ADR-0020 을 모션 트랙에 적용).
#
# 왜 따로 있나:
#   ADR-0020 은 «음원은 우리가 입힌다»를 정했지만 그 근거는 **대사가 묻힌다**였고,
#   구현도 대사 트랙이 있는 compose-reel.sh 안에 있다. 모션판(ADR-0050)은 대사가
#   없어서 그 경로를 못 탄다 — 그런데 ADR-0020 은 «음원 없이 게시»도 **기각**했다
#   (「무음 릴스는 도달에서 불리하고」). 그래서 이 한 단계가 필요하다.
#
# 🔴 대사가 없으므로 **음악이 오디오의 전부다.** compose-reel 의 LT_BGM_VOL=0.25 를
#    그대로 가져오면 안 된다 — 그 값은 «말보다 15dB 아래»를 만드는 값이고, 여기엔
#    말이 없다. 대신 방송 표준으로 **정규화**한다(I=-14 LUFS · TP=-1.5dB) — 인스타가
#    어차피 정규화하므로, 우리가 먼저 맞춰두면 편마다 크기가 안 갈린다.
#
# 🔴 보이스오버 카브(gen-bgm.py:424 · 350Hz -7dB)는 **Lyria 경로에만** 걸린다.
#    여기는 --sec/--mood 로 부르므로 합성 경로라 카브가 안 걸린다 — 팔 목소리가 없으니 맞다.
#
# 사용법: ./scripts/add-motion-bgm.sh output/drafts/<슬러그>
set -euo pipefail

DIR="${1:-}"
[ -n "$DIR" ] || { echo "사용법: $0 output/drafts/<슬러그>"; exit 2; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
MP4="$DIR/reel.mp4"
[ -f "$MP4" ] || { echo "❌ reel.mp4 없음: $MP4"; exit 1; }
command -v ffmpeg >/dev/null || { echo "❌ ffmpeg 없음"; exit 1; }

# 🔴 «고정 이름»은 세션 간 오염 경로다 (CLAUDE.md 커밋 위생 4) → $$ 로 가르고 trap 으로 치운다.
TMP="$DIR/.bgm-mux-$$.mp4"
trap 'rm -f "$TMP"' EXIT

SEC="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$MP4")"
# 🔴 곡은 영상보다 **짧으면 안 된다** — ffmpeg 은 짧아도 오류를 안 내고 뒤를 조용히 무음으로
#    남긴다(gen-bgm.py 가 같은 함정을 주석으로 적어뒀다). 0.3초 여유를 두고 굽는다.
GEN="$(python3 -c "print(f'{float('$SEC')+0.3:.2f}')")"
# 편마다 곡이 같으면 피드에서 «같은 영상»으로 읽힌다 (gen-bgm.py MOODS 주석) → meta 가 정한다
MOOD="$(python3 -c "
import json,sys
try: print(json.load(open('$DIR/meta.json',encoding='utf-8')).get('bgmMood') or 'warm')
except Exception: print('warm')")"

echo "🎵 $MOOD · ${GEN}초"
python3 "$ROOT/scripts/gen-bgm.py" "$DIR/bgm.mp3" --sec "$GEN" --mood "$MOOD" >/dev/null

# 🔴 `-map 0:v:0` 로 **영상만** 집는다 → 이미 오디오가 붙은 편에 다시 돌려도 트랙이 안 쌓인다.
#    영상은 `-c:v copy` — 다시 인코딩하면 커버 첫 프레임이 흔들린다.
ffmpeg -y -v error -i "$MP4" -i "$DIR/bgm.mp3" \
  -map 0:v:0 -map 1:a:0 -c:v copy \
  -af "loudnorm=I=-14:TP=-1.5:LRA=11,afade=t=out:st=$(python3 -c "print(f'{float('$SEC')-1.2:.2f}')"):d=1.2" \
  -c:a aac -b:a 128k -ar 48000 -ac 2 -shortest -movflags +faststart "$TMP"
mv "$TMP" "$MP4"

DUR="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$MP4" | cut -c1-5)"
STREAMS="$(ffprobe -v error -show_entries stream=codec_type -of csv=p=0 "$MP4" | tr '\n' '+' | sed 's/+$//')"
echo "✅ $MP4 — ${DUR}초 · 스트림 ${STREAMS}"
echo "   👤 크기는 귀로 봐야 합니다 — 정규화는 «편끼리 안 갈리게»만 보장합니다"
