#!/usr/bin/env bash
# 밀리 목소리 생성 — 자막 한 줄 = 음성 한 개 (Gemini TTS).
#
# 🔴 이건 [ADR-0006](../docs/decisions/_archive/0006-reel-no-narration-subtitles-only.md) §1「나레이션 없음」의
#    **부분 번복**이다 (2026-08-17 사용자 확정). 당시 기각 사유 셋 중 둘은 무력화된다:
#      ② "무음 시청이 기본이라 나레이션에 의존하면 정보 0"
#         → 자막을 **그대로 두고** 음성을 얹는다. 순수 추가라 무음 시청자는 손해가 없다
#      ③ "나레이션 길이에 컷 길이를 묶으면 제작이 직렬로 붙어 느리다"
#         → 🔴 **컷 길이는 글자수 기반 그대로 둔다.** 이 스크립트는 컷 길이를 바꾸지 않고,
#            음성이 제 자리보다 길면 **경고만** 낸다. 옛 gen-narration.sh 는 반대였다
#      ① "어색하다"  → 이것만 남는다. 당시엔 제품의 «엄마» 보이스(Aoede)였고
#            **아이 목소리는 시험한 적이 없다.** 그래서 이 스크립트가 생겼다
#
# 🔴 절대룰 6(아이 음성 수집 없음)과 충돌하지 않는다 — 합성 음성이고 수집이 아니다.
#
# 사용법:
#   gen-voice.sh <폴더>                       # storyboard 의 자막 전부
#   gen-voice.sh <폴더> --only 1-0            # 특정 줄만 (시험용)
#   gen-voice.sh --say "문장" --out a.mp3     # 폴더 없이 한 문장만 (보이스 비교용)
#   VOICE=Leda gen-voice.sh …                 # 보이스 교체
set -euo pipefail
# 🔴 전 세션 정지 신호 (2026-08-25 · scripts/halt.sh). 「조용히 틀린 산출물」이 나오는
#    상태에서 다른 세션이 이걸 돌리는 걸 막는다. 손 통지는 한 곳만 놓쳐도 뚫린다.
# 🔴 정지 신호를 **레포 루트에서** 찾는다 (2026-08-27 실측 버그).
#    바로 아래 «실행 중 편집 방어»가 자기를 `$TMPDIR` 로 복사해 exec 하는데, 그 사본에서는
#    `dirname "$0"` 이 임시 폴더라 `halt.sh` 를 못 찾는다 → `|| exit 3`. 그래서 정지가
#    안 걸려 있는데도 **정지 코드로 죽었다** — 「halt.sh: No such file or directory」 한 줄
#    뒤에 exit 3 이라 «다른 세션이 멈춰뒀나»로 읽힌다. 없는 가드보다 나쁜, 엉뚱한 것을
#    가리키는 가드다(CLAUDE.md §8 의 `-C` 사고와 같은 계열).
_lt_halt_dir="${LT_ROOT:+$LT_ROOT/scripts}"; _lt_halt_dir="${_lt_halt_dir:-$(dirname "$0")}"
"$_lt_halt_dir/halt.sh" check voice || exit 3

# 🔴 실행 중 편집 방어 (2026-08-19 · 발행 세션 실측: 내가 이 파일을 고치는 사이 그쪽
#    실행이 「line 46: 를: command not found」로 죽었다 — bash 는 스크립트를 통째로 읽지
#    않고 **바이트 오프셋으로 이어 읽어서**, 실행 중에 내용이 바뀌면 옛 오프셋이 새 내용의
#    글자 중간을 가리킨다. 더 나쁜 건 exit 0 으로 «반쯤 된 채» 끝난다는 것 — 프레임은
#    새것인데 mp4 는 옛것이었다. 그래서 시작하자마자 **자기를 임시본으로 복사해 exec** 한다.
#    사본은 스크립트 위치가 다르므로 LT_ROOT 로 레포 루트를 물려준다 (CLAUDE.md ④ 의 변종:
#    포트·임시파일만이 아니라 **스크립트 파일 자체**도 세션 간 공유 자원이다).
if [ -z "${LT_SELF:-}" ]; then
  LT_ROOT="${LT_ROOT:-$(cd "${LT_ROOT:-$(dirname "$0")/..}" && pwd)}"
  _self="$(mktemp "${TMPDIR:-/tmp}/lt-self.$$.XXXXXX")"
  cp "$0" "$_self"
  LT_SELF=1 LT_ROOT="$LT_ROOT" exec bash "$_self" "$@"
fi
rm -f "$0" 2>/dev/null || true   # 사본은 fd 로 이미 열려 있어 지워도 끝까지 돈다
unset LT_SELF                    # 🔴 자식 스크립트도 자기 가드를 타야 한다 — 물려주면 자식은 무방비다
ROOT="${LT_ROOT:?}"; cd "$ROOT"   # 가드가 항상 물려준다 — 사본 위치로 파생하면 깨진다
[ -f .env ] && set -a && . ./.env && set +a
KEY="${GEMINI_API_KEY:?GEMINI_API_KEY 가 필요합니다}"

