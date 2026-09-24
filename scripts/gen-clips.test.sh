#!/usr/bin/env bash
# gen-clips.sh 동작 검증 (실행 기반) — 2026-08-28 · Task 5 (ADR-0132).
#
# 무엇을 잡나:
#   ① 계획이 없거나 낡았거나 실측(measured)이 아니면 굽지 않는다 (크레딧 0)
#   ② 계획이 신선하면 «그림 없음» 까지는 간다 — 계획 검사가 원인으로 잘못 잡히면 안 된다
#   ③ 컷마다 계획의 dur 를 그대로 `--duration` 에 넘긴다 (하드코딩 5 가 아니다)
#   ④ 구운 실물 길이가 계획과 0.2초 넘게 갈리면 그 자리에서 실패한다
#
# 🔴 크레딧 0원으로 돈다 — 잔액이 0.23이라 실burn은 실패할 뿐더러 시도하지도 않는다.
#    진짜 Higgsfield 를 부르는 자리는 스크립트 안에 `account status` 하나뿐이고
#    (읽기 전용·무료), `generate cost`·`generate create` 는 전부 **스텁 CLI**로
#    갈아 끼운다(`HIGGSFIELD_BIN` 이 이미 그 자리를 지원한다). 클립 다운로드도
#    **로컬 HTTP 서버**(ffmpeg 로 미리 구운 더미 mp4)를 쓴다 — 외부 네트워크·
#    크레딧이 전혀 안 나간다. 포트는 0(OS 가 배정)으로 고정 이름을 피한다.
set -uo pipefail
cd "$(dirname "$0")/.."
ROOT="$(pwd)"

# 🔴 **그림 승인 게이트를 «우회하지 않고» 탄다** (2026-09-20 신설).
#    `gen-clips.sh` 는 크레딧을 걸기 직전에 `approve-scenes.sh --check` 를 부른다
#    (사장님 지시 「클립 굽기 전에 이미지 보여주고 허락 받고 진행 · **앞으로 항상**」).
#    시험에 우회 스위치를 만들면 **그 스위치가 규칙을 무력화한다** — 그래서 픽스처에도
#    사람이 본 것처럼 기록을 남기고 진짜 문을 지난다.
#    🔴 기록은 **부르기 직전에** 새로 쓴다 — 승인은 «그때 그 그림»의 해시에 묶이는데
#    픽스처는 중간에 그림이 늘어난다(mkdir 때 써 두면 해시가 낡아 깨진다).
#    🔴 파이프는 `set -u`·`pipefail` 아래서 **빈 폴더를 정상 입력으로** 받아야 한다 —
#    첫 판이 여기서 죽어 시험 출력이 통째로 빈칸이 됐다(무엇이 막았는지도 안 보였다).
_approve() {
  # 🔴 **해시 계산을 베끼지 않는다** — 진짜 승인 스크립트를 부른다 (2026-09-21).
  #    첫 판은 `sha256sum` 파이프라인을 여기에 복사해 뒀는데, 그러면 본체의 셈법이
  #    바뀌는 날 **시험만 옛 셈법으로 남아** 초록인 채 규격을 안 지키게 된다
  #    (CLAUDE.md §9 「남의 시험이 내 규칙의 증거가 된다」와 같은 자리다).
  mkdir -p "$1/scenes"
  "$ROOT/scripts/approve-scenes.sh" "$1" >/dev/null 2>&1
}
# 🔴 몸통은 **절대경로**로 부른다 — `./scripts/gen-clips.sh` 로 쓰면 이 파일의 호출을
#    일괄 치환할 때 **자기 몸통까지 바뀌어 무한 재귀**가 된다(첫 판이 그랬고, 셸이
#    세그폴트로 죽어 rc=139 · 출력 0바이트가 나왔다 — 실패 문구조차 안 보였다).
_gc() { _approve "$1"; "$ROOT/scripts/gen-clips.sh" "$@"; }

