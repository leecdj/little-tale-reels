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
echo "── 자르는 법 — 클릭·군더더기·머리꼬리 다듬기 (2026-09-13) ─────────"
# 🔴 왜 시험이 필요한가: 이 자리의 옛 코드는 **세 가지가 조용히 틀렸다** — `audioop` 이 없어
#    군더더기 제거가 한 번도 안 돌았고, `stop_periods=-1` 이 가운데 쉼을 먹었고, TTS 원본의
#    임펄스 클릭을 아무도 안 쟀다. 셋 다 exit 0 이었다. 그래서 파형으로 잰다 — 키·돈 없이.
CUTCHK="$(python3 - "$TMP" <<'PYC' 2>&1
import importlib.util, sys, math, wave, array, subprocess, pathlib
tmp = pathlib.Path(sys.argv[1])
spec = importlib.util.spec_from_file_location("g", "scripts/gen-voice-onetake.py")
g = importlib.util.module_from_spec(spec); sys.argv = ["x", "--help"]
try:
    spec.loader.exec_module(g)
except SystemExit:
    pass
sr = 24000
tone = lambda sec, amp=0.3, f=200: [amp * math.sin(2 * math.pi * f * i / sr) for i in range(int(sr * sec))]
sil = lambda sec: [0.0] * int(sr * sec)
def wr(p, x):
    a = array.array("h", [int(max(-1, min(1, v)) * 32767) for v in x])
    with wave.open(str(p), "wb") as f:
        f.setnchannels(1); f.setsampwidth(2); f.setframerate(sr); f.writeframes(a.tobytes())
out = []
# ① 군더더기 후보 — 남겨 둔 가장자리 무음 뒤의 «짧은 소리 + 무음»
h, t = g.edge_blobs(sil(0.02) + tone(0.10) + sil(0.10) + tone(0.80) + sil(0.06), sr)
out.append(("머리 군더더기 후보", h is not None and 0.15 < h < 0.25 and t is None))
h, t = g.edge_blobs(sil(0.02) + tone(0.80) + sil(0.06), sr)
out.append(("깨끗한 줄은 후보 없음", h is None and t is None))
h, t = g.edge_blobs(sil(0.02) + tone(0.40) + sil(0.10) + tone(0.80), sr)
out.append(("긴 머리는 말이다", h is None))
# ② 임펄스 클릭 — 2샘플 스파이크만 잡고 매끈한 파형은 안 잡는다
y = tone(1.0); out.append(("깨끗한 파형 클릭 0", g.impulse_clicks(y, sr) == []))
y[12000] += 0.6; y[12001] += 0.5
hits = g.impulse_clicks(y, sr); out.append(("스파이크 1개 @0.5초", len(hits) == 1 and abs(hits[0][0] - 0.5) < 0.002))
# ③ ffmpeg 체인 — 가운데 쉼은 남고 · 머리꼬리 무음은 KEEP 만큼 · 클릭은 사라진다
x = sil(0.5) + tone(0.4) + sil(0.35) + tone(0.4) + sil(0.5)
x[int(sr * 0.7)] += 0.6; x[int(sr * 0.7) + 1] += 0.5          # 말 한가운데 클릭
wr(tmp / "chain-in.wav", x)
trim = (f"silenceremove=start_periods=1:start_duration=0:start_threshold=-32dB:start_silence={g.KEEP_HEAD}:detection=peak,areverse,"
        f"silenceremove=start_periods=1:start_duration=0:start_threshold=-32dB:start_silence={g.KEEP_TAIL}:detection=peak,areverse")
subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(tmp / "chain-in.wav"), "-filter:a", f"{g.DECLICK},{trim}",
                "-c:a", "pcm_s16le", str(tmp / "chain-out.wav")], check=True)
z, _ = g.read_wav(tmp / "chain-out.wav")
loud, step = g.loud_track(z, sr)
runs = []; cur = loud[0]; n = 0
for v in loud:
    if v == cur: n += 1
    else: runs.append((cur, n * step / sr)); cur = v; n = 1