VOICE="${VOICE:-Zephyr}"        # --say 단문 모드의 기본값일 뿐 — 실전 릴스는 acting-map `voices`(화자별)가 정한다.
                                # child=Zephyr (2026-08-20 사용자 확정 — 옛 «Leda 확정(8/17)» 메모는 폐기된 결정이었다)
# 🔴 속도. Gemini TTS 는 기본이 느긋해서 릴스에 안 맞는다(사용자 판정).
#    프롬프트로 «빠르게»를 지시하면 발음이 뭉개진다 — **합성 뒤 atempo 로 당긴다.**
#    atempo 는 피치를 안 바꿔서 목소리 나이가 유지된다(속도만 붙는다).
# 🔴 **여기 숫자를 박지 않는다** (2026-09-20). 원래 `1.25` 가 박혀 있었는데 그건
#    `brand/acting-map.json` `base.speed` 의 **사본**이었다 — `gen-voice-onetake.py` 머리글이
#    이미 같은 병을 적어 뒀다(「두 곳에 적으면 반드시 어긋난다」). 사장님이 base.speed 를
#    1.25 → 1.11 로 내린 날, 이 사본이 그대로면 **한 줄만 다시 구울 때 그 줄만 빨라진다**
#    (실제로 2026-09-19 에 오분만 컷2 를 이 경로로 다시 구웠다). 그래서 맵에서 읽는다.
SPEED="${SPEED:-$(python3 -c "import json;print(json.load(open('$ROOT/brand/acting-map.json'))['base']['speed'])" 2>/dev/null || echo 1.11)}"
# 🔴 **자리 맞춤** (2026-08-17 실측으로 생긴 것). TTS 는 같은 문장·같은 속도로 불러도
#    길이가 매번 다르다 — 실측: 1.20배 2.14초 / 1.35배 2.50초로 **더 빠른 쪽이 더 길게** 나왔다.
#    호출 간 변동이 속도 효과보다 크다. 그래서 고정 속도로는 자리를 절대 못 맞춘다.
#    → 굽고 나서 **재보고, 넘치면 그만큼만 더 당긴다.** 자리에 딱 맞으면 자막과 음성이
#      영원히 안 어긋난다(컷 길이는 여전히 글자수 기반 그대로 — ADR-0006 ③ 을 안 건드린다).
FIT="${FIT:-1}"            # 0 이면 자리 맞춤 없이 SPEED 만 적용
# 🔴 1.7 → 1.12 로 내렸다 (2026-08-18 사용자 지적 «첫 문장이 빠르다»).
#    1호 훅은 2초 자리에 2.4초 음성이 와서 **1.2배를 더 당겼다** = 실효 1.5배였다.
#    당김은 «어색함»으로 곧장 들린다. 그래서 당기는 대신 **테이크를 다시 굴린다**(TAKES).
FIT_MAX="${FIT_MAX:-1.12}"
# 🔴 재굴림 — 같은 문장·같은 속도로 불러도 길이가 매번 다르다. 2026-08-18 실측:
#    폭 9.7 이 1.0배에서 2.80초 · 1.25배에서 3.05초로 **더 빠른 쪽이 더 길게** 나왔다.
#    변동이 속도 효과보다 크다 = 길이는 «폭 → 초» 공식으로 못 맞춘다. 대신 그 변동을 쓴다:
#    자리에 들어오는 테이크가 나올 때까지 굴리고, 가장 짧은 것을 남긴다. TTS 는 거의 무료다.
TAKES="${TAKES:-3}"
MODEL="${GEMINI_TTS_MODEL:-gemini-2.5-flash-preview-tts}"
# 🔴 스타일 지시가 보이스 이름보다 결과를 크게 좌우한다(옛 스크립트 실측).
#    🔴 **컷마다 다른 지시를 준다** (2026-08-18) — 전 컷에 이 한 줄을 주던 게
#    «감정을 안 받고 낭독한다»의 원인이었다. 지시는 `brand/acting-map.json` 이 만들고
#    `scripts/acting-direction.py` 가 대본 필드(seg·emotion·reveal·mirror·rank)에서 파생한다.
#    아래 STYLE 은 **--say 한 문장 모드**의 기본값으로만 남는다.
STYLE="${VOICE_STYLE:-일곱 살 여자아이가 혼잣말하듯 작고 자연스럽게. 또박또박 읽는 낭독 말고, 방금 겪은 일을 떠올리며 말하듯. 과장하지 말고 담담하게:}"

# 🔴 **짧은 문장이 무음으로 돌아온다** (2026-08-18 실측 · 병행 세션이 재현해 넘겼다).
#    `finishReason: "OTHER"` · `content` 자체가 없음 · HTTP 200 인데 과금은 된다.
#    「좋아」 0/3 · 「하나씩 볼게요」 실패. 구두점·인용부호·스타일 길이를 바꿔도 같았다.
#    🔴 **말줄임표를 붙이면 살아난다** — 실측 8/9 (「좋아…」 0.76~0.94초로 정상 길이).
#    자막은 그대로 두고 **TTS 입력에만** 붙인다. 화면 글자는 안 바뀐다.
#    F3 골격은 셋째 줄이 항상 짧은 「아이의 말」이라 이 보정이 없으면 매 편 재발한다.
PAD_CHAR="${PAD_CHAR:-…}"
SHORT_W="${SHORT_W:-8.0}"   # 이 폭 미만이면 처음부터 붙여 보낸다