FAIL=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-genclips-test-$$-XXXXXX")"
HPID=""
cleanup() { [ -n "$HPID" ] && kill "$HPID" 2>/dev/null; rm -rf "$TMP"; }
trap cleanup EXIT

t()  { if printf '%s' "$2" | grep -qE -- "$3"; then echo "  ✓ $1"
       else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }
tn() { if printf '%s' "$2" | grep -qE -- "$3"; then echo "  ✗ $1 — 있으면 안 되는 게 있다: $3"; FAIL=1
       else echo "  ✓ $1"; fi; }

SRC="$(cat scripts/gen-clips.sh)"

echo "── 셸 문법"
OUT="$(bash -n scripts/gen-clips.sh 2>&1 && echo OK)"
t "bash -n 통과" "$OUT" 'OK'

echo "── 소스 계약"
t  "clips/.clip-plan.json 를 쓴다 (이름이 .plan.json 이 아니다 — render-motion-card.sh 의 motion/.plan.json 과 겹치지 않게)" \
   "$SRC" 'clips/\.clip-plan\.json'
tn "옛 이름 clips/\.plan\.json 흔적이 없다"      "$SRC" 'clips/\.plan\.json[^-]'
t  "plan-clips.py --check 로 계획을 요구한다"    "$SRC" 'plan-clips\.py" "\$DIR" --check'
tn "--duration 5 가 코드로 쓰이지 않는다 (주석의 옛 이력 언급은 예외)" \
   "$SRC" '\-\-duration 5 \-\-mode'
t  "--duration \"\$SEC\" 로 계획의 초를 넘긴다"  "$SRC" '\-\-duration "\$SEC"'
t  "길이 대조 허용치가 0.2초다"                  "$SRC" '> 0\.2'

# ══ 픽스처 준비 — 실측(measured) 계획을 만든다 ══
# 🔴 «fit-to-voice 없이도 voSec 만으로 된다」는 전제가 이제 틀렸다 (2026-08-29 · 최종
#    리뷰 · Critical 1). voSec 만 있고 음성이 하나도 없으면 plan-clips.py 가 이제
#    `MissingVoiceError` 로 하드 실패한다 — «측정」이라 부르려면 진짜 mp3 가 있어야
#    한다. 그래서 여기 voSec 값(GAP=0.12 를 뺀 길이)에 맞춘 무음 더미 mp3 를
#    깔아 **진짜로 측정**되게 한다(값 자체는 그대로 — 사다리 계산 기대값이 안 바뀐다).
# 🔴 더미의 길이는 «적지» 않고 **잰다** (2026-09-07 실측). 옛 판은 `-t 2.28` 이 ffprobe 에서
#    2.40 으로 읽힌다고 믿었는데 그건 맥의 한 ffmpeg 판에서만 참이었다 — ffmpeg 6.1 은 2.57,
#    최신 정적판은 2.47 로 읽고(mp3 인코더 패딩이 판마다 다르다), 대조 허용치는 0.05 라
#    이 시험이 다른 환경에서 전부 빨갰다(원격 세션 · 새 맥). 그래서 목표 길이(voSec − GAP,
#    ffprobe 가 읽을 값)에 실측이 0.02 안에 들 때까지 -t 를 찾는다. 44.1kHz 로 굽는 이유: 8kHz 는 프레임이 0.072초라
#    어떤 -t 로도 목표에 0.02 안에 못 든다(실측 2.376 · 2.448 · 2.520 …).
mkvoice() {  # mkvoice <목표초=voSec−GAP> <파일> — 실측(ffprobe)이 목표 ±0.02 인 무음 mp3 를 만든다
  local want="$1" out="$2" t m lo hi
  lo="$(python3 -c "print('%.2f' % ($want - 0.20))")"; hi="$(python3 -c "print('%.2f' % ($want + 0.05))")"
  for t in $(seq -f '%.2f' "$lo" 0.01 "$hi"); do
    ffmpeg -v error -y -f lavfi -i anullsrc=r=44100:cl=mono -t "$t" -q:a 9 "$out"
    m="$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$out")"
    if python3 -c "import sys; sys.exit(0 if abs(float('${m:-0}') - $want) <= 0.02 else 1)"; then return 0; fi
  done
  echo "  ✗ 더미 음성 보정 실패 — $out 목표 ${want}s 에 못 맞췄다 (마지막 실측 ${m:-?})"; FAIL=1; return 1
}
D1="$TMP/ep1"   # 1컷 · 필요 2.4초 → 사다리로 3초
mkdir -p "$D1/clips" "$D1/scenes" "$D1/voice"
cat > "$D1/storyboard.json" <<'JSON'
{ "meta": { "voiced": true, "speaker": "child" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 2.4, "voSec": [2.4], "vo": ["짧은 줄"] } ] }
JSON
mkvoice 2.28 "$D1/voice/v-0-0.mp3"

