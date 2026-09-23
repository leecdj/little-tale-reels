#!/usr/bin/env bash
# plan-clips.py 검증 (실행 기반)
#
# 1차에서 못 박은 것 일곱:
#   ① 사다리 경계 — 2.9→3 · 3.0→3 · 3.01→4 · 15.0→15 · 15.01→거부
#   ② 바닥 3초 — Kling 이 2초를 안 받는다
#   ③ 줄 오프셋이 «누적»이다 (꼬리 되감기가 아니다)
#   ④ 연출 상한 6.0 초과는 meta.overLength 없으면 계획을 거부한다
#   ⑤ 연구 컷(rcard)·CTA 는 계획에 안 들어간다 (클립이 없다)
#   ⑥ 낭비 회계가 «구운 초 − 쓴 초» 다
#   ⑦ --check 가 음성이 바뀌면 낡음(3)으로 죽는다
#
# 3차 (2026-09-02 사용자 질문 «앞으로 어떤 릴스를 생성하더라도 계획이 still 을 다 파악하고
# clipFrom 도 다 보도록 하는 거지?» — 약속이 아니라 여기서 못박는다):
#   ⑧ `cuts[].still` 컷은 계획에 안 들어간다 (켄번즈로 채우므로 크레딧을 안 산다)
#   ⑨ `cuts[].clipFrom` 만큼 **더 굽는다** — 합성이 앞머리를 버리므로 need 만 구우면 모자란다
#      그리고 그 앞머리는 «낭비»로 안 센다 (일부러 버리는 것이다)
#
# 2차 리뷰(더 강한 모델)로 추가된 것 — 전부 F1~F5 대응:
#   F1 scriptHash 가 자막 줄(vo)을 본다 · voiceHash 가 .gaps.json 바이트를 본다
#   F2 음성을 다시 굽고 fit-to-voice 를 건너뛰면 build() 가 하드 실패한다(세탁 금지)
#   F3 kind:"scene" 컷이 0개면 계획이 exit 1 로 죽는다 (0건 통과 금지)
#   F4 음성 없는 컷이 섞이면 plan.from = "script-sec" · --check 는 measured 만 신선하다고 본다
#   F5 테스트 자체의 구멍 — 낭비/견적 숫자 검증 · 연구컷 실제 배제 검증 ·
#      음성 바이트 변경 검증 · voSec/실제 mp3 로 굽는 «생산 경로» 자체가 없던 것 보강
#   + 작은 것: 형제 줄 평균 통일 · gaps_of 파싱 실패는 시끄럽게 · --predict 가
#      cuts[].rate 를 반영 · ladder() 엡실론 주석 정정 · 입력 오류는 exit 2
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-planclips-$$-XXXXXX")"   # 🔴 고정 이름 금지
trap 'rm -rf "$TMP"' EXIT
t() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
      else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }

