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

# 렌더 전 계약 검사 — ADR-0010(형식) + ADR-0009(CTA 4덩어리) + 절대룰 1
#                    + REEL-GRAMMAR §5 「자막 1종」(이식 규칙 T11 · SCORECARD 층 1).
# 왜 여기서 거는가: 렌더된 뒤에 틀린 걸 알면 영상 생성까지 되돌려야 한다.
# 이 단계 비용은 0원이고, 여기서 걸리는 것은 전부 파일 한 줄 고치면 끝난다.
python3 - "$SRC" <<'PY'
import json, os, re, sys

SOFT = "아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요."
# (중간 CTA 는 2026-08-08 폐기 — 페이오프를 깔고 앉았다)

# ── 🔴 자막 1종 (T11 · REEL-GRAMMAR §5) ──
# 화면에 나가는 글은 자막 하나뿐이고, **한 줄을 넘기면 안 된다.**
# CAP_MAX 는 추측이 아니라 실측이다: 1080px 폭에서 박스 안쪽 폭 812px · Jua 50px 기준
# 한 줄에 들어가는 최대 길이(2026-08-16 렌더로 확인). 이 값을 올리면 자막이 두 줄이 되고
# 박스 높이가 두 배가 돼 §5 규격이 무너진다 — `check-render.py --reel` 이 픽셀에서 잡는다.
CAP_MAX = 18
# 자막에 쓸 수 없는 마크업. `//` 는 줄바꿈이고 `==`·`[[` 는 강조라, 붙는 순간 자막이 2종이 된다.
CAP_MARKUP = ("//", "==", "[[")
# v1 잔재 필드 — 렌더 경로가 사라졌다. 조용히 무시하면 승인본과 영상이 달라진다.
DEAD_FIELDS = {
    "title":    "제목 카드 폐기 — 상황 라벨은 훅이 아니다 (REEL-GRAMMAR §2 H3). 열린 고리를 vo 대사로 옮겨라",
    "question": "제목 카드 폐기 — 질문은 자막(vo)으로 낸다 (REEL-GRAMMAR §2 H3)",
    "board":    "해설(칠판) 프레임 폐기 — 해설자를 지운다 (REEL-GRAMMAR §1)",
    "sub":      "해설(칠판) 프레임 폐기 (REEL-GRAMMAR §1)",
    "midCta":   "중간 CTA 폐기 (2026-08-08) — 페이오프를 깔고 앉았다",
}

d = json.load(open(sys.argv[1], encoding="utf-8"))
cuts, cta = d.get("cuts", []), d.get("cta") or {}
err, warn = [], []

# ── 에셋 ── 없는 파일로 렌더하면 빈 칸이 조용히 나온다
for c in cuts:
    if c.get("card") and not os.path.exists(os.path.join("brand", "assets", "cards", c["card"])):
        err.append(f"컷{c.get('n')}: 없는 카드 {c['card']}")

# ── 형식 ── 전부 움직이는 장면. 정지 해설 프레임도 제목 카드도 쓰지 않는다.
# 옛 상황↔해설 교차 구조는 2026-08-08 폐기(39초 중 19초가 정지라 처졌다),
# 제목 카드는 2026-08-16 폐기(훅 3.8초 정지 + 위계 역전 — REEL-DIAGNOSIS §2①).
kinds = [c.get("kind") for c in cuts]
if set(kinds) != {"scene"}:
    err.append(f"컷은 전부 kind='scene' 이어야 한다 (제목 카드·해설 프레임 폐기): {kinds}")
if not (5 <= len(cuts) <= 8):
    err.append(f"장면이 {len(cuts)}개 — 5~8개여야 한다")

# ── 죽은 필드 ── 렌더가 안 받는 걸 들고 있으면 승인본과 영상이 갈린다
for c in cuts:
    for k, why in DEAD_FIELDS.items():
        if c.get(k):
            err.append(f"컷{c.get('n')}.{k}: 폐기된 필드 — {why}")

# ── 기승전결 ── 네 박자가 다 있어야 드라마다
beats = "".join(c.get("beat", "") for c in cuts)
for b in ("기", "승", "전", "결"):
    if b not in beats:
        err.append(f"'{b}' 박자가 없음 — 기승전결이 다 있어야 한다 (beat 필드)")

# ── 훅 ── 첫 컷은 아이의 말로 연다. 갈등부터 시작하고 설명은 뒤로 민다.
first = cuts[0] if cuts else {}
fvo = (first.get("vo") or [{}])
fvo = fvo[0] if isinstance(fvo, list) else fvo
if fvo.get("speaker") != "child":
    err.append("첫 장면이 아이 대사로 시작하지 않음 — 이야기는 아이의 말로 연다")

