#!/usr/bin/env bash
# lipsync-align.test.sh — 입↔소리 정렬 도구의 짝 시험
#
# 🔴 무엇을 지키나: 이 도구의 판정이 틀리면 **아무것도 안 터진다.** 클립 파일은 멀쩡히
#    있고 합성도 성공하며, 어긋난 입은 사람이 완성본을 봐야만 보인다(CLAUDE.md §9).
#    그래서 «재는 자» 자체를 시험한다.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PY="${PYTHON:-python3}"
OK=0; NG=0
t() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; OK=$((OK+1));
      else echo "  ✗ $1"; echo "      기대: $3"; echo "      받음: $2"; NG=$((NG+1)); fi }

M=$("$PY" - <<'PY'
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("la", "scripts/lipsync-align.py")
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
out = {}

def env(pairs, win=0.02):
    """[(시작, 끝, dB)] → 포락선."""
    e, t = [], 0.0
    for (a, b, db) in pairs:
        while t < b - 1e-9:
            e.append((round(t, 3), db)); t += win
    return e

# ── ① 말 구간을 뽑는다 · 짧은 잡음은 버린다 ──────────────────────
e = env([(0.0, 0.5, -10.0), (0.5, 1.0, -60.0), (1.0, 1.6, -12.0)])
out["two_spans"] = [[round(x, 2) for x in s] for s in m.spans(e, 0)]

# ② 짧은 숨(0.06초)은 한 마디 안으로 합친다
e2 = env([(0.0, 0.4, -10.0), (0.4, 0.46, -60.0), (0.46, 1.0, -10.0)])
out["merged_breath"] = len(m.spans(e2, 0))

# ③ 줄 수를 주면 **제일 짧은 쉼부터** 합쳐 그 수에 맞춘다
e3 = env([(0.0, 0.3, -10.0), (0.3, 0.5, -60.0), (0.5, 0.8, -10.0),
          (0.8, 1.4, -60.0), (1.4, 1.8, -10.0)])
out["forced_two"] = len(m.spans(e3, 2))
out["free_three"] = len(m.spans(e3, 0))

# ④ 잡음(0.04초)은 «말»로 안 센다 — MIN_SPAN 아래
e4 = env([(0.0, 0.04, -10.0), (0.04, 0.6, -60.0), (0.6, 1.2, -10.0)])
out["noise_dropped"] = len(m.spans(e4, 0))

# ⑤ 쉼 배수 상한 — 넘치는 몫은 **앞 토막**이 진다 (사장님 판정: 늘린 쉼이 걸린다)
segs = [(0.0, 1.0, 1.0, "말1"), (1.0, 1.1, 0.5, "쉼1"), (1.1, 2.0, 0.9, "말2")]
cl = m.clamp_gaps(segs)
out["gap_capped"] = round(cl[1][2], 3)          # 0.1 * GAP_MAX(2.0) = 0.2
out["prev_absorbs"] = round(cl[0][2], 3)        # 1.0 + (0.5-0.2) = 1.3

# ⑥ 앞머리의 «말 아닌 소리»를 뗀다 (2026-09-23 · EP.16 컷1)
#    짧고(0.24초) 뒤가 길게 비면(0.80초) 문 닫는 소리지 말이 아니다.
#    이걸 «말»로 세면 창이 1초 앞으로 끌려가 입이 그만큼 늦게 열린다.
out["blip_dropped"] = [[round(x, 2) for x in s] for s in
                       m.drop_head_blip([(0.0, 0.24), (1.04, 2.78)])]
#    반대로 **첫 구간이 진짜 말**이면 안 뗀다 — 길거나, 뒤가 바로 이어지거나
out["real_first_kept"] = len(m.drop_head_blip([(0.9, 1.66), (1.88, 2.82)]))
out["short_gap_kept"] = len(m.drop_head_blip([(0.3, 0.5), (0.72, 1.4)]))
out["single_kept"] = len(m.drop_head_blip([(0.0, 0.2)]))

# ⑦ 화자의 입이 화면 밖이면 «어긋남»을 판정 안 한다 (2026-09-23 · 엄마 편 파일럿)
#    🔴 관용구: **이유가 있어야** 열린다. `true`·빈 값·짧은 말로는 안 열린다.
out["offscr_open"] = m.offscreen_reason(
    {"voOffScreen": "엄마가 뒷모습으로만 말한다 — 얼굴이 화면 밖이다"}) or ""
out["offscr_true"] = m.offscreen_reason({"voOffScreen": True}) or "안 열림"
out["offscr_empty"] = m.offscreen_reason({"voOffScreen": "  "}) or "안 열림"
out["offscr_short"] = m.offscreen_reason({"voOffScreen": "뒷모습"}) or "안 열림"
out["offscr_none"] = m.offscreen_reason({}) or "안 열림"

# ⑧ 토막 계획 — 앞쪽 쉼·꼬리가 들어가나
kl = [(0.2, 1.0), (1.4, 2.0)]
tg = [(0.0, 0.9), (1.2, 2.0)]
pl = m.plan(kl, tg, 2.4, 2.0)
out["plan_labels"] = [s[3] for s in pl]
print(json.dumps(out, ensure_ascii=False))
PY
) || { echo "❌ 모듈을 못 불렀다"; exit 1; }