D2="$TMP/ep2"   # 2컷 · 서로 다른 초 (3 · 6) — 컷마다 다른 값이 넘어가는지 보려고
mkdir -p "$D2/clips" "$D2/scenes" "$D2/voice"
cat > "$D2/storyboard.json" <<'JSON'
{ "meta": { "voiced": true, "speaker": "child" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 2.4, "voSec": [2.4], "vo": ["짧은 줄"] },
            { "n": 1, "kind": "scene", "sec": 5.6, "voSec": [3.0, 2.6], "vo": ["한 줄", "두 줄"] } ] }
JSON
mkvoice 2.28 "$D2/voice/v-0-0.mp3"
mkvoice 2.88 "$D2/voice/v-1-0.mp3"
mkvoice 2.48 "$D2/voice/v-1-1.mp3"

echo
echo "── 픽스처: plan-clips.py 기대값 (브리프 Step 4 재확인)"
DUR=$(cd "$D2" && python3 "$ROOT/scripts/plan-clips.py" . --json | python3 -c \
  "import json,sys; print([(c['n'],c['dur']) for c in json.load(sys.stdin)['cuts']])")
t "컷별 dur 가 기대대로 [(0, 3), (1, 6)]" "$DUR" '^\[\(0, 3\), \(1, 6\)\]$'
python3 scripts/plan-clips.py "$D1" --json >/dev/null   # ep1 의 clips/.clip-plan.json 도 만들어 둔다

# 스텁 higgsfield — 진짜 CLI 대신 넣는다. HIGGSFIELD_BIN 이 gen-clips.sh 에 이미 있는 자리다.
mkdir -p "$TMP/bin"
cat > "$TMP/bin/higgsfield" <<'STUBEOF'
#!/usr/bin/env bash
case "$1 $2" in
  "account status") echo "stub@example.com — plus plan, 0.23 credits"; exit 0 ;;
  "generate cost")
    echo "$*" >> "${LT_STUB_LOG:-/dev/null}"
    echo "견적: 0.00cr (stub)"; exit 0 ;;
  "generate create")
    echo "$*" >> "${LT_STUB_LOG:-/dev/null}"
    printf '{"url": "%s"}\n' "${LT_STUB_URL:?LT_STUB_URL not set}"
    exit 0 ;;
  *) echo "stub: 모르는 인자: $*" >&2; exit 1 ;;
esac
STUBEOF
chmod +x "$TMP/bin/higgsfield"
export HIGGSFIELD_BIN="$TMP/bin/higgsfield"

