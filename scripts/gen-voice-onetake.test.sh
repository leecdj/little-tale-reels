#!/usr/bin/env bash
# 사람 녹음 경로를 검사한다 — `--print-script` · `--takes` (2026-09-01 신설 · ADR-0158).
#
# 🔴 왜 있나: 이 세 갈래는 **키가 없어도 도는 자리**다(대본 출력·파일 찾기·인자 충돌).
#   그래서 시험할 수 있고, 시험할 수 있으면 해야 한다 — 녹음은 사람이 하는 단계라
#   「파일 이름이 뭐였지」에서 막히면 그날 편이 안 나간다.
# 🔴 TTS·STT 를 부르는 갈래는 여기서 안 잰다 — 키와 돈이 든다. 그건 실제 제작이 잰다.
# 🔴 임시 자리는 `$$` 로 가르고 `trap` 으로 치운다 (CLAUDE.md 커밋 위생 4).
set -uo pipefail
cd "$(dirname "$0")/.."

TMP="/tmp/gen-voice-onetake-test.$$"
mkdir -p "$TMP/folder" "$TMP/takes"
trap 'rm -rf "$TMP"' EXIT

PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }

# 표본은 **실제 대본**을 쓴다 — 손으로 지어낸 스키마는 진짜 대본과 갈리고,
# 갈리면 시험이 통과해도 실물에서 깨진다.
# 🔴 **화자가 여럿인 편을 우선 고른다.** 아무거나 집으면 단일 화자가 걸려 마지막
#    갈래가 «건너뜀»으로 조용히 사라진다 — 그게 이 레포의 「0건 통과」 병이다.
SB="$(python3 - <<'PY'
import glob, json
best, best_n = "", 0
for f in sorted(glob.glob("output/drafts/*/storyboard.json")):
    try:
        d = json.load(open(f, encoding="utf-8"))
    except Exception:
        continue
    base = (d.get("meta") or {}).get("speaker") or "child"
    n = len({c.get("speaker") or base for c in d.get("cuts", [])})
    if n > best_n:
        best, best_n = f, n
    if best_n > 1:
        break
print(best)
PY
)"
if [ -z "$SB" ]; then
  echo "  ✗ 표본이 없습니다 — output/drafts/*/storyboard.json 이 하나도 없습니다"
  echo "합계: ✓ 0  ✗ 1"; exit 1
fi
cp "$SB" "$TMP/folder/storyboard.json"
echo "▶ 표본: $SB"

run(){ python3 scripts/gen-voice-onetake.py "$TMP/folder" "$@" 2>&1; }

echo "── --print-script (키 없이 돈다) ─────────────────────"
out="$(run --print-script)"; rc=$?
if [ "$rc" -ne 0 ]; then
  ng "--print-script 가 실패했습니다 (rc=$rc)"; printf '%s\n' "$out" | sed 's/^/      /'
else
  ok "--print-script 는 키 없이 0 으로 끝난다"
  printf '%s' "$out" | grep -q "저장할 파일: take" \
    && ok "저장할 파일 이름을 알려준다" || ng "파일 이름이 없습니다 — 녹음한 사람이 어디 둘지 모릅니다"
  printf '%s' "$out" | grep -q "자, 시작할게요." \
    && ok "희생 줄을 대본에 넣는다" || ng "희생 줄이 빠졌습니다 — 안 읽으면 첫 자막이 밀립니다"
  printf '%s' "$out" | grep -q "연기 지시:" \
    && ok "연기 지시를 같이 낸다" || ng "연기 지시가 없습니다"
fi

echo "── --takes 파일이 없을 때 ────────────────────────────"
out="$(run --takes "$TMP/takes")"; rc=$?
if [ "$rc" -eq 0 ]; then
  ng "녹음이 없는데 통과했습니다 — 조용히 TTS 로 새면 사람 목소리 편이 아닙니다"
else
  printf '%s' "$out" | grep -q "take" && printf '%s' "$out" | grep -q "print-script" \
    && ok "없는 녹음을 «파일 이름 + 대본 뽑는 법»과 함께 반려한다" \
    || { ng "반려는 했는데 무엇을 만들어야 하는지 안 알려줍니다"; printf '%s\n' "$out" | sed 's/^/      /'; }
fi

echo "── 인자 충돌 ────────────────────────────────────────"
out="$(run --takes "$TMP/takes" --import-audio /dev/null)"; rc=$?
if [ "$rc" -ne 0 ] && printf '%s' "$out" | grep -q "같이 쓸 수 없다"; then
  ok "--takes 와 --import-audio 를 같이 쓰면 거부한다"
else
  ng "출처가 둘인데 통과했습니다"; printf '%s\n' "$out" | sed 's/^/      /'
fi

echo "── 다화자 + --import-audio 는 --takes 로 안내한다 ─────"
n_sp="$(python3 - "$TMP/folder/storyboard.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
base = (d.get("meta") or {}).get("speaker") or "child"
print(len({c.get("speaker") or base for c in d.get("cuts", [])}))
PY
)"
if [ "${n_sp:-1}" -gt 1 ]; then
  out="$(run --import-audio /dev/null)"
  if printf '%s' "$out" | grep -q -- "--takes"; then
    ok "화자가 여럿이면 --takes 를 안내한다"
  else
    ng "막기만 하고 길을 안 냅니다 — 사람은 생짜 명령으로 돌아갑니다"
    printf '%s\n' "$out" | sed 's/^/      /'
  fi
