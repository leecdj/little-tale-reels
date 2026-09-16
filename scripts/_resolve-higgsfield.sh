#!/usr/bin/env bash
# Higgsfield CLI 실행 파일 하나를 찍는다 — PATH → 맥(brew node 의 전역 bin) → 원격(npm 전역 prefix) 순.
# 왜: 클립 스크립트 셋이 `/opt/homebrew/bin/higgsfield` 를 **하드코딩**해서 폰(원격 세션)에서는
#     클립을 아예 못 구웠다. `_resolve-chrome.sh` 와 **같은 병**이다(2026-09-13 렌더가 그랬다).
#     2026-09-16 실측: 이 CLI 는 brew formula 가 아니라 **npm 패키지 `@higgsfield/cli`** 다.
#     맥에서 `/opt/homebrew/bin/` 에 있던 건 brew 가 깐 게 아니라 **brew 로 깐 node 의 전역 bin**
#     이 거기라서였다 — 그래서 `brew info higgsfield` 가 「그런 formula 없다」고 답했다.
#     `HIGGSFIELD_BIN` 환경변수가 있으면 그게 이긴다.
set -u
_npm_bin=""
command -v npm >/dev/null 2>&1 && _npm_bin="$(npm prefix -g 2>/dev/null)/bin/higgsfield"
for c in "${HIGGSFIELD_BIN:-}" \
         "$(command -v higgsfield 2>/dev/null || true)" \
         "$_npm_bin" \
         /opt/homebrew/bin/higgsfield /usr/local/bin/higgsfield; do
  [ -n "$c" ] && [ -x "$c" ] && { printf '%s' "$c"; exit 0; }
done
echo "❌ higgsfield CLI 를 못 찾았습니다 — npm i -g @higgsfield/cli (docs/USER-TASKS.md P3)" >&2
exit 1
