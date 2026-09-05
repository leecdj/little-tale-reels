#!/usr/bin/env bash
# 카드뉴스 텍스트 왕복의 뒷반 — 시트 되박기 → 검사 → PNG 전장 재렌더 → 픽셀 검사.
#
# 왜 있나 (2026-08-18 · ADR-0022 조항 7):
#   `edit-slides.py --export` 로 글자를 뽑아 사람이 고치고 나면, 그 다음이 매번 손이었다.
#   되박고 · 작업본 만들고 · 서버 띄우고 · 8장 캡처하고 · 검사하는 다섯 단계다.
#   손으로 하면 «작업본 만들 때 두 번 밟은 지뢰»(cardnews-design SKILL.md)를 또 밟는다.
#
#   🔴 **재렌더는 0원이다.** 브라우저 스크린샷이라 클립도 TTS 도 없다. 그래서 몇 번이고 돌린다.
#
# 사용법:
#   ./scripts/rerender-cardnews.sh output/drafts/{슬러그}
#   ./scripts/rerender-cardnews.sh output/drafts/{슬러그} --no-apply   # 시트 없이 현재 JSON 으로만 다시 굽는다
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"
# 🔴 죽은-렌더 검사가 Pillow 를 쓴다. 맨 `python3` 은 이 기계에서 PIL 이 없어
#    검사가 크래시했고, `|| exit 1` 이 **캡처 루프를 통째로 멈췄다** (2026-08-23 실측:
#    2장짜리 편에서 2장째가 안 구워졌다). 레포에 이미 있는 해석기를 여기서도 쓴다.
. "$ROOT/scripts/_resolve-py.sh"   # → $PY

FOLDER="${1:-}"
[ -z "$FOLDER" ] && { echo "사용법: $0 output/drafts/{슬러그} [--no-apply]"; exit 2; }
[ -d "$FOLDER" ] || { echo "❌ 폴더 없음: $FOLDER"; exit 2; }
[ -f "$FOLDER/slides.json" ] || { echo "❌ slides.json 없음: $FOLDER"; exit 2; }
APPLY=1; ONLY=""; RATIO=""; PDF=0
for a in "${@:2}"; do
  case "$a" in
    --no-apply) APPLY=0 ;;
    --only=*)   ONLY="${a#--only=}" ;;   # 한 장만 다시 굽는다 (0부터)
    # 🔴 피드에 안 들어가는 판(DM 자산 등)은 비율이 다르다 (2026-08-24 · ADR-0058).
    #    캔버스 높이는 **템플릿 CSS 와 창 크기 둘 다** 맞춰야 한다 — 하나만 바꾸면
    #    남는 자리가 잘리거나 흰 띠로 나온다.
    --ratio=*)  RATIO="${a#--ratio=}" ;;
    # DM·인쇄로 나가는 판은 PNG 옆에 PDF 도 낸다 (링크 한 줄로 보내려면 PDF 가 편하다)
    --pdf)      PDF=1 ;;
  esac
done

# 🔴 비율은 **쓰기 전에** 검증한다. 전에는 이 case 가 ⑤ 캡처 직전(작업본보다 아래)에
#    있었는데, 그러면 «비율을 보고 갈리는» 아래 ②-b 가 이 case 의 부작용(오타면 뒤에서
#    죽는다)에 기대게 된다. 게이트가 다른 게이트의 부작용에 기대면 그 case 를 완화하거나
#    옮기는 순간 조용히 뚫린다 — `--ratio=9X16`(대문자) 하나면 자막 계획이 통째로 안 돈다.
case "$RATIO" in
  "")   CANVAS_H=1350; RATIO_Q="" ;;
  a4)   CANVAS_H=1527; RATIO_Q="&ratio=a4" ;;
  9x16) CANVAS_H=1920; RATIO_Q="&ratio=9x16" ;;
  *)    echo "❌ 모르는 --ratio: $RATIO (a4 · 9x16)"; exit 2 ;;
esac