echo
echo "── ① 계획이 없으면 굽지 않는다 (크레딧 0)"
D0="$TMP/ep0-no-plan"; mkdir -p "$D0/clips" "$D0/scenes"
cat > "$D0/storyboard.json" <<'JSON'
{ "meta": { "voiced": true, "speaker": "child" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 2.4, "voSec": [2.4], "vo": ["짧은 줄"] } ] }
JSON
OUT="$(_gc "$D0" --cost 2>&1)"; RC=$?
t "계획 없으면 거부 문구"     "$OUT" '계획이 없거나 낡았거나 실측이 아닙니다'
t "종료 코드 1"              "$RC"  '^1$'
tn "계획 없는데 견적(generate cost)까지 가지 않는다" "$OUT" '견적: 0\.00cr \(stub\)'

echo
echo "── ② 계획이 신선하면 «그림 없음»까지 간다 (계획 검사가 원인이 아니어야 한다)"
OUT="$(_gc "$D1" --cost 2>&1)"; RC=$?
t "계획 신선 문구가 먼저 뜬다"   "$OUT" '계획이 신선합니다'
# 🔴 **시작 그림은 없어도 굽는다** (2026-09-02 사용자 확정 「시작 그림 없이 굽는다」).
#    옛 판은 여기서 하드 실패였다. 그 길을 연 이유: 시작 그림이 «끝과 다른 방·다른 옷»으로
#    두 번 연속 실패하는 컷이 나오는데, 그때 선택지가 «또 굽기 / 컷 삭제 / 수용» 셋뿐이었다.
#    넷째가 있었다 — **끝 그림 하나로 굽기**(그림값 0원). 잃는 건 «방향» 통제이고
#    그건 조용히 넘어가지 않고 매번 찍는다.
#    👉 그래서 이 픽스처(그림이 하나도 없다)는 이제 **끝 그림**에서 죽는다.
t "시작이 아니라 «끝» 그림에서 죽는다" "$OUT" '끝 그림 없음'
tn "시작 그림 없음으로는 안 죽는다"    "$OUT" '❌ 시작 그림 없음:'

