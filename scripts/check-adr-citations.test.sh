#!/usr/bin/env bash
# 🔴 **커밋이 ADR 번호를 빌려 쓰면, 사람은 없는 근거를 읽는다.**
#
# 왜 생겼나 (2026-08-29 · 하루에 셋):
# 커밋 메시지와 코드 주석이 `(ADR-XXXX)` 를 다는데 **그 문서엔 그 내용이 없는** 자리가
# 셋 나왔다. 문서는 이 레포에서 «결정의 유일한 권위»(CLAUDE.md 지식 배선)라, 번호가
# 틀리면 사람이 **없는 결정을 근거로 판단한다.** 실패하지 않고 조용히 틀린다 — §9 부류다.
#
#   ① `ADR-0097`(연구 «예고»를 빼는 손잡이 `meta.noPeek`) 이 `check-storyboard.py` 에서
#      「상수가 아니라 파일을 잰다」(S38 · `CLIP_SEC` 대신 ffprobe 실측)에 붙어 있다.
#      근인: 커밋 `b30b69f`(2026-08-27)가 무관한 **다섯 수정을 한 메시지에 묶었고**
#      그중 ④(`meta.noPeek`)만 번호를 받았는데, 주석이 «그 커밋»과 «번호를 받은 항목»을
#      혼동해 ②(S38)에도 같은 번호를 달았다. 어떤 ADR 도 그 설계를 정한 적이 없다.
#   ② `ADR-0129` 를 커밋 `688ea6e`·`cae64a1`·`385c56c` 가 인용하는데, 그 문서의
#      **마지막 수정(`5c63513`)이 그 커밋들보다 앞선다.** `lineClip`·24fps 는 문서에 없다.
#   ③ `ADR-0032` 가 «소급 면제 · 규칙의 생일» 선례로 인용되는데(`check-storyboard.py` 의
#      `RUNTIME_CUTOFF` 옆 주석 — 「S40·S50 의 생일 · ADR-0032 구현일」) 그 문서엔
#      「소급」도 `CUTOFF` 도 `S40`·`S50` 도 없다. 사용자 보고는 `CAP_WIDTH_CUTOFF` 를
#      들었는데, 지금 트리에서 그 상수 주석은 ADR-0032 를 인용하지 않는다 — 같은 병의
#      **살아 있는 자리**가 `RUNTIME_CUTOFF` 쪽이라 그걸 못 박는다.
#
# 이 검사가 **못 하는 것**: 인용이 «옳은지»는 못 본다 — 의미 판정은 기계가 못 한다.
#   그래서 낱말이 안 맞으면 «신뢰 낮음»으로만 알린다(하드 실패 아님). 오탐으로 사람을
#   지치게 하면 경고 전체가 소음이 된다(CAP_WIDTH_CUTOFF 주석과 같은 판단).
# **할 수 있는 것**: ⓐ없는 번호를 인용하는 것 ⓑ어떤 낱말도 문서에 없는 것
#   ⓒ문서가 인용보다 먼저 굳은 것 — 셋은 기계로 확실히 본다.
#
# 사용법: ./scripts/check-adr-citations.test.sh
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
ok()  { printf '  ✓ %s\n' "$1"; }
bad() { printf '  ✗ %s\n' "$1"; FAIL=1; }

