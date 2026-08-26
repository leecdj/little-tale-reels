#!/usr/bin/env bash
# 카드뉴스 PNG 를 릴스로 굽는다 — 그림은 그대로, 아주 느린 줌만 얹는다 (2026-08-26 신설).
#
# ── 컷 길이: 장마다 다르다 (실측 근거) ────────────────────────────────
#   한 편 안에서 장별 글자수가 17자~140자로 **8배** 벌어진다(대사 장 ↔ 연구 카드 장).
#   한 값을 주면 대사 장은 늘어지고 연구 카드는 못 읽는다. 그래서 글자수로 잰다:
#       초 = BASE + 글자수 × 0.035      (하한 2.6 · 상한 6.5)
#   BASE=1.6 — 초판 1.2 에서 올렸다(2026-08-26 사용자: "조금 빠르다, 편당 3~5초만 길게").
#   실측 상향폭: 편당 +3.2~3.7초.
#   🔴 이 계수는 **가정이지 실측이 아니다.** 게시 후 완주율로 조정한다(SCORECARD).
#
# ── 켄번즈: «아무것도 안 더한다»와 안 부딪히는 이유 ──────────────────
#   `EXTERNAL-FACTS` 「2.5초 넘게 시각 변화가 없으면 자극 밀도가 낮아 리텐션이 떨어진다」.
#   연구 카드 장은 6초 넘게 선다 — 거기가 정지 구간이다. 줌은 **내용을 더하는 게 아니라
#   정지를 없애는 것**이라 «추가 없음» 주문을 안 깬다. 5%만 움직이고 장마다 방향을 바꾼다.
#   지터를 막으려고 원본을 2배로 올린 뒤 줌한다(1080 에서 바로 줌하면 글자가 떤다).
#
# ── 비율 ──────────────────────────────────────────────────────────
#   4:5 원본 그대로. Buffer 릴스 요건이 4:5~9:16 이라 통과하고, 9:16 으로 늘리면
#   위아래 여백이 생겨 글자만 작아진다.
#
# ── 소리 ──────────────────────────────────────────────────────────
#   `$DIR/bgm.mp3` 가 있으면 깐다(우리가 만든 곡 — 저작권·표기 0, `gen-bgm.py`).
#   없으면 무음 AAC 를 넣는다 — 오디오 스트림 없는 mp4 를 거부하는 경로가 있다.
#
# 사용법:  ./scripts/cardnews-to-reel.sh output/approved/<슬러그> [출력.mp4]
#          ./scripts/cardnews-to-reel.sh output/approved/<슬러그> --plan   # 초만 계산
set -euo pipefail
cd "$(dirname "$0")/.."

if [ $# -lt 1 ]; then
  echo "사용법: $0 output/approved/<슬러그> [출력.mp4|--plan]"; exit 2
fi
DIR="$1"
[ -d "$DIR" ] || { echo "❌ 폴더 없음: $DIR"; exit 2; }
[ -f "$DIR/slides.json" ] || { echo "❌ slides.json 없음"; exit 2; }
MODE="${2:-}"
OUT="$DIR/reel.mp4"
case "$MODE" in --plan) ;; "") ;; *) OUT="$MODE" ;; esac

PLAN="$(mktemp "/tmp/lt-c2r-$$-plan-XXXX.json")"   # $$ 로 가른다 (커밋 위생 4)
WORK="/tmp/lt-c2r-$$-parts"
trap 'rm -rf "$PLAN" "$WORK"' EXIT
mkdir -p "$WORK"

python3 - "$DIR" "$PLAN" <<'PY'
import json, re, sys, os
d, planfile = sys.argv[1], sys.argv[2]
PROSE = ("text", "foot", "title", "promise", "soft", "line", "headline")
BASE, PER, LO, HI = 1.6, 0.035, 2.6, 6.5
slides = json.load(open(f"{d}/slides.json", encoding="utf-8"))
rows, total = [], 0.0
for i, s in enumerate(slides):
    png = os.path.abspath(f"{d}/slide-{i}.png")
    if not os.path.exists(png):
        sys.exit(f"❌ {png} 없음 — 먼저 렌더하세요")
    n = sum(len(re.sub(r"\s", "", l.get("text", ""))) for l in s.get("lines", []))
    n += sum(len(re.sub(r"\s", "", s[k])) for k in PROSE if isinstance(s.get(k), str))
    sec = round(min(HI, max(LO, BASE + n * PER)), 2)
    rows.append({"png": png, "sec": sec, "chars": n, "i": i})
    total += sec
