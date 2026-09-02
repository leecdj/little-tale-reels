#!/usr/bin/env bash
# 🔴 로케일 분리가 한국어 편의 판정을 **한 글자도** 안 바꿨는지 본다.
#
# 🔴 **이름에 `.test.sh` 가 없는 건 일부러다 — `run-tests.sh` 가 이걸 안 집는다.**
#    이건 자족 테스트가 아니라 «전후 비교 도구»다. 기준 파일은 `.superpowers/` 에
#    떨어지고 그 폴더는 gitignore 라, 전수 러너에 들어 있으면 언제나 «건너뜀 → rc=0»
#    으로 ✓ 가 찍힌다. 이 레포에서 «가만히 통과하는 게이트»는 대표 사고다
#    (CLAUDE.md §9 ② — 「전수 검사가 조용히 아무것도 안 보고 ✅ 라고 말한다」).
#    사람이 그 ✓ 를 «회귀 확인»으로 읽으면 그게 정확히 그 사고다.
#
# 🔴 **쓰는 사람이 손으로 두 번 부른다:**
#      코드를 고치기 «전»  ./scripts/check-storyboard-regress.sh --record  <파일>
#      고친 «뒤»          ./scripts/check-storyboard-regress.sh --compare <파일>
#    기준을 안 뜨고 `--compare` 를 부르면 rc=2 로 거절한다. 순서가 규율이다.
#
# 🔴 `git worktree add` 를 쓰지 않는다 (CLAUDE.md §8). 생짜 worktree add 는 훅이 막고,
#    레포 밖에 파면 이 레포의 settings.json·훅이 통째로 격리된다. 그리고 «기준 출력»만
#    있으면 워크트리가 애초에 필요 없다.
#
#   인자 없음: 기준이 없으므로 건너뛴다고 «말하고» 0 으로 끝낸다 (사람이 잘못 부른 경우).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0

run_all() {
  local d
  for d in output/drafts/*/ output/approved/*/; do
    [ -f "$d/storyboard.json" ] || continue
    echo "=== $(basename "$d")"
    python3 scripts/check-storyboard.py "$d" 2>&1
  done
}

MODE="${1:-}"; REF="${2:-}"
case "$MODE" in
  --record)
    [ -n "$REF" ] || { echo "❌ --record 에는 파일 경로가 필요합니다"; exit 2; }
    run_all > "$REF"
    N="$(grep -c '^=== ' "$REF" || true)"
    # 🔴 «0건 통과»를 못 하게 한다 — 편을 못 찾은 기준은 기준이 아니다 (CLAUDE.md §9 ②)
    [ "${N:-0}" -ge 1 ] || { echo "❌ 편을 하나도 못 찾았다 — 기준이 헛돌았다"; exit 1; }
    echo "✅ 기준 $N 편 기록: $REF"; exit 0 ;;
  --compare)
    [ -f "$REF" ] || { echo "❌ 기준 파일이 없습니다: $REF"; exit 2; } ;;
  "")
    echo "⏭ 기준 파일이 없어 건너뜁니다 — 코드 고치기 **전에** --record 로 뜨세요"; exit 0 ;;
  *) echo "❌ 모르는 옵션: $MODE"; exit 2 ;;
esac

echo "▶ check-storyboard 한국어 회귀"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
run_all > "$TMP/after.txt"
N="$(grep -c '^=== ' "$REF" || true)"
if [ "${N:-0}" -lt 1 ]; then echo "  ✗ 기준에 편이 0개다 — 검사가 헛돌았다"; FAIL=1; fi
if diff -u "$REF" "$TMP/after.txt" > "$TMP/d.txt"; then
  echo "  ✓ $N 편 판정이 동일하다"
else
  echo "  ✗ 판정이 달라졌다:"; head -40 "$TMP/d.txt"; FAIL=1
fi

[ "$FAIL" -eq 0 ] && echo "✅ 한국어 회귀 0" || echo "❌ 한국어 회귀 발생"
exit "$FAIL"