SLUG="$(basename "${FOLDER%/}")"
# 🔴 작업본 이름은 **두 번 갈라야 한다** (2026-08-18, 이 스크립트가 첫날 두 번 다 밟았다):
#   ① 남과 안 겹치게 — `brand/_r/{슬러그}` 에는 cardnews-designer 작업본이 편별로 살아 있다
#      (gitignore 라 커밋에도 안 잡힌다). 같은 이름을 쓰면 끝의 `rm -rf` 가 **남의 작업본을 지운다.**
#   ② 나 자신과도 안 겹치게 — `_rerender` 고정 이름을 쓰자 **이 스크립트 두 개가 동시에 돌 때**
#      먼저 끝난 쪽의 `trap` 이 나중 쪽 작업본을 지웠다. 렌더는 404 를 찍어 **순백 7장**이 나왔고,
#      그 7장이 픽셀 게이트(R2·R5)에 걸려서야 드러났다.
#      → `$$` 로 가른다 (CLAUDE.md 커밋 위생 4 — "새 스크립트는 `$$` 로 가르고 `trap` 으로 치운다").
WORK_NAME="_rerender-$$"
WORK="$ROOT/brand/_r/$WORK_NAME"
# 서버도 같은 이유로 내 포트를 쓴다. 4599 를 재사용하면 남이 그 포트에 **다른 루트**로 서버를
# 띄웠을 때 조용히 엉뚱한 파일을 받는다 — 아래 ④에서 루트를 확인하고 아니면 내 포트로 띄운다.
PORT=4599
# 🔴 $$ 만으로는 부족했다 (2026-08-25 실측): 죽은 세션들의 서버가 4600~4899 에 수십 개
#    살아 있어서, $$ % 300 이 그중 하나와 겹치면 내 서버는 EADDRINUSE 로 조용히 죽고
#    serves_me 는 **남의 루트**에서 404 를 받는다. 빈 포트를 스캔해서 잡는다.
MY_PORT=$(( 4600 + ($$ % 300) ))
while lsof -ti:$MY_PORT >/dev/null 2>&1; do
  MY_PORT=$(( MY_PORT + 1 ))
  [ "$MY_PORT" -gt 4999 ] && { echo "❌ 4600~4999 가 전부 점유됐습니다"; exit 1; }
done
STARTED_SERVER=0

cleanup() {
  [ "$STARTED_SERVER" = "1" ] && kill "$SERVER_PID" 2>/dev/null
  rm -rf "$WORK"
  rm -rf /tmp/lt-shot-$$-* 2>/dev/null
}
trap cleanup EXIT

# ── 1. 시트 되박기 ────────────────────────────────────────────────
# 🔴 브리프 트랙은 원본이 brief.json 이고 slides.json 은 **파생본**이다 (ADR-0255).
#    그래서 시트는 brief.json 으로 되박고, 굽기 전에 **항상 다시 컴파일한다.**
#    컴파일을 건너뛰면 원본은 새 글인데 렌더는 옛 slides.json 을 보고 굽는다 —
#    터지지 않고 조용히 틀리는 자리다 (CLAUDE.md §커밋 위생 9).
if [ -f "$FOLDER/brief.json" ]; then
  if [ "$APPLY" = "1" ] && [ -f "$FOLDER/texts.edit.txt" ]; then
    echo "① 시트 되박기 (브리프 → brief.json)"
    python3 scripts/edit-brief.py --apply "$FOLDER" || exit 1
  elif [ "$APPLY" = "1" ]; then
    echo "① 시트 없음 (뽑으려면 edit-brief.py --export)"
  fi
  echo "①-b 컴파일 brief.json → slides.json"
  python3 scripts/build-brief.py "$FOLDER" || exit 1
elif [ "$APPLY" = "1" ] && [ -f "$FOLDER/texts.edit.txt" ]; then
  echo "① 시트 되박기"
  python3 scripts/edit-slides.py --apply "$FOLDER" || exit 1
elif [ "$APPLY" = "1" ]; then
  echo "① 시트 없음 — 현재 slides.json 으로 굽는다 (뽑으려면 edit-slides.py --export)"
fi

