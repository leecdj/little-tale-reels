#!/usr/bin/env bash
# preview-reel.sh — 클립 «전»에 듣고 보는 애니매틱 (2026-09-13 · ADR-0377)
#
# 왜 있나 (사용자 「내가 대사를 계속 영상 굽고 나서 수정하면서 문제가 더 자주 생기는 것 같은데,
# 그 뿌리를 없애자」):
#   게이트 ① 은 **글자만** 보는 자리였다. 사람은 mp4 를 보고서야 «안 읽히는 줄»을 안다(make-reel
#   삽질방지 ⑦). 그래서 대사 수정이 늘 **클립을 사고 난 뒤**에 왔고, 그때의 한 줄 수정은
#   ① 그 화자의 테이크 전체 리롤(목소리가 통째로 바뀐다) ② 새 길이가 산 클립에 안 맞음(S27)
#   ③ 20분 재굽기 뒤에야 보이는 새 문제 — 로 번졌다.
#   👉 **듣고 보는 자리를 클립 앞으로 옮긴다.** 목소리·자막·타이밍·커튼은 완성본과 같고,
#      그림은 있으면 그대로(켄번즈), 없으면 민무늬 판이다. 크레딧 0.
#
# 사용:  ./scripts/preview-reel.sh output/drafts/{슬러그} [--no-voice]
#        → {슬러그}/preview.mp4   (실제 편 폴더에는 voice/·storyboard.json 만 갱신된다)
#
# 🔴 실제 폴더에서 하는 일은 딱 둘 — 음성 굽기(gen-voice-onetake · 테이크는 캐시된다)와
#    fit-to-voice(voSec·sec). 둘 다 정식 파이프라인이 어차피 하는 일이라 «프리뷰를 봤다»가
#    «다음 단계 절반을 이미 했다»가 된다. 그림·클립·프레임·합성은 **임시 사본**에서 돌고 지운다.
# 🔴 고정 이름 없음 — 사본은 mktemp · $$ 로 가르고 trap 으로 치운다 (CLAUDE.md 커밋 위생 4).
set -euo pipefail
cd "$(dirname "$0")/.."
D="${1:?폴더 경로가 필요합니다 — 예: output/drafts/2026-09-05-슬러그}"
shift || true
NO_VOICE=0
for a in "$@"; do
  case "$a" in
    --no-voice) NO_VOICE=1 ;;
    *) echo "❌ 모르는 옵션: $a"; exit 2 ;;
  esac
done
[ -f "$D/storyboard.json" ] || { echo "❌ storyboard.json 없음: $D"; exit 1; }
D="$(cd "$D" && pwd)"                      # 🔴 한글 경로는 절대경로로 (CLAUDE.md §9)

echo "▶ 애니매틱 · $D"
if [ "$NO_VOICE" = "0" ]; then
  python3 scripts/gen-voice-onetake.py "$D"
fi
[ -d "$D/voice" ] || { echo "❌ $D/voice 가 없습니다 — --no-voice 는 음성이 이미 있을 때만"; exit 1; }
python3 scripts/fit-to-voice.py "$D" | tail -2
# 🔴 계획(clips/.clip-plan.json)은 음성 뒤에 선다(ADR-0132) — 계약 S38 이 «계획 없이 굽지 않는다»
#    를 보므로 프리뷰도 같은 순서로 간다. 클립을 사는 건 아니다(계획 파일만 쓴다).
python3 scripts/plan-clips.py "$D" | tail -2
python3 scripts/check-storyboard.py "$D"

