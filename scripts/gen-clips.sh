#!/usr/bin/env bash
# 스토리보드 릴스 클립 생성 — storyboard.json 의 장면 컷을 Kling 으로 굽는다.
#
# 🔴 gen-silent-clips.sh(무자막 레인)의 검증된 드라이버를 본떴다 (2026-08-28 · ADR-0117 시대).
#    다른 것 둘뿐: ① cuts.json 이 아니라 storyboard.json — rcard(연구)·CTA 는 걸러진다
#    (연구 컷 클립은 보이지 않는 그림에 7.5크레딧 — ADR-0043 이 이미 금지)
#    ② 프롬프트를 motion 그대로가 아니라 **clip-prompt.py 로 조립**한다
#    (자세 고정 + 움직일 것 — 손으로 쓰면 열 번 다르게 쓴다).
# 🔴 크레딧: 컷마다 초가 다르다 — `clips/.clip-plan.json` 의 계획대로 굽는다
#    (2026-08-28 · ADR-0132, Task 5). 견적은 컷마다 다르게 찍힌다.
#    **한 컷 먼저 굽고 눈으로**(make-reel 삽질방지 ④).
#
# 쓰는 법:
#   ./scripts/gen-clips.sh <폴더>                 # 아직 없는 장면 컷 전부
#   ./scripts/gen-clips.sh <폴더> --cut 1         # 컷 1 만
#   ./scripts/gen-clips.sh <폴더> --cost          # 태우지 않고 견적만
#   ./scripts/gen-clips.sh <폴더> --cut 1 --force # 이미 있어도 다시
#
# 출력: <폴더>/clips/cut<N>.raw.mp4  (자르기 전 원본 — 🔴 지우지 않는다)
set -euo pipefail
DIR="${1:?편 폴더가 필요합니다}"; shift || true
ONLY=""; COST=0; FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --cut)   ONLY="${2:?--cut 뒤에 번호}"; shift 2 ;;
    --cost)  COST=1; shift ;;
    --force) FORCE=1; shift ;;
    *) echo "❌ 모르는 인자: $1" >&2; exit 1 ;;
  esac
done
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$(cd "$DIR" && pwd)"          # 🔴 절대경로 — 한글 폴더에서 상대경로는 조용히 어긋난다
SB="$DIR/storyboard.json"
HF="$("$ROOT/scripts/_resolve-higgsfield.sh" 2>/dev/null || true)"
[ -f "$SB" ] || { echo "❌ storyboard.json 없음: $SB" >&2; exit 1; }
[ -x "$HF" ] || { echo "❌ higgsfield CLI 없음 — npm i -g @higgsfield/cli (docs/USER-TASKS.md P3)" >&2; exit 1; }
mkdir -p "$DIR/clips"
. "$ROOT/scripts/_resolve-py.sh"   # → $PY
"$ROOT/scripts/halt.sh" check clips 2>/dev/null || exit 3
echo "▶ 잔액: $("$HF" account status 2>&1 | tail -1)"
# 🔴 계획 없이 굽지 않는다 (2026-08-28 · ADR-0132, Task 5). 컷마다 몇 초를 굽나는
#    `clips/.clip-plan.json` 이 정한다 — 전에는 여기서 `--duration 5` 를 하드코딩했고,
#    그래서 구운 초의 53.4%를 버렸다(실측 10편 90컷).
#    낡은 계획으로 굽는 것도 막는다 — 음성이 바뀌었는데 옛 초로 구우면 조용히 어긋난다.
#    predicted·script-sec 계획(`from` 이 "measured" 가 아님 — 음성 전 예측이거나
#    음성 없는 줄을 대본 sec 으로 대신 채운 것)도 `--check` 가 3 으로 막는다:
#    실측이 아닌 초로는 절대 굽지 않는다.
"$PY" "$ROOT/scripts/plan-clips.py" "$DIR" --check || {
  echo "❌ 계획이 없거나 낡았거나 실측이 아닙니다 — 크레딧을 태우지 않습니다." >&2
  echo "   predicted·script-sec 계획(음성 전 예측 · 대본 sec 대체)으로는 절대 못 굽습니다 —" >&2
  echo "   억지로 통과시키지 말고 음성을 갖추세요. 순서: gen-voice-onetake.py → fit-to-voice.py → plan-clips.py → (여기)" >&2
  exit 1; }