echo
echo "── ②-2 끝 그림만 있으면 굽는다 — 잃는 것을 찍으면서 (2026-09-02 사용자 확정)"
mkdir -p "$D1/scenes"
# 끝 그림만 놓는다(시작 없음). 1×1 PNG 로 충분하다 — 여기서 보는 건 «분기»지 그림이 아니다.
printf '\x89PNG\r\n\x1a\n' > "$D1/scenes/cut0.png"
python3 -c "
import base64, sys
open(sys.argv[1], 'wb').write(base64.b64decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=='))
" "$D1/scenes/cut0.png"
LT_STUB_LOG="$TMP/stub-oneimg.log"; : > "$LT_STUB_LOG"; export LT_STUB_LOG
OUT2="$(_gc "$D1" --cost 2>&1)"
ARGS2="$(cat "$LT_STUB_LOG")"; unset LT_STUB_LOG
t "시작 그림이 없어도 안 죽는다"   "$OUT2" '시작 그림 없음 — 끝 그림 하나를'
t "무엇을 잃는지 같이 말한다"      "$OUT2" '동작 «방향» 통제'
# 🔴 **여기가 진짜 회귀다** (2026-09-03 · ADR-0232). 위 두 줄은 «안 죽는다»만 봤고,
#    그래서 「그림 하나를 `--end-image` 로 준다」는 **틀린 호출이 시험을 통과했다.**
#    Kling 은 `--start-image` 없이 오면 사유 없이 `failed` 로 끝난다(컷0·컷1 재현).
#    안 죽는 것과 굽히는 것은 다르다 — 호출 모양을 직접 못박는다.
t "그림이 하나면 그것을 --start-image 로 준다" "$ARGS2" '\-\-start-image'
tn "그림이 하나면 --end-image 를 안 준다"      "$ARGS2" '\-\-end-image'
tn "옛 하드 실패 문구는 안 뜬다"   "$OUT2" '❌ 시작 그림 없음:'
tn "«계획이 없거나 낡았거나» 문구가 안 뜬다 (그림 문제지 계획 문제가 아니다)" \
   "$OUT" '계획이 없거나 낡았거나'
t "종료 코드 1"                  "$RC"  '^1$'

echo
echo "── ③ 계획이 낡으면(대본 자리 변경) 거부한다"
python3 - "$D1" <<'PY'
import json
p = __import__("sys").argv[1] + "/storyboard.json"
d = json.load(open(p, encoding="utf-8"))
d["cuts"][0]["sec"] = 9.0
d["cuts"][0]["voSec"] = [9.0]
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
OUT="$(_gc "$D1" --cost 2>&1)"; RC=$?
t "plan-clips.py 의 낡음 사유가 보인다"   "$OUT" '계획이 낡았습니다'
t "gen-clips.sh 자체 거부 문구도 뜬다"    "$OUT" '계획이 없거나 낡았거나 실측이 아닙니다'
t "종료 코드 1"                          "$RC"  '^1$'

echo
echo "── ④ predicted 계획(실측 아님)은 계획 파일이 신선해도 거부한다"
D3="$TMP/ep3-predicted"; mkdir -p "$D3/clips" "$D3/scenes"
cat > "$D3/storyboard.json" <<'JSON'
{ "meta": { "voiced": true, "speaker": "child" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 2.4, "vo": ["짧은 줄"] } ] }
JSON
python3 scripts/plan-clips.py "$D3" --predict --json > "$D3/clips/.clip-plan.json"
FROM=$(python3 -c "import json; print(json.load(open('$D3/clips/.clip-plan.json'))['from'])")
t "저장한 계획의 from 이 predicted 다" "$FROM" '^predicted$'
OUT="$(_gc "$D3" --cost 2>&1)"; RC=$?
t "predicted 라는 사유가 보인다"          "$OUT" 'predicted'
t "gen-clips.sh 자체 거부 문구가 뜬다"     "$OUT" '계획이 없거나 낡았거나 실측이 아닙니다'
t "억지로 넘기지 말라는 안내가 있다"       "$OUT" '억지로 통과시키지'
t "종료 코드 1"                           "$RC"  '^1$'

echo
echo "── ⑤ 컷마다 계획의 초가 --duration 으로 그대로 넘어간다 (하드코딩 5 아님)"
touch "$D2/scenes/cut0-a.png" "$D2/scenes/cut0.png" "$D2/scenes/cut1-a.png" "$D2/scenes/cut1.png"
LOG="$TMP/calls.log"
OUT="$(LT_STUB_LOG="$LOG" _gc "$D2" --cost 2>&1)"; RC=$?
t "종료 코드 0"  "$RC" '^0$'
CALLS=$(grep -oE -- '--duration [0-9]+' "$LOG" | paste -sd, -)
t "컷0=3초 · 컷1=6초 순서로 견적을 물었다" "$CALLS" '^--duration 3,--duration 6$'

echo
echo "── ⑥ 실물 길이가 계획과 맞으면 통과 · 갈리면 그 자리에서 실패한다 (진짜로 굽는 경로)"
# 🔴 D1 을 재사용하지 않는다 — ③에서 이미 대본을 고쳐 낡게 만들어 뒀다. 새 폴더로 깨끗하게.
D4="$TMP/ep4-realclip"; mkdir -p "$D4/clips" "$D4/scenes" "$D4/voice"
cat > "$D4/storyboard.json" <<'JSON'
{ "meta": { "voiced": true, "speaker": "child" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 2.4, "voSec": [2.4], "vo": ["짧은 줄"] } ] }
JSON
mkvoice 2.28 "$D4/voice/v-0-0.mp3"   # 🔴 8kHz -t 2.28 그대로 두면 ffmpeg 판마다 실측이 갈린다 — 위 mkvoice 주석
touch "$D4/scenes/cut0-a.png" "$D4/scenes/cut0.png"
python3 scripts/plan-clips.py "$D4" --json >/dev/null
mkdir -p "$TMP/http"
ffmpeg -y -loglevel error -f lavfi -i color=c=black:s=64x64:d=3 -c:v libx264 -pix_fmt yuv420p "$TMP/http/ok.mp4"
ffmpeg -y -loglevel error -f lavfi -i color=c=black:s=64x64:d=5 -c:v libx264 -pix_fmt yuv420p "$TMP/http/bad.mp4"
python3 -u -m http.server -d "$TMP/http" -b 127.0.0.1 0 > "$TMP/http.log" 2>&1 &
HPID=$!
for i in $(seq 1 30); do grep -q "Serving HTTP" "$TMP/http.log" 2>/dev/null && break; sleep 0.2; done
PORT=$(grep -oE 'port [0-9]+' "$TMP/http.log" | grep -oE '[0-9]+' | head -1)
if [ -z "$PORT" ]; then
  echo "  ✗ 로컬 HTTP 서버가 안 떴다 — ⑥을 건너뜁니다"; FAIL=1
