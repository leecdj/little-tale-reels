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
case "$MODE" in --plan) ;; --bar|--no-bar|--pace=*) MODE="" ;; "") ;; *) OUT="$MODE" ;; esac

# ── 진행 바 (2026-08-26 사용자 확정) ────────────────────────────────
#   피드백: 「카드뉴스를 영상화해서 보는 사람 입장에선 **다음 장이 있는지가 안 느껴진다**.
#   넘어가는 것이고 언제 끝나는지도 느낄 수 있게 해야 한다」.
#   정지 슬라이드는 «읽는 화면»이라 안에서 움직일 수 없다(켄번즈 반려 · 위 주석).
#   그래서 **읽는 영역 밖**에 스토리 문법을 빌려온다 — 장 수만큼 칸을 나누고 지나온 칸을 채운다.
#   칸 분할이라 «넘어간다»와 «몇 장 남았다»를 한 장치가 같이 답한다.
#   🔴 이건 켄번즈의 재론이 아니다. 켄번즈는 **그림이** 움직여 글자를 방해한 것이고,
#      진행 바는 글자를 1픽셀도 안 가린다 (docs/LESSONS.md 참조).
# 🔴 **기본은 «없음»이다** (2026-08-26 18:05 사용자 반려: 「프로그래스 바는 없애자」).
#    같은 날 오후에 넣었다가 저녁에 빠졌다. 기계는 남기고 스위치만 껐다 —
#    다시 넣자는 말이 나오면 `--bar` 로 한 편만 구워 보고 판정하면 된다.
#    코드를 지우지 않은 이유: G4 게이트까지 음성 시험으로 검증해 둔 것이라
#    다시 만들면 그 검증을 처음부터 다시 해야 한다.
# ── 편별 «속도 배수» (2026-08-26 신설) ──────────────────────────────
#   피드백은 편마다 다르게 온다 — 「내사람 이거 좀 더 짧게」처럼 **한 편만** 빠르게 하라는
#   주문이 있다. 계수(BASE·PER·LO·HI)를 내리면 **이미 승인된 다른 편까지 같이 움직인다.**
#   그래서 계수는 두고 편별 배수만 곱한다. 하한(LO)에도 걸리지 않게 **맨 마지막에** 곱한다.
#   자리: `meta.json` 의 `reel_pace` (없으면 1.0) · 한 번 굽는 동안만 바꾸려면 `--pace=0.85`.
#   🔴 meta.json 에 적어야 **다시 구워도 같은 길이가 나온다.** 플래그만 쓰면 다음 번에 되돌아간다.
PACE=""
BAR=0
for a in "$@"; do
  [ "$a" = "--bar" ] && BAR=1
  case "$a" in --pace=*) PACE="${a#--pace=}" ;; esac
done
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

python3 - "$DIR" "$PLAN" "${PACE:-}" <<'PY'
import json, re, sys, os
d, planfile = sys.argv[1], sys.argv[2]
pace_arg = sys.argv[3] if len(sys.argv) > 3 else ""
PROSE = ("text", "foot", "title", "promise", "soft", "line", "headline")
BASE, PER, LO, HI = 2.1, 0.036, 3.0, 6.6
HOOK_CUT = 1.0        # 첫 컷만 이만큼 짧다
# 🔴 **연구 각주는 글자 수를 다 세지 않는다** (2026-08-26 사용자 지시).
#    「유저들은 연구 있는 장을 그렇게 오래 안 볼 거라 연구가 있다고 해서 너무 길 필요는 없어」.
#    각주는 «읽으면 좋고 아니어도 되는» 층이라 대사와 같은 무게로 초를 먹으면 안 된다.
#    실측: 각주가 60~90자여서 그 장 혼자 2~3초를 더 먹고 있었다.
FOOT_W = 0.45
slides = json.load(open(f"{d}/slides.json", encoding="utf-8"))
# 편별 속도 배수: 플래그 > meta.json > 1.0
PACE = 1.0
try:
    PACE = float(json.load(open(f"{d}/meta.json", encoding="utf-8")).get("reel_pace", 1.0))
except Exception:
    pass
if pace_arg:
    PACE = float(pace_arg)
