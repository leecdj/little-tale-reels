#!/usr/bin/env bash
# check-clip-motion.py · K2(첫 컷은 정지가 아니다) 짝 시험 — 2026-09-05 · ADR-0307
#
# 🔴 회귀로 못박는 것 (사용자 「첫 클립 제일 앞에 거는 정지 이미지 말고 클립으로 가자」):
#    `cuts[].still`(K77)·`cuts[].freezeOk`(K83)는 둘 다 옳은 출구인데 **첫 컷에까지
#    열려 있었다.** 실측 재고 7편 중 다섯 편이 정지 화면으로 시작했고 게이트는 초록이었다:
#        내가하려고했는데 · 미워 · 옆에서지켜볼때   첫 컷 `still: true`
#        내거만지지마 · 자라고하면                  첫 컷 `freezeOk`
#
# 🔴 여기서는 **클립 파일을 안 만든다.** K2 는 대본만 보고 판정하고, 클립이 없으면
#    이 게이트는 exit 2(「한 컷도 못 쟀다」)로 끝난다 — 그 둘을 가르는 것이 시험의 값이다.
#    움직임 측정 자체는 이 시험의 대상이 아니다(그건 MAX_RUN·HEAD_RUN 몫이다).
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-k2-XXXX")"
trap 'rm -rf "$TMP"' EXIT
FAIL=0

t() { # t <이름> <실제> <기대정규식>
  if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
  else echo "  ✗ $1"; echo "     기대: $3"; echo "     실제: $2"; FAIL=1; fi
}

mk() { # mk <이름> [파이썬 변형문] — scene 컷 셋짜리 대본
  local d="$TMP/$1"; mkdir -p "$d/clips"
  MUT="${2:-}" python3 - "$d" <<'PY'
import json, os, sys
d = {"meta": {"format": "F1"},
     "cuts": [{"n": 0, "kind": "scene", "sec": 1.5},
              {"n": 1, "kind": "scene", "sec": 1.5},
              {"n": 2, "kind": "scene", "sec": 1.5}]}
meta, cuts = d["meta"], d["cuts"]
mut = os.environ.get("MUT", "")
if mut:
    exec(mut)
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False)
PY
  echo "$d"
}
run() { python3 "$ROOT/scripts/check-clip-motion.py" "$1" 2>&1; }

echo "▶ K2 첫 컷은 정지가 아니다 (2026-09-05 · ADR-0307)"

# 🔴 이 두 줄이 회귀 자체다 — 옛 코드에서는 둘 다 «출구»라 통과였다
t "첫 컷 still 을 잡는다" \
  "$(run "$(mk k2_still 'cuts[0]["still"]=True')")" \
  'K2 컷0 은 \*\*편의 첫 컷\*\*인데 `cuts\[\].still`'
t "첫 컷 freezeOk 를 잡는다" \
  "$(run "$(mk k2_frz 'cuts[0]["freezeOk"]="사람이 보고 수용했다 — 괜찮다"')")" \
  'K2 컷0 은 \*\*편의 첫 컷\*\*인데 `cuts\[\].freezeOk`'

# 🔴 대조군이 없으면 「전부 잡는다」와 「규칙이 돈다」를 못 가른다 (CLAUDE.md §9 · S61)
t "뒤 컷의 still 은 그대로 통한다" \
  "$(printf '%s' "$(run "$(mk k2_mid 'cuts[1]["still"]=True')")" | grep -c 'K2 ')" "^0$"
t "뒤 컷의 freezeOk 도 그대로 통한다" \
  "$(printf '%s' "$(run "$(mk k2_mid2 'cuts[2]["freezeOk"]="사람이 보고 수용했다 — 괜찮다"')")" | grep -c 'K2 ')" "^0$"
t "아무 표시도 없으면 K2 는 안 뜬다" \
  "$(printf '%s' "$(run "$(mk k2_clean)")" | grep -c 'K2 ')" "^0$"

