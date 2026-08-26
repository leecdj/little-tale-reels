#!/usr/bin/env bash
# 🔴 브랜치를 딴다 — **여기 말고 다른 방법으로 따지 않는다.**
#
# 왜 생겼나 (2026-08-25 실측):
# CLAUDE.md §「세션이 여럿이다」 6 이 2026-08-19 에 이미 정확하게 적어 뒀다:
#   «브랜치는 main 에서 딴다 … git fetch && git switch -c <이름> origin/main»
# 그런데 규칙에 **기계가 한 줄도 없어서** 일주일 뒤 같은 사고가 났다:
#   · 세션 하나가 **이미 머지된 브랜치**(PR #10)를 되살려 이틀을 더 썼다.
#     base 가 origin/main 보다 3커밋 낡았고, 그 사이 다른 세션이 origin/main 에서 딴
#     브랜치를 **알 방법이 없었다.**
#   · 두 브랜치가 각자 «내 브랜치의 다음 ADR 번호»를 세어 **0047~0050 이 넷 다 겹쳤다.**
#   · 결과: 사용자가 같은 지시를 두 번 했다 (「그게 시스템에 없었니?」).
#
# 🔴 번호는 **전역 이름**인데 지역에서 발급하면 반드시 겹친다.
#    그래서 여기서 `git log --all` 로 «레포 전체가 아는 최대치»를 보고 발급한다.
#
# 쓰는 법:
#   ./scripts/branch-start.sh feat/무엇을-한다            # 워크트리 없이 현재 체크아웃에서
#   ./scripts/branch-start.sh feat/무엇을-한다 --worktree # 격리해서 (권장 · 세션이 여럿일 때)
#
# 🔴 `--worktree` 는 본 체크아웃의 `.env` 를 새 워크트리에 **링크로 잇는다.**
#    안 이으면 새 워크트리엔 API 키가 하나도 없다 — 아래 §.env 참고 (2026-08-26).
#
# 🔴 워크트리는 **레포 안** `.claude/worktrees/` 에 판다. 밖에 파면 레포의
#    `.claude/settings.json`·훅이 안 걸린다 — 2026-08-25 에 `git add -A` 금지가 그렇게 뚫렸다.
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

NAME="${1:-}"
MODE="${2:-}"
if [ -z "$NAME" ]; then
  echo "❌ 브랜치 이름이 필요합니다"
  echo "   ./scripts/branch-start.sh feat/무엇을-한다 [--worktree]"
  exit 1