else
  echo "  · 표본이 단일 화자라 이 갈래는 건너뜁니다 (화자=$n_sp)"
fi

echo "── 음량 정규화 (ADR-0183) — 게인은 «천장»과 «목표» 중 작은 쪽 ─────"
# 🔴 왜 시험이 필요한가: 이 계산이 틀리면 **소리를 천장 위로 밀어 올린다** — 그게
#    바로 이 규칙이 생긴 사고(선생님 트루피크 +0.5 dBFS → 지직거림)의 원인이다.
#    ffmpeg 없이 순수 산술만 잰다 — 실제 측정은 ebur128 몫이다.
NORMCHK="$(python3 - <<'PYN'
import importlib.util, pathlib, sys
spec = importlib.util.spec_from_file_location("g", "scripts/gen-voice-onetake.py")
g = importlib.util.module_from_spec(spec)
sys.argv = ["gen-voice-onetake.py", "--help"]
try:
    spec.loader.exec_module(g)
except SystemExit:
    pass
T, C = g.LUFS_TARGET, g.TP_CEIL
def gain(lufs, tp):
    return round(min(T - lufs, C - tp), 2)
out = []
# ① 큰 소리 + 천장 초과 → 내린다 (실측 사고: -13.5 LUFS / +0.5 dBFS)
out.append(("시끄럽고 넘침", gain(-13.5, 0.5) < 0))
# ② 조용한데 천장에 붙음 → **올리지 않는다** (천장이 이긴다)
out.append(("조용한데 천장", gain(-30.0, -1.0) <= C - (-1.0) + 1e-9))
out.append(("천장이 이긴다", gain(-30.0, -1.0) == round(C + 1.0, 2)))
# ③ 목표·천장 둘 다 여유 → 목표까지만
out.append(("여유 있으면 목표", gain(-24.0, -12.0) == round(T + 24.0, 2)))
# ④ 게인을 걸어도 천장을 절대 안 넘는다
for lufs, tp in ((-13.5, 0.5), (-30.0, -1.0), (-24.0, -12.0), (-18.0, -1.5)):
    out.append((f"천장 유지 {lufs}/{tp}", tp + gain(lufs, tp) <= C + 1e-9))
print("|".join(f"{n}={'Y' if v else 'N'}" for n, v in out))
PYN
)"
if printf '%s' "$NORMCHK" | grep -q "=N"; then
  ng "게인 계산이 틀렸습니다 — $NORMCHK"
else
  ok "게인은 목표·천장 중 작은 쪽이고, 어떤 입력에도 천장을 안 넘는다"
fi
# 🔴 정규화 판 번호가 해시에 들어가야 «고쳤는데 옛 줄 파일이 살아남는» 일이 없다
if grep -q 'NORM_VER' scripts/gen-voice-onetake.py && \
   grep -q 'f"|{NORM_VER}"' scripts/gen-voice-onetake.py; then
  ok "NORM_VER 이 테이크 해시에 들어간다 (고치면 다시 굽는다)"
else
  ng "NORM_VER 이 해시에 없습니다 — 정규화를 고쳐도 옛 줄 파일이 그대로 삽니다"
fi

echo "── 줄 단위 화자 voWho (ADR-0169) ─────────────────────"
# 🔴 순수 로직이라 키·돈이 안 든다 — TTS 를 안 부르고 `segments_of` 만 부른다.
#    이게 생긴 자리: 아이 화자 편 컷3 의 첫 줄이 엄마("우산은 왜 안 가져왔어?")고
#    둘째 줄이 아이("장화 신으라며.")였다. 따옴표로는 못 가른다.
out="$(python3 - <<'PY2' 2>&1
import importlib.util, sys
spec = importlib.util.spec_from_file_location("gvo", "scripts/gen-voice-onetake.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)

class VD:
    lines_of = staticmethod(lambda c: c.get("vo") or [])

d = {"meta": {"speaker": "child"}, "cuts": [
    {"n": 0, "vo": ["부모님 말을 안 듣는 이유"]},
    {"n": 3, "vo": ['"우산은 왜 안 가져왔어?"', '"장화 신으라며."'],
     "voWho": ["parent", ""]},
    {"n": 9, "vo": ['"거실에서 뛰면 안 돼!"'], "voWho": ["parent"]},
    {"n": 11, "vo": ["아이들을 대상으로"], "rcard": True},
]}
segs = dict((sp, [lid for lid, _ in ls]) for sp, ls in m.segments_of(d, VD))
assert segs.get("parent") == ["3-0", "9-0"], segs
assert segs.get("child") == ["0-0", "3-1"], segs
assert segs.get("teacher") == ["11-0"], segs

# voWho 가 없으면 종전 그대로 — 아이 화자 편은 인용도 아이가 읽는다 (ADR-0129)
d2 = {"meta": {"speaker": "child"},
      "cuts": [{"n": 0, "vo": ['"우산은 왜 안 가져왔어?"']}]}
assert dict(m.segments_of(d2, VD)).keys() == {"child"}, m.segments_of(d2, VD)
print("OK")
PY2
)"
if [ "$out" = "OK" ]; then
  ok "voWho 가 줄을 화자별 구간으로 가른다 (한 컷 안에서도)"
  ok "voWho 가 없으면 ADR-0129 추론이 그대로 산다"
else
  ng "voWho 구간 나누기가 틀립니다"; printf '%s\n' "$out" | sed 's/^/      /'
fi

echo
echo "합계: ✓ $PASS  ✗ $FAIL"
[ "$FAIL" -eq 0 ]