# 🔴 편 전체가 정지 편성이면 「첫 컷을 클립으로」가 성립하지 않는다 — 대신 **소리 내어** 뺀다
CM="$(run "$(mk k2_allstill 'meta["clipMotion"]="still"; cuts[0]["still"]=True')")"
t "clipMotion=still 편은 K2 를 안 건다" "$(printf '%s' "$CM" | grep -c 'K2 ')" "^0$"
t "면제를 조용히 넘기지 않는다"          "$CM" 'clipMotion.*still.*K2\(첫 컷\)를 안 건다'

# 🔴 «첫 컷»은 **나가는 것 중 첫째**다 — 도려낸 컷은 한 프레임도 안 나간다(ADR-0132 계열)
t "excise 된 컷은 첫 컷이 아니다" \
  "$(run "$(mk k2_ex 'cuts[0]["excise"]=True; cuts[1]["still"]=True')")" \
  'K2 컷1 은'

# 🔴 K2 는 **맨 앞에** 선다 — 첫 컷이 정지면 나머지 판정은 부차적이다
t "K2 가 실패 목록 첫 줄이다" \
  "$(run "$(mk k2_order 'cuts[0]["still"]=True')" | grep -A1 '클립 정지 검사 실패' | tail -1)" \
  '^   - K2 '

# 🔴 **K2 가 막는 것은 «정지 이미지»지 «잠깐 멈추는 클립»이 아니다** (2026-09-05 정정 ·
#    사용자 판정). 원문은 첫 컷의 `freezeOk` 를 **무조건** 닫았는데, 그러면 분명히 움직이는
#    클립도 잠깐 멈춤 하나로 무한 재굽기가 된다 — 실측: 미워 컷0 을 **여섯 번** 구웠고
#    매번 0.5초 안팎이 남았다. 정지(0.01~0.06)와 클립(3.9~20.9)은 자릿수가 다르다.
#    🔴 여기서만 진짜 클립 파일이 필요하다 — 위 시험들은 대본만 보고 판정하는 자리다.
if command -v ffmpeg >/dev/null; then
  echo "▶ K2 — 움직이는 첫 컷은 freezeOk 로 통과한다"
  mkclip() { # mkclip <이름> <움직임: live|still>
    local d="$TMP/$1"; mkdir -p "$d/clips"
    if [ "$2" = "live" ]; then
      ffmpeg -v error -y -f lavfi -i "testsrc=size=1080x1920:rate=30:duration=3" \
             -c:v libx264 -pix_fmt yuv420p "$d/clips/cut0.mp4" </dev/null
    else
      ffmpeg -v error -y -f lavfi -i "color=c=gray:size=1080x1920:rate=30:duration=3" \
             -c:v libx264 -pix_fmt yuv420p "$d/clips/cut0.mp4" </dev/null
    fi
    MUT="${3:-}" python3 - "$d" <<'PY'
import json, os, sys
d = {"meta": {"format": "F1"}, "cuts": [{"n": 0, "kind": "scene", "sec": 1.5}]}
meta, cuts = d["meta"], d["cuts"]
mut = os.environ.get("MUT", "")
if mut: exec(mut)
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False)
PY
    echo "$d"
  }
  FRZ='cuts[0]["freezeOk"]="사람이 보고 수용했다 — 분명히 움직인다"'
  R="$(mkclip k2_live live "$FRZ")"
  t "움직이는 첫 컷은 freezeOk 가 열린다" \
    "$(printf '%s' "$(run "$R")" | grep -c '^   - K2 ')" "^0$"
  t "열어 준 이유를 화면에 찍는다" "$(run "$R")" '🔺 K2 컷0 은 정지를 열어 뒀지만 \*\*실제로 움직인다\*\*'
  # 🔴 대조군 — **진짜 정지**면 freezeOk 로도 안 열린다(규칙의 뜻은 그대로다)
  R="$(mkclip k2_frozen still "$FRZ")"
  t "정지한 첫 컷은 freezeOk 로도 안 열린다" "$(run "$R")" 'K2 컷0 은 \*\*편의 첫 컷\*\*인데'
else
  echo "⏭ ffmpeg 이 없어 K2 «움직이는 첫 컷» 시험을 건너뜁니다"
fi

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