fi
case "$NAME" in
  feat/*|fix/*|docs/*|chore/*) ;;
  *) echo "❌ 이름은 feat/ · fix/ · docs/ · chore/ 로 시작합니다: $NAME"; exit 1 ;;
esac

echo "▶ origin 을 당깁니다"
git fetch origin --prune

BASE="origin/main"
if ! git rev-parse --verify --quiet "$BASE" >/dev/null; then
  echo "❌ $BASE 가 없습니다 — 원격 설정을 확인하세요"; exit 1
fi

if git rev-parse --verify --quiet "$NAME" >/dev/null; then
  echo "❌ 브랜치 $NAME 가 이미 있습니다."
  echo "   🔴 **되살려 쓰지 마세요.** 머지된 브랜치를 이어 쓰는 것이 2026-08-25 사고의 시작이었습니다."
  echo "   이어서 할 일이면 그 브랜치로 switch 하고, 새 일이면 다른 이름을 쓰세요."
  exit 1
fi

# ── 다음 ADR 번호 — **레포 전체 + 아직 안 커밋된 것까지** 센다 ──────────
# 🔴 워킹트리만 보면 «다른 브랜치가 이미 쓴 번호»를 못 본다. 그게 겹침의 직접 원인이다.
#    `git log --all` 은 아직 머지 안 된 브랜치의 «커밋된» 파일도 본다.
#
# 🔴 그런데 그것만으로는 부족했다 (2026-08-25 18:00 실측 — 이 도구를 만든 **당일**에 재발):
#    두 세션이 32분 간격으로 브랜치를 땄는데 **둘 다 0066 을 받았다.** 둘 다 아직
#    아무것도 커밋 안 했으니 `git log --all` 에 안 보였기 때문이다. 각자 ADR 파일을
#    쓴 시각 차이는 **41초**였다. 커밋을 기다리면 이미 늦는다.
#    → ①**발급 순간 예약**한다. 공유 위치(`--git-common-dir`, 워크트리 전부가 본다)에
#       «이 번호는 나갔다»를 적는다. 커밋 전에도 다음 세션이 피한다.
#      ②**다른 워크트리의 `docs/decisions/` 도 훑는다.** 예약을 안 거친 손 작업도 잡는다.
#    (예약 파일은 `.git` 안이라 커밋되지 않는다 — 발급 상태지 레포 내용이 아니다.)
RESV="$(git rev-parse --git-common-dir)/adr-reserved"
mkdir -p "$RESV"

next_adr() {
  local mx=0 n
  for n in $(git log --all --name-only --pretty=format: -- 'docs/decisions/*.md' 2>/dev/null \
             | sed -n 's#.*/\([0-9]\{4\}\)-.*#\1#p'; \
             ls docs/decisions/ 2>/dev/null | sed -n 's#^\([0-9]\{4\}\)-.*#\1#p'; \
             git worktree list --porcelain 2>/dev/null | sed -n 's#^worktree ##p' \
               | while read -r w; do ls "$w/docs/decisions" 2>/dev/null; done \
               | sed -n 's#^\([0-9]\{4\}\)-.*#\1#p'; \
             ls "$RESV" 2>/dev/null | sed -n 's#^\([0-9]\{4\}\).*#\1#p'); do
    n=$((10#$n)); [ "$n" -gt "$mx" ] && mx=$n
  done
  printf '%04d' $((mx + 1))
}
ADR="$(next_adr)"
# 🔴 **발급과 동시에 예약한다.** 사이에 틈이 있으면 그 틈에서 겹친다 — 오늘 41초였다.
printf '%s\t%s\n' "$NAME" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$RESV/$ADR"

if [ "$MODE" = "--worktree" ]; then
  WT=".claude/worktrees/$(basename "$NAME")"
  if [ -e "$WT" ]; then echo "❌ $WT 가 이미 있습니다"; exit 1; fi
  git worktree add "$WT" -b "$NAME" "$BASE"

  # ── 🔴 `.env` 를 잇는다 (2026-08-26 신설) ────────────────────────────
  # `.env` 는 gitignore 라 `git worktree add` 가 **안 가져온다.** 그래서 새 워크트리엔
  # API 키가 **하나도 없다.** 실측(`.claude/worktrees/hangul-reel`): `gen-scenes.sh` 가
  # 컷마다 `❌` 만 찍고 `✅ 0 장` 으로 끝났다 — 진짜 이유(`❌ 마케팅 GEMINI_API_KEY 없음`)는
  # `gen-scene.sh` 안에 있었고 부르는 쪽이 삼키고 있었다. «키가 없다»가 «모델이 거부했다»와
  # 구분이 안 돼 추적으로 찾아야 했다.
  #
  # 🔴 CLAUDE.md §「세션이 여럿이다」 8 과 **같은 병**이다 —
  #    격리하면 설정도 같이 격리된다. 8 은 훅이 안 걸리는 것이었고, 이건 키가 안 오는 것이다.
  #
  # 복사가 아니라 **링크**다: 키를 돌리면 워크트리 전부가 같이 따라간다.
  # 본 체크아웃은 `--git-common-dir` 에서 찾는다 — 이 스크립트를 워크트리 안에서 돌려도
  # `--show-toplevel` 은 그 워크트리를 가리키기 때문이다.
  CMN="$(git rev-parse --git-common-dir)"
  case "$CMN" in /*) ;; *) CMN="$PWD/$CMN" ;; esac
  MAIN="$(cd "$(dirname "$CMN")" && pwd)"
  if [ -f "$MAIN/.env" ]; then
    ln -s "$MAIN/.env" "$WT/.env"
    # 🔴 «잇고 나서도 무시되나»를 기계로 본다. 시크릿이 추적 대상이 되는 건
    #    조용히 틀리면 안 되는 자리다 (.gitignore 2번째 줄이 `.env` 다).
    if git -C "$WT" check-ignore -q .env; then
      echo "   🔑 .env → $MAIN/.env (링크 · gitignore 라 커밋되지 않습니다)"
    else
      echo "   🔴 .env 를 이었는데 **gitignore 가 안 잡습니다** — 커밋되기 전에 .gitignore 를 고치세요"
    fi
  fi
  # 본 체크아웃에 `.env` 가 없으면 조용히 넘어간다 — 이을 것이 없는 것뿐이다.

  echo
  echo "✅ 워크트리 $WT · 브랜치 $NAME (base = $BASE)"
  echo "   👤 다음: cd $WT"
else
  git switch -c "$NAME" "$BASE"
  echo
  echo "✅ 브랜치 $NAME (base = $BASE)"
fi

echo "   📄 새 ADR 을 쓴다면 **$ADR** 번입니다 — 레포 전체(git log --all)에서 센 다음 번호"
# 🔴 레인 등록 — «누가 어느 파일을 잡고 있나»를 물어보지 않고 알게 한다 (2026-08-25).
#    등록하는 순간 겹침을 알린다: 그날 `brTitle` 한 고장을 두 세션이 각각 고쳤고,
#    착지 카드도 2026-08-18 에 양쪽이 각각 만들었다. 이 한 줄이면 둘 다 막혔다.
./scripts/lane.sh sweep 2>/dev/null | grep -v '치울 레인 없음' || true
./scripts/lane.sh claim 2>/dev/null || true
echo "   🔴 끝낼 때는 ./scripts/branch-finish.sh 를 돌리세요. 로컬 커밋은 «끝»이 아닙니다"
