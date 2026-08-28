#!/usr/bin/env bash
# lane.sh 동작 검증
#
# 🔴 이 테스트가 증명해야 하는 것: **오늘의 사고를 잡는가.**
#    2026-08-25 에 `brTitle` 한 고장을 두 세션이 각각 고쳤다. 겹침을 «등록하는 순간»
#    알렸으면 둘 다 막혔다. 그리고 훅은 **로케일이 없는 환경**에서도 짖어야 한다 —
#    첫 판이 거기서 죽었고, 죽은 채로 «겹침 없음»처럼 조용했다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

D="$(git rev-parse --git-common-dir)/lanes"
BK="$(mktemp -d)"; [ -d "$D" ] && cp -R "$D/." "$BK/" 2>/dev/null
trap 'rm -rf "$D"; mkdir -p "$D"; cp -R "$BK/." "$D/" 2>/dev/null; rm -rf "$BK"' EXIT

echo "▶ 겹침 판정"
# 지금 열린 브랜치 둘을 레인으로 세우고, 실제 겹치는 파일이 잡히는지 본다
# 🔴 **diff 가 있는 브랜치만 고른다** — 커밋 0개인 브랜치를 고르면 핵심 검사(로케일)가
#    조용히 건너뛰어진다. 「검사가 안 도는데 초록불」이 오늘 8건을 만든 그 모양이다.
# 🔴 **현재 브랜치는 «남»이 될 수 없다.** `lane.sh check` 는 자기 레인을 일부러
#    건너뛴다(lane.sh `check` 의 `[ "$br" = "$BR" ] && continue`). 표본에 섞이면 아래
#    「남의 레인 파일이면 exit 4」가 rc=0 을 받는데, 그건 lane.sh 고장이 아니라
#    **이 시험의 표본 고장**이다 — 가드를 못 믿게 만드는 쪽이라 더 나쁘다.
#    실측 2026-08-28: 세션 브랜치(`claude/…`)가 커밋을 하나 갖는 순간 정렬상 맨 앞이라
#    BRS[0] 이 됐고, 자기 파일을 「남의 레인」으로 물어 세 줄이 한꺼번에 깨졌다.
CUR="$(git rev-parse --abbrev-ref HEAD)"
BRS=()
for b in $(git for-each-ref --format='%(refname:short)' refs/heads | grep -v '^main$'); do
  [ "$b" = "$CUR" ] && continue
  [ -n "$(git diff --name-only "origin/main...$b" 2>/dev/null | head -1)" ] && BRS+=("$b")
  [ "${#BRS[@]}" -ge 3 ] && break
done
[ "${#BRS[@]}" -ge 2 ] || { echo "  🔺 브랜치가 둘 미만 — 이 스위트는 건너뜁니다"; exit 0; }
rm -f "$D"/*
for b in "${BRS[@]}"; do printf 'tester\t2026-08-25T00:00:00Z\n' > "$D/$(printf '%s' "$b" | tr '/' '_')"; done
OUT="$(./scripts/lane.sh status 2>&1)"
t "열린 레인을 센다" "$OUT" "열린 레인"

echo "▶ 훅이 «로케일 없는 환경»에서도 짖는가"
# 🔴 첫 판은 여기서 죽었다: LANG 이 안 물려와 bash 가 `«$want»` 의 다중바이트를
#    변수 이름으로 먹고 rc=1 로 죽었고, 훅은 그걸 «겹침 없음»으로 읽었다.
#    가드가 죽었는데 조용한 형태 — 오늘 내내 잡던 그 병이다.
F="$(git -c core.quotepath=false diff --name-only "origin/main...${BRS[0]}" 2>/dev/null | head -1)"
if [ -n "$F" ]; then
  RC="$(env -u LANG -u LC_ALL ./scripts/lane.sh check "$F" >/dev/null 2>&1; echo $?)"
  t "남의 레인 파일이면 exit 4" "$RC" "^4$"
  ERR="$(env -u LANG -u LC_ALL ./scripts/lane.sh check "$F" 2>&1 >/dev/null | head -1)"
  t "이유를 말한다"            "$ERR" "잡고 있습니다"
  t "죽지 않는다 (bash 오류 없음)" "$ERR" "^🔺"
else
  echo "  🔺 비교할 파일이 없어 건너뜁니다"
fi

echo "▶ 없는 파일은 조용하다"
RC="$(./scripts/lane.sh check "no/such/file.txt" >/dev/null 2>&1; echo $?)"
t "안 겹치면 exit 0" "$RC" "^0$"

echo "▶ sweep — 갓 딴 브랜치를 쓸지 않는다"
# 🔴 첫 판이 «main 의 조상인가»만 봐서 커밋 0개인 새 브랜치를 머지된 걸로 오인했다
CUR="$(git rev-parse --abbrev-ref HEAD)"
printf 'tester\t2026-08-25T00:00:00Z\n' > "$D/$(printf '%s' "$CUR" | tr '/' '_')"
./scripts/lane.sh sweep >/dev/null 2>&1
t "현재 브랜치 레인은 남는다" "$([ -f "$D/$(printf '%s' "$CUR" | tr '/' '_')" ] && echo 남음 || echo 쓸림)" "남음"

[ "$FAIL" = "0" ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