else
  OUT="$(LT_STUB_URL="http://127.0.0.1:$PORT/ok.mp4" _gc "$D4" --force 2>&1)"; RC=$?
  t "실물이 계획과 맞으면 통과 문구"     "$OUT" '✓ 컷0'
  tn "맞는 케이스에 길이 불일치 문구가 없다" "$OUT" '컷 길이가 계획과 다릅니다'
  t "종료 코드 0"                       "$RC"  '^0$'

  OUT="$(LT_STUB_URL="http://127.0.0.1:$PORT/bad.mp4" _gc "$D4" --force 2>&1)"; RC=$?
  t "실물이 계획과 갈리면 그 자리에서 실패" "$OUT" '❌ 컷 길이가 계획과 다릅니다 — 요청 3\.0초, 실물 5\.00초'
  t "종료 코드 1"                          "$RC"  '^1$'
fi

echo "▶ 클립 프롬프트가 «움직여라»와 «얼지 마라»를 같이 말하지 않는가 (2026-09-01 · K73)"
python3 - <<'PY2'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("cp", os.path.join(os.getcwd(), "scripts", "clip-prompt.py"))
cp = importlib.util.module_from_spec(spec); spec.loader.exec_module(cp)
bad = 0
# 🔴 왜 있나: `POSE_LOCK` 이 무조건 「첫 프레임 그대로 · 몸은 몇 픽셀만」이었는데, 조립 마지막에
#    대본 `motion`(「상체를 일으켜 앉고 두 손이 올라온다」)이 붙었다. 앞의 금지가 이겼고,
#    `gen-clips.sh` 가 --start-image 와 --end-image 를 **둘 다** 넘기는데도 Kling 이 끝 프레임을
#    무시했다. 실측: 켄번즈 0.35 vs Kling 0.07 (data/trends/2026-09-01-motion-measured.md).
FREEZE = ("stays exactly where the first frame put it", "few pixels",
          "nothing else about her body changes")
travel = cp.POSE_COMMON + cp.POSE_TRAVEL + " " + cp.BODY_TRAVEL
hold   = cp.POSE_COMMON + cp.POSE_HOLD   + " " + cp.BODY_HOLD
for f in FREEZE:
    if f in travel:
        print("  ✗ 움직이는 갈래에 «%s» 가 남아 있다 — director's note 를 스스로 취소한다" % f); bad += 1
if "POSE TRAVEL" not in travel:
    print("  ✗ 움직이는 갈래에 여정 지시가 없다"); bad += 1
for f in ("never perform the action twice", "never return to the opening pose"):
    if f not in travel:
        print("  ✗ 움직이는 갈래에 «%s» 가 없다 — 방향 역전은 실측된 실패다" % f); bad += 1
if "POSE LOCK" not in hold:
    print("  ✗ 안 움직이는 갈래가 자세 고정을 잃었다 (2026-08-27 표류가 돌아온다)"); bad += 1