# ── 2. 텍스트 검사 (렌더 전에 건다 — 실패한 글자를 굽는 건 낭비다) ──
echo "② 텍스트 검사"
# 🔴 **재렌더는 «창작»이 아니다** (2026-08-20 실측으로 생긴 것).
#    A1·A3·A4·A9 는 「최근 3편과 겹치지 마라」는 **창작 다양성** 규칙이고, 기준은
#    제작 로그다. 이미 만들어 승인까지 난 편을 다시 굽는 데 그걸 걸면:
#      · 그 편이 로그에 없으면 **엉뚱한 최근 3편**과 비교된다 (재고 10편 중 7편이 이랬다)
#      · 로그에 있으면 **자기 자신**과 비교된다
#    실측: 재고 10편을 다시 구우려는데 8편이 «A3 캐스팅: 최근 3편이 전부 엄마»,
#    «A4 팔레트: 직전 편과 같은 P3» 로 막혔다. 글자 한 자 안 바꿨는데도.
#    빈 로그를 주면 이력 규칙만 자연히 꺼진다(recent 가 비어 조건이 성립 안 한다) —
#    폭·자수·해요체·표정 같은 **편 자체의 규격은 그대로 검사한다.**
#    새로 만드는 흐름은 `make-cardnews` 이고 거기서는 로그를 제대로 본다.
# 🔴 결과를 **종료코드에 싣지 않는다** (사용자 확정 2026-08-27). 여기 목적은 굽기 전에
#    «보여주는» 것이다 — 재고 편이 이 검사에 걸리는 건 알려진 상태고(내사람 캡션 342자 ·
#    배터리 훅 경고), 그걸로 재렌더를 막지 않는다. 막으려면 그때 여기에 실으면 된다.
# 🔴 트랙마다 계약이 다르다 (2026-09-03 · ADR-0255). `brief.json` 이 있으면 브리프
#    지면이고, 그 편에 `check-slides.py` 를 대면 밀리 지면 규칙(레시피 라벨 R1~R8 ·
#    첫 댓글 · 팔레트 교대)이 전부 «없다»고 짖는다. 없는 게 맞는 것들이다.
if [ -f "$FOLDER/brief.json" ]; then
  echo "   ①-b 컴파일이 브리프 계약을 이미 봤다 (통과 못 하면 굽지 않는다)"
else
  python3 scripts/check-slides.py "$FOLDER" --log "${LT_HISTORY_LOG:-/dev/null}"
fi

# ── 2-b. 자막 계획 (9:16 장면 자막) ────────────────────────────────
# 🔴 **이 단계가 없어서 자막 자리·색·크기를 아무도 안 정하고 있었다** (2026-08-27 실측).
#    9:16 장면 자막은 지면 밝기가 글자 색을 정한다(`.say.ink` ↔ `.on-light`). 그 판정을
#    하는 게 `plan-scene-subtitle.py` 인데 조리법(`make-reel/SKILL.md`)에도 여기에도
#    **아무 데도 없었다.** 그래서 조리법대로 구우면 연한 지면에도 흰 글자가 그대로 나갔다 —
#    실측 나는바보야(밤) 8.27:1 ↔ 내사람(연한 하늘) 1.69:1 · 배터리(크림 벽) 1.41:1.
#    큰 글자 기준이 3:1 이다. 사용자 판정은 「자막이 작고 안 보인다」로 왔는데
#    **작게 그린 게 아니라 대비가 없었다.** 근거 = ADR-0105.
#    재고 두 편에 계획 파일이 있는 건 **사람이 손으로 돌려서**다.
# 🔴 조리법 줄이 아니라 **여기**에 두는 이유: 9:16 을 굽는 경로가 이 스크립트 하나뿐이라
#    (`cardnews-to-reel.sh` 는 들어온 PNG 규격을 그대로 따른다 — 렌더를 안 한다)
#    여기 두면 건너뛸 수가 없다. 조리법 줄은 건너뛸 수 있고 **이 건이 그렇게 샜다.**
# 🔴 ③ «앞»이어야 한다 — ③ 이 `slides.json` 을 읽어 `render.html` 에 박는다.
#    뒤에 돌리면 계획은 새 값인데 렌더는 옛 값으로 굽는다.
#    ② 와의 순서는 무관하다 — `check-slides.py` 는 `at`·`ground`·`fontSize` 를 안 본다.
# 🔴 `--only` 여도 **건너뛰지 않는다.** 건너뛰면 지금 굽는 그 한 장이 옛 계획으로 구워지고,
#    그게 이 배선이 없애려는 상태 그대로다 — **확실한 결함**이다. 반대로 돌리면 계획기가
#    전장을 다시 계산하는데, 실측상 **멱등**이라(같은 입력 → 같은 출력 · 내사람 7장 확인)
#    보통은 아무것도 안 움직인다. 움직이는 건 좁은 경우다 — 계획기 상수를 바꿨거나, 고친
#    장의 칸이 바뀌어 `prev_slots` 벌점 연쇄가 뒷장을 민 때. 즉 **조건부 결함**이다.
#    그래서 돌리고, **실제로 갈렸을 때만** 알린다. 🔴 «언제나 경고»는 안 한다 — 늘 뜨는
#    경고는 사람이 안 읽게 되고, 그러면 진짜 갈린 날도 같이 묻힌다.
if [ "$RATIO" = "9x16" ]; then
  echo "②-b 자막 계획 (9:16)"
  _PLAN_WAS=""
  if [ -n "$ONLY" ] && [ -f "$FOLDER/.subtitle-plan.json" ]; then
    _PLAN_WAS="$(mktemp)"; cp "$FOLDER/.subtitle-plan.json" "$_PLAN_WAS"
  fi
  python3 scripts/plan-scene-subtitle.py "$FOLDER" || exit 1
  # --only 인데 «안 굽는 장»의 계획이 움직였으면, 그 장들의 PNG 는 옛 모양인 채로
  # slides.json 만 새 자리를 말하게 된다. 조용히 갈리는 자리라 여기서 잡아 알린다.
  if [ -n "$_PLAN_WAS" ]; then
    "$PY" - "$_PLAN_WAS" "$FOLDER/.subtitle-plan.json" "$ONLY" <<'PLANDIFF' || true
