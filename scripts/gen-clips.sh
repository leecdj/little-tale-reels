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
# 🔴 **굽는 단위는 «컷»이 아니라 «묶음»이다** (2026-09-15 사용자 지시 「클립을 적게 대신
#    길게 … 상황에 알맞게 클립을 공유하는 거야 대사끼리」). 계획에 `groups` 가 있으면
#    묶음 하나를 **한 번** 사서 컷 자리마다 잘라 쓴다 — 움직임이 컷을 넘어 이어진다.
#    🔴 `groups` 가 없는 편은 아래 전부가 **옛 경로 그대로**다(단위 = 컷 하나).
#       재고를 다시 굽게 만들지 않는다.
GROUPED=$("$PY" -c "import json,sys
print(1 if json.load(open(sys.argv[1])).get('groups') else 0)" "$PLANF")
NS=$("$PY" -c "import json,sys
p=json.load(open(sys.argv[1]))
print(' '.join(str(g['id']) for g in p['groups']) if p.get('groups')
      else ' '.join(str(c['n']) for c in p['cuts']))" "$PLANF")
[ -n "$NS" ] || { echo "❌ 계획에 장면 컷이 하나도 없습니다: $PLANF" >&2; exit 1; }
# 단위 u 의 (굽는 초 · 첫 컷 · 끝 컷 · 속한 컷 전부)
unit_field() { "$PY" -c "import json,sys
p=json.load(open(sys.argv[1])); u=sys.argv[2]; f=sys.argv[3]
g={}
if p.get('groups'):
    g=next(g for g in p['groups'] if str(g['id'])==u); ns=g['cuts']; dur=g['dur']
else:
    c=next(c for c in p['cuts'] if str(c['n'])==u); ns=[c['n']]; dur=c['dur']
print({'dur':dur,'first':ns[0],'last':ns[-1],'cuts':' '.join(map(str,ns)),
       'chain':int(bool(g.get('chain'))) if p.get('groups') else 0,
       'startfrom':(g.get('startFromCut') if p.get('groups') else '') or ''}[f])" "$PLANF" "$1" "$2"; }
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

for u in $NS; do
  UCUTS=$(unit_field "$u" cuts); UF=$(unit_field "$u" first); UL=$(unit_field "$u" last)
  if [ "$GROUPED" = 1 ]; then n="$UF"; LBL="묶음$u(컷 $UCUTS)"; OUT="$DIR/clips/g$u.raw.mp4"
  else n="$u"; LBL="컷$u"; OUT="$DIR/clips/cut$n.raw.mp4"; fi
  # `--cut` 으로 하나만 고를 때는 그 컷이 속한 묶음을 고른다
  if [ -n "$ONLY" ]; then case " $UCUTS " in *" $ONLY "*) : ;; *) continue ;; esac; fi
  if [ -f "$OUT" ] && [ "$FORCE" = 0 ]; then
    # 🔴 **건너뛰는 컷도 이어 둔다** — 안 그러면 「있음」인데 합성이 못 찾는다(2026-09-22).
    if [ "$GROUPED" = 0 ]; then
      _F="$DIR/clips/cut$n.mp4"
      # 🔴 **복제다 — 하드링크가 아니다** (2026-09-23 실측). 링크로 이으면 둘이 «같은
      #    파일»이라, 뒤에서 `ffmpeg -i cutN.raw.mp4 … cutN.mp4` 를 하는 도구
      #    (`lipsync-align.py`)가 읽는 중인 파일을 잘라 **raw 까지 같이 죽인다.**
      #    실측으로 8편 16개가 3.04초 → 0.17초가 됐고, ffmpeg 은 성공으로 끝났다.
      [ -f "$_F" ] || cp "$OUT" "$_F"
    fi
    echo "  ⏭  $LBL (있음)"; continue
  fi
  SEC=$(unit_field "$u" dur)
  # 🔴 묶음은 **첫 컷에서 시작해 끝 컷으로 간다** — 한 테이크가 그 사이를 지난다
  # 🔴 **`cutN-a.png` 가 «파일로» 있다고 시작 그림으로 쓰지 않는다** (2026-09-17 실측).
  #    옛 판은 파일 존재만 봤다. 대본에서 `startImg` 를 껐는데 **옛 `-a` 파일이 폴더에
  #    남아 있어** 그대로 `--start-image + --end-image` 로 구워졌다 — 사용자가 「start
  #    frame end frame 때문에 다 이상하다」고 한 바로 그 경로로 조용히 되돌아갔다.
  #    끈 사람은 껐다고 믿고, 화면은 안 바뀐다. 실패하지 않는 자리다(CLAUDE.md §9).
  #    👉 대본이 그 컷에 `startImg` 를 켰을 때만 `-a` 를 본다.
  # 🔴 **대사 컷은 «소리를 켜고» 굽는다** (2026-09-21 신설 · 사장님 「입모양이 최고 문제점」).
  #    Kling 3.0 은 `--sound on` 이면 한국어를 음절대로 말하고 **입이 자기 소리에 맞는다**
  #    (실측: 무음 구간에 입이 완전히 닫혔다 — wan3_0 를 기각한 그 자를 통과했다).
  #    합성은 그 소리를 버리고 우리 TTS 를 얹지만, 잰 어긋남이 0.20초(≈5프레임)라 그대로
  #    쓸 만하다. 판정은 `lipsync-align.py` 가 한다.
  #    🔴 **컷마다 다르다** — 전역 `HF_SOUND` 는 실험용으로 남기고, 대본이 그 컷에
  #    `lipsync: true` 를 켰을 때만 켠다. 속마음 컷에 소리를 켜면 값만 더 낸다(+1크레딧).
  _LIPSYNC=$("$PY" -c "
import json,sys
d=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8'))
ns=[int(x) for x in sys.argv[2].split()]
print('1' if any((c.get('lipsync') and c.get('voWho'))
                 for c in d['cuts'] if c.get('n') in ns) else '0')" "$DIR" "$UCUTS" 2>/dev/null || echo 0)
  if [ "$_LIPSYNC" = 1 ]; then SND=on; else SND="${HF_SOUND:-off}"; fi
  # 🔴 `[ ... ] && echo` 로 쓰지 않는다 — 조건이 거짓이면 목록 상태가 1 이고 `set -e` 가
  #    거기서 스크립트를 죽인다. 속마음 컷에서 굽기가 통째로 멎는 꼴이다.
  if [ "$SND" = on ]; then
    echo "  🔊 $LBL 은 대사 컷입니다 — 네이티브 오디오로 굽습니다(+1크레딧 · 입이 소리에 맞습니다)"
  fi
  _WANT_A=$("$PY" -c "
import json,sys
d=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8'))
c=next((x for x in d['cuts'] if x.get('n')==int(sys.argv[2])), {})
print('1' if c.get('startImg') else '0')" "$DIR" "$UF" 2>/dev/null || echo 0)
  A="$DIR/scenes/cut$UF-a.png"; B="$DIR/scenes/cut$UL.png"
  if [ "$_WANT_A" != 1 ] && [ -f "$A" ]; then
    echo "  ⏭  컷$UF 는 대본에 startImg 가 없습니다 — 남아 있는 $(basename "$A") 를 **안 씁니다**" >&2
    A="$DIR/scenes/__no_start__.png"
  fi
  # 🔴 **이어지는 묶음은 앞 묶음의 «끝 그림»에서 출발한다** (2026-09-16 사용자 지적
  #    「2·3·4번째 클립은 그전 영상의 end 이미지를 start 로 가져와야 이어진다」).
  #    그림을 새로 안 뽑는다 — 이미 있는 그림을 다시 쓰는 것이라 **그림값이 0원**이다.
  #    끊기는 묶음(`chain:false`)은 이 줄을 안 타고 아래 폴백으로 간다: 시작 그림 없이
  #    자기 끝 그림 하나. 세팅이 바뀐 자리에 앞 화면을 주면 Kling 이 둘을 녹인다.
  if [ "$GROUPED" = 1 ] && [ "$(unit_field "$u" chain)" = 1 ]; then
    _SF=$(unit_field "$u" startfrom)
    if [ -n "$_SF" ] && [ -f "$DIR/scenes/cut$_SF.png" ]; then
      A="$DIR/scenes/cut$_SF.png"
      echo "  ↪︎ $LBL 은 컷$_SF 의 끝 그림에서 이어집니다 (그림값 0원)"
    else
      echo "  ⚠️  $LBL 이 이어지기로 돼 있는데 컷$_SF 그림이 없습니다 — 끊어서 굽습니다" >&2
    fi
  fi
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
  # 🔴 **묶음의 시작 그림은 «첫 컷»의 그림이다** (2026-09-16 · 연출 감독이 잡았다).
  #    옛 폴백은 그림이 없으면 «끝 그림»을 시작 프레임으로 줬다(ADR-0232). 컷 하나짜리
  #    단위에서는 첫=끝이라 맞았는데, **묶음에서는 테이크가 거꾸로 구워진다** —
  #    컷5·6 묶음이면 «바닥 인서트에서 시작해 얼굴로 올라가는» 클립이 나온다.
  #    묶음의 첫 컷은 자기 그림(`cut{첫}.png`)을 이미 갖고 있으므로 **새로 안 뽑아도 된다.**
  if [ ! -f "$A" ] && [ "$UF" != "$UL" ] && [ -f "$DIR/scenes/cut$UF.png" ]; then
    A="$DIR/scenes/cut$UF.png"
  fi
  # 🔴 **끝 그림(`--end-image`)을 안 보낸다** (2026-09-17 사용자 확정 「start frame
  #    end frame 때문에 다 이상하네 … 이런 거 없이 기존에 원래 클립 생성했던 파이프라인으로
  #    쓸까」 → 실물 비교 뒤 「좋다 앞으로 이렇게 굽자 … start end 이런 거 없애자」).
  #    두 장을 주면 Kling 이 A 에서 B 로 **억지로 끌고 가느라** 동작이 어색해진다 —
  #    사람이 걸어가다 미끄러지듯 이동하고, 카메라가 목적지를 향해 끌린다.
  #    한 장만 주면 그 프레임에서 **자연스럽게 이어서** 움직인다. 실측: 오분만 여섯 컷을
  #    한 장씩으로 다시 구워 나란히 보고 사용자가 확정했다.
  #    🔴 잃는 것: «도착 프레임 통제». 묶음이 여러 컷을 한 테이크로 지날 때 끝 자세를
  #    못 박는다 — 그래서 묶음도 같이 기본에서 내렸다(docs/PRODUCTION.md §2-b).
  IMG_ARGS=(--start-image "$A")
  if [ ! -f "$A" ]; then
    IMG_ARGS=(--start-image "$B")
    echo "  ⚠️  $LBL 시작 그림 없음 — 끝 그림 하나를 **시작 프레임**으로 굽습니다(그림값 0원)." >&2
    echo "     잃는 것: 동작 «방향» 통제. 되감기·역방향이 나오면 필름스트립으로 잘라 쓰세요(0원)." >&2
  fi
  # 🔴 묶음이면 **묶음 전체의 컷 목록**을 같이 넘긴다 — 한 테이크 안에 말하는 구간이
  #    있으면 clip-prompt 가 입 잠금을 «클립 전체»에서 «그 구간»으로 바꾼다(2026-09-16).
  #    안 넘기면 첫 컷이 속마음일 때 묶음 안의 대사 컷에서 입이 안 움직인다.
  if [ "$GROUPED" = 1 ]; then
    P=$("$PY" "$ROOT/scripts/clip-prompt.py" "$DIR" --cut "$n" --group-cuts "$UCUTS")
  else
    P=$("$PY" "$ROOT/scripts/clip-prompt.py" "$DIR" --cut "$n")
  fi
  [ -n "$P" ] || { echo "❌ $LBL 클립 프롬프트가 비었다 (clip-prompt.py — 상한 초과면 위 메시지대로 줄여라)" >&2; exit 1; }
  # 🔴 Kling 3.0 은 프롬프트가 2500자(코드포인트)를 넘으면 **사유 없이 failed** 를 준다
  #    (2026-09-14 실측 · 작업 8건이 2484/2517 에서 정확히 갈렸다 · clip-prompt.py 머리말).
  #    clip-prompt.py 가 스스로 줄이지만, 여기서 한 번 더 재서 크레딧을 걸기 전에 멈춘다.
  _PLEN=$(printf %s "$P" | "$PY" -c "import sys; print(len(sys.stdin.read()))")
  [ "$_PLEN" -le 2500 ] || { echo "❌ $LBL 클립 프롬프트 ${_PLEN}자 > 2500 — Kling 이 failed 를 준다. 굽지 않는다" >&2; exit 1; }
  # 🔴 **그림 승인 없이는 크레딧을 안 건다** (2026-09-20 사장님 지시 「매번 앞으로 클립
  #    굽기 전에 나한테 이미지 보여주고 허락 받고 진행해 **앞으로 항상**」).
  #    🔴 **자리가 여기인 이유** — 첫 판은 계획 검사보다 **앞**에 뒀고, 그래서 돈이 한 푼도
  #    안 드는 검사들(계획 없음·프롬프트 길이·끝 그림 없음)까지 같이 막혔다. 짝 시험 9건이
  #    그렇게 깨졌는데, 깨진 모양이 「기대 … 받음: **빈칸**」이라 **무엇이 막았는지도 안 보였다.**
  #    가드는 «돈이 나가는 줄» 바로 앞에 서야 한다 — 그 앞의 무료 검사는 오히려 다 돌아야
  #    사람이 그림을 보기 전에 고칠 것을 안다.
  #    🔴 승인은 «그때 그 그림»에만 붙는다 — 한 컷이라도 다시 구우면 해시가 달라져 깨진다.
  "$ROOT/scripts/approve-scenes.sh" "$DIR" --check || {
    echo "   🔴 크레딧을 태우지 않습니다 — 사람이 그림을 본 기록이 없습니다." >&2
    exit 1; }
  if [ "$COST" = 1 ]; then
    printf "  %-16s (%s초) 견적: " "$LBL" "$SEC"
    "$HF" generate cost kling3_0 --prompt "$P" "${IMG_ARGS[@]}" \
        --aspect-ratio 9:16 --duration "$SEC" --mode pro --sound "$SND" 2>&1 | tail -1
    continue
  fi
  echo "▶ $LBL 굽는 중 ($SEC초 · 견적 $("$PY" -c "print(round($SEC*1.75,2))")크레딧)"
  RES=$("$HF" generate create kling3_0 --prompt "$P" "${IMG_ARGS[@]}" \
        --aspect-ratio 9:16 --duration "$SEC" --mode pro --sound "$SND" \
        --wait --wait-timeout "${HF_WAIT_TIMEOUT:-20m}" --wait-interval 5s --json 2>&1) || {
    # 🔴 **«실패»와 «아직 안 끝남»은 다르다** (2026-09-22 실측). 20분이 박혀 있었는데
    #    Kling 큐가 그보다 길어지자 우리가 먼저 포기했다 — **크레딧은 나갔고 파일은 없고
    #    작업은 살아서 돌고 있었다.** 그대로 두면 40개를 그 상태로 태운다.
    #    그래서 ①대기 시간을 환경변수로 풀고 ②포기할 때 **작업 ID 를 남긴다**.
    #    그 ID 로 나중에 0원에 받아 온다: ./scripts/fetch-clip.sh <편> <컷> <job_id>
    _JOB=$(printf %s "$RES" | grep -oE '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}' | head -1)
    echo "❌ $LBL 생성 실패"; echo "$RES" | tail -20
    if [ -n "$_JOB" ]; then
      printf '%s\t%s\t%s\n' "$DIR" "$LBL" "$_JOB" >> "$DIR/clips/.pending-jobs.tsv"
      echo "   🔵 작업 ID 를 남겼습니다: $_JOB — 아직 도는 중이면 나중에 0원에 받습니다"
      echo "      ./scripts/fetch-clip.sh \"$DIR\" \"$LBL\" $_JOB"
    fi
    exit 1; }
  URL=$(printf %s "$RES" | "$PY" "$ROOT/scripts/_hf-result-url.py")
  [ -n "$URL" ] || { echo "❌ $LBL 결과 URL 을 못 찾았습니다"; echo "$RES" | tail -30; exit 1; }
  curl -fsSL --max-time 300 -o "$OUT" "$URL" || { echo "❌ $LBL 내려받기 실패: $URL"; exit 1; }
  D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" 2>/dev/null || echo 0)
  AUD=$(ffprobe -v error -select_streams a -show_entries stream=codec_type -of csv=p=0 "$OUT" 2>/dev/null | head -1)
  WH=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0:s=x "$OUT" 2>/dev/null)
  printf "  ✓ %-16s %.2fs · %s · 오디오 %s\n" "$LBL" "$D" "$WH" "${AUD:-없음 ✓}"
  # 🔴 요청한 초와 실물이 갈리면 여기서 말한다 — 합성이 조용히 잘라 쓰는 것보다 낫다
  "$PY" -c "
import sys
want, got = float(sys.argv[1]), float(sys.argv[2])
if abs(got - want) > 0.2:
    sys.exit(f'❌ 컷 길이가 계획과 다릅니다 — 요청 {want}초, 실물 {got:.2f}초')" "$SEC" "$D" || exit 1
  awk -v d="$D" 'BEGIN{exit (d>1)?0:1}' || { echo "❌ $LBL 이 영상이 아닙니다"; exit 1; }
  # 🔴 소리 스위치 (2026-09-06 · ADR-0344): 기본은 off — 파이프라인이 TTS+합성 전제다.
  #    `HF_SOUND=on` 은 Kling 3.0 네이티브 오디오 «실험»용이다(_probe-kling-audio.sh 가 켠다).
  #    실험 통과 전에 본 굽기에서 켜면 fit-to-voice·S13·compose 가 클립 오디오를 모른 채 돈다.
  if [ "$SND" = off ]; then
    [ -z "$AUD" ] || echo "  ⚠️  $LBL 에 오디오가 있습니다 — --sound off 가 안 먹었습니다"
  else
    [ -n "$AUD" ] || echo "  ⚠️  $LBL 에 오디오가 없습니다 — 소리를 켜고 구웠는데 안 왔습니다"
  fi
  # 🔴 **묶음을 컷 자리로 잘라 낸다** (2026-09-15). 합성(`compose-reel-v2.sh`)은 예나
  #    지금이나 `clips/cutN.mp4` 를 **컷마다 하나씩** 기대한다 — 그 계약을 안 건드리고
  #    «한 번 사서 나눠 쓰기»를 넣는 길이 이것이다. 뒷단이 바뀌지 않으므로 합성·게이트·
  #    검사기가 전부 그대로 돈다.
  #    🔴 자르는 자리는 계획이 정한다(`sliceFrom`·`sliceDur`) — 여기서 다시 세지 않는다.
  #    🔴 다시 인코딩한다(`-c:v libx264`). 스트림 복사는 키프레임에서만 잘려 컷 경계가
  #    최대 1초까지 밀린다 — 자막과 어긋나는 그 사고를 만들지 않는다.
  # 🔴 **«이어 두는 것»까지가 클립 단계다 — 그런데 기계가 없었다** (2026-09-22 실측).
  #    `compose-reel-v2.sh` 주석이 「gen-clips 는 cutN.raw.mp4 를 내므로 자르기 전이면
  #    clips/cutN.mp4 로 이어 두는 것까지가 클립 단계다」라고 **옳게** 적어 뒀는데,
  #    그 «이어 두기»를 하는 코드가 **묶음 편에만** 있었다. 안 묶은 편은 사람이 손으로
  #    복사해 왔고, 안 하면 합성이 「조각 0(scene) 에 클립이 없다」로 죽는다.
  #    실측: 8편을 굽고 합성에서 전부 이 자리에 걸렸다 — 클립값은 이미 다 낸 뒤였다.
  #    👉 자를 게 없으면 **그대로 복제한다.** 자를 게 있으면 아래가 한다.
  #    🔴 **하드링크로 잇지 않는다** (2026-09-23 실측). 링크면 둘이 «같은 파일»이라
  #    `lipsync-align.py` 의 `ffmpeg -i raw … cutN.mp4` 가 제 입력을 잘라 버린다 —
  #    8편 16개가 3.04초 → 0.17초가 됐고 **raw 도 같이** 죽었다(실패는 안 났다).
  if [ "$GROUPED" = 0 ] && [ "$COST" = 0 ] && [ -f "$OUT" ]; then
    _FINAL="$DIR/clips/cut$n.mp4"
    if [ ! -f "$_FINAL" ]; then
      cp "$OUT" "$_FINAL"
      echo "  📄 $LBL → $(basename "$_FINAL") (자를 게 없어 그대로 복제합니다)"
    fi
  fi
  if [ "$GROUPED" = 1 ] && [ "$COST" = 0 ]; then
    for m in $UCUTS; do
      FR=$("$PY" -c "import json,sys
p=json.load(open(sys.argv[1])); m=int(sys.argv[2])
c=next(c for c in p['cuts'] if c['n']==m); print(c['sliceFrom'])" "$PLANF" "$m")
      LN=$("$PY" -c "import json,sys
p=json.load(open(sys.argv[1])); m=int(sys.argv[2])
c=next(c for c in p['cuts'] if c['n']==m); print(c['sliceDur'])" "$PLANF" "$m")
      ffmpeg -y -v error -ss "$FR" -i "$OUT" -t "$LN" \
             -c:v libx264 -crf 18 -an -movflags +faststart \
             "$DIR/clips/cut$m.mp4" </dev/null || {
        echo "❌ $LBL → 컷$m 자르기 실패 (${FR}초부터 ${LN}초)" >&2; exit 1; }
      printf "     ✂︎ 컷%-2s ← %s  %ss부터 %ss\n" "$m" "$(basename "$OUT")" "$FR" "$LN"
    done
  fi
done
# ── 🔴 **입모양은 굽는 자리에서 끝낸다** (2026-09-23 사장님 「클링 구울 때부터 해결하는
#    방법을 찾아 **항상 0.00초** 입모양 립싱크되도록」) ─────────────────────────────
#    왜 여기인가: Kling 은 `--sound on` 으로 제 소리에 입을 맞춰 굽는데, **그 소리는
#    화면에 안 나간다** — 합성이 우리 TTS 를 얹는다. 두 말 속도가 다르면 맞았던 입이
#    그 순간 어긋난다. 실측(EP.14~21 대사 컷 16개): Kling 이 우리보다 **1.2~4.4배 느리다**
#    (클립은 3초를 사는데 우리 줄은 0.8~2.3초라 모델이 느긋하게 읽는다).
#    전에는 이 맞추기가 **사람이 따로 부르는 단계**였고, 그래서 여덟 편이 한 번도 안 불린 채
#    합성까지 갔다 — 「규칙은 있는데 기계가 없다」(CLAUDE.md §커밋 위생 6)의 그 자리다.
#    👉 클립이 나오자마자 **여기서** 맞춘다. 합성·게이트는 이미 맞은 클립만 본다.
#    🔴 `--retime` 은 «늘리기»가 아니라 «우리 자리에 앉히기»다 — 쉼은 `GAP_MAX` 로 묶여 있어
#       2026-09-21 에 사장님이 반려한 «4.3배로 늘어난 쉼»은 구조적으로 안 나온다.
#    🔴 끄려면 `LT_LIPSYNC=off`. 대사 컷(`voWho`)이 없는 편은 아무 일도 안 한다.
if [ "${LT_LIPSYNC:-on}" != "off" ]; then
  _LSC=$("$PY" -c "
import json, sys
try: d = json.load(open(sys.argv[1] + '/storyboard.json', encoding='utf-8'))
except Exception: raise SystemExit
print(' '.join(str(c['n']) for c in d.get('cuts', []) if c.get('voWho')))" "$DIR" 2>/dev/null || echo "")
  if [ -n "$_LSC" ]; then
    echo "👄 대사 컷 입모양 맞추기 — 우리 TTS 자리에 앉힙니다 (크레딧 0)"
    for _n in $_LSC; do
      [ -f "$DIR/clips/cut$_n.raw.mp4" ] || continue
      "$PY" "$ROOT/scripts/lipsync-align.py" "$DIR" --cut "$_n" --retime 2>&1         | grep -E "어긋남|❌" | sed "s/^/  /" || true
    done
  fi
fi
echo "✅ 완료 · 잔액: $("$HF" account status 2>&1 | tail -1)"
