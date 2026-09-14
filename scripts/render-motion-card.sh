#!/usr/bin/env bash
# 카드뉴스 모션판 렌더 — slides.json(top5) → motion.mp4 (1080×1920 · 크레딧 0원).
#
# 왜 있나 (2026-08-24 · ADR-0058):
#   TOP 5 판은 «한 화면에 다 있는 대체 문장 다섯 줄»이라 그 자체가 공유물이다
#   (sends per reach 가 릴스 1순위 신호 · docs/EXTERNAL-FACTS.md:34).
#   그런데 이미지로만 올리면 릴스 도달을 못 받는다. 그래서 **같은 판을 영상으로** 돌린다:
#   제목 → 행이 하나씩 채워짐 → 다 찬 판(스크린샷 자리) → CTA.
#
#   🔴 이건 릴스(make-reel)가 아니다. 장면·클립·연구 카드가 없고 계약도 다르다
#      (check-storyboard.py 는 이 산출물을 보지 않는다 — ADR-0058 §3).
#
#   🔴 Kling·Gemini 를 한 번도 안 부른다. Chrome 렌더 + ffmpeg 뿐이라 **0원**이고,
#      그래서 몇 번이든 다시 돌린다.
#
# 사용법:
#   ./scripts/render-motion-card.sh output/drafts/{슬러그}
#   FRAME_BATCH=3 ./scripts/render-motion-card.sh ...   # 스크린샷이 잘리면 batch 를 줄인다
set -euo pipefail

# 실행 중 편집 방어 — render-reel-frames.sh 와 같은 이유 (bash 는 바이트 오프셋으로 이어 읽는다)
if [ -z "${LT_SELF:-}" ]; then
  LT_ROOT="${LT_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
  _self="$(mktemp "${TMPDIR:-/tmp}/lt-mc.$$.XXXXXX")"
  cp "$0" "$_self"
  LT_SELF=1 LT_ROOT="$LT_ROOT" exec bash "$_self" "$@"
fi
rm -f "$0" 2>/dev/null || true
unset LT_SELF

# 🔴 `${1:?...}` 메시지 안에 `}` 를 쓰면 거기서 확장이 닫힌다 — 경로에 `}` 가 붙어
#    「slides.json 없음」으로 죽었다. 메시지는 중괄호 없이 쓴다.
DIR="${1:-}"
[ -n "$DIR" ] || { echo "사용법: $0 output/drafts/<슬러그>"; exit 2; }
ROOT="${LT_ROOT:?}"; cd "$ROOT"
SRC="$DIR/slides.json"
[ -f "$SRC" ] || { echo "❌ slides.json 없음: $SRC"; exit 1; }

# 🔴 이 기계엔 파이썬이 여럿이고 PIL 은 그중 하나에만 있다 — 자르기·빈 프레임 검사가 PIL 을 쓴다.
#    맨 python3 로 쓰면 「No module named 'PIL'」로 죽고, 그러면 «통과»가 아니라 «안 본 것»이다.
. "$ROOT/scripts/_resolve-py.sh"   # → $PY

CHROME="${CHROME:-$("$ROOT/scripts/_resolve-chrome.sh")}"   # 원격 세션(리눅스)은 _resolve-chrome.sh 가 /opt/pw-browsers/chromium 을 찾는다 (2026-09-13). 🔴 $ROOT 로 — 이 스크립트는 자기를 /tmp 로 복사해 돌므로 $(dirname "$0") 는 /tmp 다 (2026-09-14 실측: 물먹고싶어 편이 여기서 막혔다)
[ -x "$CHROME" ] || { echo "❌ Chrome 없음: $CHROME"; exit 1; }
command -v ffmpeg >/dev/null || { echo "❌ ffmpeg 없음"; exit 1; }

# 🔴 «고정 이름»은 전부 세션 간 오염 경로다 (CLAUDE.md 커밋 위생 4).
#    작업방·포트·Chrome 프로파일·임시 PNG 를 전부 $$ 로 가르고 trap 으로 치운다.
RUN="_mc-$$"
WORK="$ROOT/brand/$RUN"
UDD="/tmp/lt-mc-$$"
PORT="${LT_MOTION_PORT:-$(python3 -c "
import socket
s=socket.socket(); s.bind(('',0)); print(s.getsockname()[1]); s.close()")}"
SRVPID=""
cleanup() {
  [ -n "$SRVPID" ] && kill "$SRVPID" 2>/dev/null || true
  pkill -f "user-data-dir=$UDD" 2>/dev/null || true
  rm -rf "$WORK" "$UDD" /tmp/lt-mcshot-$$-*.png /tmp/lt-mclist-$$.txt
}
trap cleanup EXIT