synth() { # synth <문장> <출력 mp3> <속도> <스타일> [보정1/0] [보이스]  → 초를 출력
  local text="$1" out="$2" speed="$3" style="$4" pad="${5:-0}" voice="${6:-$VOICE}"
  # 🔴 «» 를 TTS 입력에서 **벗긴다** (2026-08-18 실측 · 병행 세션):
  #    「혼날까 봐 «안 했어» 할 때」는 3/3 무음, 벗기면 2/3 성공에 발화도 안 끊긴다.
  #    «» 는 **화면 표기**일 뿐이라 자막은 그대로 두고 입력만 바꾼다.
  text="${text//«/}"; text="${text//»/}"
  [ "$pad" = "1" ] && text="${text}${PAD_CHAR}"
  # 🔴 **종결부호가 없으면 마침표를 붙인다** (2026-08-18 실측 · 병행 세션).
  #    「~할 때」처럼 어미로 안 닫힌 줄을 TTS 가 **흐려서 삼킨다**. 거짓말 편 19줄을
  #    「실제 − 회귀 기대」로 훑으니 「~할 때」 다섯 줄이 **전부** 짧았다(−0.19 ~ −0.37초).
  #    같은 문장에 마침표만 붙이면 1.57 → 1.81초로 **삼켜진 0.35초가 돌아온다**(2회씩 확인).
  #    어미를 바꾸는 것(「…할 때요」)은 효과가 없고 무음 실패만 늘었다.
  #    🔴 자막은 그대로 둔다 — «» 벗기기·말줄임표 보정과 **같은 자리**의 입력 보정이다.
  case "$text" in *.|*!|*\?|*…|*"${PAD_CHAR}") ;; *) text="${text}." ;; esac
  local body
  body="$(python3 -c "
import json,sys
print(json.dumps({
 'contents':[{'parts':[{'text': sys.argv[2] + ' ' + sys.argv[1]}]}],
 'generationConfig':{'responseModalities':['AUDIO'],
   'speechConfig':{'voiceConfig':{'prebuiltVoiceConfig':{'voiceName': sys.argv[3]}}}}
}, ensure_ascii=False))" "$text" "$style" "$voice")"
  local resp b64
  resp="$(curl -s -X POST "https://generativelanguage.googleapis.com/v1beta/models/${MODEL}:generateContent?key=${KEY}" \
    -H 'Content-Type: application/json' -d "$body")"
  b64="$(printf '%s' "$resp" | jq -r '[.candidates[]?.content.parts[]?|(.inlineData.data // .inline_data.data)|select(.!=null)]|first // empty')"
  if [ -z "$b64" ]; then
    # 🔴 stderr 로 뺀다 — 호출부가 `D="$(synth …)"` 로 stdout 을 통째로 캡처하기 때문에
    #    stdout 에 찍으면 실패 이유가 변수 안으로 삼켜진다(2026-08-18 병행 세션이 짚었다).
    local why fin
    fin="$(printf '%s' "$resp" | jq -r '.candidates[0].finishReason // "없음"')"
    why="$(printf '%s' "$resp" | jq -r '.error.message // empty' | head -c 160)"
    echo "  ✗ 오디오 없음 (finishReason=$fin) ${why:+· $why}" >&2
    return 1
  fi
  # Gemini 는 raw PCM(24kHz mono s16le)을 준다 → mp3
  printf '%s' "$b64" | base64 --decode > "$out.pcm"
  ffmpeg -y -f s16le -ar 24000 -ac 1 -i "$out.pcm" -filter:a "atempo=${speed}" -q:a 4 "$out" >/dev/null 2>&1
  ffprobe -v error -show_entries format=duration -of csv=p=0 "$out" | tr -d '\n'
}

# ── 한 문장 모드 (보이스·톤 비교용) ─────────────────────────────
if [ "${1:-}" = "--say" ]; then
  TEXT="${2:?문장이 필요합니다}"; OUT="${4:-voice.mp3}"
  D="$(synth "$TEXT" "$OUT" "$SPEED" "$STYLE")" && rm -f "$OUT.pcm" && \
    echo "✅ $OUT · ${D}초 · 보이스=$VOICE · 속도 ${SPEED}배"
  exit 0
fi