g() { printf %s "$M" | "$PY" -c "import json,sys; print(json.load(sys.stdin)['$1'])"; }

echo "▶ lipsync-align — 말 구간 읽기"
t "무음으로 갈린 두 마디를 둘로 읽는다"      "$(g two_spans)" "[[0.0, 0.5], [1.0, 1.6]]"
t "0.06초 숨은 한 마디 안으로 합친다"        "$(g merged_breath)" "1"
t "잡음(0.04초)은 «말»로 안 센다"            "$(g noise_dropped)" "1"

echo "▶ lipsync-align — 줄 수에 맞춰 합치기"
t "안 시키면 있는 그대로 셋"                 "$(g free_three)" "3"
t "둘로 시키면 **짧은 쉼부터** 합쳐 둘"      "$(g forced_two)" "2"

echo "▶ lipsync-align — 쉼을 크게 늘리지 않는다 (2026-09-21 사장님 판정)"
t "쉼 배수가 GAP_MAX 로 묶인다"              "$(g gap_capped)" "0.2"
t "넘치는 몫은 앞 토막이 진다"               "$(g prev_absorbs)" "1.3"

echo "▶ lipsync-align — 앞머리 잡음 떼기 (2026-09-23)"
t "짧고 뒤가 빈 첫 구간은 «말»이 아니다"     "$(g blip_dropped)" "[[1.04, 2.78]]"
t "긴 첫 구간은 그대로 둔다"                 "$(g real_first_kept)" "2"
t "뒤가 바로 이어지면 그대로 둔다"           "$(g short_gap_kept)" "2"
t "구간이 하나뿐이면 안 뗀다"                "$(g single_kept)" "1"

echo "▶ lipsync-align — 입이 화면 밖인 컷의 면제 (2026-09-23)"
t "이유를 적으면 열린다"                     "$(g offscr_open)" "엄마가 뒷모습으로만 말한다 — 얼굴이 화면 밖이다"
t "🔴 true 로는 안 열린다"                   "$(g offscr_true)" "안 열림"
t "🔴 빈 값으로는 안 열린다"                 "$(g offscr_empty)" "안 열림"
t "🔴 짧은 말로는 안 열린다"                 "$(g offscr_short)" "안 열림"
t "칸이 없으면 안 열린다"                    "$(g offscr_none)" "안 열림"

echo "▶ lipsync-align — 토막 계획"
t "앞쪽 쉼·말·꼬리가 순서대로 선다"          "$(g plan_labels)" "['쉼0', '말1', '쉼1', '말2', '꼬리']"

echo

echo "▶ mouth_lag_stable — 세 번 재서 모일 때만 말한다 (2026-09-30 · ADR-0534 D4)"
OUT="$(python3 - <<'MLS_EOF'
import importlib.util
s = importlib.util.spec_from_file_location("la", "scripts/lipsync-align.py")
la = importlib.util.module_from_spec(s); s.loader.exec_module(la)