BIN=scripts/check-adr-citations.py
[ -f "$BIN" ] || { echo "✗ $BIN 이 없다"; exit 1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
OUT="$TMP/out.txt"; JS="$TMP/out.json"
python3 "$BIN" >"$OUT" 2>&1
RC=$?
python3 "$BIN" --json >"$JS" 2>/dev/null

# 보고에서 «그 번호의 없는 낱말»만 정확히 꺼낸다.
# 🔴 줄 통째로 grep 하면 안 된다 — 커밋 제목에 다른 번호가 박혀 있어 엉뚱하게 걸린다
#    (실측: ADR-0052 소견의 제목이 「… (ADR-0097)」 이라 대조군이 거짓 실패했다).
absent_of() { # absent_of <번호> → 그 번호 소견들의 «없는 낱말» 한 줄씩
  ADR="$1" python3 - "$JS" <<'PYX'
import json, os, sys
d = json.load(open(sys.argv[1]))
want = os.environ["ADR"]
for x in d["low"] + d["partial"]:
    if x["adr"] == want:
        print(x["kind"], x["where"], " ".join(x.get("absent", [])))
PYX
}

# ── 0. 전수성 — 0건이면 그 자체가 실패다 (§9: 헛도는 검사) ──────────────────
echo "▶ 전수 수집"
CITES="$(python3 "$BIN" --json 2>/dev/null | python3 -c 'import json,sys; d=json.load(sys.stdin); print(len(d["citations"]))' 2>/dev/null)"
if [ -n "${CITES:-}" ] && [ "$CITES" -gt 100 ]; then
  ok "인용 ${CITES}건을 뽑았다"
else
  bad "인용을 못 뽑았거나 너무 적다 (${CITES:-없음}) — 전수 검사가 헛돌고 있다"
fi
if grep -q '커밋' "$OUT" && grep -q '주석' "$OUT"; then
  ok "커밋·주석 두 갈래를 다 본다"
else
  bad "커밋 또는 주석 갈래가 보고에 없다"
fi

# ── 1. 회귀 ① ADR-0097 ← 「상수가 아니라 파일을 잰다」(S38) ──────────────────
echo "▶ 회귀 ① ADR-0097 은 «파일을 잰다»를 정한 적이 없다"
if grep -q 'ADR-0097' "$OUT" && grep 'ADR-0097' "$OUT" | grep -q 'check-storyboard'; then
  ok "ADR-0097 ← check-storyboard.py 인용이 신뢰 낮음으로 떴다"
else
  bad "ADR-0097 ← check-storyboard.py 인용을 못 잡았다"
fi
if absent_of 0097 | grep -q 'CLIP_SEC'; then
  ok "없는 낱말로 CLIP_SEC 을 지목했다"
else
  bad "CLIP_SEC 이 문서에 없다는 걸 못 짚었다"
fi

# ── 2. 거짓 양성 대조 — 같은 번호의 «옳은» 인용은 조용해야 한다 ─────────────
echo "▶ 대조군 — meta.noPeek 인용은 ADR-0097 에 실제로 있다"
if absent_of 0097 | grep -q 'noPeek'; then
  bad "옳은 인용(meta.noPeek)까지 «없는 낱말»로 지목했다 — 오탐이다"
  absent_of 0097 | grep 'noPeek'
else
  ok "meta.noPeek 은 ADR-0097 에 실제로 있어 지목되지 않았다"
fi

# ── 3. 회귀 ② ADR-0129 — 문서가 인용보다 먼저 굳었다 ────────────────────────
echo "▶ 회귀 ② ADR-0129 를 인용한 커밋 셋"
for c in 688ea6e cae64a1 385c56c; do
  if grep -q "$c" "$OUT"; then ok "커밋 $c 가 보고됐다"
  else bad "커밋 $c 를 못 잡았다 (ADR-0129 인용)"; fi
done
if grep -q '먼저 굳' "$OUT"; then
  ok "«문서가 인용보다 먼저 굳었다» 표시가 있다"
else
  bad "문서 최종 수정 ↔ 인용 시각 비교 표시가 없다"
fi

# ── 4. 회귀 ③ ADR-0032 ← RUNTIME_CUTOFF 소급 면제 선례 ──────────────────────
echo "▶ 회귀 ③ ADR-0032 는 «소급 면제»를 정한 적이 없다"
if absent_of 0032 | grep 'check-storyboard.py' | grep -q 'S40 S50'; then
  ok "ADR-0032 ← «S40·S50 의 생일» 주석이 떴다 (RUNTIME_CUTOFF 자리)"
else
  bad "ADR-0032 ← S40·S50 인용을 못 잡았다"
  absent_of 0032 | head -3
fi

# 🔴 시험용 번호는 **런타임에 만든다 — 이 파일에 글자 그대로 적지 않는다.**
#    전수 검사는 `.sh` 도 소스로 읽고, 그 줄이 히어독 «안»인지는 안 본다.
#    그래서 아래 픽스처 문장이 «진짜 인용»으로 잡혔다 — 2026-08-31 실측:
#      🔴 주석 scripts/check-adr-citations.test.sh:123 → 9999 번 문서가 없다
#    없는 번호는 하드 실패라 **전수 실행이 영원히 exit 1** 이 됐고,
#    아래 §7(「신뢰 낮음만으로는 실패하지 않는다」)이 **상시 RED** 였다.
#    짝인 §6 픽스처도 같은 병이다 — 0001 번 문서에 없는 `realToken` 을 인용한 꼴이라
#    «신뢰 낮음»에 상시로 한 줄을 얹었다.
#    **항상 실패하는 게이트는 사람이 읽기를 그만둔다** (CLAUDE.md §9 — 조용히 틀리는 자리).
#
#    픽스처의 뜻은 그대로다: **만들어진 파일엔 번호가 글자로 들어가고**, 없는 번호는
#    여전히 하드 실패여야 한다. 스캐너가 못 읽는 건 **이 시험 파일 쪽**뿐이다.
#    🔴 되돌리지 마라 — 히어독을 `<<'PY'` 로 다시 굳히면 그 순간 §7 이 다시 RED 가 된다.
#    이 규칙을 지키는 기계가 §7 이다: 새 픽스처가 번호를 글자로 적으면 거기서 걸린다.
adr_tag() { printf 'ADR-%04d' "$1"; }
GHOST_ADR="$(adr_tag 9999)"   # 문서가 없는 번호
REAL_ADR="$(adr_tag 1)"       # 바로 아래에서 만들어 두는 번호

# ── 5. 없는 번호는 하드 실패 (기계로 확실한 자리) ───────────────────────────
echo "▶ 없는 번호를 인용하면 하드 실패"
mkdir -p "$TMP/dec" "$TMP/src"
cat > "$TMP/dec/0001-real.md" <<MD
# $REAL_ADR: 있는 결정
본문에 \`realToken\` 이 있다.
MD
cat > "$TMP/src/a.py" <<PY
# 없는 번호를 인용한다 ($GHOST_ADR) — \`ghostToken\`
X = 1
PY
python3 "$BIN" --paths "$TMP/src/a.py" --decisions "$TMP/dec" --no-commits >"$TMP/o2.txt" 2>&1
RC2=$?
if [ "$RC2" -ne 0 ] && grep -q "$GHOST_ADR" "$TMP/o2.txt"; then
  ok "$GHOST_ADR 를 하드 실패로 냈다"
else
  bad "없는 번호를 하드 실패로 못 냈다 (exit=$RC2)"
  sed -n '1,20p' "$TMP/o2.txt"
fi

# ── 6. 낱말이 맞으면 조용하다 (오탐 억제) ───────────────────────────────────
echo "▶ 낱말이 문서에 있으면 조용하다"
cat > "$TMP/src/b.py" <<PY
# 옳게 인용한다 ($REAL_ADR) — \`realToken\` 을 쓴다
Y = 2
PY
python3 "$BIN" --paths "$TMP/src/b.py" --decisions "$TMP/dec" --no-commits >"$TMP/o3.txt" 2>&1
RC3=$?
if [ $RC3 -eq 0 ] && ! grep -q '신뢰 낮음.*b\.py' "$TMP/o3.txt" && ! grep -q 'b\.py' "$TMP/o3.txt"; then
  ok "낱말이 있는 인용은 보고하지 않는다"
else
  bad "옳은 인용을 보고했다 — 오탐 (exit=$RC3)"
  sed -n '1,20p' "$TMP/o3.txt"
fi

# ── 7. 하드 실패가 아닌 경고는 통과여야 한다 ────────────────────────────────
echo "▶ 신뢰 낮음만으로는 실패하지 않는다"
if [ "$RC" -eq 0 ]; then
  ok "전수 실행이 통과했다 (경고는 exit 0)"
else
  bad "전수 실행이 실패로 끝났다 (exit=$RC) — 경고를 하드 실패로 만들면 안 된다"
  grep -n '🔴' "$OUT" | head -5
fi

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
