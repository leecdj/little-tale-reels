#!/usr/bin/env bash
# 🔴 게시 전 점검 — **인계 직전에 반드시 한 번.** 통과 못 하면 내보내지 않는다.
#
# 왜 생겼나 (2026-08-18 F3 1호 회고):
# 이 세션에서 되돌린 것 대부분이 «만드는 법»을 몰라서가 아니라 **낡은 산출물을 내보내서**였다.
#   · 대본을 고치고 프레임을 다시 안 렌더해 옛 자막이 나갔다
#   · 음성을 다시 굽고 `fit-to-voice.py` 를 안 돌려 자막과 말이 어긋났다
#     (`recompose-reel.sh` 가 그 단계를 아예 몰랐다)
#   · 판 글귀를 바꾸고 판을 렌더해 보지 않아 「1. 라고 배려해요」가 나갔다
#   · 커버를 만들어놓고 영상에 안 넣었다
#
# 공통 형태가 하나다: **A 를 고쳤는데 A 에서 파생된 B 가 옛것이다.**
# 사람 눈으로는 안 보인다 — 파일은 멀쩡히 있고 스크립트도 성공으로 끝나기 때문이다.
# 그래서 여기서 **파생 관계를 기계가 본다.**
#
# 🔴 이 검사가 **못 하는 것**: 좋은 영상인지는 못 본다. 그건 층 2(layer2.md)와 사람 몫이다.
#    여기가 보는 건 «지금 파일들이 서로 아귀가 맞나» 하나다.
#
# 사용법: ./scripts/ship-check.sh output/drafts/{슬러그}
# 종료 코드: 0 = 통과 · 1 = 실패
set -uo pipefail
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SB="$DIR/storyboard.json"
[ -f "$SB" ] || { echo "❌ storyboard.json 없음: $SB"; exit 1; }

FAIL=0
step() { printf '\n▶ %s\n' "$1"; }
bad()  { printf '   ❌ %s\n' "$1"; FAIL=1; }
ok()   { printf '   ✓ %s\n' "$1"; }
note() { printf '   🔺 %s\n' "$1"; }

echo "══ 게시 전 점검 — $DIR"

step "① 계약"
if OUT="$(python3 scripts/check-storyboard.py "$DIR" 2>&1)"; then
  ok "$(printf '%s' "$OUT" | tail -1)"
  printf '%s\n' "$OUT" | grep '🔺' | sed 's/^ */   /'
else
  printf '%s\n' "$OUT" | sed 's/^/   /'; bad "계약 실패"
fi

step "①-2 브랜드 워드마크 (ADR-0030)"
# 🔴 편이 아니라 «템플릿»을 본다 — 커버 마크가 갈리면 그날 나가는 편 전부가 갈린다.
#    편별 검사로 두면 첫 편에서 걸러도 템플릿은 그대로라 다음 편에 또 나온다.
if OUT="$(./scripts/check-brand.sh 2>&1)"; then
  printf '%s\n' "$OUT" | grep '✓' | sed 's/^ */   /'
else
  printf '%s\n' "$OUT" | grep -E '❌|      ' | sed 's/^ */   /'; bad "워드마크 불일치"
fi

step "② 자막 자리가 «지금» 음성과 맞나 (fit-to-voice 를 돌렸나)"
# 🔴 mtime 으로는 못 잡는다 — `fit-to-voice.py` 가 storyboard.json 을 쓰므로 항상 대본이 더 새롭다.
#    그래서 **내용을 본다**: voSec 이 실제 mp3 길이 + 숨과 같은가.
python3 - "$DIR" <<'PY' || FAIL=1
import json, os, subprocess, sys
D = sys.argv[1]
d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
if not (d.get("meta") or {}).get("voiced"):
    print("   ✓ 자막만 나가는 편 — 해당 없음"); raise SystemExit(0)
GAP, TOL = 0.15, 0.06
def dur(p):
    return float(subprocess.run(["ffprobe","-v","error","-show_entries","format=duration",
                 "-of","csv=p=0",p], capture_output=True, text=True).stdout.strip() or 0)
bad = []
for c in d.get("cuts", []):
    vs = c.get("voSec") or []
    vo = c.get("vo") if isinstance(c.get("vo"), list) else [c.get("vo")]
    if len(vs) != len(vo):
        bad.append(f"컷{c['n']}: voSec {len(vs)}개 ≠ 자막 {len(vo)}줄"); continue
    for i, w in enumerate(vs):
        p = f"{D}/voice/v-{c['n']}-{i}.mp3"
        if not os.path.exists(p):
            continue
        want = round(dur(p) + GAP, 2)
        if abs(float(w) - want) > TOL:
            bad.append(f"컷{c['n']}-{i}: 자리 {w}초인데 음성은 {want}초 — 어긋난다")
    if abs(sum(vs) - float(c.get("sec") or 0)) > TOL:
        bad.append(f"컷{c['n']}: sec {c.get('sec')} ≠ voSec 합 {round(sum(vs),2)}")