runs.append((cur, n * step / sr))
quiet_mid = [d for q, d in runs[1:-1] if not q]
out.append(("가운데 쉼이 남는다(0.35초)", any(0.30 <= d <= 0.40 for d in quiet_mid)))
out.append(("머리 무음 ≈ KEEP_HEAD", (not runs[0][0]) and abs(runs[0][1] - g.KEEP_HEAD) <= 0.015))
out.append(("꼬리 무음 ≈ KEEP_TAIL", (not runs[-1][0]) and abs(runs[-1][1] - g.KEEP_TAIL) <= 0.015))
out.append(("클릭이 사라진다", g.impulse_clicks(z, sr) == []))
out.append(("CUT_RECIPE 에 자르는 값이 다 들어간다",
            all(str(v) in g.CUT_RECIPE for v in (g.DECLICK, g.KEEP_HEAD, g.KEEP_TAIL, g.BOUNDARY_FADE, g.END_FADE))))
print("|".join(f"{k}={'Y' if v else 'N'}" for k, v in out))
PYC
)"
if printf '%s' "$CUTCHK" | grep -q "=N" || ! printf '%s' "$CUTCHK" | grep -q "=Y"; then
  ng "자르는 법이 틀렸습니다 — $CUTCHK"
else
  ok "클릭은 걷히고 · 가운데 쉼은 남고 · 머리꼬리 무음은 KEEP 만큼이고 · 군더더기 후보와 스파이크를 잰다"
fi
# 🔴 audioop 은 Python 3.13 에서 사라졌다 — 다시 기대면 그 자리가 조용히 죽는다
if grep -q "import audioop" scripts/gen-voice-onetake.py; then
  ng "audioop 을 다시 씁니다 — Python 3.13+ 에 없어 그 갈래가 조용히 안 돕니다"
else
  ok "audioop 에 기대지 않는다 (wave+array)"
fi

echo "── 말 빠르기(pace · ADR-0376) ───────────────────────"
out="$(run --plan)"; rc=$?
# 🔴 2026-09-13 23:49 — 세 목소리 다 pace 를 껐다(자라고하면 조건 · 지시 없이 base×배수). 그래서 --plan 의 명목 속도는
#    역할 배수다. pace 를 다시 켜면 그 화자만 1.0 으로 돌아온다(acting-direction.nominal_speed).
# 🔴 **1.4배 → 1.12배** (2026-09-23 에 이 줄을 고친다 · 값은 2026-09-20 에 바뀌었다).
#    1.4 는 «기준 1.25 × 아이 배수 1.12» 였다. 사장님이 기준을 1.25 → 1.11 → **1.00** 으로
#    두 번 내리셨고(「속도가 너무 빠른거같에서」 · 09-20 저녁), **역할 배수는 일부러 안
#    건드렸다** — 그 상대값은 따로따로 받은 결정이라서다(`brand/acting-map.json._speed_history`).
#    그래서 명목 속도는 이제 배수 그대로 1.12 다. 표는 그날 바뀌었는데 이 줄만 안 따라와
#    **머지된 채로 빨갛게** 있었다. 기준이 또 움직이면 여기도 같이 움직인다.
if [ "$rc" -eq 0 ] && printf '%s' "$out" | grep -q "child.*속도=1.12배"; then
  ok "pace 가 꺼진 화자는 --plan 에서 역할 배수(1.12배)다 (지시가 아니라 배속이 속도를 만든다 · 자라고하면 조건)"
else
  ng "아이의 명목 속도가 1.12배가 아닙니다"; printf '%s\n' "$out" | sed 's/^/      /'
fi
SIGCHK="$(python3 - <<'PYS'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("g", "scripts/gen-voice-onetake.py")
g = importlib.util.module_from_spec(spec); sys.argv = ["x", "--help"]
try:
    spec.loader.exec_module(g)
except SystemExit:
    pass
a = g.ledger_sig("ONETAKE|Kore|1.04|cut2-x|abc123|안녕 세상")
b = g.ledger_sig("ONETAKE|Kore|1.0|cut2-x|abc123|안녕 세상")
c = g.ledger_sig("ONETAKE|Kore|1.0|cut2-y|abc123|안녕 세상")
print("same" if a == b else "diff", "recipe" if b != c else "same", g.ledger_sig("bad") is None)
PYS
)"
if [ "$SIGCHK" = "same recipe True" ]; then
  ok "원장 «그대로» 판정은 실효 atempo 칸을 빼고 견준다 (자르는 법·테이크·자막은 본다)"
else
  ng "원장 지문 비교가 틀렸습니다 — $SIGCHK"
fi