import json, sys
old = json.load(open(sys.argv[1], encoding="utf-8"))
new = json.load(open(sys.argv[2], encoding="utf-8"))
only = int(sys.argv[3])
key = lambda r: (r.get("at"), r.get("ground"), r.get("px"))
o = {r["i"]: key(r) for r in old.get("rows", []) if r.get("at")}
n = {r["i"]: key(r) for r in new.get("rows", []) if r.get("at")}
moved = sorted(i for i in set(o) & set(n) if o[i] != n[i] and i != only)
if moved:
    print(f"   🔺 --only={only} 로 굽는데 **안 굽는 장의 자막 계획이 움직였습니다**: "
          + ", ".join(f"{i+1}장" for i in moved))
    print("      그 장들의 PNG 는 옛 자리로 그려져 있는데 slides.json 은 새 자리를 말합니다.")
    print("      → --only 없이 전장을 한 번 구우세요.")
PLANDIFF
    rm -f "$_PLAN_WAS"
  fi
fi

# ── 3. 작업본 만들기 ──────────────────────────────────────────────
# 🔴 두 지뢰를 코드로 막는다 (cardnews-design SKILL.md):
#    ①치환을 lambda 로 준다 — 문자열로 주면 JSON 의 \n 이 진짜 줄바꿈으로 풀려 스크립트가 깨진다
#    ②tokens.css 를 절대경로로 바꾼다 — 서버 루트가 brand/ 라 상대경로는 404 → 순백 8장
echo "③ 작업본"
mkdir -p "$WORK"
python3 - "$ROOT" "$FOLDER" "$WORK" <<'PY' || exit 1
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
print(f"   {len(slides)}장")
PY

N="$(python3 -c "import json;print(len(json.load(open('$FOLDER/slides.json',encoding='utf-8'))))")"
# 질감 축은 meta.json 이 권위다 — 렌더 파라미터와 어긋나면 check-slides A6 가 잡는다
TX="$(python3 -c "
import json,os
p='$FOLDER/meta.json'
print(','.join(json.load(open(p,encoding='utf-8')).get('texture',[])) if os.path.exists(p) else '')")"

# ── 4. 서버 ───────────────────────────────────────────────────────
# 🔴 «떠 있으니 재사용»만으로는 부족하다. 그 포트의 루트가 brand/ 가 아니면 조용히 엉뚱한
#    파일을 받아 **순백 슬라이드**가 나온다. 그래서 내 작업본이 그 서버로 실제로 보이는지
#    확인하고, 안 보이면 내 포트로 새로 띄운다.
serves_me() { curl -sf -m 3 "http://localhost:$1/_r/$WORK_NAME/render.html" >/dev/null 2>&1; }

if lsof -ti:$PORT >/dev/null 2>&1 && serves_me $PORT; then
  echo "④ 서버 재사용 (:$PORT — 내 작업본이 보인다)"
else
  PORT=$MY_PORT
  echo "④ 내 서버 띄움 (:$PORT)"
  (cd "$ROOT/brand" && python3 -m http.server $PORT >/dev/null 2>&1) &
  SERVER_PID=$!
  STARTED_SERVER=1
  for _ in 1 2 3 4 5 6 7 8 9 10; do serves_me $PORT && break; sleep 0.5; done
  serves_me $PORT || { echo "❌ 서버가 작업본을 못 준다 (:$PORT)"; exit 1; }
