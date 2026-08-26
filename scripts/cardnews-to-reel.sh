#!/usr/bin/env bash
# 카드뉴스 PNG 를 릴스로 굽는다 — 그림도 움직임도 건드리지 않는다 (2026-08-26 신설).
#
# ── 컷 길이: 장마다 다르다 (실측 근거) ────────────────────────────────
#   한 편 안에서 장별 글자수가 17자~140자로 **8배** 벌어진다(대사 장 ↔ 연구 카드 장).
#   한 값을 주면 대사 장은 늘어지고 연구 카드는 못 읽는다. 그래서 글자수로 잰다:
#       초 = BASE + 글자수 × 0.035      (하한 3.0 · 상한 7.0)
#   BASE 는 두 번 올랐다 — 1.2 → 1.6 → **2.0** (2026-08-26 사용자 "여전히 빠르다" ×2).
#   하한도 2.2 → 2.6 → **3.0**: 짧은 대사 장이 제일 빨라 보인다는 게 두 번의 공통 지적이었다.
#   상향폭은 매번 편당 +3~4초로 맞춘다(사용자 주문). 실측: +3.2~3.6초.
#   🔴 **첫 컷만 예외로 1초 짧다**(HOOK_CUT) — 아래 계산부 주석 참고.
#   🔴 이 계수는 **가정이지 실측이 아니다.** 게시 후 완주율로 조정한다(SCORECARD).
#
# ── 🔴 움직임을 넣지 않는다 (2026-08-26 사용자 확정) ────────────────
#   켄번즈(5% 느린 줌 · 방향 교대)를 한 번 넣어 봤고 **반려됐다**: "오히려 있으니까 어지러워".
#   `EXTERNAL-FACTS` 의 「2.5초 넘는 무변화는 리텐션 하락」은 **영상 문법 일반론**이고,
#   우리 화면은 **읽는 화면**이라 글자가 움직이면 읽기를 방해한다. 여기선 정지가 맞다.
#   다시 넣자는 제안이 오면 이 줄을 근거로 반려한다.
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
BASE, PER, LO, HI = 2.0, 0.035, 3.0, 7.0
HOOK_CUT = 1.0        # 첫 컷만 이만큼 짧다
slides = json.load(open(f"{d}/slides.json", encoding="utf-8"))
rows, total = [], 0.0
for i, s in enumerate(slides):
    png = os.path.abspath(f"{d}/slide-{i}.png")
    if not os.path.exists(png):
        sys.exit(f"❌ {png} 없음 — 먼저 렌더하세요")
    n = sum(len(re.sub(r"\s", "", l.get("text", ""))) for l in s.get("lines", []))
    n += sum(len(re.sub(r"\s", "", s[k])) for k in PROSE if isinstance(s.get(k), str))
    sec = round(min(HI, max(LO, BASE + n * PER)), 2)
    # 🔴 첫 컷만 1초 짧다 (2026-08-26 사용자 확정). 훅은 대사 한 줄이라 글자가 제일 적은데,
    #   하한(LO)에 걸려 나머지와 같은 초가 된다 — 그러면 시작이 느리게 느껴진다.
    #   «3초 리텐션이 1순위»(EXTERNAL-FACTS)라 첫 컷에서 지체하는 게 제일 비싸다.
    if i == 0:
        sec = round(max(1.5, sec - HOOK_CUT), 2)
    rows.append({"png": png, "sec": sec, "chars": n, "i": i})
    total += sec
json.dump({"rows": rows, "total": round(total, 2)}, open(planfile, "w"))
print("  " + " · ".join(f"{r['i']+1}장 {r['sec']}s({r['chars']}자)" for r in rows))
print(f"  총 {round(total,1)}초 · {len(rows)}장")
PY

[ "$MODE" = "--plan" ] && exit 0

TOTAL=$(python3 -c "import json;print(json.load(open('$PLAN'))['total'])")

echo "▶ 장별 길이 목록"
python3 - "$PLAN" "$WORK" <<'MKLIST'
import json, sys
plan, work = json.load(open(sys.argv[1])), sys.argv[2]
with open(f"{work}/list.txt", "w") as f:
    for r in plan["rows"]:
        f.write(f"file '{r['png']}'\nduration {r['sec']}\n")
    # 마지막 장을 한 번 더 적어야 그 duration 이 먹는다 (concat 데먹서 규칙).
    # 🔴 그 «한 번 더»가 마지막 장을 통째로 다시 재생시킨다 — 아래 -t 로 정확히 자른다.
    f.write(f"file '{plan['rows'][-1]['png']}'\n")
MKLIST

echo "▶ 인코딩 (정지 슬라이드 · 4:5 원본 비율)"
ffmpeg -y -loglevel error -f concat -safe 0 -i "$WORK/list.txt" \
  -c:v libx264 -pix_fmt yuv420p -r 30 -preset medium -crf 20 \
  -vf "scale=1080:-2:flags=lanczos,format=yuv420p" -t "$TOTAL" "$WORK/video.mp4"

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