json.dump({"rows": rows, "total": round(total, 2)}, open(planfile, "w"))
print("  " + " · ".join(f"{r['i']+1}장 {r['sec']}s({r['chars']}자)" for r in rows))
print(f"  총 {round(total,1)}초 · {len(rows)}장")
PY

[ "$MODE" = "--plan" ] && exit 0

TOTAL=$(python3 -c "import json;print(json.load(open('$PLAN'))['total'])")

echo "▶ 장별 클립 (켄번즈 5% · 방향 교대)"
python3 - "$PLAN" "$WORK" <<'PY' > "$WORK/cmds.sh"
import json, sys
plan, work = json.load(open(sys.argv[1])), sys.argv[2]
for r in plan["rows"]:
    n = max(2, int(round(r["sec"] * 30)))
    # 장마다 방향을 바꾼다 — 같은 방향만 반복하면 그것도 «변화 없음»으로 읽힌다
    z = (f"1+0.05*on/{n-1}" if r["i"] % 2 == 0 else f"1.05-0.05*on/{n-1}")
    vf = (f"scale=2160:2700:flags=lanczos,"
          f"zoompan=z='{z}':d={n}:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)'"
          f":s=1080x1350:fps=30,format=yuv420p")
    print(f'ffmpeg -y -loglevel error -i "{r["png"]}" -vf "{vf}" -frames:v {n} '
          f'-c:v libx264 -preset medium -crf 20 -r 30 "{work}/p{r["i"]:02d}.mp4"')
    print(f'printf "file \'{work}/p{r["i"]:02d}.mp4\'\\n" >> "{work}/list.txt"')
PY
bash "$WORK/cmds.sh"

echo "▶ 이어붙이기"
ffmpeg -y -loglevel error -f concat -safe 0 -i "$WORK/list.txt" -c copy "$WORK/video.mp4"

if [ -f "$DIR/bgm.mp3" ]; then
  echo "▶ 소리 입히기 (우리 곡 · 페이드 인 1.2s / 아웃 1.8s)"
  FO=$(python3 -c "print(max(0.1, $TOTAL - 1.8))")
  ffmpeg -y -loglevel error -i "$WORK/video.mp4" -i "$DIR/bgm.mp3" \
    -c:v copy -c:a aac -b:a 128k \
    -af "afade=t=in:st=0:d=1.2,afade=t=out:st=${FO}:d=1.8" \
    -t "$TOTAL" -movflags +faststart "$OUT"
  SND="우리 곡"
else
  echo "▶ 소리 없음 — 무음 트랙만 (컨테이너 요건)"
  ffmpeg -y -loglevel error -i "$WORK/video.mp4" \
    -f lavfi -i anullsrc=channel_layout=stereo:sample_rate=44100 \
    -c:v copy -c:a aac -b:a 96k -t "$TOTAL" -movflags +faststart "$OUT"
  SND="무음"
fi

D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT")
S=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$OUT")
MB=$(python3 -c "import os;print(round(os.path.getsize('$OUT')/1048576,1))")
echo "✅ $OUT · ${S} · $(printf %.1f "$D")초 · ${MB}MB · ${SND}"
python3 -c "
d=float('$D'); mb=float('$MB')
assert 3 <= d <= 900, f'❌ 길이 {d}s 가 Buffer 허용(3초~15분) 밖'
assert mb <= 300, f'❌ {mb}MB 가 300MB 초과'
print('   ✓ Buffer 릴스 요건 통과 (H.264 · 3초~15분 · 4:5 · 300MB 이하)')
"