fi

# ── 5. 캡처 ───────────────────────────────────────────────────────
# 🔴 브라우저 경로를 macOS 하나로 박아 두면 **클라우드 세션에서 렌더가 통째로 막힌다**
#    (2026-09-04 실측 — 인용편 카드뉴스를 굽다 여기서 죽었다). 렌더는 이 파이프라인에서
#    유일하게 «0원»인 단계라 어디서든 돌아야 한다. 있는 것을 찾아 쓴다.
#    `LT_CHROME` 로 손수 지정할 수도 있다 — 찾는 순서보다 사람 지정이 이긴다.
CHROME="${LT_CHROME:-}"
if [ -z "$CHROME" ]; then
  for C in "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
           /opt/pw-browsers/chromium-*/chrome-linux/chrome \
           /usr/bin/chromium /usr/bin/chromium-browser /usr/bin/google-chrome; do
    [ -x "$C" ] && { CHROME="$C"; break; }
  done
fi
[ -n "$CHROME" ] && [ -x "$CHROME" ] || {
  echo "❌ 크롬/크로미움을 못 찾았습니다. LT_CHROME 에 실행 파일 경로를 주세요."; exit 1; }
# 글자 한 줄만 고쳤을 때 8장을 다 굽는 건 낭비다 — 그 장만 굽는다(장당 ≈30초).
# 픽셀 검사는 여전히 폴더 전체를 본다(나머지 장은 이미 있으므로 판정이 온전하다).
# 🔴 **장수가 줄면 옛 장이 남는다** (2026-08-24 실측: 9장 → 7장으로 줄였는데 `slide-7·8.png`
#    가 그대로 있어 PDF 가 9장으로 나왔다). 이건 렌더 사고로 안 끝난다 —
#    `publish-buffer.sh` 는 `slide-*.png` 를 통째로 집으므로 **버린 장이 인스타에 나간다.**
#    한 장만 다시 굽는 모드(--only)에서는 지우면 안 된다(나머지가 이미 있는 게 정상이다).
if [ -z "$ONLY" ]; then
  for _f in "$FOLDER"/slide-*.png; do
    [ -e "$_f" ] || continue
    _n="$(basename "$_f" .png)"; _n="${_n#slide-}"
    if [ "$_n" -ge "$N" ] 2>/dev/null; then rm -f "$_f"; echo "   🧹 옛 장 제거: slide-$_n.png"; fi
  done
fi
if [ -n "$ONLY" ]; then
  TARGETS="$ONLY"; echo "⑤ 캡처 ${ONLY}번 한 장만 (tx=${TX:-없음})"
else
  TARGETS="$(seq 0 $((N-1)))"; echo "⑤ 캡처 ${N}장 (tx=${TX:-없음})"
fi
for i in $TARGETS; do
  # 🔴 브라우저 프로파일도 «고정 이름»이었다 (2026-08-18 · 세 번째 같은 병).
  #    `/tmp/lt-shot-$i` 는 **편이 달라도 같은 이름**이라, 12편을 연달아 굽자
  #    앞 Chrome 이 프로파일을 붙든 채 남아 다음 캡처가 6/12 편에서 통째로 실패했다.
  #    작업본·포트에 이어 여기까지 — `$$` 로 가른다 (CLAUDE.md 커밋 위생 4).
  PROF="/tmp/lt-shot-$$-$i"
  rm -rf "$PROF"
  # macOS 엔 timeout 이 없다. Chrome 이 캡처 후 안 죽는 경우가 있어 perl alarm 으로 감싼다.
  # --virtual-time-budget: 웹폰트(Jua·Gowun Dodum)를 기다린다. 없으면 시스템 폰트로 폴백돼 브랜드가 깨진다.
  perl -e 'alarm 30; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --no-first-run --no-default-browser-check --disable-extensions --hide-scrollbars \
    --force-device-scale-factor=1 --window-size=1080,$CANVAS_H --user-data-dir="$PROF" \
    --virtual-time-budget=4000 \
    --screenshot="$FOLDER/slide-$i.png" \
    "http://localhost:$PORT/_r/$WORK_NAME/render.html?only=$i&tx=$TX$RATIO_Q" >/dev/null 2>&1
  [ -f "$FOLDER/slide-$i.png" ] || { echo "   ❌ slide-$i.png 안 나옴"; }

  # 🔴 첫 장에서 죽은 렌더를 바로 잡는다. 끝의 check-render.py 도 잡지만, 그때까진 8장을
  #    다 굽고 나서다 — 서버·작업본이 어긋난 날은 그 4분이 통째로 버려진다.
  # 🔴 «첫 장»이 아니라 «이번에 처음 구운 장»을 본다 — --only=4 로 돌 때도 지켜야 한다
  if [ "$i" = "${TARGETS%% *}" ] || [ "$i" = "$(echo "$TARGETS" | head -1)" ]; then
    "$PY" - "$FOLDER/slide-$i.png" <<'PY' || exit 1
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert("RGB")
n = len(im.getcolors(999999) or [])
if n < 500:
    sys.exit(f"   ❌ {sys.argv[1]} 고유색 {n}개 — 죽은 렌더다(정상은 수천~수만 개). "
             "작업본·서버가 어긋났다. 나머지 장은 굽지 않는다.")
