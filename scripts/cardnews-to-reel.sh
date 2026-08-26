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
#   🔴 **9:16(1080×1920)** 으로 굽는다 (2026-08-26 · ADR-0075 조항 3).
#   전에는 4:5 였다. 근거가 「9:16 으로 늘리면 글자가 작아진다」였는데 **그 계산이 틀렸다** —
#   4:5 는 릴스 화면에서 가로에 맞춰 확대되고 9:16 도 가로를 꽉 채운다. 글자 크기는 같다.
#   그리고 인스타는 원본이 9:16 이 아니면 **커버를 가운데 9:16 으로 잘라 쓴다**(공식 도움말).
#   즉 재생 중에 안 잘려도 썸네일에서는 잘린다. 판은 렌더가 정한다 —
#   `rerender-cardnews.sh --ratio=9x16`. 여기서는 **들어온 PNG 규격을 그대로 따른다.**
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
case "$MODE" in --plan) ;; --no-bar) MODE="" ;; "") ;; *) OUT="$MODE" ;; esac

# ── 진행 바 (2026-08-26 사용자 확정) ────────────────────────────────
#   피드백: 「카드뉴스를 영상화해서 보는 사람 입장에선 **다음 장이 있는지가 안 느껴진다**.
#   넘어가는 것이고 언제 끝나는지도 느낄 수 있게 해야 한다」.
#   정지 슬라이드는 «읽는 화면»이라 안에서 움직일 수 없다(켄번즈 반려 · 위 주석).
#   그래서 **읽는 영역 밖**에 스토리 문법을 빌려온다 — 장 수만큼 칸을 나누고 지나온 칸을 채운다.
#   칸 분할이라 «넘어간다»와 «몇 장 남았다»를 한 장치가 같이 답한다.
#   🔴 이건 켄번즈의 재론이 아니다. 켄번즈는 **그림이** 움직여 글자를 방해한 것이고,
#      진행 바는 글자를 1픽셀도 안 가린다 (docs/LESSONS.md 참조).
BAR=1
for a in "$@"; do [ "$a" = "--no-bar" ] && BAR=0; done
# 🔴 바의 세로 자리는 **판 비율이 정한다** (2026-08-26 · 9:16 전환).
#   · 4:5(1350) — 릴스 화면에서 레터박스라 프레임 전체가 인스타 UI 아래에 온다.
#     맨 위 y=28 이면 되고, 1:1 크롭선(135) 위라 썸네일에는 안 들어간다.
#   · 9:16(1920) — 화면을 꽉 채우므로 위 200px 를 인스타 UI 가 **직접 덮는다.**
#     그 아래(210)로 내리되 프로필 그리드 크롭선(240) 위에 둔다 —
#     그래야 재생 중엔 보이고 그리드 타일에는 안 들어간다. 창이 30px 뿐이라 좁다.
CANVAS_H_SRC=$(ffprobe -v error -select_streams v:0 -show_entries stream=height -of csv=p=0 "$DIR/slide-0.png" 2>/dev/null || echo 1350)
case "$CANVAS_H_SRC" in
  1920) BAR_Y=210 ;;
  *)    BAR_Y=28 ;;
esac
BAR_H=8; BAR_MX=48; BAR_GAP=8
BAR_COLOR="0xEC7051"          # 지나온 칸 = 브랜드 코랄 (tokens.css --primary hsl(12 80% 62%))
# 🔴 안 지난 칸은 **불투명**이어야 한다 (2026-08-26 실측으로 고침).
#    처음엔 코랄 28% 반투명이었는데, 「내일이면」의 **노을 배경** 위에서 그 값이
#    (210,139,95) 로 섞여 **꽉 찬 칸과 구분이 안 됐다**(코랄과 거리 40). 화면으로도
#    애매했고 검사기도 8칸 중 8칸을 «점등»으로 읽었다. 반투명은 배경에 따라 색이
#    변하니 **바탕이 무엇이든 같은 색**이 되게 불투명 잉크로 깐다.
BAR_TRACK="0x3B322B"          # ink-900 계열 (tokens.css hsl(28 16% 20%))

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

