#!/usr/bin/env bash
# 스토리보드 렌더 — 영상 생성 **전에** 눈으로 승인하는 게이트.
#
# 왜 필요한가: 지금까지 삽질의 원인이 "만들고 나서 판단"이었다.
#   여기서 승인된 것만 영상으로 만든다. 이 단계 비용은 0원.
#
# 사용법: ./scripts/make-storyboard.sh output/drafts/{슬러그}
# 필요:   {폴더}/storyboard.json
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
PORT=4599

# 렌더 전 계약 검사 — ADR-0010(형식) + ADR-0009(CTA 4덩어리) + 절대룰 1.
# 왜 여기서 거는가: 렌더된 뒤에 틀린 걸 알면 영상 생성까지 되돌려야 한다.
# 이 단계 비용은 0원이고, 여기서 걸리는 것은 전부 파일 한 줄 고치면 끝난다.
python3 - "$SRC" <<'PY'
import json, os, re, sys

SOFT = "아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요."
MID  = "이런 말, 매일 밤 올려요"
TEACHER = os.path.join("brand", "assets", "character", "teacher-cut.png")

d = json.load(open(sys.argv[1], encoding="utf-8"))
cuts, cta = d.get("cuts", []), d.get("cta") or {}
err, warn = [], []

# ── 에셋 ── 없는 파일로 렌더하면 빈 칸이 조용히 나온다
if not os.path.exists(TEACHER):
    err.append(f"이야기 선생님 참조 시트 없음: {TEACHER} (ADR-0010 §4)")
for c in cuts:
    if c.get("card") and not os.path.exists(os.path.join("brand", "assets", "cards", c["card"])):
        err.append(f"컷{c.get('n')}: 없는 카드 {c['card']}")

# ── 형식 (ADR-0010 §1) ── 상황↔해설이 교차하는 6프레임
kinds = [c.get("kind") for c in cuts]
if kinds != ["situation", "explain"] * 3:
    err.append(f"프레임 구성이 상황↔해설 교차 6개가 아님: {kinds}")

# ── 길이 (ADR-0010 §2) ──
secs = sum(c.get("sec", 0) for c in cuts) + cta.get("sec", 0)
if not (34 <= secs <= 42):
    err.append(f"길이 {secs}초 — 34~42초를 벗어남 (REEL-PSYCHOLOGY §1)")

# ── ❌/✅ 대사쌍 (ADR-0010 §5) ── 없으면 부모가 가져갈 게 없다
blob = json.dumps(d, ensure_ascii=False)
if "❌" not in blob: err.append("❌(흔한 대답) 컷이 없음 — 페이오프가 안 산다")
if "✅" not in blob: err.append("✅(이렇게) 컷이 없음 — 부모가 가져갈 게 없다")

# ── 중간 CTA (ADR-0010 §6) ── 22초 지점에 정확히 1개
mids = [c for c in cuts if c.get("midCta")]
if len(mids) != 1:
    err.append(f"중간 CTA가 {len(mids)}개 — 정확히 1개여야 한다")
elif mids[0].get("midCta") != MID:
    err.append(f"중간 CTA 문구 고정 위반: {mids[0]['midCta']!r} ≠ {MID!r}")
elif "한 장" in mids[0]["midCta"]:
    err.append("중간 CTA에 '한 장'을 쓰지 않는다 — 정체성 문구는 promise 한 자리에만")

# ── CTA 네 덩어리 (ADR-0009 §1) ──
for k in ("title", "promise", "follow", "soft", "variant"):
    if not cta.get(k):
        err.append(f"cta.{k} 누락 — ADR-0009 네 덩어리 + 변형 표기")
# CTA 장면 그림 — 누끼 스티커로는 감정이 안 실린다(2026-08-07 카드뉴스 대조)
if not cta.get("img"):
    err.append("cta.img 누락 — CTA에 장면 그림이 없으면 카드뉴스보다 확실히 약하다")
elif not os.path.exists(os.path.join(sys.argv[1].rsplit("/", 1)[0], "scenes", cta["img"])):
    err.append(f"cta.img 파일 없음: scenes/{cta['img']}")
if cta.get("promise", "").count("매일 밤 한 장") != 1:
    err.append("promise에 '매일 밤 한 장'이 정확히 한 번 있어야 한다 (ADR-0009 §3)")
if cta.get("follow") and cta["follow"] != "팔로우하고 받기":
    err.append(f"버튼 문구 고정 위반: {cta['follow']!r} ≠ '팔로우하고 받기'")
if cta.get("soft") and cta["soft"] != SOFT:
    err.append("soft(런칭 예고) 토씨 변경 — ADR-0009 §4는 전 편 동일을 요구한다")