SLUG="$(basename "${DIR%/}")"

# 🔴 채움 방식은 **편에 붙어 있어야 한다** (2026-08-25 · ADR-0058 §8분의 1).
#    환경변수로만 두면 다시 구울 때 조용히 18초 판으로 돌아간다 — 그래서 meta.json 이
#    권위고 MOTION_FILL 은 그걸 덮는 임시 손잡이다. bgmMood 와 같은 자리다.
FILL="${MOTION_FILL:-$(python3 -c "
import json
try: print(json.load(open('$DIR/meta.json',encoding='utf-8')).get('motionFill') or 'rows')
except Exception: print('rows')")}"
case "$FILL" in rows|once) ;; *) echo "❌ motionFill 은 rows|once 다 (받은 값: $FILL)"; exit 2;; esac
export FILL
OUT="$DIR/motion"
mkdir -p "$OUT"
rm -f "$OUT"/f-*.png

# ── 1. 프레임 계획 ────────────────────────────────────────────────
# 프레임 수와 프레임당 초를 **한 곳에서** 계산한다. 템플릿(motionFrames)과 순서가
# 같아야 하므로 산식을 여기 한 벌만 두고, 어긋나면 아래 ④ 에서 장수로 걸린다.
PLAN="$OUT/.plan.json"
python3 - "$SRC" "$PLAN" <<'PY' || exit 1
import json, os, sys
slides = json.load(open(sys.argv[1], encoding="utf-8"))
if not any(s.get("type") == "top5" for s in slides):
    sys.exit("❌ top5 장이 없다 — 모션판은 TOP 5 판을 영상으로 돌리는 트랙이다")

# 🔴 «너무 느려» (2026-08-24 사용자 판정 · 25초 판을 보고). 초당 12자는 **처음 읽는 글**
#    기준이고, 이 판은 그렇지 않다 — 앞 행이 화면에 그대로 남아 있어서 매 프레임 새로
#    읽는 건 **새로 뜬 한 행뿐**이다. 그리고 못 읽어도 마지막 «꽉 찬 판»이 전부 돌려준다.
#    그래서 초당 18자로 올리고 상한을 2.5초로 내렸다 (25.0 → 약 18초).
HOOK_SEC, FULL_SEC, CTA_SEC = 1.4, 2.8, 2.6
# 🔴 fill=once — 다섯 줄을 «한꺼번에» 띄우고 편 전체를 8초로 짠다 (2026-08-25 사용자 지시).
#    행을 하나씩 세우던 18초 판과 **읽는 방식이 다르다**: 여기선 아무도 다섯 줄을 다 못
#    읽는다(226자 ÷ 18cps ≈ 12.6초). 대신 8초짜리는 인스타가 **되감아 다시 재생**하고,
#    이 트랙의 목적은 처음부터 읽히는 게 아니라 «다 찬 판»이 캡처되는 것이다(§4).
#    제목 한 박자만 남긴다 — 후킹을 다섯 줄과 동시에 던지면 어디도 안 읽힌다.
ONCE_TOTAL = float(os.environ.get("MOTION_TOTAL", "8.0"))
ONCE_HOOK, ONCE_CTA = 1.0, 2.4
FILL = os.environ.get("FILL", "rows")
# 🔴 커버 — 그리드 썸네일용 정지 한 장. 영상 맨 앞에 **1프레임만** 선다
#    (0.05초 · 30fps 에서 1~2프레임). 릴스 트랙이 2026-08-19 에 쓴 수법과 같다
#    (ADR-0032 ④ · compose-reel.sh COVER_FRAMES=1 — 「영상 들어가자마자 재생되도록」).
#    왜 필요한가: 프로필 그리드는 위아래 20% 를 자르는데(EXTERNAL-FACTS.md:31)
#    본판 제목이 y=129~275 라 통째로 잘려 나간다. 실측하면 그리드에 나가던 건
#    「빈 하늘색 사각형 + 머리카락 끝」이었다. 커버만 제목을 안전대 안으로 내린다.
COVER_SEC = 0.05
ROW_MIN, ROW_MAX, CPS = 1.5, 2.5, 18.0
# 🔴 가속 — 뒤로 갈수록 짧아져야 텐션이 오른다 (check-storyboard S50 과 같은 취지).
#    마지막 행이 제일 길면 완주 직전에 놓친다. 첫 행 1.0 → 끝 행 0.85 로 선형.
ACCEL_END = 0.85
SPEED = float(os.environ.get("MOTION_SPEED", "1"))   # >1 이면 더 빠르게