if [ "$BAR" = "1" ]; then
  echo "▶ 진행 바 굽기 (칸 분할 · 지나온 칸 점등)"
  # 칸마다 drawbox 하나. 장 수가 8~9라 필터 체인이 짧다.
  python3 - "$PLAN" "$WORK" "$BAR_Y" "$BAR_H" "$BAR_MX" "$BAR_GAP" "$BAR_COLOR" "$BAR_TRACK" <<'MKBAR' > "$WORK/bar.sh"
import json, shlex, sys
# 🔴 `json.dumps` 로 셸 인자를 감싸지 않는다 — 한글 경로가 `\uXXXX` 로 이스케이프돼
#    ffmpeg 이 「No such file or directory」로 죽는다(실측 2026-08-26). 이 레포는 편
#    폴더가 전부 한글이라 «가끔»이 아니라 **항상** 걸린다 (CLAUDE.md §9 와 같은 계열).
plan, work = json.load(open(sys.argv[1])), sys.argv[2]
y, h, mx, gap = (int(sys.argv[i]) for i in (3, 4, 5, 6))
color, track = sys.argv[7], sys.argv[8]
rows = plan["rows"]
n = len(rows)
W = 1080
seg = (W - 2 * mx - gap * (n - 1)) / n
for i, r in enumerate(rows):
    boxes = []
    for k in range(n):
        x = mx + k * (seg + gap)
        # 지나온 칸 + 지금 칸 = 코랄, 나머지는 잉크 트랙. 둘 다 **불투명**이라
        # 바탕 그림이 무엇이든 같은 색으로 나온다 (위 주석 참고).
        c = color if k <= i else track
        boxes.append(f"drawbox=x={x:.0f}:y={y}:w={seg:.0f}:h={h}:color={c}@1:t=fill")
    out = f"{work}/p-{i:02d}.png"
    print("ffmpeg -y -loglevel error -i %s -vf %s %s"
          % (shlex.quote(r["png"]), shlex.quote(",".join(boxes)), shlex.quote(out)))
    r["png"] = out
json.dump(plan, open(sys.argv[1], "w"))
MKBAR
  sh "$WORK/bar.sh"
  # 🔴 전수로 확인한다 — 한 장이라도 안 구워지면 concat 이 «없는 파일»에서 멈추거나
  #    (더 나쁘게) 바가 없는 장이 섞인다. 「거의 다 됐다」는 통과가 아니다.
  python3 - "$PLAN" <<'CHKBAR'
import json, os, sys
rows = json.load(open(sys.argv[1]))["rows"]
missing = [r["png"] for r in rows if not os.path.exists(r["png"])]
if missing:
    sys.exit(f"❌ 진행 바가 안 구워진 장이 있습니다: {missing}")
print(f"   ✓ {len(rows)}장 전부 바가 얹혔습니다")
CHKBAR
fi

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

# ── 계약 파일 — 검사기가 «내가 뭘 구웠는지» 를 추측하지 않게 한다 ────────
#   CLAUDE.md §9: 새 중간 산출물은 CONTRACTS 표에 적는다. 쓰는 쪽이 여기고
#   읽는 쪽이 `scripts/check-cardnews-reel.py` 다.
python3 - "$PLAN" "$DIR" "$BAR" "$BAR_Y" "$BAR_H" "$BAR_MX" "$BAR_GAP" "$BAR_COLOR" "$BAR_TRACK" <<'MKCONTRACT'
import json, sys
plan = json.load(open(sys.argv[1]))
d, bar = sys.argv[2], sys.argv[3] == "1"
y, h, mx, gap = (int(sys.argv[i]) for i in (4, 5, 6, 7))
t = 0.0
for r in plan["rows"]:
    r["start"] = round(t, 3)
    t += r["sec"]
plan["bar"] = ({"on": True, "y": y, "h": h, "mx": mx, "gap": gap,
                "color": sys.argv[8], "track": sys.argv[9],
                "n": len(plan["rows"])} if bar else {"on": False})
json.dump(plan, open(f"{d}/.reel-plan.json", "w"), ensure_ascii=False, indent=1)
MKCONTRACT

echo "▶ 인코딩 (정지 슬라이드 · 원본 비율 유지 ${CANVAS_H_SRC}p)"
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
print('   ✓ Buffer 릴스 요건 통과 (H.264 · 3초~15분 · $S · 300MB 이하)')
"