echo "── TTS 엔진 스위치 (2026-09-13) ─────────────────────"
out="$(VOICE_ENGINE=typecast python3 scripts/gen-voice-onetake.py "$TMP/folder" --plan 2>&1)"
if printf '%s' "$out" | grep -q "엔진=typecast" && printf '%s' "$out" | grep -q "보이스=tc:"; then
  ok "VOICE_ENGINE=typecast 면 --plan 이 제품 배우(tc:)를 보여 준다"
else
  ng "typecast 엔진이 --plan 에 안 잡힙니다"; printf '%s\n' "$out" | sed 's/^/      /'
fi
out="$(VOICE_ENGINE=gemini python3 scripts/gen-voice-onetake.py "$TMP/folder" --plan 2>&1)"
if printf '%s' "$out" | grep -q "엔진=gemini"; then
  ok "VOICE_ENGINE=gemini 면 옛 경로가 그대로 산다 (되돌릴 길)"
else
  ng "gemini 경로로 못 돌아갑니다"; printf '%s\n' "$out" | sed 's/^/      /'
fi
out="$(python3 scripts/gen-voice-onetake.py "$TMP/folder" --plan 2>&1)"
if printf '%s' "$out" | grep -q "엔진=gemini"; then
  ok "기본 엔진은 gemini 다 (Typecast 는 청음으로 기각 · ADR-0380 rejected)"
else
  ng "기본 엔진이 gemini 가 아닙니다 — 사용자 「목소리는 기본 거 유지」"; printf '%s\n' "$out" | sed 's/^/      /'
fi
if grep -q "TYPECAST_API_KEY" scripts/gen-voice-onetake.py && ! grep -q "wonder-words-ai/.env" scripts/gen-voice-onetake.py; then
  ok "typecast 키는 마케팅 .env 만 본다 (제품 키 폴백 없음)"
else
  ng "typecast 키 규율이 어긋났습니다"
fi

echo "── 이어 붙은 조각 (CONTIG · 2026-09-13) ─────────────────"
# 🔴 왜 시험이 필요한가: 「나 나나를」의 뿌리는 «잘라서 다시 놓기»였다. 조각 가장자리가 격자에 안 맞으면
#    합성이 한 프레임을 잘라 같은 병이 작게 돌아오고, 조각 합이 구간을 못 덮으면 끝소리가 잘린다.
CTG="$(python3 - <<'PYG'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("g", "scripts/gen-voice-onetake.py")
g = importlib.util.module_from_spec(spec); sys.argv = ["x", "--help"]
try:
    spec.loader.exec_module(g)
except SystemExit:
    pass
e = g.slice_edges([1.234, 2.5, 2.51], 0.2, 4.0, 1.1)
ok = [e[0] == 0.0, all(abs(x * 30 - round(x * 30)) < 0.02 for x in e),   # 3자리 반올림 안에서 격자에 맞는다(합성 grid() 와 같은 정밀도)
      all(e[i + 1] > e[i] for i in range(len(e) - 1)), e[-1] >= (4.0 - 0.2) / 1.1 - 1e-9, len(e) == 5,
      "contig" in g.CUT_RECIPE, g.CONTIG is True]
print("|".join("Y" if v else "N" for v in ok))
PYG
)"
if [ "$CTG" = "Y|Y|Y|Y|Y|Y|Y" ]; then
  ok "조각 가장자리는 0 에서 시작·격자(1/30)에 맞고·단조 증가·구간을 덮는다 · 지문에 contig 가 있다"
else
  ng "조각 가장자리 계산이 틀렸습니다 — $CTG"
fi
# fit-to-voice 는 .contig.json 의 줄을 파일 길이 그대로 자리로 쓴다 (숨·최소자리 없음)
mkdir -p "$TMP/ctg/voice"
python3 - "$TMP/ctg" <<'PYF'
import json, sys, pathlib, subprocess
d = pathlib.Path(sys.argv[1])
(d / "storyboard.json").write_text(json.dumps({"meta": {"title": "x", "voiced": True, "speaker": "child"},
    "cuts": [{"n": 0, "kind": "scene", "sec": 2.5, "vo": ["첫 줄", "둘"], "voSec": [1.3, 1.2]}]}, ensure_ascii=False), encoding="utf-8")