def strip(t):
    return (t or "").replace("[[", "").replace("]]", "").replace("==", "")

frames = []
for i, s in enumerate(slides):
    if s.get("type") != "top5":
        sec = ONCE_CTA if FILL == "once" else round(CTA_SEC / SPEED, 2)
        frames.append({"slide": i, "sec": sec, "why": "CTA"})
        continue
    items = s.get("items") or []
    # 🔴 순서·장수가 템플릿 motionFrames() 와 **같아야** 한다. 커버도 거기서
    #    `if (!out.length)` 로 첫 top5 판에만 한 번 붙는다 — 한쪽만 고치지 말 것.
    if not frames:
        frames.append({"slide": i, "upto": 0, "tail": False, "cover": True,
                       "sec": COVER_SEC, "why": "커버 (그리드 썸네일 · 1프레임)"})
    if FILL == "once":
        # 커버 + 제목 + 꽉 찬 판. CTA 는 아래 루프 밖에서 붙으므로 여기서 빼둔다.
        full = round(ONCE_TOTAL - COVER_SEC - ONCE_HOOK - ONCE_CTA, 2)
        if full < 2.0:
            sys.exit(f"❌ MOTION_TOTAL={ONCE_TOTAL} 는 너무 짧다 — 꽉 찬 판이 {full}초뿐이다")
        frames.append({"slide": i, "upto": 0, "tail": False,
                       "sec": ONCE_HOOK, "why": "제목"})
        frames.append({"slide": i, "upto": len(items), "tail": True,
                       "sec": full, "why": f"꽉 찬 판 {len(items)}행 동시 (스크린샷 자리)"})
        continue
    frames.append({"slide": i, "upto": 0, "tail": False,
                   "sec": round(HOOK_SEC / SPEED, 2), "why": "제목"})
    last = max(1, len(items) - 1)
    for k, it in enumerate(items, 1):
        n = sum(len(strip(it.get(f))) for f in ("said", "why", "alt"))
        accel = 1.0 - (1.0 - ACCEL_END) * ((k - 1) / last)
        sec = round(min(ROW_MAX, max(ROW_MIN, n / CPS)) * accel / SPEED, 2)
        frames.append({"slide": i, "upto": k, "tail": False, "sec": sec, "why": f"{k}행 ({n}자)"})
    frames.append({"slide": i, "upto": len(items), "tail": True,
                   "sec": round(FULL_SEC / SPEED, 2), "why": "꽉 찬 판 (스크린샷 자리)"})