M() { python3 -c "
import importlib.util,sys
s=importlib.util.spec_from_file_location('pc','scripts/plan-clips.py')
m=importlib.util.module_from_spec(s); s.loader.exec_module(m)
$1"; }

# ① 사다리
O=$(M "print(m.ladder(2.9), m.ladder(3.0), m.ladder(3.01), m.ladder(15.0))")
t "사다리 경계" "$O" '^3 3 4 15$'
O=$(M "
try: m.ladder(15.01); print('NOERR')
except ValueError as e: print('ERR')")
t "15 초과는 거부" "$O" '^ERR$'

# ② 바닥
O=$(M "print(m.ladder(0.5), m.ladder(2.26))")
t "바닥 3초" "$O" '^3 3$'

# ③ 누적 오프셋
O=$(M "print(m.offsets([2.13, 1.97, 1.4]))")
t "줄 오프셋이 누적이다" "$O" '^\[0\.0, 2\.13, 4\.1\]$'

# 편 픽스처 — 음성 없이 --predict 로 돈다 (④⑤⑥ 및 F4 의 «음성 없는 컷» 경로용)
D="$TMP/2026-08-28-시험편"
mkdir -p "$D/clips"
cat > "$D/storyboard.json" <<'JSON'
{ "meta": { "title": "시험편", "voiced": true, "speaker": "child" },
  "cuts": [
    { "n": 0, "kind": "scene", "sec": 2.37, "vo": ["불 껐는데 저기 뭐가 있어"] },
    { "n": 1, "kind": "scene", "sec": 4.10, "vo": ["무서워서 엄마를 불렀어", "엄마는 아무것도 없대"] },
    { "n": 2, "kind": "scene", "rcard": true, "sec": 7.0, "vo": ["연구 카드는 클립이 없어요"] }
  ] }
JSON

# ⑤ 연구 컷 실제 배제 (1차엔 포함 여부만 봤다 — F5 로 배제를 직접 검증)
O=$(python3 scripts/plan-clips.py "$D" --predict --json 2>&1)
NS=$(printf '%s' "$O" | python3 -c "import json,sys; d=json.load(sys.stdin); print(sorted(c['n'] for c in d['cuts']))")
t "장면 컷 [0, 1] 만 — 연구 컷(n=2, rcard)은 배제된다" "$NS" '^\[0, 1\]$'

# ⑧ 정지 컷 배제 — `still` 은 켄번즈(stills-to-clips.sh)로 채우므로 크레딧을 안 산다.
#    🔴 이 자리가 비어 있어서 견적이 부풀고(35 vs 실제 21) gen-clips 가 정지 컷까지 구울
#    뻔했다 (2026-09-02 · 「친구가 나 때렸어」 편). check-clip-motion 은 2026-09-01 에
#    이미 still 을 존중했는데 계획 쪽만 몰랐다 — 한쪽만 아는 필드가 제일 위험하다.
DS="$TMP/still"; mkdir -p "$DS/clips"
cat > "$DS/storyboard.json" <<'JSON'
{ "meta": { "title": "정지편", "voiced": true, "speaker": "child" },
  "cuts": [
    { "n": 0, "kind": "scene", "sec": 2.37, "vo": ["움직이는 컷이에요"] },
    { "n": 1, "kind": "scene", "still": true, "sec": 4.10, "vo": ["정지로 가는 컷이에요"] }
  ] }
JSON
OS=$(python3 scripts/plan-clips.py "$DS" --predict --json 2>&1)
NS2=$(printf '%s' "$OS" | python3 -c "import json,sys; d=json.load(sys.stdin); print(sorted(c['n'] for c in d['cuts']))")
t "장면 컷 [0] 만 — 정지 컷(n=1, still)은 계획에서 배제된다" "$NS2" '^\[0\]$'
CR=$(printf '%s' "$OS" | python3 -c "import json,sys; print(json.load(sys.stdin)['totals']['estCr'])")
t "견적이 정지 컷을 안 센다 (3초 × 1.75 = 5.25)" "$CR" '^5\.25$'

# ⑨ clipFrom 만큼 더 굽는다 — 합성은 클립 앞 clipFrom 초를 **버리고** 쓴다(S27).
#    🔴 절대값이 아니라 **짝 비교**로 잰다: 같은 자막 두 컷을 두고 한 쪽에만 clipFrom 을
#    준다. --predict 는 need 를 자막 길이로 예측하므로(초가 아니다) 숫자를 박으면
#    자막을 한 글자만 고쳐도 테스트가 깨진다. 여기서 지킬 것은 «더 굽는가»다.
DC="$TMP/clipfrom"; mkdir -p "$DC/clips"
cat > "$DC/storyboard.json" <<'JSON'
{ "meta": { "title": "잘라쓰는편", "voiced": true, "speaker": "child" },
  "cuts": [
    { "n": 0, "kind": "scene", "sec": 2.37, "vo": ["앞머리를 버리는 컷이에요"] },
    { "n": 1, "kind": "scene", "sec": 2.37, "clipFrom": 2.0, "vo": ["앞머리를 버리는 컷이에요"] }
  ] }
JSON
OC=$(python3 scripts/plan-clips.py "$DC" --predict --json 2>&1)
GAP=$(printf '%s' "$OC" | python3 -c "
import json,sys
c = {x['n']: x for x in json.load(sys.stdin)['cuts']}
ok = all(abs(x['waste'] - (x['dur'] - x['need'] - (x.get('clipFrom') or 0))) < 0.011
         for x in c.values())
print('%d %s' % (c[1]['dur'] - c[0]['dur'], 'waste-ok' if ok else 'waste-BAD'))")
# 🔴 «1초»가 아니라 «더»다 (2026-09-13). 사다리는 need 를 정수로 올리므로 +2.0초가 +1·+2·+3 중
#    어느 칸으로 떨어지는지는 예측된 need 의 소수부에 달렸다 — 회귀표 키가 바뀌자(ADR-0376 ·
#    pace 키 1.0) 같은 자막이 +2 로 떨어져 «1초»를 박은 이 줄이 깨졌다. 지킬 것은 «더 굽는가»다.
t "clipFrom 2.0 을 준 컷이 더 길게 굽힌다 (안 보면 같은 길이라 모자란다)" "$GAP" '^[123] '
t "낭비 회계가 «구운 초 − 쓴 초 − 버린 앞머리» 다 (앞머리는 낭비가 아니다)" "$GAP" 'waste-ok$'

# ⑥ 낭비·견적 — 표 헤더 문구가 아니라 사다리 공식으로 검산한다 (F5)
V1=$(printf '%s' "$O" | python3 -c "
import json,sys,math
plan=json.load(sys.stdin)
bad=[]
for c in plan['cuts']:
    need=c['need']
    dur=max(3, math.ceil(round(float(need),6) - 1e-9))
    exp_waste=round(dur-need,2); exp_cr=round(dur*1.75,2)
    if c['dur']!=dur or abs(c['waste']-exp_waste)>0.005 or abs(c['estCr']-exp_cr)>0.005:
        bad.append(c['n'])
print('OK' if not bad else f'BAD:{bad}')
")
t "컷별 낭비·견적이 사다리 공식(dur-need · dur×1.75)과 일치한다" "$V1" '^OK$'
V2=$(printf '%s' "$O" | python3 -c "
import json,sys
plan=json.load(sys.stdin)
t=plan['totals']
print('OK' if abs(t['waste'] - round(t['dur']-t['need'],2)) < 0.005 else 'BAD')
")
t "총계 낭비 = 굽는 초 − 필요초" "$V2" '^OK$'

# ④ 연출 상한
python3 - "$D" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["cuts"][0]["sec"]=6.5; d["cuts"][0]["vo"]=["아주 긴 대사가 여기에 들어갑니다 정말로 길어요"]
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D" --json 2>&1; echo "rc=$?")
t "6.0초 초과는 계획을 거부한다" "$O" 'rc=1'
t "거부 사유가 연출 상한이다" "$O" '연출 상한|overLength'

python3 - "$D" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["meta"]["overLength"]="착지에서 한 호흡을 길게 간다 — 사용자 확정"
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D" --json 2>&1; echo "rc=$?")
t "overLength 가 있으면 통과" "$O" 'rc=0'
t "긴 컷은 7초를 굽는다" "$O" '"dur": 7'

# 🔴 Critical 1 (2026-08-29 · 최종 리뷰) — 위 $D 는 voSec 자체가 없다. 그건 실제
# 파이프라인이 plan-clips 를 부르는 시점엔 **일어나지 않는 상태**다(순서가 대본 →
# 음성 → fit-to-voice → plan-clips 라 fit-to-voice 가 늘 먼저 voSec 을 써 둔다).
# 진짜로 일어나는 건 «voSec 은 있는데 음성이 없다」다 — `git worktree add` 는
# gitignore 된 voice/*.mp3 를 안 가져오는데 storyboard.json 의 voSec 은 커밋돼
# 있어서, **모든 새 워크트리의 모든 기존 편**이 이 상태로 시작한다. 예전 코드는
# 이 경우 `m is None` 이라 교차검증이 스킵돼 옛 voSec 을 그대로 «measured»로
# 찍었다 — --check 가 «신선합니다」라 하고 gen-clips.sh 가 진짜 크레딧을 썼다.
D7="$TMP/2026-08-29-오디오없는편"
mkdir -p "$D7/clips"
cat > "$D7/storyboard.json" <<'JSON'
{ "meta": { "title": "오디오없는편", "voiced": true, "speaker": "child" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 6.50, "voSec": [6.50],
              "vo": ["아주 긴 대사가 여기에 들어갑니다 정말로 길어요"] } ] }
JSON
O=$(python3 scripts/plan-clips.py "$D7" --json 2>&1; echo "rc=$?")
t "voSec 있고 음성이 통째로 없으면 계획이 하드 실패한다" "$O" 'rc=1'
t "사유가 음성이 하나도 없다는 것이다" "$O" '음성이 하나도 없'
if printf '%s' "$O" | grep -q '"from": "measured"'; then
  echo "  ✗ voSec + 음성 0개가 «measured» 로 찍히면 안 된다 — 받음:"
  printf '%s\n' "$O" | sed 's/^/      /'; FAIL=1
else
  echo "  ✓ voSec + 음성 0개는 «measured」 로 찍히지 않는다"
fi
if [ -f "$D7/clips/.clip-plan.json" ]; then
  echo "  ✗ 하드 실패인데 계획 파일을 남겼다"; FAIL=1
else
  echo "  ✓ 하드 실패는 계획 파일을 안 남긴다"
fi

# 부분 오디오 — voSec 두 줄인데 mp3 는 한 줄만 있다. 있는 줄까지 버릴 이유는 없으니
# 하드 실패가 아니라 (형제-평균 경로와 같은 취급으로) degrade 한다.
D8="$TMP/2026-08-29-부분오디오편"
mkdir -p "$D8/voice" "$D8/clips"
ffmpeg -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 1.30 -q:a 9 "$D8/voice/v-0-0.mp3"
cat > "$D8/voice/.gaps.json" <<'JSON'
{ "0-0": 0.10 }
JSON
python3 - "$D8" <<'PY'
import sys, os, json, importlib.util
d8 = sys.argv[1]
spec = importlib.util.spec_from_file_location('ftv', 'scripts/fit-to-voice.py')
ftv = importlib.util.module_from_spec(spec); spec.loader.exec_module(ftv)
s0 = ftv.slot_seconds(d8, 0, 0, ftv.gaps_of(d8))
sb = {"meta": {"title": "부분오디오편", "voiced": True, "speaker": "child"},
      "cuts": [{"n": 0, "kind": "scene", "sec": round(s0 + 1.50, 2),
                "vo": ["첫 줄은 음성이 있다", "둘째 줄은 음성이 없다"],
                "voSec": [s0, 1.50]}]}
json.dump(sb, open(os.path.join(d8, "storyboard.json"), "w", encoding="utf-8"), ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D8" --json 2>&1; echo "rc=$?")
t "voSec 일부만 음성이 없으면 하드 실패가 아니라 통과한다" "$O" 'rc=0'
t "부분 오디오는 script-sec 로 degrade 한다" "$O" '"from": "script-sec"'
J8=$(python3 scripts/plan-clips.py "$D8" --json 2>/dev/null | python3 -c "
import json,sys
d=json.load(sys.stdin)
print('OK' if d.get('degraded')==[0] else f'BAD:{d.get(\"degraded\")}')")
t "degraded 컷 번호(0)가 남는다" "$J8" '^OK$'

# 🔴 **자막이 «일부러» 없는 컷은 degraded 가 아니다** (2026-09-23 · 엄마 편 신설).
#    0줄 컷을 1줄로 세어 없는 mp3 를 찾던 자리다 — 무음은 설계된 상태지 «빠진 음성»이
#    아니다(시간 점프 뒤 되돌아오는 컷 · 불 꺼지고 달빛만 남는 마지막 컷).
#    🔴 아래 «줄이 있는데 mp3 가 없으면 그대로 degraded» 는 위 부분오디오 케이스가 지킨다 —
#    이 완화가 그것까지 같이 죽이면 안 된다.
D9="$TMP/silent"; mkdir -p "$D9/voice" "$D9/clips"
printf '%s' '{"meta":{"title":"무음컷편","voiced":true,"speaker":"parent"},"cuts":[{"n":0,"kind":"scene","sec":2.0}]}' > "$D9/storyboard.json"
O=$(python3 scripts/plan-clips.py "$D9" --json 2>&1; echo "rc=$?")
t "자막 0줄 컷은 하드 실패도 degrade 도 아니다" "$O" 'rc=0'
if printf '%s' "$O" | grep -qE '"degraded": \[[0-9]'; then
  echo "  ✗ 무음 컷이 degraded 로 찍힌다"; FAIL=1
else
  echo "  ✓ 무음 컷은 degraded 목록에 안 들어간다"
fi
t "무음 컷의 필요초는 대본 sec 이다 (2.0)" "$O" '"need": 2\.0'

# Important 2 — 스퀴즈 교착 재현 + 해소. fit-to-voice 는 클립이 필요초보다 짧으면
# 줄 사이 숨을 균일하게 줄이고(squeeze) 그 축소값을 voSec 에 쓴다. plan-clips 가
# voSec 을 재측정(slot_seconds, 원본값)과 그대로 대조하면 스퀴즈된 편은 매번
# «음성을 다시 구웠다»는 오진(StaleVoiceError)을 받고, 클립이 그대로인 한 몇 번을
# 다시 돌려도 값이 똑같아 **영영 계획을 못 세운다**(클립을 지우는 것만이 문서
# 없는 탈출구였다). fit-to-voice 가 배율(voSqueeze)을 storyboard 에 남기고
# plan-clips 가 그 배율을 반영해 기대값을 다시 만들면 이 교착이 풀린다.
D9="$TMP/2026-08-29-스퀴즈편"
mkdir -p "$D9/voice" "$D9/clips"
ffmpeg -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 1.40 -q:a 9 "$D9/voice/v-0-0.mp3"
ffmpeg -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 1.40 -q:a 9 "$D9/voice/v-0-1.mp3"
# 클립이 이미 짧게 구워져 있다(3초) — 두 줄(각 1.40+GAP≈1.52초, 합 3.04초)이
# 안 들어가 squeeze 를 유발한다. bare(2.80) ≤ avail(3.0) 이라 too_short 이 아니다.
ffmpeg -v error -y -f lavfi -i color=c=black:s=64x64:d=3.0:r=25 -pix_fmt yuv420p "$D9/clips/cut0.raw.mp4"
cat > "$D9/storyboard.json" <<'JSON'
{ "meta": { "title": "스퀴즈편", "voiced": true, "speaker": "child" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 3.5,
              "vo": ["첫 줄이 여기 있다", "둘째 줄도 여기 있다"] } ] }
JSON
O=$(python3 scripts/fit-to-voice.py "$D9" 2>&1)
t "fit-to-voice 가 스퀴즈를 알린다(교착 재현 조건)" "$O" '줄 사이 숨을 줄여'
HAS_SQ=$(python3 -c "
import json
d = json.load(open('$D9/storyboard.json', encoding='utf-8'))
print('voSqueeze' in d['cuts'][0])")
t "voSqueeze 배율이 storyboard 에 남는다" "$HAS_SQ" '^True$'
O=$(python3 scripts/plan-clips.py "$D9" --json 2>&1; echo "rc=$?")
t "스퀴즈된 voSec 도 재측정과 맞아 계획이 선다(교착 해소)" "$O" 'rc=0'
t "스퀴즈된 계획도 from:\"measured\" 다" "$O" '"from": "measured"'
O=$(python3 scripts/plan-clips.py "$D9" --check 2>&1; echo "rc=$?")
t "스퀴즈 계획도 --check 가 신선하다고 본다(StaleVoiceError 오진 없음)" "$O" 'rc=0'

# 재검토 2차 버그 재현 + 해소 — 배율(voSqueeze)로 기대값을 스케일하면 tol=0.05초도
# 같이 늘어나 raw 기준 0.05/voSqueeze 가 된다. 세게 스퀴즈할수록(voSqueeze 가
# 작을수록) 사각이 커진다: 거의 무음인 필러 줄 3개(0.1초, MIN_SLOT=0.9 로 바닥)를
# 1초 클립에 스퀴즈하면 voSqueeze≈0.37 인데, 그중 한 줄만 0.1초 무음 → 0.85초
# 실제 음성으로 재녹음해도(fit-to-voice 는 건너뜀) raw 차 0.07초가 배율을 곱하면
# 0.03초로 졸아들어 예전 코드에선 tol 을 통과했다 — StaleVoiceError 도 안 뜨고
# --check 도 «신선하다»고 했다. 이 블록은 그 재현이고, 고친 코드(raw 대 raw 고정
# tol)에서는 두 검사 다 실패(음성 다시 구움)로 잡혀야 한다.
D11="$TMP/2026-08-29-스퀴즈재녹음편"
mkdir -p "$D11/voice" "$D11/clips"
for i in 0 1 2; do
  ffmpeg -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 0.10 -q:a 9 "$D11/voice/v-0-$i.mp3"
done
ffmpeg -v error -y -f lavfi -i color=c=black:s=64x64:d=1.0:r=25 -pix_fmt yuv420p "$D11/clips/cut0.raw.mp4"
cat > "$D11/storyboard.json" <<'JSON'
{ "meta": { "title": "스퀴즈재녹음편", "voiced": true, "speaker": "child" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 3.0,
              "vo": ["첫 줄", "둘째 줄", "셋째 줄"] } ] }
JSON
python3 scripts/fit-to-voice.py "$D11" >/dev/null 2>&1
SQ_OK=$(python3 -c "
import json
d = json.load(open('$D11/storyboard.json', encoding='utf-8'))
sq = d['cuts'][0].get('voSqueeze')
print('True' if sq and 0.2 < sq < 0.6 else f'False:{sq}')")
t "재현 조건: 세게 스퀴즈된다(voSqueeze 가 작을수록 이 버그가 세진다)" "$SQ_OK" '^True$'
python3 scripts/plan-clips.py "$D11" >/dev/null 2>&1   # 재녹음 전 baseline 계획을 남긴다
# 재녹음(무음 0.1초 → 실제 음성 0.85초, fit-to-voice 는 건너뛴다)
ffmpeg -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 0.85 -q:a 9 "$D11/voice/v-0-1.mp3"
O=$(python3 scripts/plan-clips.py "$D11" --json 2>&1; echo "rc=$?")
t "raw 기준 재녹음(0.07초 차)은 스퀴즈와 무관하게 하드 실패한다" "$O" 'rc=1'
t "사유가 음성을 다시 굽고 fit-to-voice 를 건너뛰었다는 것이다" "$O" '다시 구운|fit-to-voice'
O=$(python3 scripts/plan-clips.py "$D11" --check 2>&1; echo "rc=$?")
t "재녹음 뒤에는 --check 도 신선하다고 하면 안 된다" "$O" 'rc=[1-9]'

# F4 후단 — reviewer 가 지적한 구멍: predicted 계획을 손으로 clips/.clip-plan.json 에
# 놓아도(voiceHash 가 None 이라 예전엔 그걸로 --check 를 통과했다) 이제는 from 이
# "measured" 가 아니면 무조건 낡음이다.
python3 - "$D" <<'PY'
import json,sys
p=sys.argv[1]+"/clips/.clip-plan.json"
json.dump({"v":1,"from":"predicted","voiceHash":None,"scriptHash":"x",
           "totals":{"dur":0,"estCr":0}}, open(p,"w",encoding="utf-8"))
PY
O=$(python3 scripts/plan-clips.py "$D" --check 2>&1; echo "rc=$?")
t "손으로 놓은 predicted 계획도 --check 가 낡음(3)으로 본다" "$O" 'rc=3'

# F3 — kind:"scene" 이 하나도 없으면(오타·누락) 계획이 0초로 조용히 통과하면 안 된다
D3="$TMP/2026-08-28-빈컷편"
mkdir -p "$D3/clips"
cat > "$D3/storyboard.json" <<'JSON'
{ "meta": { "title": "빈컷편" },
  "cuts": [ { "n": 0, "kind": "scnee", "sec": 2.0, "vo": ["오타난 kind"] } ] }
JSON
O=$(python3 scripts/plan-clips.py "$D3" --predict 2>&1; echo "rc=$?")
t "장면 컷 0개는 계획 불가(1)로 죽는다" "$O" 'rc=1'
t "사유가 «장면 컷이 없다» 다" "$O" '장면 컷이 하나도 없'

# 입력 오류 — storyboard.json 이 깨지면 exit 2 (문서화된 코드와 실제가 갈려 있었다)
D4="$TMP/2026-08-28-깨진json편"
mkdir -p "$D4"
printf '{ 이거 json 아님' > "$D4/storyboard.json"
O=$(python3 scripts/plan-clips.py "$D4" --predict 2>&1; echo "rc=$?")
t "깨진 storyboard.json 은 입력 오류(2) 로 죽는다" "$O" 'rc=2'

# gaps_of 가 깨진 원장을 조용히 삼키지 않는다 (작은 항목 — fit-to-voice.py 쪽)
D6="$TMP/2026-08-28-깨진갭편"
mkdir -p "$D6/voice"
ffmpeg -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 1.0 -q:a 9 "$D6/voice/v-0-0.mp3"
printf '{ 이것도 json 아님' > "$D6/voice/.gaps.json"
cat > "$D6/storyboard.json" <<'JSON'
{ "meta": { "title": "깨진갭편" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 1.0, "vo": ["줄 하나"] } ] }
JSON
O=$(python3 scripts/fit-to-voice.py "$D6" --dry 2>&1)
t "깨진 .gaps.json 은 조용히 넘어가지 않는다" "$O" '못 읽었습니다|gaps\.json'

# ── 생산 경로 — 실제 mp3 + voSec 으로 굽는다 (F5: 이전엔 이 경로가 테스트에 없었다) ──
D2="$TMP/2026-08-28-실측편"
mkdir -p "$D2/voice" "$D2/clips"
ffmpeg -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 1.30 -q:a 9 "$D2/voice/v-0-0.mp3"
ffmpeg -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 0.95 -q:a 9 "$D2/voice/v-0-1.mp3"
cat > "$D2/voice/.gaps.json" <<'JSON'
{ "0-0": 0.10, "0-1": 0.15 }
JSON

# storyboard.json 을 "지금 mp3 실측과 맞는 voSec" 으로 (다시) 쓴다. 값은 fit-to-voice.py
# 의 상수(GAP_MIN·GAP_MAX·MIN_SLOT)만 빌리고 계산은 slot_seconds() 를 부르지 않고
# 손으로 한다 — 구현을 되부르는 게 아니라 스펙 공식으로 기대값을 낸다(F5).
d2_write_storyboard() {
  python3 - "$D2" <<'PY'
import sys, os, json, subprocess, importlib.util
d2 = sys.argv[1]
spec = importlib.util.spec_from_file_location('ftv', 'scripts/fit-to-voice.py')
ftv = importlib.util.module_from_spec(spec); spec.loader.exec_module(ftv)

def dur(p):
    out = subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration',
                          '-of', 'csv=p=0', p], capture_output=True, text=True).stdout
    return float(out.strip() or 0)

gaps = ftv.gaps_of(d2)
d0 = dur(os.path.join(d2, "voice", "v-0-0.mp3"))
d1 = dur(os.path.join(d2, "voice", "v-0-1.mp3"))
g0 = gaps.get("0-0"); g0 = ftv.GAP if g0 is None else min(ftv.GAP_MAX, max(ftv.GAP_MIN, float(g0)))
g1 = gaps.get("0-1"); g1 = ftv.GAP if g1 is None else min(ftv.GAP_MAX, max(ftv.GAP_MIN, float(g1)))
s0 = round(max(ftv.MIN_SLOT, d0 + g0), 2)
s1 = round(max(ftv.MIN_SLOT, d1 + g1), 2)

sb = {"meta": {"title": "실측편", "voiced": True, "speaker": "child"},
      "cuts": [{"n": 0, "kind": "scene", "sec": round(s0 + s1, 2),
                "vo": ["실제 음성 줄 하나", "실제 음성 줄 둘"],
                "voSec": [s0, s1]}]}
json.dump(sb, open(os.path.join(d2, "storyboard.json"), "w", encoding="utf-8"), ensure_ascii=False)
print(s0, s1)
PY
}

read -r S0 S1 <<< "$(d2_write_storyboard)"

# 🔴 rc 는 별도 변수로 — $O 는 V3 가 그대로 json.load 해야 하므로 "rc=" 를 안 섞는다
O=$(python3 scripts/plan-clips.py "$D2" --json 2>&1); RC=$?
t "생산 경로: rc 0 로 계획을 쓴다" "rc=$RC" 'rc=0'
t "생산 경로: from:\"measured\"" "$O" '"from": "measured"'
if printf '%s' "$O" | grep -q '"degraded"'; then
  echo "  ✗ 생산 경로: degraded 키가 없어야 한다 — 받음:"; printf '%s\n' "$O" | sed 's/^/      /'; FAIL=1
else
  echo "  ✓ 생산 경로: degraded 키가 없다"
fi
V3=$(printf '%s' "$O" | python3 -c "
import json,sys,math
plan=json.load(sys.stdin)
S0,S1=$S0,$S1
need=round(S0+S1,2)
exp_dur=max(3, math.ceil(round(need,6)-1e-9))
c=plan['cuts'][0]
ok = (plan['from']=='measured' and 'degraded' not in plan
      and c['n']==0 and abs(c['need']-need)<0.005 and c['dur']==exp_dur
      and abs(c['lines'][0]['sec']-S0)<0.005 and abs(c['lines'][1]['sec']-S1)<0.005
      and abs(c['lines'][0]['off']-0.0)<0.005 and abs(c['lines'][1]['off']-round(S0,3))<0.005)
print('OK' if ok else 'BAD')
")
t "생산 경로: dur/off 가 실측 voSec 에서 손으로 낸 기대값과 일치한다" "$V3" '^OK$'

# ⑦(재확인) — 방금 쓴 «measured» 계획은 신선하다
O=$(python3 scripts/plan-clips.py "$D2" --check 2>&1; echo "rc=$?")
t "실측 계획은 갓 만든 채로 신선하다" "$O" 'rc=0'

# F1-a — 자막 줄을 쪼개면(voSec/sec 은 그대로 둬도) scriptHash 가 잡는다
python3 - "$D2" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["cuts"][0]["vo"] = ["실제 음성 줄 하나", "실제 음성 줄 둘", "새로 쪼갠 셋째 줄"]
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D2" --check 2>&1; echo "rc=$?")
t "자막 줄을 쪼개면(sec·voSec 그대로) 낡음(3)으로 죽는다" "$O" 'rc=3'
d2_write_storyboard >/dev/null   # 되돌린다
O=$(python3 scripts/plan-clips.py "$D2" --check 2>&1; echo "rc=$?")
t "되돌리면 다시 신선하다" "$O" 'rc=0'

# F1-b / F5 — 음성 바이트가 바뀌면(.gaps.json 도 재료) --check 가 죽는다.
# 오디오가 유효할 필요가 없다 — voice_hash 는 바이트만 본다.
cp "$D2/voice/.gaps.json" "$TMP/gaps.orig.json"
printf 'xx' >> "$D2/voice/.gaps.json"
O=$(python3 scripts/plan-clips.py "$D2" --check 2>&1; echo "rc=$?")
t ".gaps.json 바이트만 바뀌어도(오디오 안 건드림) 낡음(3)으로 죽는다" "$O" 'rc=3'
t "사유가 음성을 다시 구웠다는 것이다" "$O" '음성을 다시 구웠'
cp "$TMP/gaps.orig.json" "$D2/voice/.gaps.json"   # 되돌린다
O=$(python3 scripts/plan-clips.py "$D2" --check 2>&1; echo "rc=$?")
t "복구하면 다시 신선하다" "$O" 'rc=0'

# ⑦(원안) — voSec 을 직접 고치면(음성은 안 건드려도) 낡음(3)
python3 - "$D2" <<'PY'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
d["cuts"][0]["voSec"] = [round(d["cuts"][0]["voSec"][0] + 0.5, 2), d["cuts"][0]["voSec"][1]]
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY
O=$(python3 scripts/plan-clips.py "$D2" --check 2>&1; echo "rc=$?")
t "voSec 을 손으로 고치면 낡음(3)으로 죽는다" "$O" 'rc=3'

# F2 — 음성 재녹음 세탁 방지: voSec 은 그대로 둔 채 mp3 만 다른 길이로 다시 구우면
# (fit-to-voice 를 건너뛴 상황을 흉내낸다) plan-clips 가 **하드 실패**해야 한다 —
# 조용히 새 voiceHash 를 찍고 넘어가면 굽는 초가 옛 음성 것으로 영영 남는다.
d2_write_storyboard >/dev/null   # 깨끗한 기준선으로 복귀
python3 scripts/plan-clips.py "$D2" >/dev/null 2>&1   # 신선한 저장본
ffmpeg -v error -y -f lavfi -i anullsrc=r=8000:cl=mono -t 2.60 -q:a 9 "$D2/voice/v-0-0.mp3"  # 재녹음(길이 大변경)
O=$(python3 scripts/plan-clips.py "$D2" --json 2>&1; echo "rc=$?")
t "voSec 그대로 두고 음성만 다시 구우면 계획이 하드 실패한다" "$O" 'rc=1'
t "사유가 음성을 다시 굽고 fit-to-voice 를 건너뛰었다는 것이다" "$O" '다시 구운|fit-to-voice'

# ── 견적 표 — 그림 + 클립 + 합계 (2026-09-02 · ADR-0203) ────────────────────
# 🔴 이 표가 «편 하나에 얼마 드나»를 사람이 읽는 유일한 자리다. 크레딧만 찍던 시절에
#    그림값이 통째로 빠진 견적이 게이트 ①-A 에 올라갔다. 항이 빠졌는지는 눈으로 못 본다 —
#    빠진 자리에는 아무것도 안 보이기 때문이다. 그래서 시험이 **항목마다** 있는지 센다.
d2_write_storyboard >/dev/null
O=$(python3 scripts/plan-clips.py "$D2" --predict 2>&1)
t "견적에 그림 항이 있다"        "$O" '그림 [0-9]+장 필요'
t "견적에 클립 항이 있다"        "$O" '클립 [0-9]+개'
t "견적에 합계가 있다"           "$O" '합계 ≈\$'
t "컷마다 «정지로 내리면» 이 붙는다" "$O" '정지로 내리면'
t "전부 정지로 내린 값도 같이 낸다"  "$O" '전부 정지로 내리면'
# 🔴 단가가 미확인이라는 사실을 **기계가 매번 같이 찍는다** — 게이트에서 사람이
#    덧붙이는 데 기대면 언젠가 빠지고, 그러면 추정치가 실측처럼 읽힌다.
t "그림 단가가 미확인이라고 같이 찍는다" "$O" '미확인'
# 🔴 컷당 1장이 기본이라는 근거(ADR-0199)를 표가 스스로 말한다
t "컷당 1장 근거를 표가 말한다"   "$O" 'ADR-0199'

# CTA 는 은행에서 꺼내면 0장, 없으면 **한 장을 굽는다** — 새 화풍의 숨은 비용
python3 - "$D2" <<'PY2'
import json,sys
p=sys.argv[1]+"/storyboard.json"; d=json.load(open(p,encoding="utf-8"))
# 🔴 픽스처는 **일부러 가짜 화풍 이름**이다 (2026-09-03 · ADR-0209 가 clay 를 폐기했다).
# 전에는 clay 를 썼는데 그게 폐기되면서 «살아 있는 화풍 중 앵커가 빈 것»이 하나도 안 남았다
# — 이 경고는 이제 «앞으로 새로 여는 화풍»에서만 뜬다. 그래서 실재하지 않는 이름으로 잰다.
d["meta"]["cast"]="newstyle"; d.setdefault("cta",{})["variant"]="R4"
json.dump(d,open(p,"w",encoding="utf-8"),ensure_ascii=False)
PY2
O=$(python3 scripts/plan-clips.py "$D2" --predict 2>&1)
t "은행에 없는 CTA 화풍이면 한 장을 견적에 넣는다" "$O" 'CTA 그림이 은행에 없다'
t "그 장수가 필요 장수에 포함된다"                 "$O" '\+ CTA 1장'
O=$(python3 scripts/plan-clips.py "$D2" --predict 2>&1)
t "화풍 정본이 없으면 견적이 배수 경고를 낸다" "$O" '화풍 정본이 없다'
d2_write_storyboard >/dev/null
O=$(python3 scripts/plan-clips.py "$D2" --predict 2>&1)
t "앵커가 있는 화풍이면 조용하다" "$(echo "$O" | grep -c '화풍 정본이 없다')" '^0$'

# ⑨ 클립 묶기 — «적게, 대신 길게» (2026-09-15 사용자 지시)
mkg() {   # $1=폴더이름  $2=컷 JSON
  local G="$TMP/$1"; mkdir -p "$G/clips"
  printf '%s' "{ \"meta\": { \"title\": \"묶음\", \"voiced\": true, \"speaker\": \"child\" }, \"cuts\": [$2] }" > "$G/storyboard.json"
  echo "$G"
}
SC() { echo "{ \"n\": $1, \"kind\": \"scene\"${2:+, \"clip\": \"$2\"}${3:+, \"clipChain\": $3}, \"sec\": 2.2, \"vo\": [\"짧은 한 줄\"] }"; }

# ⓐ 안 묶은 편은 groups 키가 **안 생긴다** — 재고가 전과 글자 그대로 같아야 한다
G=$(mkg g_none "$(SC 1),$(SC 2),$(SC 3)")
O=$(python3 scripts/plan-clips.py "$G" --predict --json 2>&1)
t "안 묶으면 groups 키가 없다 (하위호환)" \
  "$(printf '%s' "$O" | python3 -c "import json,sys; print('groups' in json.load(sys.stdin))")" '^False$'

# ⓑ 묶으면 묶음이 나오고, 같은 묶음의 둘째 컷은 **앞 컷 뒤에서** 잘린다
G=$(mkg g_ok "$(SC 1 a),$(SC 2 a),$(SC 3 b true)")
O=$(python3 scripts/plan-clips.py "$G" --predict --json 2>&1)
t "묶으면 groups 가 나온다" \
  "$(printf '%s' "$O" | python3 -c "import json,sys; print(len(json.load(sys.stdin)['groups']))")" '^2$'
t "같은 묶음의 둘째 컷은 앞 컷 뒤에서 잘린다" \
  "$(printf '%s' "$O" | python3 -c "
import json,sys; d=json.load(sys.stdin)
c1,c2=[c for c in d['cuts'] if c['n'] in (1,2)]
print('OK' if c1['sliceFrom']==0 and c2['sliceFrom']>0 and c1['group']==c2['group']=='a' else 'BAD')")" '^OK$'
# 🔴 여기가 돈이 갈리는 자리다 — 컷별 dur 을 더하면 **같은 클립을 두 번 산다**
t "합계는 묶음 기준이다 (컷별 dur 합이 아니다)" \
  "$(printf '%s' "$O" | python3 -c "
import json,sys; d=json.load(sys.stdin)
print('OK' if d['totals']['dur']==sum(g['dur'] for g in d['groups'])
      and d['totals']['dur']<sum(c['dur'] for c in d['cuts']) else 'BAD')")" '^OK$'

# ⓒ 상한 5개 (2026-09-17 · 4 → 5. 상황이 갈리면 테이크도 갈린다 — plan-clips 머리말)
G=$(mkg g_five "$(SC 1 a),$(SC 2 b true),$(SC 3 c true),$(SC 4 d true),$(SC 5 e true)")
O=$(python3 scripts/plan-clips.py "$G" --predict --json 2>&1 || true)
t "묶음이 5개면 통과한다 (상한 5)" "$O" '"groups"'
G=$(mkg g_many "$(SC 1 a),$(SC 2 b true),$(SC 3 c true),$(SC 4 d true),$(SC 5 e true),$(SC 6 f true)")
O=$(python3 scripts/plan-clips.py "$G" --predict --json 2>&1 || true)
t "묶음이 6개면 반려한다 (상한 5)" "$O" '클립 묶음이 6개다'

# ⓓ 떨어진 컷은 한 테이크가 못 된다
G=$(mkg g_gap "$(SC 1 a),$(SC 2 b true),$(SC 3 a)")
O=$(python3 scripts/plan-clips.py "$G" --predict --json 2>&1 || true)
t "떨어진 컷을 묶으면 반려한다" "$O" '떨어져 있다'

# ⑩ 이어지나 끊기나 — 묶음 경계의 한 비트 (2026-09-16)
# 🔴 경계가 생기는 이유가 둘이라(세팅이 바뀜 / 길어서 쪼갬) 기계가 못 가른다.
#    그래서 «안 적으면 멈춘다» — 크레딧을 걸기 전에 답하게 만드는 자리다.
G=$(mkg g_nochain "$(SC 1 a),$(SC 2 a),$(SC 3 b)")
O=$(python3 scripts/plan-clips.py "$G" --predict --json 2>&1 || true)
t "둘째 묶음에 clipChain 이 없으면 반려한다" "$O" 'clipChain. 이 없다'
t "반려 문장이 «언제 false 인지»를 알려준다" "$O" '장소가 바뀐다'

G=$(mkg g_chain "$(SC 1 a),$(SC 2 a),$(SC 3 b true)")
O=$(python3 scripts/plan-clips.py "$G" --predict --json 2>&1)
t "이어지는 묶음은 앞 묶음의 «끝 컷»에서 출발한다" \
  "$(printf '%s' "$O" | python3 -c "
import json,sys; d=json.load(sys.stdin); g=d['groups'][1]
print('OK' if g['chain'] and g['startFromCut']==2 else 'BAD')")" '^OK$'
t "첫 묶음은 이을 앞이 없어 chain 이 거짓이다" \
  "$(printf '%s' "$O" | python3 -c "
import json,sys; d=json.load(sys.stdin); g=d['groups'][0]
print('OK' if g['chain'] is False and 'startFromCut' not in g else 'BAD')")" '^OK$'

G=$(mkg g_break "$(SC 1 a),$(SC 2 a),$(SC 3 b false)")
O=$(python3 scripts/plan-clips.py "$G" --predict --json 2>&1)
t "끊기로 적으면 앞 그림을 안 가져온다" \
  "$(printf '%s' "$O" | python3 -c "
import json,sys; d=json.load(sys.stdin); g=d['groups'][1]
print('OK' if g['chain'] is False and 'startFromCut' not in g else 'BAD')")" '^OK$'

[ "$FAIL" = 0 ] && echo "✅ plan-clips 통과" || { echo "❌ 실패"; exit 1; }