# ── 🔴 자막 1줄 (T11 · REEL-GRAMMAR §5) ──
# 여기가 화면에 나가는 유일한 글이다. 2026-08-16 이전에는 vo[].text 를 **아무도 안 봤다** —
# 해요체 검사조차 board·sub 만 봤고, 그래서 깨진 자막이 8일간 안 걸렸다(LESSONS §2).
def cap_lines(c):
    vo = c.get("vo")
    return vo if isinstance(vo, list) else ([vo] if vo else [])

for c in cuts:
    for i, line in enumerate(cap_lines(c)):
        t = (line or {}).get("text", "")
        if not t:
            err.append(f"컷{c.get('n')}.vo[{i}]: 자막이 비었다")
            continue
        if len(t) > CAP_MAX:
            err.append(f"컷{c.get('n')}.vo[{i}]: 자막 {len(t)}자 — {CAP_MAX}자 이하여야 한다 "
                       f"(두 줄이 되면 §5 박스 규격이 무너진다): {t!r}")
        for mk in CAP_MARKUP:
            if mk in t:
                err.append(f"컷{c.get('n')}.vo[{i}]: 자막에 {mk!r} — 자막은 순수 텍스트 한 줄이다 "
                           f"(강조·줄바꿈이 붙으면 자막이 2종이 된다)")

# ── 선생님 코멘터리 ── 편당 정확히 1회, 마지막 장면에서만(착지)
# ⚠️ 2026-08-16: 선생님의 **자막 모양**은 사라졌다(흰 말풍선·캐릭터 스티커 → 자막 1종).
#    선생님이라는 **화자 자체**를 지우는 건 REEL-GRAMMAR §1 이고, 스토리보드 스키마 v2
#    개정(로드맵 C2 ③)에서 한다. 그때 이 검사는 「필수」에서 「금지」로 뒤집힌다.
tc = [c for c in cuts if c.get("teacherCommentary")]
if len(tc) != 1:
    err.append(f"선생님 코멘터리가 {len(tc)}개 — 편당 정확히 1회다 (여러 번이면 다시 주석 슬라이드가 된다)")
elif cuts and tc[0]["n"] != cuts[-1]["n"]:
    err.append(f"선생님 코멘터리가 마지막 장면이 아님(컷{tc[0]['n']}) — 가르치는 건 착지에서 한 번이다")

# ── 길이 (ADR-0010 §2) ──
secs = sum(c.get("sec", 0) for c in cuts) + cta.get("sec", 0)
if not (34 <= secs <= 42):
    err.append(f"길이 {secs}초 — 34~42초를 벗어남 (REEL-PSYCHOLOGY §1)")

# ── ❌ 실패가 보여야 한다 ── 부모가 뜨끔할 자리다
blob = json.dumps(d, ensure_ascii=False)
if "❌" not in blob:
    err.append("❌(흔한 대답) 컷이 없음 — 실패를 안 보여주면 뜨끔하지 않다")

# ── 반전 ── ✅ 는 이제 자막이 아니라 **장면**이다.
# 드라마 규칙: 인물은 설명하지 않고 행동한다. 그래서 '전' 박자에 대사가 있어야 한다.
turn = [c for c in cuts if "전" in c.get("beat", "") and c.get("vo")]
if not turn:
    err.append("'전' 박자에 대사가 없음 — 반전은 설명이 아니라 인물의 말·행동으로 온다")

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

# ── 해요체 (절대룰 1 · ADR-0001) ──
# `합니다|습니다|입니다` 세 개만 보면 갑니다·나옵니다·모릅니다를 통째로 놓친다.
# 합니다체의 실제 구조는 **받침 ㅂ + 니다**다 (scripts/check-slides.py:126 과 같은 판정).
# scene·motion·note 는 연출 메모라 화면에 안 나간다 → 검사 대상에서 뺀다.
def hapnida(t):
    return [m.group(0) for m in re.finditer(r"([가-힣])니다", t or "")
            if (ord(m.group(1)) - 0xAC00) % 28 == 17]

# 🔴 검사 대상은 **화면에 나가는 자막**(vo[].text)이다. 2026-08-16 이전에는 board·sub 만 봤고
#    vo[].text 는 아무도 안 봤다 — 그 사각지대에서 깨진 자막이 8일간 살아남았다(LESSONS §2).
for c in cuts:
    for i, line in enumerate(cap_lines(c)):
        for hit in hapnida((line or {}).get("text")):
            err.append(f"컷{c.get('n')}.vo[{i}]: 합니다체 '{hit}' — 해요체 하나 (절대룰 1)")
for k in ("title", "promise", "follow", "soft"):
    for hit in hapnida(cta.get(k)):
        err.append(f"cta.{k}: 합니다체 '{hit}' — 해요체 하나 (절대룰 1)")

if err:
    print("❌ 계약 검사 실패:")
    for e in err: print("   -", e)
    sys.exit(1)
for w in warn: print("⚠️", w)
caps = sum(len(cap_lines(c)) for c in cuts)
print(f"✓ 계약 통과 · {secs}초 · 영상 생성 {len(cuts)}컷 · 자막 {caps}장(1종) · CTA {cta.get('variant')}")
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