print(f"   ✓ 첫 장 살아 있음 (고유색 {n})")
PY
  fi
done

# ── 6. 픽셀 검사 ──────────────────────────────────────────────────
echo "⑥ 픽셀 검사"
python3 scripts/check-render.py "$FOLDER" --canvas "1080x$CANVAS_H"
RENDER_OK=$?

# ── 6-b. 자막 대비 (9:16 장면 자막) ────────────────────────────────
# ②-b 가 «자막 자리·색·크기를 정한 것»이라면 여기는 «정한 대로 실제로 읽히는지» 본다.
# 큰 글자 최소 기준 3:1 — 그 아래면 글자 «속»이 배경에 녹아 얇은 테두리만 남는다.
# 사용자 판정은 「자막이 작고 안 보인다」로 오는데 **작게 그린 게 아니라 대비가 없는 것**이다.
# 근거 = ADR-0105. 계획한 지면과 렌더가 실제로 그린 글자색이 갈린 것도 여기서 잡는다(S5).
# 🔴 ⑥ «뒤»여야 한다 — 구운 `slide-N.png` 를 읽는다.
# 🔴 9:16 에만 건다 — 4:5 캐러셀엔 `body.v916` 자막 규격 자체가 없다.
# 🔴 `RENDER_OK` 에 접는다. 종료코드에 안 실으면 **판정이 화면에만 찍히고 아무도 안 본다** —
#    이 게이트는 2026-08-27 까지 부르는 곳이 아예 없었고, 그게 §9 가 겨눈 자리였다.
if [ "$RATIO" = "9x16" ]; then
  echo "⑥-b 자막 대비"
  python3 scripts/check-scene-subtitle.py "$FOLDER" || RENDER_OK=1
fi

if [ "$PDF" = "1" ]; then
  # 🔴 PNG 가 진실이고 PDF 는 그 사본이다 — 따로 만들지 않는다. 두 벌이 되면 갈린다.
  "$PY" - "$FOLDER" "$SLUG" <<'PYX' || exit 1
import glob, os, re, sys
from PIL import Image
folder, slug = sys.argv[1], sys.argv[2]
pngs = sorted(glob.glob(os.path.join(folder, "slide-*.png")),
              key=lambda p: int(re.search(r"slide-(\d+)", p).group(1)))
if not pngs:
    sys.exit("❌ PDF 로 묶을 slide-*.png 가 없다")
ims = [Image.open(p).convert("RGB") for p in pngs]
out = os.path.join(folder, f"{slug}.pdf")
ims[0].save(out, "PDF", resolution=150.0, save_all=True, append_images=ims[1:])
print(f"⑦ PDF {out} ({len(ims)}장 · 150dpi)")
PYX
fi
echo
if [ "$RENDER_OK" -eq 0 ]; then
  echo "✅ 재렌더 완료 — $FOLDER"
  echo "   👤 PNG 를 눈으로 본다: 글자 잘림·사라짐은 기계가 원리상 못 잡는다"
else
  echo "❌ 검사 실패 — 위 항목을 고치고 다시 돌린다 (렌더는 0원이다)"
fi
# 🔴 여기 `exit` 가 **요약보다 위에 있었다** (2026-08-27 발견). 그래서 요약 블록 전체가
#    도달 못 했고, 거기서 읽던 `TEXT_OK` 는 아무 데도 안 쓰이는 값이었다.
#    지금은 **실제로 종료코드를 정하는 것만** 본다 — ⑥ 픽셀 + ⑥-b 자막 대비.
exit $RENDER_OK