PLANF="$DIR/clips/.clip-plan.json"
NS=$("$PY" -c "import json,sys
print(' '.join(str(c['n']) for c in json.load(open(sys.argv[1]))['cuts']))" "$PLANF")
[ -n "$NS" ] || { echo "❌ 계획에 장면 컷이 하나도 없습니다: $PLANF" >&2; exit 1; }
# 🔴 **모순 관문 — 크레딧 태우기 전** (2026-09-02 신설 · ADR-0196).
#    클립 프롬프트는 «잠금 문장 + 감독 노트» 두 층이라 서로 부정하는 조합이 나온다.
#    그러면 Kling 이 **사유 없이** failed 를 준다 — 로그로는 원인이 안 나온다.
#    실측: 5c 세션 같은 컷 4연속 실패 · ce 세션 2연속 실패(원인은 `_frag` 오판정).
#    재고 11편에 돌려 **2편에서 진짜 모순**을 잡았다(둘 다 «나간다» vs 들고남 금지).
#    🔴 `check-prompts.py` 를 `gen-scenes.sh` 안에 묶은 것과 같은 배선이다 —
#       「굽기 전에 읽어라」를 지시로 두면 안 읽는다.
#    🔴 `--cost`(견적만)는 안 막는다 — 태우지 않는 명령까지 막으면 사람이 관문을 끄고 돈다.
if [ "${LT_SKIP_CLIP_GATE:-0}" != "1" ] && [ "$COST" = 0 ]; then
  if ! "$PY" "$ROOT/scripts/check-clip-prompts.py" "$DIR" ${ONLY:+--cut "$ONLY"}; then
    echo "   🔴 굽지 않았습니다 — 위 모순을 먼저 고치세요." >&2
    echo "      (정말 넘겨야 하면 LT_SKIP_CLIP_GATE=1 ./scripts/gen-clips.sh …)" >&2
    exit 1
  fi
fi

for n in $NS; do
  [ -z "$ONLY" ] || [ "$ONLY" = "$n" ] || continue
  OUT="$DIR/clips/cut$n.raw.mp4"
  if [ -f "$OUT" ] && [ "$FORCE" = 0 ]; then echo "  ⏭  컷$n (있음)"; continue; fi
  SEC=$("$PY" -c "import json,sys
p=json.load(open(sys.argv[1])); n=int(sys.argv[2])
print(next(c['dur'] for c in p['cuts'] if c['n'] == n))" "$PLANF" "$n")
  A="$DIR/scenes/cut$n-a.png"; B="$DIR/scenes/cut$n.png"
  [ -f "$B" ] || { echo "❌ 끝 그림 없음: $B" >&2; exit 1; }
  # 🔴 **시작 그림은 없어도 굽는다** (2026-09-02 사용자 확정).
  #    전에는 없으면 하드 실패였다. 그런데 시작 그림이 «끝과 다른 방·다른 옷»으로 나와
  #    두 번 연속 실패하는 컷이 나온다(삽질 방지 ②). 그때 선택지는 셋인데
  #    — 또 굽기 / 컷 삭제 / 그대로 수용 — **넷째가 있었다: 끝 그림 하나로 굽기.**
  #    Kling 은 `--start-image` 없이도 굽는다. 잃는 것은 «방향 통제»다:
  #    시작을 안 주면 모델이 도입 자세를 스스로 정하므로 되감기·역방향이 날 수 있다.
  #    👉 그래서 **조용히 넘어가지 않는다** — 무엇을 잃는지 매번 찍는다.
  # 🔴 **그림이 하나면 그것을 `--start-image` 로 준다** (2026-09-03 실측 · ADR-0232).
  #    위 문단은 「Kling 은 `--start-image` 없이도 굽는다」고 적어 뒀는데 **그 문장은
  #    실측된 적이 없었다.** ADR-0199 가 «컷당 그림 하나»를 기본으로 만든 뒤 이 가지가
  #    기본 경로가 됐고, 첫 클립에서 드러났다: `--end-image` 만 주면 Kling 이 **사유 없이
  #    `status: failed`** 로 끝난다(컷0·컷1 에서 각각 재현). 같은 그림을 `--start-image`
  #    로 주면 **한 번에 완료**된다. 빈 배열도 같이 사라져 bash 3.2 의 `set -u` 문제까지 없어진다.
  IMG_ARGS=(--start-image "$A" --end-image "$B")
  if [ ! -f "$A" ]; then
    IMG_ARGS=(--start-image "$B")
    echo "  ⚠️  컷$n 시작 그림 없음 — 끝 그림 하나를 **시작 프레임**으로 굽습니다(그림값 0원)." >&2
    echo "     잃는 것: 동작 «방향» 통제. 되감기·역방향이 나오면 필름스트립으로 잘라 쓰세요(0원)." >&2
  fi
  P=$("$PY" "$ROOT/scripts/clip-prompt.py" "$DIR" --cut "$n")
  [ -n "$P" ] || { echo "❌ 컷$n 클립 프롬프트가 비었다 (clip-prompt.py — 상한 초과면 위 메시지대로 줄여라)" >&2; exit 1; }
  # 🔴 Kling 3.0 은 프롬프트가 2500자(코드포인트)를 넘으면 **사유 없이 failed** 를 준다
  #    (2026-09-14 실측 · 작업 8건이 2484/2517 에서 정확히 갈렸다 · clip-prompt.py 머리말).
  #    clip-prompt.py 가 스스로 줄이지만, 여기서 한 번 더 재서 크레딧을 걸기 전에 멈춘다.
  _PLEN=$(printf %s "$P" | "$PY" -c "import sys; print(len(sys.stdin.read()))")
  [ "$_PLEN" -le 2500 ] || { echo "❌ 컷$n 클립 프롬프트 ${_PLEN}자 > 2500 — Kling 이 failed 를 준다. 굽지 않는다" >&2; exit 1; }
  if [ "$COST" = 1 ]; then
    printf "  컷%-2s (%s초) 견적: " "$n" "$SEC"
    "$HF" generate cost kling3_0 --prompt "$P" "${IMG_ARGS[@]}" \
        --aspect-ratio 9:16 --duration "$SEC" --mode pro --sound "${HF_SOUND:-off}" 2>&1 | tail -1
    continue
  fi
  echo "▶ 컷$n 굽는 중 ($SEC초 · 견적 $("$PY" -c "print(round($SEC*1.75,2))")크레딧)"
  RES=$("$HF" generate create kling3_0 --prompt "$P" "${IMG_ARGS[@]}" \
        --aspect-ratio 9:16 --duration "$SEC" --mode pro --sound "${HF_SOUND:-off}" \
        --wait --wait-timeout 20m --wait-interval 5s --json 2>&1) || {
    echo "❌ 컷$n 생성 실패"; echo "$RES" | tail -20; exit 1; }
  URL=$(printf %s "$RES" | "$PY" "$ROOT/scripts/_hf-result-url.py")
  [ -n "$URL" ] || { echo "❌ 컷$n 결과 URL 을 못 찾았습니다"; echo "$RES" | tail -30; exit 1; }
  curl -fsSL --max-time 300 -o "$OUT" "$URL" || { echo "❌ 컷$n 내려받기 실패: $URL"; exit 1; }
  D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" 2>/dev/null || echo 0)
  AUD=$(ffprobe -v error -select_streams a -show_entries stream=codec_type -of csv=p=0 "$OUT" 2>/dev/null | head -1)
  WH=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$OUT" 2>/dev/null)
  printf "  ✓ 컷%-2s %.2fs · %s · 오디오 %s\n" "$n" "$D" "$WH" "${AUD:-없음 ✓}"
  # 🔴 요청한 초와 실물이 갈리면 여기서 말한다 — 합성이 조용히 잘라 쓰는 것보다 낫다
  "$PY" -c "
import sys
want, got = float(sys.argv[1]), float(sys.argv[2])
if abs(got - want) > 0.2:
    sys.exit(f'❌ 컷 길이가 계획과 다릅니다 — 요청 {want}초, 실물 {got:.2f}초')" "$SEC" "$D" || exit 1
  awk -v d="$D" 'BEGIN{exit (d>1)?0:1}' || { echo "❌ 컷$n 이 영상이 아닙니다"; exit 1; }
  # 🔴 소리 스위치 (2026-09-06 · ADR-0344): 기본은 off — 파이프라인이 TTS+합성 전제다.
  #    `HF_SOUND=on` 은 Kling 3.0 네이티브 오디오 «실험»용이다(_probe-kling-audio.sh 가 켠다).
  #    실험 통과 전에 본 굽기에서 켜면 fit-to-voice·S13·compose 가 클립 오디오를 모른 채 돈다.
  if [ "${HF_SOUND:-off}" = off ]; then
    [ -z "$AUD" ] || echo "  ⚠️  컷$n 에 오디오가 있습니다 — --sound off 가 안 먹었습니다"
  else
    [ -n "$AUD" ] || echo "  ⚠️  컷$n 에 오디오가 없습니다 — HF_SOUND=on 인데 소리가 안 왔습니다"
  fi
done
echo "✅ 완료 · 잔액: $("$HF" account status 2>&1 | tail -1)"
