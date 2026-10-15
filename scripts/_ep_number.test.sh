#!/usr/bin/env bash
# `_ep_number.sh` 짝 시험 — 번호를 **실제로 잡는가**
#
# 🔴 왜 생겼나 (2026-10-15). `ep-claim.sh` 가 50번 전부 실패하며
#    「num: unbound variable」을 50줄 뱉었다. 원인은 한 줄이다:
#
#      local num="$1" ... ref="refs/ep-claims/$(printf '%04d' "$num")"
#
#    `local` 은 **빌트인**이라 bash 가 인자를 먼저 전개한다 — 그 시점에 `num` 은
#    아직 없다. `set -u` 가 짚지만 **치명적이 아니라서** `ref` 가 빈 채로 이어진다.
#    그래서 온라인에서 `refs/ep-claims/` (번호 없는 ref) 로 push 하다 전부 거절됐고,
#    **오프라인에서는 조용히 성공했다** — 그래서 아무도 안 터뜨린 채 살아 있었다.
#    👉 시험은 **stderr 가 비어 있는지**를 본다. rc 만 보면 오프라인에서 초록이다.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
fail=0
ok()   { printf '  ✓ %s\n' "$1"; }
bad()  { printf '  ❌ %s\n' "$1"; fail=1; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

# ── ① lt_ep_try_claim 은 경고 한 줄 없이 번호를 잡는다 ──
#    오프라인 길(online=0)로만 돈다 — 원격을 건드리지 않는다.
err="$(
  { bash -c '
      set -uo pipefail
      . scripts/_ep_number.sh
      _EPN_RESV="'"$TMP"'/resv"
      lt_ep_try_claim 4040 tester 0 >/dev/null
    '; } 2>&1 >/dev/null
)"
if [ -n "$err" ]; then
  bad "lt_ep_try_claim 이 stderr 를 뱉었다 — «$err»"
else
  ok "lt_ep_try_claim 4040 이 조용히 성공한다"
fi

# ── ② 잡은 번호가 **그 번호로** 장부에 남는다 (ref 가 빈 꼴이면 여기서 걸린다) ──
if [ -e "$TMP/resv/4040" ]; then
  ok "장부에 0-채움 4040 으로 적힌다"
else
  bad "장부에 4040 이 없다 — 있는 것: $(ls "$TMP/resv" 2>/dev/null | tr '\n' ' ')"
fi

# ── ③ 같은 번호를 두 번 잡지 못한다 ──
if bash -c '
      set -uo pipefail
      . scripts/_ep_number.sh
      _EPN_RESV="'"$TMP"'/resv"
      lt_ep_try_claim 4040 tester 0
    ' >/dev/null 2>&1; then
  bad "이미 잡힌 4040 을 또 내줬다"
else
  ok "이미 잡힌 번호는 거절한다"
fi

[ "$fail" = 0 ] && echo "✅ _ep_number 짝 시험 통과" || echo "❌ _ep_number 짝 시험 실패"
exit "$fail"