# 🔴 **사본 폴더는 «편의 슬러그 이름»을 달아야 한다** (2026-09-20 실측).
#    이 레포의 날짜 갈림은 전부 **폴더 이름**에서 날짜를 읽는다
#    (`prepend-cover.sh` 의 머리 규격·여는 커튼, `check-storyboard.py` 의 `_episode_date`
#    → CTA 이력·자막 폭·`RESEARCH_LANDING_OPTIN` …). 사본 이름이 `lt-preview.28888.FnFUnl`
#    이면 `re.match(r'\d{4}-\d{2}-\d{2}', ...)` 가 **전부 None** 이라 그 규칙들이
#    «날짜 모르는 옛 편»으로 읽힌다 — 미리보기가 실물과 다른 것을 보여준다.
#    실측: 여는 커튼을 끈 편에서 `SEC=0 · OPEN=0 · LEAD=0` 이 되어 머리가 0초가 되고
#    `prepend-cover.sh` 가 「Output file does not contain any stream」으로 죽었다.
#    실제 폴더에서는 LEAD 가 0.2 라 안 나는 실패다 — **미리보기에서만 나는 실패**가
#    미리보기를 못 믿게 만든다(CLAUDE.md §9 의 «조용히 틀리는» 자리의 거울상이다).
#    👉 고유한 부모(mktemp + `$$`) 밑에 **슬러그 이름 그대로** 작업 폴더를 판다.
#       충돌 안전(커밋 위생 4)은 부모가 지고, 날짜는 자식 이름이 진다.
W0="$(mktemp -d "${TMPDIR:-/tmp}/lt-preview.$$.XXXXXX")"
trap 'rm -rf "$W0"' EXIT
W="$W0/$(basename "${D%/}")"
mkdir -p "$W/scenes" "$W/voice" "$W/clips" "$W/frames"
cp "$D/storyboard.json" "$W/"
cp "$D"/voice/v-*.mp3 "$W/voice/"
for f in .gaps.json .lines.json; do [ -f "$D/voice/$f" ] && cp "$D/voice/$f" "$W/voice/"; done
if [ -d "$D/scenes" ]; then
  find "$D/scenes" -maxdepth 1 -name '*.png' -exec cp {} "$W/scenes/" \;
fi
# 🔴 `closing.mp3` 를 빠뜨리면 **프리뷰에서만 끝이 무음**이다 (2026-09-22 실측).
#    편은 멀쩡한데 이 게이트가 「목소리·자막·타이밍은 완성본과 같다」고 말하면서
#    **엔드카드 구간을 다르게** 보여 준다 — 승인자가 못 들은 것이 나가는 자리다.
#    실측: 물줘 프리뷰 끝 3.37초가 −91dB(완전 무음)이었다.
for f in cover.png caption.txt closing.mp3; do [ -f "$D/$f" ] && cp "$D/$f" "$W/"; done
python3 scripts/_preview_placeholders.py "$W"

# 🔴 켄번즈 클립은 «제일 긴 컷 + 1초» 로 굽는다 — 상수 5.04 로 굽으면 그보다 긴 컷에서
#    합성이 «클립이 컷보다 짧습니다»로 죽는다(정당한 게이트지만 프리뷰엔 클립이 없다).
_LONGEST="$(python3 -c "
import json, sys
d = json.load(open(sys.argv[1], encoding='utf-8'))
print(round(max([float(c.get('sec') or 0) for c in d.get('cuts', [])] + [3.0]) + 1.0, 2))" "$W/storyboard.json")"
CLIP_SEC="$_LONGEST" ./scripts/stills-to-clips.sh "$W" --force | tail -2
./scripts/render-reel-frames.sh "$W" | tail -3
./scripts/compose-reel-v2.sh "$W" | tail -2
if [ -f "$W/cover.png" ]; then
  ./scripts/prepend-cover.sh "$W" | tail -1
else
  echo "   · cover.png 가 아직 없어 커버·커튼 없이 냅니다 (완성본에는 붙습니다)"
fi
cp "$W/reel.mp4" "$D/preview.mp4"
_SEC="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$D/preview.mp4" 2>/dev/null || echo '?')"
echo "✅ $D/preview.mp4 · ${_SEC}초 — 클립 0원 · 목소리·자막·타이밍은 완성본과 같다"
echo "👤 여기서 대사를 고치세요: texts.edit.txt 를 고친 뒤  ./scripts/recompose-reel.sh $D --preview"
echo "   클립을 산 뒤의 대사 수정은 그 화자 테이크 전체가 다시 굽힌다 — 목소리가 통째로 바뀐다"