if bad:
    print("   ❌ 음성을 다시 굽고 fit-to-voice.py 를 안 돌린 것 같다:")
    for b in bad[:6]: print("      -", b)
    print("      → python3 scripts/fit-to-voice.py " + D + " 뒤 프레임 재렌더·재합성")
    raise SystemExit(1)
print("   ✓ 자막 자리와 음성 길이가 일치한다")
PY

step "③ 산출물이 대본보다 새로운가 (파생이 낡지 않았나)"
newer() { [ -e "$1" ] && [ "$1" -nt "$2" ]; }
LATEST_FRAME="$(ls -t "$DIR"/frames/*.png 2>/dev/null | head -1)"
if [ -z "$LATEST_FRAME" ]; then bad "frames/ 가 없다 — render-reel-frames.sh"
elif ! newer "$LATEST_FRAME" "$SB"; then bad "프레임이 대본보다 낡았다 — ./scripts/render-reel-frames.sh $DIR"
else ok "프레임 최신"; fi
if [ ! -f "$DIR/reel.mp4" ]; then bad "reel.mp4 가 없다"
elif [ -n "$LATEST_FRAME" ] && ! newer "$DIR/reel.mp4" "$LATEST_FRAME"; then
  bad "reel.mp4 가 프레임보다 낡았다 — ./scripts/compose-reel.sh $DIR"
else ok "reel.mp4 최신"; fi

step "④ 픽셀 — 여기서 board.png 가 구워진다"
if OUT="$(python3 scripts/check-render.py --reel "$DIR" 2>&1)"; then
  printf '%s\n' "$OUT" | grep -E '✅|🔺|🖼' | sed 's/^ *//;s/^/   /'
else printf '%s\n' "$OUT" | sed 's/^/   /' | head -8; bad "픽셀 게이트 실패"; fi

step "⑤ 사람이 «봐야» 하는 것이 굽어져 있나"
# 🔴 **픽셀 게이트 뒤에 와야 한다** — board.png 를 굽는 게 그쪽이다.
#    처음엔 이 검사가 앞에 있어서 «board.png 가 대본보다 낡았다»가 늘 떴다(2026-08-18 자체 발견).
# 🔴 지시로 「확인하라」를 적어두면 안 본다 — 파일이 있어야 본다 (규칙 ⑨·⑯).
FMT="$(python3 -c "import json;print((json.load(open('$SB',encoding='utf-8')).get('meta') or {}).get('format') or '')")"
if [ "$FMT" = "F3" ]; then
  if [ ! -f "$DIR/board.png" ]; then bad "board.png 없음 — 판을 안 봤다 (check-render.py --reel 이 굽는다)"
  elif [ -n "$LATEST_FRAME" ] && ! newer "$DIR/board.png" "$SB"; then bad "board.png 가 대본보다 낡았다"
  else ok "board.png — 👤 다 찬 판이 목록으로 읽히나"; fi
fi
CUTS="$(ls "$DIR"/scenes/cut*.png 2>/dev/null | grep -vc -- "-a\.png" || echo 0)"
FACES="$(ls "$DIR"/faces/cut*.png 2>/dev/null | wc -l | tr -d ' ')"
if [ "$FACES" -lt "$CUTS" ]; then bad "표정 대조표가 $FACES/$CUTS — ./scripts/face-sheet.sh $DIR"
else ok "표정 대조표 $FACES컷 — 👤 섞인 감정은 전환에만 있다"; fi

step "⑥ 층 2 검수"
if OUT="$(python3 scripts/check-layer2.py "$DIR" 2>&1)"; then
  printf '%s\n' "$OUT" | sed 's/^/   /' | head -8
else printf '%s\n' "$OUT" | sed 's/^/   /' | head -6; bad "층 2 미완"; fi

step "⑦ 인계 묶음"
for f in reel.mp4 cover.png caption.txt comment.txt reel.srt; do
  [ -f "$DIR/$f" ] && ok "$f" || note "$f 없음"
done
python3 - "$DIR" <<'PY'
import json, subprocess, sys
D = sys.argv[1]; d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
m = d.get("meta") or {}
h = next((c for c in d["cuts"] if c.get("seg") == "H"), None)
dur = float(subprocess.run(["ffprobe","-v","error","-show_entries","format=duration","-of","csv=p=0",
      f"{D}/reel.mp4"], capture_output=True, text=True).stdout.strip() or 0)
print(f"   · 길이 {dur:.1f}초 · 커버 {m.get('coverSec',0)}초 · 훅 {h.get('sec') if h else '?'}초 "
      f"· 착지 {m.get('landing','resolved')} · 형식 {m.get('format')}")
PY

echo
if [ "$FAIL" = 0 ]; then
  echo "✅ 게시 전 점검 통과 — 👤 board.png·faces/ 를 **눈으로 본 뒤** 인계하세요"
  echo "   ./scripts/confirm.sh $DIR          # Buffer 연결 뒤 (ADR-0029)"
  echo "   ./scripts/send-telegram.sh $DIR --stage queued   # 그 전까지는 이쪽"
else
  echo "❌ 게시 전 점검 실패 — 위 ❌ 를 먼저 고치세요"
fi
exit "$FAIL"
