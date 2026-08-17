#!/usr/bin/env bash
# 릴스 프레임 렌더 — 1080×1920 PNG.
#
#   장면(scene) → **투명 오버레이** — 자막 1종만 얹힌다 (T11 · REEL-GRAMMAR §5)
#   CTA         → 불투명 전체 프레임 (이야기 밖 엔드카드 · ADR-0009)
#
# 제목 카드·해설(칠판) 프레임은 2026-08-16 폐기 — 한 편에 자막이 6종이라 완주가 깎였다
# (REEL-DIAGNOSIS §2②). 규격 준수는 렌더 뒤 `check-render.py --reel` 이 픽셀에서 판정한다.
#
# 왜 세로로 쌓아 한 번에 찍고 자르는가: Chrome 을 프레임마다 띄우면 프로파일 충돌 +
# 좀비 프로세스가 쌓인다 (docs/VIDEO.md 함정 4).
#
# 사용법: ./scripts/render-reel-frames.sh output/drafts/{슬러그}
# 필요:   {폴더}/storyboard.json · {폴더}/scenes/
set -euo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
PORT=4599

# 🔴 레거시 필드 가드 — 이 스크립트는 make-storyboard.sh 없이도 단독 실행된다.
# 템플릿이 안 받는 필드를 조용히 무시하면 승인본과 영상이 갈린다(그래서 여기서 한 번 더 본다).
# **frames/ 를 지우기 전에** 본다 — 계약 위반으로 죽으면서 지난 렌더까지 날리면 안 된다.
python3 - "$SRC" <<'PY' || exit 1
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
dead = ("title", "question", "board", "sub", "midCta", "caption", "beat", "teacherCommentary")
bad = [f"컷{c.get('n')}.{k}" for c in d.get("cuts", []) for k in dead if c.get(k)]
kinds = {c.get("kind") for c in d.get("cuts", [])}
if kinds - {"scene"}:
    bad.append(f"kind={sorted(kinds - {'scene'})} — 제목 카드·해설 프레임은 폐기됐다")
# 🔴 에셋 존재는 **여기서** 본다. 계약(check-storyboard.py)은 승인 게이트 ①에서 도는데
# 그때는 그림이 아직 없다 — 거기서 요구하면 게이트를 통과할 수 없다. 렌더는 실제로 파일이 필요하다.
import os
scenes = os.path.join(os.path.dirname(sys.argv[1]), "scenes")
cta_img = (d.get("cta") or {}).get("img")
if cta_img and not os.path.exists(os.path.join(scenes, cta_img)):
    bad.append(f"cta.img 파일 없음: scenes/{cta_img} — 장면 생성(Phase 4)을 먼저 돌려라")
# 착지 카드는 **마지막 컷 그림을 다시 쓴다**(새로 생성하지 않는다). 그 파일이 없으면
# 카드가 빈 사각형으로 나가므로 여기서 막는다.
m = d.get("meta") or {}
if m.get("insight") and m.get("takeaway"):
    last = (d.get("cuts") or [{}])[-1].get("img")
    if not last:
        bad.append("착지 카드: 마지막 컷에 img 가 없다 — 장면 생성(Phase 4)을 먼저 돌려라")
    elif not os.path.exists(os.path.join(scenes, last)):
        bad.append(f"착지 카드: scenes/{last} 없음 (마지막 컷 그림을 재사용한다)")
if bad:
    print("❌ 폐기된 필드가 남아 있다 (REEL-GRAMMAR §5 자막 1종):")
    for b in bad:
        print("   -", b)
    print("   → scripts/make-storyboard.sh 로 계약을 먼저 통과시켜라")
    sys.exit(1)
PY

OUT="$DIR/frames"; rm -rf "$OUT"; mkdir -p "$OUT"

# 프레임 목록 — **대사 한 줄에 프레임 하나**다. 이름이 곧 파일명이 된다: f-{컷}-{줄}.png
# 대사가 여러 줄인데 자막 프레임이 하나면 말이 바뀌어도 글자가 안 바뀐다.
NAMES="$(python3 -c "
import json; d=json.load(open('$SRC',encoding='utf-8'))
n=[]
for c in d['cuts']:
    vo = c.get('vo')
    lines = vo if isinstance(vo, list) else ([vo] if vo else [])
    n += [f\"{c['n']}-{i}\" for i in range(max(1, len(lines)))]
m = d.get('meta') or {}
if m.get('insight') and m.get('takeaway'): n.append('land')
if d.get('cta'): n.append('cta')
if m.get('title'): n.append('cover')   # 커버 — 영상 밖 산출물
print(' '.join(n))")"
N="$(echo "$NAMES" | wc -w | tr -d ' ')"
H=$((1920 * N))
echo "▶ 프레임 렌더 · ${N}장 (1080×${H} 한 번에 찍어 자른다)"

cp brand/templates/reel-frame.html brand/_rfview.html
cp "$SRC" brand/_sb.json
rm -rf brand/_sbscenes
[ -d "$DIR/scenes" ] && cp -R "$DIR/scenes" brand/_sbscenes || mkdir -p brand/_sbscenes
pgrep -f "http.server $PORT" >/dev/null || ( cd brand && python3 -m http.server $PORT >/tmp/lt-srv.log 2>&1 & )
for t in 1 2 3 4 5; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; sleep 1; done

rm -rf /tmp/lt-rf
# 🔴 --default-background-color=00000000 이 없으면 rgb 로 저장돼 오버레이가 불투명해진다.
# Chrome 은 스크린샷 후 종료하지 않는다 → alarm + `|| true` (142가 set -e 를 죽인다).
perl -e 'alarm 90; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --default-background-color=00000000 \
  --force-device-scale-factor=1 --window-size=1080,$H --user-data-dir=/tmp/lt-rf \
  --virtual-time-budget=12000 --screenshot=/tmp/lt-frames.png \
  "http://localhost:$PORT/_rfview.html" >/dev/null 2>&1 || true

rm -f brand/_rfview.html brand/_sb.json; rm -rf brand/_sbscenes /tmp/lt-rf
[ -f /tmp/lt-frames.png ] || { echo "❌ 렌더 실패"; exit 1; }

PIX="$(ffprobe -v error -show_entries stream=pix_fmt -of csv=p=0 /tmp/lt-frames.png)"
[ "$PIX" = "rgba" ] || { echo "❌ 투명 실패 (pix_fmt=$PIX) — --default-background-color 확인"; exit 1; }

# 프레임 순서대로 잘라낸다. 이름은 컷 번호를 그대로 쓴다(합성이 이 이름을 찾는다).
i=0
for name in $NAMES; do
  ffmpeg -y -i /tmp/lt-frames.png -vf "crop=1080:1920:0:$(( i * 1920 ))" \
    "$OUT/f-$name.png" >/dev/null 2>&1
  i=$((i+1))
done
rm -f /tmp/lt-frames.png

# 커버는 영상에 안 들어간다 — 폴더 루트로 꺼내 산출물로 만든다
[ -f "$OUT/f-cover.png" ] && cp "$OUT/f-cover.png" "$DIR/cover.png" && \
  echo "🖼  $DIR/cover.png (릴스 썸네일 · 영상엔 안 들어감)"
echo "✅ $OUT/ · $(ls "$OUT" | wc -l | tr -d ' ')장"
ls "$OUT" | sed 's/^/   /'
