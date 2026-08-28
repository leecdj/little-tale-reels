#!/usr/bin/env bash
# 🔴 브랜치를 끝낸다 — **「끝」의 정의가 여기다.**
#
# 왜 생겼나 (2026-08-25 실측):
# 「끝났다」가 **로컬 커밋**으로 정의돼 있었다. 그래서:
#   · 두 브랜치 **36커밋**이 로컬에만 있었고 (`feat/url-reverse-continue` 25 ·
#     `feat/reel-research-landing` 11 — 후자는 원격에 브랜치조차 없었다)
#   · 열린 PR 이 **0개**, 마지막 머지가 8/23 인데 그 뒤 이틀치가 통째로 로컬
#   · 그래서 **다른 세션이 알 방법이 없었다.** 안 밀린 것은 fetch 해도 안 보인다.
#   · 결과: 같은 결정을 두 번 하고 ADR 번호가 넷 겹쳤다.
#
# 🔴 사용자 질문이 정확했다: «내가 업데이트한 걸 다른 세션에서 모르는 것인가»
#    → 그렇다. 밀지 않으면 모른다. 그래서 «끝 = push + PR» 로 정의를 옮긴다.
#
# 쓰는 법:
#   ./scripts/branch-finish.sh                        # push + PR (제목은 마지막 커밋)
#   ./scripts/branch-finish.sh --title "제목" --body-file b.md
#   ./scripts/branch-finish.sh --draft                # 아직 이르면 draft 로
#   ./scripts/branch-finish.sh --push-only            # PR 은 나중에
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

TITLE=""; BODY_FILE=""; DRAFT=""; PUSH_ONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --title) TITLE="${2:-}"; shift 2 ;;
    --body-file) BODY_FILE="${2:-}"; shift 2 ;;
    --draft) DRAFT="--draft"; shift ;;
    --push-only) PUSH_ONLY=1; shift ;;
    *) echo "❌ 모르는 인자: $1"; exit 1 ;;
  esac
done

BR="$(git rev-parse --abbrev-ref HEAD)"
if [ "$BR" = "main" ] || [ "$BR" = "HEAD" ]; then
  echo "❌ 지금 브랜치가 $BR 입니다 — main 에 직접 올리지 않습니다"; exit 1
fi

# ── ⓪ origin 을 먼저 당긴다 ────────────────────────────────────────
#    ① 이 «내 범위»를 재려면 origin/main 이 최신이어야 한다. fetch 는 읽기 전용이라
#    되돌릴 것이 없다 — 되돌리기 어려운 일(push)은 여전히 판정 «뒤»(⑤)다.
echo "▶ origin 을 당깁니다"
git fetch origin --prune

# ── ① 안 커밋된 것 — **이 브랜치가 만진 범위만 본다** ───────────────
# 🔴 왜 좁혔나 (2026-08-27 실측):
#    예전 코드는 `git status --porcelain` **전체**가 비어야 통과시켰다. 그런데 이
#    레포는 세션이 여럿이라 워킹 트리가 **늘 더럽다**(§커밋 위생 1·2). 내 4파일을
#    전부 커밋하고 불렀는데 **남의 untracked 20개**(`brand/assets/fonts/`,
#    `data/shorts/*.json`, `data/youtube/*.json`) 때문에 멈췄고, 안내는
#    「커밋하고 다시 부르세요」였다 — 그건 §커밋 위생 1 이 **금지한** 짓이다.
#    그래서 사람이 fetch→PR 상태→push→도달 검증→PR 을 손으로 밟았다(PR #60).
#    **규칙 8(«끝» = push + PR)을 기계로 세우려던 가드가 규칙 8 을 지키려는 사람을 막았다.**
#    👉 되돌릴 수 있는 상태(커밋 안 됨)를 되돌릴 수 없는 상태(PR 못 엶)로 바꾸지 않는다.
#
# «내 것»의 정의 둘 — 이 둘만 막는다:
#   ⓐ 이 브랜치가 만진 경로(`origin/main...HEAD`)의 미커밋 변경 → 원래 의도가 이것이다
#   ⓑ **staged** 된 것 전부 — 이 인덱스에 올린 건 누가 봐도 이 세션이 올린 것이다
#      (§커밋 위생 1 이 «남의 파일은 add 하지 마라»니까, staged 면 내 것이다)
# 나머지는 **보여만 주고 지나간다** — 남의 것을 내가 커밋할 수도, 지울 수도 없다.
LT_TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-finish-$$-XXXXXX")"
trap 'rm -rf "$LT_TMP"' EXIT

SCOPE=()
if git rev-parse --verify -q origin/main >/dev/null; then
  # 🔴 NUL 로 읽는다 — 이 레포는 편 폴더가 전부 한글이라 공백/따옴표 사고가 «항상»이다(§9)
  while IFS= read -r -d '' f; do SCOPE+=("$f"); done \
    < <(git -c core.quotePath=false diff -z --name-only origin/main...HEAD)