# 표류를 막는 절은 **양쪽 다** 남아야 한다
for keep in ("camera is locked off", "NEVER turn toward the camera", "ENTERS OR LEAVES"):
    for name, txt in (("여정", travel), ("고정", hold)):
        if keep not in txt:
            print("  ✗ %s 갈래에서 «%s» 가 사라졌다 — 이건 움직임이 아니라 표류다" % (name, keep)); bad += 1
if bad == 0:
    print("  ✓ 여정 갈래는 몸을 풀고, 고정 갈래는 몸을 잡고, 표류 금지는 양쪽에 남는다")
sys.exit(1 if bad else 0)
PY2
[ "$?" = "0" ] || FAIL=1

echo "▶ 입의 주인 — 들리는 말의 주인인가 (ADR-0129 §3 · ADR-0169)"
python3 - <<'PY3'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("cp", os.path.join(os.getcwd(), "scripts", "clip-prompt.py"))
cp = importlib.util.module_from_spec(spec); spec.loader.exec_module(cp)
bad = 0
M = {"casting": "엄마"}
NAMES = ["엄마", "밀리"]        # face 사전의 첫 키가 어른인 구도 — 옛 사고의 자리

def eq(got, want, why):
    global bad
    if got != want:
        print("  ✗ %s — 받음 %r, 기대 %r" % (why, got, want)); bad += 1

# ① ADR-0129 §3 — 인용 컷은 아이 입이 움직인다 (face 첫 키가 어른이어도)
eq(cp.mouth_owner({"vo": ['"어제 이렇게 했잖아!"']}, M, NAMES), "밀리",
   "인용 컷인데 어른 입이 잡혔다")
# ② ADR-0169 — 대본이 엄마라고 적었으면 엄마 입이다 (거울상)
eq(cp.mouth_owner({"vo": ['"거실에서 뛰면 안 돼!"'], "voWho": ["parent"]}, M, NAMES), "엄마",
   "voWho 를 무시하고 아이 입을 잡았다 — 소리는 엄마인데 화면은 아이 입이 된다")
# ③ 한 컷에 둘이면 먼저 들리는 쪽 (클립도 입도 하나뿐이다)
eq(cp.mouth_owner({"vo": ['"우산은 왜 안 가져왔어?"', '"장화 신으라며."'],
                   "voWho": ["parent", ""]}, M, NAMES), "엄마",
   "첫 줄 화자가 아니라 다른 사람이 입을 들었다")
# ④ 화면에 없는 사람은 못 든다 — voWho 가 있어도 face 에 없으면 종전 판정
eq(cp.mouth_owner({"vo": ['"거실에서 뛰면 안 돼!"'], "voWho": ["parent"]}, M, ["밀리"]), "밀리",
   "화면에 없는 사람에게 입을 줬다")
# ⑤ voWho 가 없으면 종전 파생 그대로
eq(cp.mouth_owner({"vo": ["앞의 말 하나만 기억에 남아요"]}, M, NAMES), "엄마",
   "인용도 voWho 도 없는 컷의 판정이 바뀌었다")
# ⑥ 🔴 «화면에 선 사람»은 face 가 아니라 who 다 (2026-09-24 · EP.21 컷2 실측)
#    face 는 «감정을 연기하는 사람»이라 부분집합이다 — 그걸 명단으로 쓰면 대사의
#    주인이 명단에서 탈락하고 입이 엉뚱한 사람에게 간다.
eq(cp.mouth_owner({"vo": ['"피도 안 나는데?"'], "voWho": ["parent"],
                   "who": ["엄마", "밀리"]}, M, ["밀리"]), "엄마",
   "who 에 엄마가 있는데 face 에 없다고 밀리 입을 잡았다 — EP.21 컷2 의 그 사고")