if not cta.get("total"):
    warn.append("시즌 진행 바(series/index/total)가 비었다 — 릴스 CTA의 차별 요소다")

# ── 해요체 (절대룰 1 · ADR-0001) ──
# `합니다|습니다|입니다` 세 개만 보면 갑니다·나옵니다·모릅니다를 통째로 놓친다.
# 합니다체의 실제 구조는 **받침 ㅂ + 니다**다 (scripts/check-slides.py:126 과 같은 판정).
# scene·motion·note 는 연출 메모라 화면에 안 나간다 → 검사 대상에서 뺀다.
def hapnida(t):
    return [m.group(0) for m in re.finditer(r"([가-힣])니다", t or "")
            if (ord(m.group(1)) - 0xAC00) % 28 == 17]

for c in cuts:
    for k in ("voice", "caption", "board", "sub", "midCta"):
        for hit in hapnida(c.get(k)):
            err.append(f"컷{c.get('n')}.{k}: 합니다체 '{hit}' — 해요체 하나 (절대룰 1)")
for k in ("title", "promise", "follow", "soft"):
    for hit in hapnida(cta.get(k)):
        err.append(f"cta.{k}: 합니다체 '{hit}' — 해요체 하나 (절대룰 1)")

if err:
    print("❌ 계약 검사 실패:")
    for e in err: print("   -", e)
    sys.exit(1)
for w in warn: print("⚠️", w)
vids = kinds.count("situation")
print(f"✓ 계약 통과 · {secs}초 · 영상 생성 {vids}컷 · CTA {cta.get('variant')}")
PY

cp brand/templates/storyboard.html brand/_sbview.html
cp "$SRC" brand/_sb.json
# 생성한 장면 이미지는 output/ 아래에 있는데 서버 루트는 brand/ 다 → 렌더 동안만 복사한다
rm -rf brand/_sbscenes
[ -d "$DIR/scenes" ] && cp -R "$DIR/scenes" brand/_sbscenes || mkdir -p brand/_sbscenes
pgrep -f "http.server $PORT" >/dev/null || ( cd brand && python3 -m http.server $PORT >/tmp/lt-srv.log 2>&1 & )
for t in 1 2 3 4 5; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; sleep 1; done

rm -rf /tmp/lt-sb
# 창 높이는 컷 수로 계산한다. 고정값(1860)이면 2행째 스펙란이 화면 밖으로 잘려
# 승인자가 못 본다(2026-08-07 실측). Chrome --screenshot 은 뷰포트만 찍는다.
ROWS="$(python3 -c "
import json,math
d=json.load(open('$SRC',encoding='utf-8'))
print(math.ceil((len(d['cuts'])+(1 if d.get('cta') else 0))/4))")"
WH=$(( 300 + ROWS * 1230 ))

# Chrome은 스크린샷 후 종료하지 않는다 → alarm + `|| true` (142가 set -e를 죽인다)
perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --force-device-scale-factor=1 --window-size=1560,$WH --user-data-dir=/tmp/lt-sb \
  --virtual-time-budget=10000 --screenshot="$DIR/storyboard.png" \
  "http://localhost:$PORT/_sbview.html" >/dev/null 2>&1 || true

rm -f brand/_sbview.html brand/_sb.json; rm -rf brand/_sbscenes /tmp/lt-sb
[ -f "$DIR/storyboard.png" ] || { echo "❌ 렌더 실패"; exit 1; }
# 잘림 감지 — 맨 아래 24px가 균일한 배경이어야 전부 찍힌 것이다.
# 카드가 화면 밖에서 끊기면 그 띠에 글자·그림이 걸려 편차가 커진다.
DIM="$(ffprobe -v error -show_entries stream=width,height -of csv=p=0 "$DIR/storyboard.png")"
SPREAD="$(ffprobe -v error -f lavfi \
  -i "movie=$DIR/storyboard.png,crop=iw:24:0:ih-24,signalstats" \
  -show_entries frame_tags=lavfi.signalstats.YMIN,lavfi.signalstats.YMAX \
  -of csv=p=0 2>/dev/null | awk -F, '{print $2-$1}')"
if [ -n "$SPREAD" ] && [ "$SPREAD" -gt 12 ] 2>/dev/null; then
  echo "⚠️ 아래쪽이 잘렸을 수 있다 (하단 24px 밝기 편차 $SPREAD) — 창 높이를 키우세요"
fi
echo "   $DIM"
echo "✅ $DIR/storyboard.png ($(du -h "$DIR/storyboard.png" | cut -f1))"
echo "   승인 후에만 영상 생성으로 넘어갑니다."