DIR="${1:?폴더 경로가 필요합니다}"
ONLY=""; [ "${2:-}" = "--only" ] && ONLY="${3:-}"
# 🔴 --changed: **자막이 바뀐 줄만** 다시 굽는다 (2026-08-18 · 텍스트 수정 루프).
#    `voice/.lines.json` 에 «어떤 문장으로 구웠는지»를 남겨두고 그것과 비교한다.
#    대장이 없으면(옛 편) 전부 다시 굽는다 — 조용히 넘기면 옛 음성이 새 자막을 읽는다.
CHANGED=0; [ "${2:-}" = "--changed" ] && CHANGED=1
LEDGER="$DIR/voice/.lines.json"
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }
mkdir -p "$DIR/voice"

echo "▶ 밀리 목소리 · 보이스=$VOICE · 기준속도=${SPEED}배(톤별 가감) · 재굴림 ${TAKES}회 · 모델=$MODEL"
# (컷번호-줄번호, 자막, 그 줄에 배정된 초) 목록. 초는 **컷 시간 ÷ 줄 수**로
# compose-reel.sh · make-srt.py 와 같은 규칙이다 — 여기서 새로 계산하지 않는다.
# 🔴 연기 지시(톤·속도·스타일)는 `acting-direction.py` 가 대본에서 파생한다 — 여기서 안 짠다.
#    규칙이 안 걸리는 줄이 있으면 **여기서 죽는다.** 조용히 기본 톤으로 읽으면
#    「감정을 안 받는다」가 다시 시작된다(2026-08-18 그게 원인이었다).
python3 scripts/acting-direction.py "$DIR" --check >/dev/null || {
  echo "❌ 연기 지시를 못 찾은 자막이 있다:"; python3 scripts/acting-direction.py "$DIR"; exit 1; }