for lid, sec in (("0-0", 1.2), ("0-1", 0.7)):
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "lavfi", "-t", str(sec), "-i", "anullsrc=r=24000:cl=mono", "-c:a", "libmp3lame", str(d / "voice" / f"v-{lid}.mp3")], check=True)
(d / "voice" / ".contig.json").write_text(json.dumps({"0-0": 1.2, "0-1": 0.7}), encoding="utf-8")
PYF
out="$(python3 scripts/fit-to-voice.py "$TMP/ctg" --dry 2>&1)"
if printf '%s' "$out" | grep -q "컷0 .*→  1\.90초"; then
  ok "fit-to-voice: 이어 붙은 조각은 자리 = 조각 길이 (1.2 + 0.7 = 1.90 · 숨 0 · 0.7 은 최소자리 0.9 로 안 늘린다)"
else
  ng "fit-to-voice 가 조각에 숨·최소자리를 얹습니다"; printf '%s\n' "$out" | sed 's/^/      /'
fi

echo "── 두 번 읽은 테이크 (2026-09-13 · 동생만좋아하잖아 엄마 「동생은 아기잖아」) ─────"
# 🔴 왜: 한 줄짜리 화자 구간을 Gemini 가 두 번 읽었는데 줄 유사도(0.6)는 통과했고, 이어 붙은 조각은
#    4.4초를 통째로 자리로 잡아 클립 예산(3.0초)을 터뜨렸다. 조각이 아니라 «테이크»를 버려야 한다.
DBL="$(python3 - <<'PYD'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("g", "scripts/gen-voice-onetake.py")
g = importlib.util.module_from_spec(spec); sys.argv = ["x", "--help"]
try:
    spec.loader.exec_module(g)
except SystemExit:
    pass
ok = [g.doubled_read("동생은 아기잖아.", "동생은 애기잖아 동생은 애기잖아") is True,     # 두 번 읽음 → 잡는다
      g.doubled_read("동생은 아기잖아.", "동생은 애기잖아") is False,                # 한 번 → 통과
      g.doubled_read("1위는", "1위는 약해 보일까 봐요") is False,                    # 길지만 뒷절반이 딴 말 → 통과(다음 줄 검사 몫)
      g.doubled_read("", "무엇이든") is False]
print("|".join("Y" if v else "N" for v in ok))
PYD
)"
if [ "$DBL" = "Y|Y|Y|Y" ]; then
  ok "두 번 읽은 테이크만 잡는다 (한 번·다음 줄 섞임·빈 자막은 안 잡는다)"
else
  ng "doubled_read 판정이 틀렸습니다 — $DBL"
fi

echo "── 문장 조립 (Typecast · 2026-09-13) ─────────────────"
# 🔴 왜: 자막 조각을 문장처럼 읽어 조각마다 끝을 올렸다. 같은 컷 = 한 문장(줄 경계 = 쉼표) · 컷 끝 = 마침표(자문형도 — 말줄임은 끝음을 끈다).
SNT="$(python3 - <<'PYS'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("g", "scripts/gen-voice-onetake.py")
g = importlib.util.module_from_spec(spec); sys.argv = ["x", "--help"]
try:
    spec.loader.exec_module(g)
except SystemExit:
    pass
text, spans = g.tc_sentences([("1-0", "엄마한테는 그냥"), ("1-1", "혼자 놀았다고 했어"), ("4-0", "인사해야 되나"), ("4-1", "다가가면 되나"), ("6-0", '"동생은 아기잖아."')])
ok = [text.split("\n")[0] == "엄마한테는 그냥, 혼자 놀았다고 했어.",   # 줄 경계 = 쉼표 · 컷 끝 = 마침표
      text.split("\n")[1] == "인사해야 되나, 다가가면 되나.",         # 자문형도 마침표(말줄임 없음)
      text.split("\n")[2] == "동생은 아기잖아.",                     # 따옴표는 떼고, 있던 마침표는 그대로
      "..." not in text and "…" not in text,
      spans == [(0, 2), (2, 5), (5, 7), (7, 9), (9, 11)] and len(text.split()) == 11,   # 낱말 번호가 타임스탬프 words 와 1:1
      g.TAIL_MAX == 0.28]
print("|".join("Y" if v else "N" for v in ok))
PYS
)"
if [ "$SNT" = "Y|Y|Y|Y|Y|Y" ]; then
  ok "문장 조립: 같은 컷 = 한 문장 · 줄 경계 쉼표 · 컷 끝 마침표(자문형도) · 낱말 번호 1:1 · 끝음 상한 0.28"