# ⑦ who 가 비어 있으면 종전대로 face 로 떨어진다 (④ 가 계속 산다)
eq(cp.mouth_owner({"vo": ['"거실에서 뛰면 안 돼!"'], "voWho": ["parent"],
                   "who": []}, M, ["밀리"]), "밀리",
   "who 가 비었는데 face 로 안 떨어졌다")
if bad == 0:
    print("  ✓ 입의 주인 = 들리는 말의 주인 (voWho > 인용추론 > face 첫 키)")
sys.exit(1 if bad else 0)
PY3
[ "$?" = "0" ] || FAIL=1

echo
# ── 묶음 안의 «말하는 구간» — clip-prompt 가 잠금을 구간으로 바꾸나 (2026-09-16) ──
# 🔴 왜 여기서 재나: 이 갈래는 gen-clips 가 `--group-cuts` 를 넘겨야만 켜진다.
#    빌더만 따로 재면 «넘기는 자리»가 빠져도 초록이 된다 — 실제로 그 자리가 빈칸이었다.
WD="$TMP/2026-09-16-창시험"; mkdir -p "$WD/clips" "$WD/scenes"
cat > "$WD/storyboard.json" <<'JSON'
{ "meta": { "title": "창", "voiced": true, "speaker": "child", "casting": "엄마", "cast": "3d" },
  "cuts": [
    { "n": 1, "kind": "scene", "clip": "a", "shot": "close", "sec": 2.7,
      "face": {"밀리": "속상"}, "scene": "거실. 밀리가 서 있다.", "vo": ["나는 그냥 몰라라고 했어"] },
    { "n": 2, "kind": "scene", "clip": "a", "shot": "two", "sec": 1.5, "voWho": ["parent"],
      "face": {"밀리": "속상", "엄마": "서운"}, "scene": "같은 거실.", "vo": ["\"왜 말을 안 해줘?\""] },
    { "n": 3, "kind": "scene", "clip": "a", "shot": "wide", "sec": 2.5,
      "face": {"밀리": "속상"}, "scene": "같은 거실.", "vo": ["사실 다 생각났어"] } ] }
JSON
PLAIN=$(python3 scripts/clip-prompt.py "$WD" --cut 1 2>/dev/null)
GRP=$(python3 scripts/clip-prompt.py "$WD" --cut 1 --group-cuts "1 2 3" 2>/dev/null)
t "묶음 밖이면 옛 갈래 그대로 — 구간 문장이 없다" "$(printf '%s' "$PLAIN" | grep -c 'THE ONE EXCEPTION')" '^0$'
t "묶음 안에 대사 컷이 있으면 «구간»으로 잠근다" "$GRP" 'THE ONE EXCEPTION'
t "구간이 대사 컷의 자리에서 열린다 (앞 컷 2.7초 뒤)" "$GRP" 'about 2\.7s and about 4\.2s'
t "입을 여는 사람이 대사의 주인이다" "$GRP" '엄마 says one short line'
# 🔴 첫 컷이 이미 말하는 컷이면 PERSON 이 맞게 잠그므로 창을 안 연다
python3 - "$WD" <<'PY2'
import json, io, sys
p = sys.argv[1] + "/storyboard.json"
d = json.load(io.open(p, encoding="utf-8"))
d["cuts"][0]["voWho"] = ["parent"]; d["cuts"][0]["vo"] = ['"왜 말을 안 해줘?"']
json.dump(d, io.open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
G2=$(python3 scripts/clip-prompt.py "$WD" --cut 1 --group-cuts "1 2 3" 2>/dev/null)
t "첫 컷이 말하는 컷이면 창을 안 연다" "$(printf '%s' "$G2" | grep -c 'THE ONE EXCEPTION')" '^0$'
echo

[ "$FAIL" = 0 ] && { echo "✅ gen-clips.sh 전부 통과"; exit 0; }
echo "❌ 실패한 항목이 있습니다"; exit 1