total = sum(f["sec"] for f in frames)
json.dump({"frames": frames, "total": round(total, 2)},
          open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(f"① 프레임 {len(frames)}장 · 총 {total:.1f}초")
for j, f in enumerate(frames):
    print(f"   f-{j}  {f['sec']:>4.1f}초  {f['why']}")
PY

N="$(python3 -c "import json;print(len(json.load(open('$PLAN',encoding='utf-8'))['frames']))")"

# ── 2. 작업본 ─────────────────────────────────────────────────────
# 두 지뢰를 코드로 막는다 (rerender-cardnews.sh 와 같다):
#   ① 치환을 lambda 로 — 문자열로 주면 JSON 의 \n 이 진짜 줄바꿈으로 풀려 스크립트가 깨진다
#   ② tokens.css 를 절대경로로 — 서버 루트가 brand/ 라 상대경로는 404 → 순백 프레임
echo "② 작업본"
mkdir -p "$WORK"
python3 - "$ROOT" "$DIR" "$WORK" <<'PY' || exit 1
import json, re, sys
root, folder, work = sys.argv[1], sys.argv[2], sys.argv[3]
tpl = open(f"{root}/brand/templates/cardnews.html", encoding="utf-8").read()
slides = json.load(open(f"{folder}/slides.json", encoding="utf-8"))
body = "const SLIDES = " + json.dumps(slides, ensure_ascii=False, indent=2) + ";"
out, n = re.subn(r"const SLIDES = \[.*?\n\];", lambda m: body, tpl, count=1, flags=re.S)
out, m = re.subn(r'href="\.\./tokens\.css"', 'href="/tokens.css"', out, count=1)
if n != 1: sys.exit("❌ 템플릿에서 SLIDES 배열을 못 찾았다")
if m != 1: sys.exit("❌ 템플릿에서 tokens.css 경로를 못 찾았다")
open(f"{work}/render.html", "w", encoding="utf-8").write(out)
PY
# 장면 이미지(밀리 컷·CTA 그림)는 `/assets/...` 로 참조된다 — 서버 루트에 그 폴더가 있어야 한다
[ -d "$ROOT/brand/assets" ] || { echo "❌ brand/assets 없음 — 그림이 빈 사각형으로 나간다"; exit 1; }

# ── 3. 서버 ───────────────────────────────────────────────────────
# 🔴 재사용하지 않는다. 재사용이 곧 오염 경로였다 (2026-08-18 · 남의 편이 구워졌다).
( cd "$ROOT/brand" && exec python3 -m http.server "$PORT" >/dev/null 2>&1 ) &
SRVPID=$!
for _ in 1 2 3 4 5 6 7 8 9 10; do
  curl -sf -m 2 "http://localhost:$PORT/$RUN/render.html" >/dev/null 2>&1 && break; sleep 0.5
done
curl -sf -m 2 "http://localhost:$PORT/$RUN/render.html" >/dev/null 2>&1 || {
  echo "❌ 서버가 작업본을 못 준다 (:$PORT)"; exit 1; }
echo "③ 서버 :$PORT"

# ── 4. 캡처 ───────────────────────────────────────────────────────
# 🔴 세로로 다 쌓아 한 번에 찍으면 **조용히 잘린다** (render-reel-frames.sh 실측:
#    23장=44,160px 에서 16장만 나왔다). 나눠 찍고, 아래에서 장수를 센다.
BATCH="${FRAME_BATCH:-4}"
echo "④ 캡처 ${N}장 · ${BATCH}장씩"
i=0
while [ "$i" -lt "$N" ]; do
  CNT=$(( N - i < BATCH ? N - i : BATCH ))
  BH=$(( 1920 * CNT ))
  SHOT="/tmp/lt-mcshot-$$-$i.png"
  rm -rf "$UDD" "$SHOT"
  # Chrome 은 스크린샷 뒤 non-zero 로 끝날 때가 있고 set -e 가 그걸 죽인다 → alarm + || true
  perl -e 'alarm 90; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --no-first-run --no-default-browser-check --disable-extensions --hide-scrollbars \
    --force-device-scale-factor=1 --window-size=1080,$BH --user-data-dir="$UDD" \
    --virtual-time-budget=6000 --screenshot="$SHOT" \
    "http://localhost:$PORT/$RUN/render.html?motion=1&ratio=9x16&strip=1&fill=$FILL&from=$i&take=$CNT" \
    >/dev/null 2>&1 || true
  [ -s "$SHOT" ] || { echo "❌ 캡처 실패 (프레임 $i~)"; exit 1; }
  "$PY" - "$SHOT" "$OUT" "$i" "$CNT" <<'PY' || exit 1
import sys
from PIL import Image
shot, out, start, cnt = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4])
im = Image.open(shot)
need = 1920 * cnt
if im.height < need:
    sys.exit(f"❌ 스크린샷이 잘렸다 — {im.height}px 인데 {need}px 이 필요하다. "
             f"FRAME_BATCH 를 줄여라 (지금 {cnt})")
for k in range(cnt):
    im.crop((0, 1920 * k, 1080, 1920 * (k + 1))).save(f"{out}/f-{start + k}.png")
PY
  i=$(( i + CNT ))
done

GOT="$(ls "$OUT"/f-*.png 2>/dev/null | wc -l | tr -d ' ')"
[ "$GOT" = "$N" ] || { echo "❌ 프레임 ${GOT}/${N}장 — 계획과 다르다"; exit 1; }