# 🔴 임시파일은 **세션마다 가른다.** 고정 이름이면 두 세션이 동시에 돌 때 서로의 목록을
#    덮어써서 «다른 편 자막으로 굽는» 사고가 난다 (CLAUDE.md ④ · 2026-08-18 렌더 사고와 같은 형태).
LIST="/tmp/lt-voice-list.$$.txt"
trap 'rm -f "$LIST"' EXIT
python3 - "$SRC" "$DIR" > "$LIST" <<'PY'
import importlib.util, json, os, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
def mod(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m
vd = mod("vd", os.path.join("scripts", "acting-direction.py"))
cs = mod("cs", os.path.join("scripts", "check-storyboard.py"))
vmap = vd.load_map_for(d)  # 🔴 대본의 언어로 고른다 (T11)
# 🔴 글자수 대비 상한 (2026-08-18 · F3 1호 실측으로 생겼다). TTS 가 «좋아» 두 글자에
#    4.95초를 낸 적이 있다 — 나머지는 글자수에 비례하는데 그 둘만 튀었다.
#    이건 «자막이 길다»가 아니라 **TTS 이상치**다. 자리 초과와 다른 병이므로 따로 잡는다.
#    계수는 실측 회귀: 폭 6.7→1.9초 · 9.7→3.0 · 11.4→2.6 · 15.4→3.5. 상한을 넉넉히 잡아
#    정상 테이크는 절대 안 걸리고 배 이상 튄 것만 걸린다.
for c in d.get("cuts", []):
    lines = vd.lines_of(c)
    share = float(c.get("sec", 0) or 0) / max(1, len(lines))
    # 🔴 **자리는 클립 예산을 못 넘는다** (2026-08-19 · ADR-0032 이후).
    #    옛 전제는 「자리가 음성을 따라 늘어난다」였는데 컷이 클립(CLIP_SEC)에 묶이면서
    #    죽었다. share 가 storyboard 의 부풀려진 sec 를 그대로 믿으면, 아래 LONGEST 가
    #    그 부풀린 자리에 맞는 **긴 테이크를 일부러 고른다** — 그래서 컷이 영영 안 줄었다.
    #    상한 = (클립 − 줄 사이 숨) / 줄수. cs.CLIP_SEC 을 읽어 사본을 만들지 않는다.
    if c.get("kind") == "scene":
        budget = (cs.CLIP_SEC - 0.15 * (len(lines) + 1)) / max(1, len(lines))
        share = min(share, round(budget, 2)) if share > 0 else round(budget, 2)
    for i, t in enumerate(lines):
        tone, style, speed, vname = vd.direct(vmap, d, c, i, t)
        maxsec = round(cs.cap_width(t) * 0.22 + 1.2, 2)
        short = 1 if cs.cap_width(t) < float(os.environ.get("SHORT_W", "8.0")) else 0
        print(f"{c['n']}-{i}\t{share:.2f}\t{maxsec}\t{short}\t{speed}\t{vname}\t{tone}\t{style}\t{t}")
PY

# 🔴 자리가 음성을 따라가는 편인가 — 대본에 voSec 이 있으면 그렇다(fit-to-voice.py 가 쓴다)
LONGEST="$(python3 -c "
import json,sys
d=json.load(open(sys.argv[1],encoding='utf-8'))
print(1 if any(c.get('voSec') for c in d.get('cuts',[])) else 0)" "$SRC")"
[ "$LONGEST" = "1" ] && echo "· 자리가 음성을 따라가는 편 — **가장 긴 테이크**를 고릅니다(또박또박한 쪽)"
# 🔴 **대사 컷(`clipVoice`)의 `voice/v-*.mp3` 는 우리 것이 아니다** (2026-10-22 신설 · ADR-0738).
#    대사 컷은 그림 1장 + 우리 TTS 1개로 minimax 클립을 굽고(ADR-0662), 돌아온 클립에서
#    `gen-say-clips.split_lines()` 가 **클립의 소리를 떠서** `voice/v-{컷}-{줄}.mp3` 에 넣는다.
#    `voSec`·`.contig.json` 이 전부 그 조각 길이고, 화면에 나가는 소리가 그 파일이다.
#    그런데 이 스크립트엔 `clipVoice` 가 **한 글자도 없어서** 그 자리에 TTS 를 덮었다 —
#    2026-10-21·10-22 두 번, `recompose-reel.sh --keep`(voice 포함) 길에서 `v-1-0.mp3` 가
#    2.276초(클립) → 1.267초(TTS)로 바뀌고 `voSec` 은 2.276 그대로 남았다.
#    **원장과 산출물이 갈린다** — 터지는 건 `plan-clips.py` 를 따로 돌릴 때뿐이고,
#    그대로 두면 입과 소리가 어긋난 영상이 나간다. 두 번 다 사람이 손으로 되돌렸다.
#    👉 대사 컷의 TTS 는 **참조 자리(`voice/_tts/`)에만** 굽는다. 거기가 `gen-say-clips`
#       가 다시 구울 때 참조 소리를 꺼내는 곳이라(`_tts_line`), 대사를 고치고 클립을 다시
#       굽는 길은 **그대로 산다** — 끊는 것은 「클립이 들고 있는 소리를 덮는」 한 자리뿐이다.
#       (대사를 고쳤는데 클립을 안 다시 구우면 `check-voice-align` ②-3 이 막는다.)
SAYCUTS=" $(python3 -c "
import json,sys
d=json.load(open(sys.argv[1],encoding='utf-8'))
print(' '.join(str(c['n']) for c in d.get('cuts',[]) if c.get('clipVoice')))" "$SRC") "
OVER=0; SKIP=0; ODD=0; FAILED=""

# 🔴 대장은 **줄마다 즉시** 쓴다 — 끝에서 한 번에 쓰면 중간에 한 줄이 실패해 exit 할 때
#    앞서 구운 것들의 기록이 통째로 날아간다. 그러면 **파일은 새것인데 대장은 옛것**이 되고,
#    다음 --changed 가 멀쩡한 음성을 다시 굽거나(비용) 게이트가 거짓 불일치를 낸다.
#    2026-08-19 에 실제로 났다: 열 줄 중 하나가 실패해 아홉 줄의 기록을 잃었다.
ledger_put() {
  LEDGER="$LEDGER" LID="$1" LSIG="$2" python3 -c '
import json, os
p = os.environ["LEDGER"]
try: d = json.load(open(p, encoding="utf-8"))
except Exception: d = {}
d[os.environ["LID"]] = os.environ["LSIG"]
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)'
}
while IFS=$'\t' read -r id share maxsec short speed vname tone style text; do
  [ -n "$ONLY" ] && [ "$id" != "$ONLY" ] && continue
  OUT="$DIR/voice/v-$id.mp3"
  # 🔴 대사 컷은 참조 자리로 — 클립이 들고 있는 소리를 덮지 않는다 (위 SAYCUTS 주석)
  case "$SAYCUTS" in *" ${id%%-*} "*)
    mkdir -p "$DIR/voice/_tts"
    OUT="$DIR/voice/_tts/v-$id.mp3"
    printf '  · %-6s 대사 컷 — 소리는 클립 것이다(ADR-0662). TTS 는 참조 자리 voice/_tts/ 에만 굽는다\n' "$id"
    ;;
  esac
  # 🔴 대장에 «톤·속도·문장»을 함께 적는다 — 문장이 그대로여도 **연기 지시가 바뀌면 다시 굽는다.**
  #    문장만 비교하면 voice-map 을 고쳐도 옛 낭독이 그대로 남는다.
  # 🔴 **지시문 «전문»을 서명에 넣는다** (2026-08-19). 옛 서명은 `tone` 이름만 봤는데,
  #    톤 이름이 그대로여도 **페르소나·style 문장을 고치면 낭독이 달라진다.** 그날 페르소나를
  #    고쳤는데 --changed 가 「안 바뀜」으로 전부 건너뛰어, 옛 지시로 구운 음성이 그대로 남을 뻔했다.
  #    주석에는 「연기 지시가 바뀌면 다시 굽는다」고 **적혀 있었다** — 서명이 안 보고 있었을 뿐이다.
  STYLEH="$(printf '%s' "$style" | cksum | cut -d' ' -f1)"
  SIG="$tone|$vname|$speed|$short|$STYLEH|$text"   # 🔴 이름을 KEY 로 쓰면 위의 API 키($KEY)를 덮는다 (LESSONS: UID 함정과 같은 병)
  # 🔴 자막(text)은 **언제나 마지막 칸**이다 — ship-check ②-2 가 마지막 칸으로 자막을 읽는다.
  if [ "$CHANGED" = "1" ] && [ -f "$OUT" ] && [ -f "$LEDGER" ] && \
     LEDGER="$LEDGER" ID="$id" TEXT="$SIG" python3 -c '