else
  ng "tc_sentences 가 틀렸습니다 — $SNT"
fi

echo "── 문장별 굽기 조립 (Typecast sentences · 2026-09-13) ─────────────────"
# 🔴 왜: 문장마다 따로 굽고 사이 쉼은 우리가 넣는다. 시각(words·chars)이 이어 붙인 자리로 옮겨져야 줄 자리가 맞는다.
ASM="$(python3 - <<'PYA'
import importlib.util, sys, array
spec = importlib.util.spec_from_file_location("g", "scripts/gen-voice-onetake.py")
g = importlib.util.module_from_spec(spec); sys.argv = ["x", "--help"]
try:
    spec.loader.exec_module(g)
except SystemExit:
    pass
sr = 24000
p1 = array.array("h", [1000] * sr)            # 1.0초 소리
p2 = array.array("h", [1000] * (sr // 2))     # 0.5초 소리
w1 = [{"text": "가", "start": 0.0, "end": 0.4}, {"text": "나.", "start": 0.5, "end": 0.9}]
w2 = [{"text": "다.", "start": 0.0, "end": 0.4}]
pcm, W, C = g.tc_assemble([(p1, w1, [], 0.95), (p2, w2, [], 0.45)], 0.3, sr)
n1 = int(0.95 * sr) + int(0.03 * sr); n2 = int(0.45 * sr) + int(0.03 * sr); gap = int(0.3 * sr)
ok = [len(pcm) == n1 + gap + n2,                       # 자른 자리 + 쉼 + 자른 자리
      W[2]["start"] == round(n1 / sr + gap / sr, 3),   # 둘째 문장 시각이 (첫 문장 길이 + 쉼)만큼 밀렸다
      all(pcm[i] == 0 for i in range(n1, n1 + gap)),   # 쉼은 무음
      g.TAIL_MAX_SENT == 0.50,
      g._tc_cut_after(array.array("h", [1000] * (sr // 2) + [0] * (sr // 2)), 0.4, sr) <= 0.52]   # 소리 끝 뒤 첫 무음 창
print("|".join("Y" if v else "N" for v in ok))
PYA
)"
if [ "$ASM" = "Y|Y|Y|Y|Y" ]; then
  ok "문장별 조립: 자른 자리 + 쉼 + 다음 문장 · 시각이 밀린다 · 쉼은 무음 · 소리 끝에서 자른다"
else
  ng "tc_assemble 이 틀렸습니다 — $ASM"
fi


echo "── 속마음만 더 당긴다 (2026-09-30 · ADR-0548 D5) ─────────────────"
OUT="$(python3 - <<'PACE_EOF'
import importlib.util, json, pathlib, subprocess, tempfile
s = importlib.util.spec_from_file_location("g", "scripts/gen-voice-onetake.py")
g = importlib.util.module_from_spec(s); s.loader.exec_module(g)
d = pathlib.Path(tempfile.mkdtemp()); (d / "voice").mkdir()
def mk(name, sec):
    subprocess.run(["ffmpeg","-v","error","-y","-f","lavfi","-i",
                    f"sine=frequency=440:duration={sec}","-c:a","libmp3lame","-q:a","2",
                    str(d/"voice"/name)], check=True)
mk("v-1-0.mp3", 2.0)   # 대사 줄 (voWho 있음)  — 그대로여야 한다
mk("v-3-0.mp3", 2.0)   # 속마음 줄            — 더 당겨야 한다
sb = {"cuts": [{"n": 1, "vo": ["대사"], "voWho": ["child"]},
               {"n": 3, "vo": ["속마음"]}]}
g.pace_inner(sb, d)
def dur(p):
    r = subprocess.run(["ffprobe","-v","error","-show_entries","format=duration",
                        "-of","csv=p=0",str(p)], capture_output=True, text=True)
    return float(r.stdout.strip())
say, inner = dur(d/"voice"/"v-1-0.mp3"), dur(d/"voice"/"v-3-0.mp3")
print("SAY", round(say, 2))
print("INNER_SHORTER", inner < say - 0.05)
print("RATIO_OK", abs(say / inner - g.INNER_PACE) < 0.03)
print("PACE", round(g.INNER_PACE, 4))
PACE_EOF
)"
chk(){ if echo "$OUT" | grep -q "^$2$"; then ok "$1"; else ng "$1 — 받음: $(echo "$OUT" | grep "^${2%% *}" || echo 없음)"; fi }
chk "대사 줄은 안 건드린다"          "SAY 2.0"
chk "속마음 줄이 짧아진다"           "INNER_SHORTER True"
chk "당긴 배수가 INNER_PACE 와 같다" "RATIO_OK True"
chk "최종 1.2배가 되는 배수다"       "PACE 1.0714"

# 🔴 **두 번 걸면 두 번 빨라진다** (2026-10-01 실측 · 사장님 「속도가 왜 이렇게 빨라진 거지」)
#    `pace_inner` 가 `voice/v-*.mp3` 를 제자리에서 덮어쓰는데, 대본이 안 바뀌면 이 스크립트가
#    원테이크를 다시 안 뜬다(«원테이크 그대로»). 그러면 **이미 당긴 파일을 또 당긴다.**
#    실측: 같은 폴더에 두 번 돌리자 1.256 → 1.181 → 1.113초 — 매 실행 6%씩 복리다.
#    한 편을 만들며 네 번 돌아 **약 1.3배 빠른 소리**가 나갔고 아무것도 실패하지 않았다.
echo "▶ 같은 폴더에 두 번 돌려도 더 안 빨라진다 (복리 금지)"
OUT="$(python3 - <<'IDPY' 2>&1
import importlib.util as u, pathlib, tempfile, shutil, subprocess, json, sys
spec = u.spec_from_file_location("gv", "scripts/gen-voice-onetake.py")
gv = u.module_from_spec(spec)
sys.argv = ["gen-voice-onetake.py"]
try: spec.loader.exec_module(gv)
except SystemExit: pass

d = pathlib.Path(tempfile.mkdtemp())
(d/"voice").mkdir()
# 무음 mp3 두 개 — 하나는 속마음(1-0), 하나는 대사(2-0)
for lid in ("1-0", "2-0", "say"):   # 🔴 say = 커튼 뒤 «엄마 한마디»(meta.parentLine)
    subprocess.run(["ffmpeg","-v","error","-y","-f","lavfi","-i","anullsrc=r=44100:cl=mono",
                    "-t","2.0","-c:a","libmp3lame","-q:a","2",str(d/"voice"/f"v-{lid}.mp3")],check=True)
sb = {"cuts":[{"n":1,"vo":["속마음 한 줄"]},
              {"n":2,"vo":['"대사 한 줄"'],"voWho":"child"}]}
dur = lambda lid: float(subprocess.run(["ffprobe","-v","error","-show_entries","format=duration",
      "-of","csv=p=0",str(d/"voice"/f"v-{lid}.mp3")],capture_output=True,text=True).stdout)
t0 = dur("1-0"); s0 = dur("2-0")
gv.pace_inner(sb, d); t1 = dur("1-0")
gv.pace_inner(sb, d); t2 = dur("1-0")
gv.pace_inner(sb, d); t3 = dur("1-0")
print("FIRST_SHORTENS", t1 < t0 - 0.05)
print("SECOND_NOOP", abs(t2 - t1) < 0.01)
print("THIRD_NOOP", abs(t3 - t1) < 0.01)
print("SAY_UNTOUCHED", abs(dur("2-0") - s0) < 0.01)
print("MARKER", (d/"voice"/".paced.json").is_file())
# 🔴 **엄마 한마디는 속마음이 아니다** (2026-10-01 · 사장님 「엄마말 한마디가 … 왜 이렇게 빨라진 거지」)
#    `v-say.mp3` 는 lid 가 `say` 라 «대사 줄» 집합(`{컷}-{줄}`)에 안 들어간다. 그래서 옛 판은
#    그걸 **속마음으로 세고 1.071배 당겼다** — 엄마가 소리 내어 하는 말에 머릿속 생각 속도가 걸렸다.
print("SAY_LINE_UNTOUCHED", abs(dur("say") - 2.0) < 0.01)
shutil.rmtree(d, ignore_errors=True)
IDPY
)"
chk "첫 실행은 당긴다"                 "FIRST_SHORTENS True"
chk "두 번째 실행은 아무것도 안 한다"    "SECOND_NOOP True"
chk "세 번째도 그대로다"               "THIRD_NOOP True"
chk "대사 줄은 손대지 않는다"           "SAY_UNTOUCHED True"
chk "걸었다는 것을 파일로 남긴다"        "MARKER True"
chk "엄마 한마디(v-say)는 안 당긴다"     "SAY_LINE_UNTOUCHED True"


# ── --say-only. 엄마 한 마디만 굽는다 ── (2026-10-01 · ADR-0587)
#
# 🔴 왜 — `meta.parentLine` 은 커튼 뒤 엄마 목소리 한 줄인데 **음성 단계(승인 뒤)**에
#    생겨서 사장님이 완성본에서 처음 들으셨다. 그때 고치면 길이가 바뀌고, 길이가
#    바뀌면 fit-to-voice·프레임·합성이 다 따라 움직인다.
# 🔴 **아이 줄을 안 건드리는지**가 이 깃발의 전부다 — 건드리면 승인받은 소리가
#    조용히 바뀐다. `--plan` 으로 재면 TTS 를 한 번도 안 부른다.
echo "▶ --say-only (ADR-0587)"
_SO_D=output/drafts/2026-10-17-오분만
_so(){ python3 scripts/gen-voice-onetake.py "$_SO_D" ${1:-} --plan 2>&1 | grep -cE '^  (child|teacher|parent)	'; }
_so_who(){ python3 scripts/gen-voice-onetake.py "$_SO_D" --say-only --plan 2>&1 | grep -E '^  [a-z]+	' | cut -f1 | tr -d ' '; }
if [ "$(_so)" -ge 2 ]; then ok "보통은 화자 구간이 여럿이다"; else ng "보통은 화자 구간이 여럿이다 — 받음 $(_so)"; fi
if [ "$(_so --say-only)" = 1 ]; then ok "🔴 --say-only 는 구간이 하나로 줄어든다"; else ng "--say-only 가 구간을 안 줄였다 — 받음 $(_so --say-only)"; fi
if [ "$(_so_who)" = "parent" ]; then ok "남는 구간이 parent 다 (아이가 아니다)"; else ng "남는 구간이 parent 가 아니다 — 받음 $(_so_who)"; fi

# 🔴 **원장을 지우지 않는가** — 2026-10-01 실측 사고.
#    `--say-only` 가 `segs` 를 거르자 `all_lids` 가 `{say}` 하나가 되어 원장을 그
#    한 줄만 남기고 쳐냈다(mp3 8개 · 원장 1개 → ship-check 가 「자막과 음성이 다른
#    문장이다」로 무너졌다). 🔴 2073행 주석이 **그 사고를 미리 적어 뒀는데**
#    (「구간이 «자기 줄»만 남기면 … 원장이 마지막 구간만 남는다」· ADR-0047)
#    같은 자리를 다른 문으로 다시 밟았다. 그래서 여기서 **수로** 못 박는다.
_SO_T="$(mktemp -d)/ep"; mkdir -p "$_SO_T"
cp output/drafts/2026-10-17-오분만/storyboard.json "$_SO_T/"
cp -R output/drafts/2026-10-17-오분만/voice "$_SO_T/"
_SO_BEFORE="$(python3 -c "import json,io,sys;print(len(json.load(io.open(sys.argv[1],encoding='utf-8'))))" "$_SO_T/voice/.lines.json")"
python3 scripts/gen-voice-onetake.py "$_SO_T" --say-only >/dev/null 2>&1 || true
_SO_AFTER="$(python3 -c "import json,io,sys;print(len(json.load(io.open(sys.argv[1],encoding='utf-8'))))" "$_SO_T/voice/.lines.json")"
if [ "$_SO_BEFORE" -gt 3 ]; then ok "표본 원장이 멀쩡하다 ($_SO_BEFORE줄)"
else ng "표본 원장이 이미 깨졌다 ($_SO_BEFORE줄) — 이 시험이 아무것도 못 잰다"; fi
if [ "$_SO_AFTER" = "$_SO_BEFORE" ]; then ok "🔴 --say-only 가 원장을 안 지운다 ($_SO_BEFORE→$_SO_AFTER)"
else ng "원장이 줄었다 $_SO_BEFORE→$_SO_AFTER — all_lids 를 거르기 전에 잡아라"; fi
rm -rf "$(dirname "$_SO_T")"

echo "합계: ✓ $PASS  ✗ $FAIL"
[ "$FAIL" -eq 0 ]
