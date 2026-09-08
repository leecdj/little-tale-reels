#!/usr/bin/env bash
# 🔴 **연구 조각을 굽는 레시피가 두 곳에 있다.** 하나만 옛것이 되는 날이 온다.
#
# 왜 생겼나 (2026-09-03): `swap-research-card.sh` 는 완성본의 연구 구간만 갈아끼우려고
# `compose-reel-v2.sh` 의 «연구 카드 조각» 레시피를 **그대로 다시 굽는다**. 두 곳이 갈리면
# 갈아끼운 구간만 앞뒤와 다르게 보이는데 — 렌더도 합성도 성공하고, 프레임 수도 맞고,
# 소리도 같다. **안 터지고 조용히 틀리는** 자리다(CLAUDE.md §9).
#
# 이 시험이 **못 하는 것**: 레시피가 «옳은지»는 못 본다. 둘 다 같은 값으로 틀리면 통과한다.
# **할 수 있는 것**: 두 사본이 어긋나는 것은 본다.
#
# 사용법: ./scripts/swap-research-card.test.sh
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
ok()  { printf '  ✓ %s\n' "$1"; }
bad() { printf '  ✗ %s\n' "$1"; FAIL=1; }

A=scripts/compose-reel-v2.sh
B=scripts/swap-research-card.sh

echo "▶ 연구 조각 레시피가 두 파일에서 같은가"

# ── ① 입 모션 3단 순환 — overlay enable 식이 글자 그대로 같아야 한다 ────────────
for EXPR in \
  "overlay=0:0:enable='between(mod(t,\$P),0.075,0.150)'\[m1\]" \
  "overlay=0:0:enable='between(mod(t,\$P),0.150,0.225)'\[m2\]" \
  "overlay=0:0:enable='between(mod(t,\$P),0.225,0.300)'\[o\]"
do
  NA=$(grep -c -- "$EXPR" "$A" || true)
  NB=$(grep -c -- "$EXPR" "$B" || true)
  if [ "$NA" -ge 1 ] && [ "$NB" -ge 1 ]; then
    ok "입 모션 $EXPR"
  else
    bad "입 모션 식이 한쪽에만 있다 ($A=$NA · $B=$NB): $EXPR"
  fi
done

# ── ② 한 바퀴 길이(P) ────────────────────────────────────────────────────────
PA=$(grep -E "^\s*P=0\.[0-9]+" "$A" | head -1 | sed 's/[^0-9.]//g')
PB=$(grep -E "^\s*P=0\.[0-9]+" "$B" | head -1 | sed 's/[^0-9.]//g')
if [ -n "$PA" ] && [ "$PA" = "$PB" ]; then ok "입 모션 한 바퀴 $PA초"
else bad "입 모션 한 바퀴가 갈렸다 ($A=$PA · $B=$PB)"; fi

# ── ③ 막대 차오름(f-bars-*) 구간 ────────────────────────────────────────────
for EXPR in \
  "overlay=0:0:enable='lt(t,0.12)'\[bb1\]" \
  "overlay=0:0:enable='between(t,0.12,0.24)'\[bb2\]" \
  "overlay=0:0:enable='between(t,0.24,0.36)'\[bs\]"
do
  NA=$(grep -c -- "$EXPR" "$A" || true)
  NB=$(grep -c -- "$EXPR" "$B" || true)
  if [ "$NA" -ge 1 ] && [ "$NB" -ge 1 ]; then ok "막대 $EXPR"
  else bad "막대 식이 한쪽에만 있다 ($A=$NA · $B=$NB): $EXPR"; fi
done

# ── ④ 판을 세우는 밑판 (scale·pad·배경색) ────────────────────────────────────
BASE="scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2:color=0x14161B,setsar=1\[b\]"
NA=$(grep -c -- "$BASE" "$A" || true)
NB=$(grep -c -- "$BASE" "$B" || true)
if [ "$NA" -ge 1 ] && [ "$NB" -ge 1 ]; then ok "밑판 scale·pad·배경색"
else bad "밑판 식이 한쪽에만 있다 ($A=$NA · $B=$NB)"; fi

# ── ⑤ 조각 인코딩 인자 ──────────────────────────────────────────────────────
ENC='\-an \-c:v libx264 \-pix_fmt yuv420p \-r 30 \-frames:v "\$NFR" \-preset veryfast'
NA=$(grep -c -- "$ENC" "$A" || true)
NB=$(grep -c -- "$ENC" "$B" || true)
if [ "$NA" -ge 1 ] && [ "$NB" -ge 1 ]; then ok "조각 인코딩 인자"
else bad "조각 인코딩 인자가 갈렸다 ($A=$NA · $B=$NB)"; fi

# ── ⑥ ffmpeg 은 stdin 을 안 읽어야 한다 (목록 파일을 while 로 먹는 자리) ─────
if grep -q -- "ffmpeg -nostdin" "$B"; then ok "-nostdin (목록을 ffmpeg 이 먹지 않는다)"
else bad "$B 의 조각 굽기에 -nostdin 이 없다 — while 이 읽던 목록을 ffmpeg 이 먹는다"; fi

# ── ⑦ 소리를 안 건드린다 ────────────────────────────────────────────────────
if grep -q -- '-map 0:a -c:a copy' "$B"; then ok "-c:a copy (소리 그대로)"
else bad "$B 가 소리를 다시 굽는다 — 마스터 오디오는 복사만 해야 한다"; fi

[ "$FAIL" = 0 ] && echo "✅ 두 곳의 연구 조각 레시피가 같다" || echo "❌ 레시피가 갈렸다"
exit "$FAIL"