import json, os, sys
try: d = json.load(open(os.environ["LEDGER"], encoding="utf-8"))
except Exception: sys.exit(1)
sys.exit(0 if d.get(os.environ["ID"]) == os.environ["TEXT"] else 1)'; then
    printf '  · %-6s 그대로 (%s · 자막·톤 안 바뀜)\n' "$id" "$tone"; SKIP=$((SKIP+1))
    ledger_put "$id" "$SIG"; continue
  fi

  # 🔴 재굴림 — 자리에 들어오는 테이크가 나올 때까지 굴리고 **가장 짧은 것**을 남긴다.
  #    당기는 것(atempo)은 마지막 수단이다: 당김은 그대로 «빠르다»로 들린다.
  # 🔴 임시 파일도 **.mp3 로 끝나야 한다** — ffmpeg 는 확장자로 포맷을 고른다.
  #    `v-0-0.mp3.try` 로 주면 "No such file or directory" 로 죽는다 (2026-08-18 실측).
  TRY="$DIR/voice/.try-$id.mp3"
  BESTD=""; TRIES=0; PAD="$short"   # 짧은 줄은 처음부터 말줄임표를 붙여 보낸다
  for k in $(seq 1 "$TAKES"); do
    TRIES=$k
    # 🔴 한 테이크가 실패해도 죽지 않는다 — Gemini 는 «An internal error has occurred»를
    #    간헐적으로 낸다(2026-08-18 실측). 어차피 굴리는 중이니 다음 테이크로 넘어간다.
    if ! D="$(synth "$text" "$TRY" "$speed" "$style" "$PAD" "$vname")"; then
      # 🔴 **긴 줄에는 보정을 켜지 않는다** (2026-08-18 병행 세션 실측으로 되돌린 규칙).
      #    처음엔 「무음이 나면 그다음 테이크부터 보정을 켠다」로 짰는데, 폭 11.8·12.5 짜리에
      #    말줄임표가 붙어 3.09초 → 3.85 → 6.63초로 **더 나빠졌다.** TTS 가 말줄임표에서
      #    긴 침묵을 만든다(ADR-0018 의 「뜸을 들여 → 앞머리 침묵」과 같은 병).
      #    보정은 **폭 8.0 미만에서만** 쓰고, 그 위에서 무음이 나면 그냥 다시 굴린다.
      printf '  · %-6s 테이크 %s 실패 — 다시 굴린다\n' "$id" "$k"
      rm -f "$TRY" "$TRY.pcm"; continue
    fi
    # 🔴 **자리가 음성을 따라가는 편에서는 «가장 긴 테이크»를 고른다** (2026-08-18).
    #    짧은 것을 고르던 규칙은 «자막 자리가 고정»이던 시절의 것이다 — fit-to-voice 로
    #    자리가 음성을 따라가게 된 뒤로 짧을 이유가 없어졌다(병행 세션 지적 · 「규칙이 전제보다
    #    오래 산다」의 세 번째 사례). 같은 문장 4회 실측: 1.84 ~ 2.84초로 **1초가 벌어진다.**
    #    🔴 잘림은 아니다 — 네 테이크 전부 끝 무음이 0.06~0.26초 남아 정상 종료였다.
    #    짧은 것은 «빨리 흘려 읽은 것»이고, 긴 것이 또박또박 읽은 것이다. 상한(maxsec)이
    #    위를 막고 있으니 아래쪽 선택만 뒤집으면 «상한 안에서 가장 또박또박한 테이크»가 된다.
    # 🔴 **폭주 테이크가 첫 자리를 잡으면 아무도 못 밀어냈다** (2026-08-19 실측으로 고침).
    #    옛 조건은 `[ -z "$BESTD" ]` 로 **첫 테이크를 길이도 안 보고 받았다.** 그다음
    #    「가장 긴 것을 고른다」(LONGEST)가 걸려서, 폭주본(140초)이 1번으로 나오면
    #    2·3번이 정상(2초)이어도 `a > b` 가 거짓이라 교체가 안 됐다.
    #    실측: 폭 7.3 「마음이 급해졌어」가 **140.11초 · 기대의 87배**로 나갔고,
    #    fit-to-voice 가 컷을 142.65초로 써서 계약이 그제야 잡았다.
    #    ADR-0018 §3 이 제안 ①(「글자수 대비 상한을 넘는 테이크는 재굴림에서 버린다」)로
    #    적어뒀는데 구현이 안 돼 있었다 — `maxsec` 은 이미 계산되고 있었고 **첫 테이크에만
    #    안 걸렸다.**
    OK=$(awk -v a="$D" -v m="$maxsec" 'BEGIN{print (a<=m)?1:0}')
    BOK=$(awk -v b="${BESTD:-999999}" -v m="$maxsec" 'BEGIN{print (b<=m)?1:0}')
    # 🔴 **하드 천장** (2026-08-19 · 508초 사고로 추가). 「첫 테이크는 일단 받는다」만으로는
    #    3번 다 폭주할 때 그게 그대로 남는다 — 폭 7.3 자막이 **508.65초(316배)** 로 나갔고
    #    fit-to-voice 가 컷을 그 길이로 써서 계약이 535초로 터졌다. 없는 것보다 나쁘다.
    #    상한의 3배를 넘으면 «오디오가 아니다» 로 보고 버린다. 전부 버려지면 그 줄은
    #    파일이 없는 채로 남고, ship-check 가 «음성 없음»으로 잡는다 — 조용히 나가지 않는다.
    HARD=$(awk -v m="$maxsec" 'BEGIN{print m*3}')
    if awk -v a="$D" -v h="$HARD" 'BEGIN{exit !(a > h)}'; then
      printf '  · %-6s 테이크 %s 폭주(%.1f초 > 하드천장 %.1f초) — 버린다\n' "$id" "$k" "$D" "$HARD"
      rm -f "$TRY" "$TRY.pcm"; continue
    fi
    TAKE=0
    if [ -z "$BESTD" ]; then TAKE=1                       # 첫 테이크는 일단 받는다(없는 것보다 낫다)
    elif [ "$OK" = "1" ] && [ "$BOK" = "0" ]; then TAKE=1  # 🔴 폭주본 → 정상본으로 교체
    elif [ "$OK" = "1" ] && [ "$BOK" = "1" ]; then         # 둘 다 정상이면 기존 선택 규칙
      if [ "$LONGEST" = "1" ]; then
        # 🔴 «가장 긴»의 전제는 «자리가 따라간다»였다 — 컷이 클립에 묶인 뒤로는
        #    **자리(share) 안에서** 가장 긴 것이다. 자리 밖 테이크는 자리 안 테이크가
        #    하나도 없을 때만 남기고, 그때는 짧은 쪽을 고른다(초과를 최소로).
        AIN=$(awk -v a="$D" -v s="$share" 'BEGIN{print (s<=0||a<=s+0.05)?1:0}')
        BIN=$(awk -v b="$BESTD" -v s="$share" 'BEGIN{print (s<=0||b<=s+0.05)?1:0}')
        if   [ "$AIN" = "1" ] && [ "$BIN" = "0" ]; then TAKE=1
        elif [ "$AIN" = "1" ] && [ "$BIN" = "1" ]; then
          awk -v a="$D" -v b="$BESTD" 'BEGIN{exit !(a > b)}' && TAKE=1
        elif [ "$AIN" = "0" ] && [ "$BIN" = "0" ]; then
          awk -v a="$D" -v b="$BESTD" 'BEGIN{exit !(a < b)}' && TAKE=1
        fi
      else
        awk -v a="$D" -v b="$BESTD" 'BEGIN{exit !(a < b)}' && TAKE=1
      fi
    # 🔴 **셋 다 상한을 넘으면 «가장 짧은 것»을 남긴다** (2026-08-19 실측으로 추가).
    #    옛 코드는 이 경우를 아예 안 다뤄서 **첫 테이크를 길이도 안 보고 안고 갔다.**
    #    LONGEST 모드가 「또박또박한 쪽 = 긴 쪽」을 고르는데, 전부 이상치일 때는 그 논리가
    #    뒤집힌다 — 이상치들 사이에서 긴 쪽은 «또박또박»이 아니라 «더 튄 것»이다.
    #    실측: 폭 20.5 「왜 싫은지는 묻지도 않았더라」가 상한 4.07초인데 **8.35초**로 남았다.
    #    같은 줄을 앞서 구웠을 때는 3.95초였다 — 규칙이 더 나쁜 테이크를 고른 것이다.
    elif [ "$OK" = "0" ] && [ "$BOK" = "0" ]; then
      awk -v a="$D" -v b="$BESTD" 'BEGIN{exit !(a < b)}' && TAKE=1
    fi
    if [ "$TAKE" = "1" ]; then
      mv -f "$TRY" "$OUT"; mv -f "$TRY.pcm" "$OUT.pcm"; BESTD="$D"
    else
      rm -f "$TRY" "$TRY.pcm"
    fi
    # 자리에 들어오고 **이상치도 아닐 때** 멈춘다 (둘 중 하나만 만족하면 더 굴린다)
    if [ "$LONGEST" = "1" ]; then :   # 자리가 따라오므로 «자리에 맞음»으로 일찍 멈추지 않는다
  else awk -v d="$BESTD" -v s="$share" -v m="$maxsec" 'BEGIN{exit !(d <= s + 0.05 && d <= m)}' && break; fi
  done

  # 🔴 한 줄이 실패해도 **나머지는 굽는다.** 여기서 exit 하면 앞서 구운 줄들이 대장에 안 남고
  #    (2026-08-19 에 아홉 줄을 잃었다), 뒤의 줄은 아예 안 구워져 왕복이 한 번 더 는다.
  #    못 구운 줄은 대장에 안 적히므로 ship-check ②-2 가 **반드시 막는다** — 조용히 넘어갈 길이 없다.
  if [ -z "$BESTD" ]; then
    echo "  ✗ $id: 테이크 ${TAKES}번이 전부 실패했다 — 이 줄만 다시: --only $id"
    FAILED="$FAILED $id"; continue
  fi

  # 자리 맞춤 — 남은 초과분만 **상한(1.12배) 안에서** 당긴다. 넘치면 그대로 두고 경고한다.
  FLAG=""
  if [ "$FIT" = "1" ] && awk -v d="$BESTD" -v s="$share" 'BEGIN{exit !(s>0 && d>s)}'; then
    EXTRA="$(awk -v d="$BESTD" -v s="$share" -v m="$FIT_MAX" 'BEGIN{r=d/s; print (r>m? m : r)}')"
    ffmpeg -y -f s16le -ar 24000 -ac 1 -i "$OUT.pcm" \
      -filter:a "atempo=${speed},atempo=${EXTRA}" -q:a 4 "$OUT" >/dev/null 2>&1
    BESTD="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT" | tr -d '\n')"
  fi
  rm -f "$OUT.pcm"

  # 🔴 상한의 **2배**를 넘으면 실패다 (2026-08-19 · 발행 세션 신고로 승격).
  #    「근데 내 눈엔 보여」(7자)가 5.98초로 나갔는데 경고라 그냥 통과했다 — 그 줄이
  #    영상에서 6초의 죽은 공기가 된다. 배속으로는 못 잡는다(톤 속도는 정상이었다).
  #    테이크를 더 굴리면 잡힌다(실측 6번째에 3.57초). 그래서 통과 대신 재시도를 시킨다.
  #    🔴 **대장 기록보다 먼저** 본다 — 대장에 «구웠음»으로 남으면 --changed 재시도가
  #    조용히 건너뛰어 재시도 경로가 닫힌다.
  if awk -v a="$BESTD" -v m="$maxsec" 'BEGIN{exit !(a > m * 2)}'; then
    printf '  ✗ %-6s TTS 이상치(%.2f초 > 상한 %s초의 2배) — 이 줄만 다시: --only %s\n' \
      "$id" "$BESTD" "$maxsec" "$id"
    FAILED="$FAILED $id"; ODD=$((ODD+1)); continue
  fi
  ledger_put "$id" "$SIG"

  # 🔴 컷 길이를 **바꾸지 않는다.** 넘치면 알리기만 한다 — ADR-0006 ③ 이 기각한 게
  #    「음성이 컷 길이를 끌고 가는 구조」다. 고칠 곳은 자막(줄이기) 아니면 컷(늘리기)이다.
  if awk -v a="$BESTD" -v m="$maxsec" 'BEGIN{exit !(a > m)}'; then
    # 🔴 글자수 대비 이상치 — 자막 길이 문제가 아니다. TTS 가 튄 것이니 다시 돌리면 잡힌다.
    FLAG="  🔴 TTS 이상치: 글자수 대비 상한 ${maxsec}초를 넘는다(${TAKES}번 다 튀었다) — 이 줄만 다시: --only $id"
    ODD=$((ODD+1))
  elif awk -v a="$BESTD" -v b="$share" 'BEGIN{exit !(a > b + 0.15)}'; then
    FLAG="  ⚠️ ${TAKES}번 굴리고 ${FIT_MAX}배까지 당겨도 넘친다 — **자막을 줄이거나 컷을 늘려라**"
    OVER=$((OVER+1))
  fi
  printf '  ✓ %-6s %-12s %-6s %4.2f배 %5.2f초/%s초 (테이크 %s%s)  %s%s\n' \
    "$id" "$tone" "$vname" "$speed" "$BESTD" "$share" "$TRIES" \
    "$([ "$PAD" = "1" ] && echo " · 짧은문장보정")" "$text" "$FLAG"
done < "$LIST"

if [ -n "$FAILED" ]; then
  echo "❌ 못 구운 줄:$FAILED — 대장에 안 적혔으니 게이트가 막는다. 잠시 뒤 --only 로 다시 굽는다"
  exit 1
fi
echo "✅ $DIR/voice/"
[ "$SKIP" -gt 0 ] && echo "   · $SKIP 줄은 자막이 안 바뀌어 건너뛰었습니다 (그만큼 TTS 비용 0)"
[ "$OVER" -gt 0 ] && echo "   ⚠️ $OVER 줄이 제 자리보다 깁니다 — 합성하면 다음 자막 위로 넘칩니다"
[ "$ODD" -gt 0 ] && echo "   🔴 $ODD 줄은 **TTS 이상치**입니다 (글자수 대비). 자막을 고치기 전에 그 줄만 다시 굽습니다"
echo "   👤 들어보고 결정: 어색하면 ADR-0006 §1 을 그대로 두고 voice/ 를 지우면 됩니다"