rows, total = [], 0.0
for i, s in enumerate(slides):
    png = os.path.abspath(f"{d}/slide-{i}.png")
    if not os.path.exists(png):
        sys.exit(f"❌ {png} 없음 — 먼저 렌더하세요")
    n = sum(len(re.sub(r"\s", "", l.get("text", ""))) for l in s.get("lines", []))
    n += sum(len(re.sub(r"\s", "", s[k])) for k in PROSE
             if k != "foot" and isinstance(s.get(k), str))
    n += FOOT_W * len(re.sub(r"\s", "", s["foot"])) if isinstance(s.get("foot"), str) else 0
    sec = round(min(HI, max(LO, BASE + n * PER)), 2)
    # 🔴 첫 컷만 1초 짧다 (2026-08-26 사용자 확정). 훅은 대사 한 줄이라 글자가 제일 적은데,
    #   하한(LO)에 걸려 나머지와 같은 초가 된다 — 그러면 시작이 느리게 느껴진다.
    #   «3초 리텐션이 1순위»(EXTERNAL-FACTS)라 첫 컷에서 지체하는 게 제일 비싸다.
    if i == 0:
        sec = round(max(1.5, sec - HOOK_CUT), 2)
    # 🔴 배수는 **하한 뒤에** 곱한다 — 앞에 곱하면 LO 가 도로 끌어올려 아무것도 안 짧아진다.
    if PACE != 1.0:
        sec = round(max(1.5, sec * PACE), 2)
    rows.append({"png": png, "sec": sec, "chars": n, "i": i})
    total += sec
json.dump({"rows": rows, "total": round(total, 2)}, open(planfile, "w"))
print("  " + " · ".join(f"{r['i']+1}장 {r['sec']}s({r['chars']}자)" for r in rows))
print(f"  총 {round(total,1)}초 · {len(rows)}장" + (f" · 속도 배수 {PACE}" if PACE != 1.0 else ""))
PY

# ── --plan 도 계약 파일을 남긴다 (2026-08-26) ──────────────────────────
#   🔴 «계산했다»와 «읽는 쪽이 볼 수 있다»는 다르다 (CLAUDE.md §9).
#   전에는 --plan 이 `mktemp` 임시파일에만 쓰고 끝났다. 그런데 `gen-bgm.py --from` 은
#   `$DIR/.reel-plan.json` 의 길이로 곡을 잡는다 — 그래서 새 편에서 --plan 을 돌려도
#   그 파일이 안 생겼고, **곡이 반려된 사인파 폴백으로 떨어졌다.**
#   실패한 게 아니라 «순서를 두 번 돌아야 하는» 상태였다(굽기 → 곡 → 다시 굽기).
#   total 의 뜻은 굽기 경로와 **같게 둔다**(합계). 전환 반영 길이는 total_xf 다.
XFADE_PLAN=0.40
if [ "$MODE" = "--plan" ]; then
  python3 - "$PLAN" "$DIR" "$XFADE_PLAN" <<'MKPLAN'
import json, sys
plan = json.load(open(sys.argv[1]))
d, xf = sys.argv[2], float(sys.argv[3])
rows, n = plan["rows"], len(plan["rows"])
t = 0.0
for i, r in enumerate(rows):
    r["start"] = round(t, 3)
    t += r["sec"] - (xf if i < n - 1 else 0)
plan["total_xf"] = round(t, 3)
plan["xfade"] = xf
plan["bar"] = {"on": False}
plan["planned_only"] = True      # 아직 안 구웠다 — 영상이 없으니 픽셀 검사는 못 돈다
json.dump(plan, open(f"{d}/.reel-plan.json", "w"), ensure_ascii=False, indent=1)
MKPLAN
  exit 0
fi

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