# 🔴 순백 프레임 방어 — 404(tokens.css·assets)면 렌더가 «성공»하고 흰 장이 나온다.
"$PY" - "$OUT" "$N" <<'PY' || exit 1
import sys
from PIL import Image
out, n = sys.argv[1], int(sys.argv[2])
bad = []
for k in range(n):
    im = Image.open(f"{out}/f-{k}.png").convert("RGB").resize((108, 192))
    if len(set(im.getdata())) < 12:      # 고유색 12 미만 = 사실상 빈 장
        bad.append(k)
if bad:
    sys.exit(f"❌ 빈 프레임: {bad} — tokens.css 나 /assets 를 서버가 못 준 것이다")
print("⑤ 빈 프레임 없음")
PY

# ── 5. 합성 ───────────────────────────────────────────────────────
LIST="/tmp/lt-mclist-$$.txt"
python3 - "$PLAN" "$OUT" "$LIST" <<'PY' || exit 1
import json, os, sys
plan = json.load(open(sys.argv[1], encoding="utf-8"))
out, lst = os.path.abspath(sys.argv[2]), sys.argv[3]
with open(lst, "w", encoding="utf-8") as f:
    for k, fr in enumerate(plan["frames"]):
        f.write(f"file '{out}/f-{k}.png'\nduration {fr['sec']}\n")
    # concat demuxer 는 마지막 항목의 duration 을 무시한다 — 한 번 더 적어야 끝까지 머문다
    f.write(f"file '{out}/f-{len(plan['frames']) - 1}.png'\n")
PY
# 🔴 `reel.mp4` 로 낸다 (2026-08-24 사용자 «영상판만 올리자, 이미지판은 빼고»).
#    publish-buffer.sh 는 `reel.mp4` 가 있으면 그걸 올리고 `slide-*.png` 를 안 본다 —
#    이름 하나로 «이 편은 영상으로 나간다»가 정해진다. 새 분기를 만들지 않는다.
MP4="$DIR/reel.mp4"
# 🔴 `-t` 로 계획 길이에 딱 자른다. concat 디먹서는 마지막 항목의 duration 을 무시해서
#    끝 프레임을 한 번 더 적어야 하는데, 그러면 그 프레임이 **두 번 재생돼** 계획보다
#    마지막 초만큼 길어진다 (실측: 계획 25.0초 → 산출 28.0초).
TOT="$(python3 -c "import json;print(json.load(open('$PLAN',encoding='utf-8'))['total'])")"
ffmpeg -y -f concat -safe 0 -i "$LIST" -t "$TOT" \
  -vf "fps=30,format=yuv420p,setsar=1" -c:v libx264 -preset medium -crf 20 \
  -movflags +faststart "$MP4" >/dev/null 2>&1 || { echo "❌ ffmpeg 실패"; exit 1; }

# 🔴 커버를 파일로도 남긴다 (2026-08-25). Buffer API 는 프레임 오프셋만 받지만
#    사람이 인스타 앱에서 올릴 때는 「커버 사진」을 이미지로 고른다 — 그 경로용이다.
#    릴스 트랙도 같은 걸 한다 (render-reel-frames.sh:363).
cp "$OUT/f-0.png" "$DIR/cover.png"

DUR="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$MP4" | cut -c1-5)"
SIZE="$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$MP4")"
echo "✅ $MP4 — ${SIZE} · ${DUR}초 · 프레임 ${N}장 · 크레딧 0원"
echo "   🖼  $DIR/cover.png — 커버(영상 첫 프레임과 같은 장)"

# ── 6. BGM ────────────────────────────────────────────────────────
# 🔴 ADR-0020 은 «음원 없이 게시»를 **기각**했다(「무음 릴스는 도달에서 불리하고」).
#    모션판은 대사가 없어서 compose-reel 의 더킹 경로를 못 타므로 여기서 따로 입힌다.
#    실패해도 편을 죽이지 않는다 — 무음 mp4 는 이미 나와 있고, BGM 은 뒤에 다시 붙일 수 있다.
"$ROOT/scripts/add-motion-bgm.sh" "$DIR" || echo "⚠️ BGM 실패 — 무음 상태로 남습니다"
echo "   👤 픽셀로 못 보는 것 — 행이 채워지는 리듬은 눈으로 봐야 한다"