else
  echo "🔺 origin/main 을 모릅니다 — 범위를 못 재서 staged 된 것만 봅니다"
fi

git -c core.quotePath=false status --porcelain | LC_ALL=C sort -u > "$LT_TMP/all"
: > "$LT_TMP/mine"
if [ ${#SCOPE[@]} -gt 0 ]; then
  git -c core.quotePath=false status --porcelain -- "${SCOPE[@]}" >> "$LT_TMP/mine"
fi
grep '^[MADRCU]' "$LT_TMP/all" >> "$LT_TMP/mine" || true          # ⓑ staged
LC_ALL=C sort -u "$LT_TMP/mine" -o "$LT_TMP/mine"
LC_ALL=C comm -23 "$LT_TMP/all" "$LT_TMP/mine" > "$LT_TMP/others"

if [ -s "$LT_TMP/mine" ]; then
  echo "❌ **이 브랜치가 만진 파일**에 안 커밋된 변경이 있습니다:"
  head -12 "$LT_TMP/mine" | sed 's/^/   /'
  echo "   🔴 이대로 밀면 **이 변경은 안 올라갑니다.** 커밋하고 다시 부르세요."
  echo "      (자기가 만진 파일만 add 합니다 — CLAUDE.md §커밋 위생 1)"
  exit 1
fi

if [ -s "$LT_TMP/others" ]; then
  echo "🔺 이 브랜치 밖의 미커밋 파일이 $(wc -l < "$LT_TMP/others" | tr -d ' ')개 있습니다 — **다른 세션 것일 수 있어 막지 않습니다.**"
  head -5 "$LT_TMP/others" | sed 's/^/     /'
  # 🔴 «남의 것일 수 있다»로 끝내면 사람이 **자기 것**을 못 알아본다. 범위 밖이라도
  #    이 브랜치가 아직 커밋 안 한 새 파일이면 그건 내 것이고, 밀어도 안 올라간다.
  #    막을 근거는 없고(누구 것인지 기계가 모른다) 알릴 의무는 있다 — 그래서 여기 적는다.
  echo "     🔴 이 중에 **내가 만진 게 있으면** 그 파일만 골라 커밋한 뒤 다시 부르세요."
  echo "        (남의 것은 add 하지 않습니다 — CLAUDE.md §커밋 위생 1·2)"
fi

# ── ② base 가 낡았나 ────────────────────────────────────────────────
BEHIND="$(git rev-list --count HEAD..origin/main)"
if [ "$BEHIND" -gt 0 ]; then
  echo "🔺 origin/main 이 $BEHIND 커밋 앞서 있습니다 — PR 은 열리지만 그만큼 낡은 자리에서 갈라졌습니다."
  echo "   (하루 안에 닫으면 이 숫자가 안 커집니다 — CLAUDE.md §커밋 위생 6)"
fi

# ── ③ 게시물이 걸린 브랜치면 ship-check 를 요구한다 ─────────────────
# 🔴 대본을 만졌는데 ship-check 를 안 돌린 채 PR 을 여는 것이 «낡은 산출물» 사고의 입구다.
CHANGED="$(git diff --name-only origin/main...HEAD || true)"
if echo "$CHANGED" | grep -q '^output/drafts/.*/storyboard\.json$'; then
  for d in $(echo "$CHANGED" | sed -n 's#^\(output/drafts/[^/]*\)/.*#\1#p' | sort -u); do
    [ -f "$d/storyboard.json" ] || continue
    echo "▶ ship-check: $d"
    if ! ./scripts/ship-check.sh "$d" >/tmp/lt-ship-$$.log 2>&1; then
      echo "❌ ship-check 실패 — $d"
      grep -E "❌" /tmp/lt-ship-$$.log | head -8
      echo "   전체 로그: /tmp/lt-ship-$$.log"
      exit 1
    fi
    echo "   ✅ 통과"
  done
fi

# ── ④ 🔴 «갈 길이 있나»를 **밀기 전에** 본다 (2026-08-26 신설) ────
#    아래 ⑥ 이 이미 이 판정을 하고 있었다. **문제는 순서였다 — push 뒤였다.**
#    실측(2026-08-26): PR #37 이 머지된 뒤 이 스크립트를 돌렸더니 push 가 **먼저**
#    성공했고, 경고는 그 다음에 나왔다. 원격 브랜치에 «main 에 못 가는 커밋» 하나가
#    찌꺼기로 남았고, 그건 §커밋 위생 6 이 경고하는 자리다 — 다른 세션이 fetch 하면
#    「머지됐는데 커밋이 더 있는 브랜치」로 보이고, 그 위에서 갈라지면 같은 값을 다시 친다.
#    👉 **되돌리기 어려운 일(push)은 판정 «뒤에» 한다.** 알려 주기 전에 이미
#    벌어졌으면 그건 경고가 아니라 사후 보고다.
PR_NUM="$(gh pr list --head "$BR" --state all --json number --jq '.[0].number' 2>/dev/null || true)"
PR_STATE="$(gh pr list --head "$BR" --state all --json state --jq '.[0].state' 2>/dev/null || true)"
# gh 가 없거나 인증이 안 됐으면 빈 값이다 — 그때는 예전처럼 진행한다(위생 가드지 관문이 아니다).
case "${PR_STATE:-NONE}" in
  MERGED|CLOSED)
    if ! git merge-base --is-ancestor HEAD origin/main 2>/dev/null; then
      echo "🔴 이 브랜치의 PR #$PR_NUM 는 이미 **$PR_STATE** 입니다 — **밀지 않았습니다.**"
      echo "   지금 커밋 $(git rev-list --count origin/main..HEAD)개는 **아무 PR 도 안 실어 갑니다.**"
      echo "   닫힌 PR 은 새 커밋을 안 가져갑니다 — push 가 성공해도 main 에는 안 들어갑니다."
      echo
      echo "   → origin/main 에서 새 브랜치를 따서 옮겨 심으세요:"
      echo "       ./scripts/branch-start.sh <새이름>"
      echo "       git cherry-pick origin/main..$BR"
      exit 1
    fi ;;
esac

# ── ⑤ 민다 ─────────────────────────────────────────────────────────
echo "▶ push"
git push -u origin "$BR"
AHEAD_REMOTE="$(git rev-list --count "origin/$BR..HEAD" 2>/dev/null || echo 0)"
if [ "$AHEAD_REMOTE" != "0" ]; then
  echo "❌ push 후에도 안 밀린 커밋이 $AHEAD_REMOTE 개입니다"; exit 1
fi
echo "   ✅ origin/$BR 에 도달 확인"

if [ "$PUSH_ONLY" = "1" ]; then
  echo "🔺 --push-only — PR 은 안 열었습니다. **아직 «끝»이 아닙니다.**"
  exit 0
fi

# ── ⑥ PR ─────────────────────────────────────────────────────────────
# 🔴 **«끝»은 «PR 을 열었다»가 아니라 «main 에 도달할 경로가 있다»다** (2026-08-25 실측).
#    사고: 커밋 `47edffc`(LESSONS +70줄)가 push 도 됐고 원격 브랜치에도 있었는데
#    **main 에 없었다.** 원인은 **PR 이 머지된 뒤에 그 브랜치로 push** 한 것이다 —
#    닫힌 PR 은 새 커밋을 안 실어 간다.
#    🔴 그런데 이 스크립트는 «성공»이라고 말했다. 옛 코드가 `--state open` 만 봐서
#       머지·닫힘 PR 을 **못 봤기** 때문이다. 절대룰 8(«끝 = push + PR»)을 둘 다
#       지켰는데도 안 들어갔고, 사람은 끝난 줄 알고 떠났다. 우연히 발견되지 않았으면
#       그 70줄은 영영 안 들어갔다.
#    👉 상태를 **전부** 보고, 갈 길이 없으면 성공이라고 말하지 않는다.
#    제보: jueunlee-20 (PR #21 로 회수)
#    🔴 2026-08-26: 이 판정을 **④ 로 옮겼다**(밀기 전). $PR_NUM·$PR_STATE 는
#    거기서 이미 읽었으니 다시 묻지 않는다 — 한 판정을 두 곳에 적으면 한쪽만 낡는다(§9).
case "${PR_STATE:-NONE}" in
  OPEN)
    echo "✅ 이미 열린 PR #$PR_NUM — 커밋만 추가됐습니다"
    gh pr view "$PR_NUM" --json url --jq .url
    exit 0 ;;
  MERGED|CLOSED)
    # 🔴 나쁜 경우(main 에 못 가는 커밋)는 ④ 가 **밀기 전에** 이미 걸렀다.
    #    여기까지 왔다면 올릴 것이 이미 main 에 있다는 뜻이다.
    echo "✅ PR #$PR_NUM 는 $PR_STATE 이고, 이 커밋들은 이미 origin/main 에 있습니다"
    exit 0 ;;
esac

[ -n "$TITLE" ] || TITLE="$(git log -1 --pretty=%s)"
if [ -n "$BODY_FILE" ]; then
  gh pr create --base main --head "$BR" --title "$TITLE" --body-file "$BODY_FILE" $DRAFT
else
  gh pr create --base main --head "$BR" --title "$TITLE" \
    --body "$(git log origin/main..HEAD --pretty='- %s')

🤖 Generated with [Claude Code](https://claude.com/claude-code)" $DRAFT
fi
echo
echo "✅ 끝났습니다 — push + PR 까지가 «끝»입니다 (사람이 머지합니다)"