# ── 페이지 넘김 (2026-08-26 사용자 지시: 「책이 넘어가는 것처럼」) ──────────
#   전에는 concat 데먹서로 «툭툭» 갈아끼웠다. 그래서 「다음 장이 있는지 안 느껴진다」는
#   피드백이 나왔고, 처음 답이 진행 바였는데 그건 반려됐다(위 주석). 두 번째 답이 이것이다 —
#   **장이 옆으로 밀려 들어온다.** 카드뉴스를 넘기는 손짓이라 포맷과도 맞는다.
#   🔴 켄번즈 반려와 다른 건이다: 켄번즈는 **한 장 안에서 그림이** 계속 움직여 읽기를
#      방해했고, 이건 **장과 장 사이**에서만 일어나 읽는 동안은 완전히 정지다.
#   🔴 전환 한 번이 XFADE 초를 «먹는다» — 총 길이 = 합 − (장수−1)×XFADE.
#      계약 파일의 컷 시작 시각도 그만큼 당겨야 검사기가 엉뚱한 프레임을 본다.
XFADE="$XFADE_PLAN"   # 위 --plan 분기와 같은 값을 쓴다 (두 곳에 적으면 갈린다)
echo "▶ 페이지 넘김 체인 (${XFADE}s · slideleft)"
python3 - "$PLAN" "$WORK" "$XFADE" "$CANVAS_H_SRC" <<'MKXF' > "$WORK/enc.sh"
import json, shlex, sys
plan, work, xf, ch = json.load(open(sys.argv[1])), sys.argv[2], float(sys.argv[3]), int(sys.argv[4])
rows = plan["rows"]
n = len(rows)
args, fc, prev = [], [], None
for i, r in enumerate(rows):
    args += ["-loop", "1", "-t", f"{r['sec']:.3f}", "-i", r["png"]]
    fc.append(f"[{i}:v]fps=30,scale=1080:{ch}:flags=lanczos,setsar=1,format=yuv420p[s{i}]")
acc = 0.0
for i, r in enumerate(rows):
    if i == 0:
        prev = "s0"; acc = r["sec"]; continue
    off = acc - xf                      # 지금까지의 «전환 반영» 길이에서 한 번 겹친다
    out = f"v{i}"
    fc.append(f"[{prev}][s{i}]xfade=transition=slideleft:duration={xf}:offset={off:.3f}[{out}]")
    prev = out
    acc = acc + r["sec"] - xf
total = round(acc, 2)
cmd = (["ffmpeg", "-y", "-loglevel", "error"] + args
       + ["-filter_complex", ";".join(fc), "-map", f"[{prev}]" if n > 1 else "[s0]",
          "-c:v", "libx264", "-pix_fmt", "yuv420p", "-r", "30", "-preset", "medium",
          "-crf", "20", "-t", f"{total:.3f}", f"{work}/video.mp4"])
print(" ".join(shlex.quote(c) for c in cmd))
# 계약 파일이 쓸 «전환 반영» 시작 시각
t = 0.0
for i, r in enumerate(rows):
    r["start"] = round(t, 3)
    t += r["sec"] - (xf if i < n - 1 else 0)
plan["total_xf"] = total
plan["xfade"] = xf
json.dump(plan, open(sys.argv[1], "w"))
MKXF
sh "$WORK/enc.sh"
TOTAL=$(python3 -c "import json;print(json.load(open('$PLAN'))['total_xf'])")

# ── 계약 파일 — 검사기가 «내가 뭘 구웠는지» 를 추측하지 않게 한다 ────────
#   CLAUDE.md §9: 새 중간 산출물은 CONTRACTS 표에 적는다. 쓰는 쪽이 여기고
#   읽는 쪽이 `scripts/check-cardnews-reel.py` 다.
python3 - "$PLAN" "$DIR" "$BAR" "$BAR_Y" "$BAR_H" "$BAR_MX" "$BAR_GAP" "$BAR_COLOR" "$BAR_TRACK" <<'MKCONTRACT'
import json, sys
plan = json.load(open(sys.argv[1]))
d, bar = sys.argv[2], sys.argv[3] == "1"
y, h, mx, gap = (int(sys.argv[i]) for i in (4, 5, 6, 7))
# 🔴 start 는 위 MKXF 가 **전환을 반영해** 이미 넣었다. 여기서 다시 세면
#    검사기가 컷마다 0.4초씩 밀린 프레임을 보게 된다.
plan["bar"] = ({"on": True, "y": y, "h": h, "mx": mx, "gap": gap,
                "color": sys.argv[8], "track": sys.argv[9],
                "n": len(plan["rows"])} if bar else {"on": False})
json.dump(plan, open(f"{d}/.reel-plan.json", "w"), ensure_ascii=False, indent=1)
MKCONTRACT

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