_vals = {}
la.mouth_lag = lambda clip, wav, room, fps=24, back=0.0: _vals.get(fps)

# ① 셋이 모이면 중앙값을 준다
_vals.clear(); _vals.update({24: 0.020, 48: 0.030, 96: 0.025})
print("AGREE", la.mouth_lag_stable("c", "w", 0.3)[0])

# ② 한 프레임(41.7ms)을 넘게 벌어지면 «못 쟀다»
_vals.clear(); _vals.update({24: 0.000, 48: -0.125, 96: -0.031})
print("SPREAD", la.mouth_lag_stable("c", "w", 0.3)[0])

# ③ 하나라도 못 재면 «못 쟀다» — 남은 둘이 모여도 그렇다
_vals.clear(); _vals.update({24: 0.020, 48: 0.021, 96: None})
print("PARTIAL", la.mouth_lag_stable("c", "w", 0.3)[0])

# ④ 원자료를 같이 돌려준다 — 화면에 «왜 못 쟀나»를 보이려면 필요하다
print("RAW", len(la.mouth_lag_stable("c", "w", 0.3)[1]))
MLS_EOF
)"
t "셋이 모이면 중앙값을 준다"        "$(echo "$OUT" | grep '^AGREE')"   "AGREE 0.025"
t "폭이 한 프레임을 넘으면 «못 쟀다»" "$(echo "$OUT" | grep '^SPREAD')"  "SPREAD None"
t "하나라도 못 재면 «못 쟀다»"        "$(echo "$OUT" | grep '^PARTIAL')" "PARTIAL None"
t "잰 값 셋을 같이 돌려준다"          "$(echo "$OUT" | grep '^RAW')"     "RAW 3"
t "판정선은 ITU 표준에서 온다 (비대칭)" "$(grep -c 'LIPSYNC_SOUND_AHEAD_MAX = 0.045' scripts/lipsync-align.py)" "1"
t "소리 지연 쪽이 더 너그럽다"        "$(grep -c 'LIPSYNC_SOUND_LATE_MAX = 0.125' scripts/lipsync-align.py)" "1"
echo "▶ clipVoice 컷은 «말 배수»를 본다 — 픽셀로 입을 쫓지 않는다 (2026-09-30 정정)"
t "말 배수 문턱이 설계(1.0)에 맞다"   "$(grep -c 'MOUTH_SPEED_WARN = 1.15' scripts/lipsync-align.py)" "1"

# 🔴 **입 당김은 «경고»다 — 세지만 막지 않는다** (2026-10-06 · ADR-0658).
#    2026-09-30~10-06 사이 이 자리는 `bad += 1` 이라 **하드**였는데, 같은 자리의 다른 셋이
#    전부 «경고»라고 말하고 있었다(🔺 표시 · 상수 이름 `MOUTH_SPEED_WARN` · 그 위 주석
#    「여전히 경고만 한다」). 커널도 「판정선 2프레임 · 경고」다. 기계만 혼자 하드였다.
#    👉 이 시험이 그 되돌림을 막는다. 여기가 빨개지면 누가 다시 하드로 올린 것이다.
t "입 당김은 soft 로 센다 (bad 아님)" \
  "$(grep -c 'soft += 1' scripts/lipsync-align.py)" "1"
t "soft 는 종료 코드를 안 바꾼다" \
  "$(grep -c 'return 1 if bad else 0' scripts/lipsync-align.py)" "1"
t "클립 배수가 아니라 말 구간으로 잰다" "$(grep -c '_sr / _sf' scripts/lipsync-align.py)" "1"
t "말이 없는 clipVoice 컷을 잡는다"    "$(grep -c 'clipVoice` 인데 최종 클립에 말이 없다' scripts/lipsync-align.py)" "1"
t "픽셀 자로 판정하지 않는다"          "$(grep -c 'mouth_lag_stable(_clip' scripts/lipsync-align.py)" "0"

if [ "$NG" -gt 0 ]; then echo "❌ $NG 건 실패 · $OK 건 통과"; exit 1; fi
echo "✅ 전부 통과 ($OK 건)"
