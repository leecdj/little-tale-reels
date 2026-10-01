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
# 🔴 2026-09-02 — «끝»이 한 칸 더 갔다 (사용자 「머지도 시스템이 해야해」):
#   전: push + PR 까지. 사람이 머지.
#   후: push + PR + **게이트 통과하면 머지까지.** 사람은 안 부른다.
#   이유는 위와 같다 — PR 로 쌓인 것도 «다른 세션이 못 쓰는 것»이다. 낡은 base 에서 갈라져
#   같은 값을 다시 치는 비용은 안 밀렸을 때와 똑같다. 판정은 `premerge-check.sh` 가 한다.
#   🔴 **편 산출물이 걸린 브랜치도 자동으로 머지된다** (2026-09-02 오후 · ADR-0177).
#      오전엔 「편이 걸리면 사람 승인(게이트 ②) 없이는 안 머지」였는데, 그 조건은
#      사용자 지시에 없었고 게이트 ② 를 대신하지도 못했다(사람이 보는 자리는 여전히
#      파이프라인 밖이고, 막힌 건 머지뿐이라 브랜치만 쌓였다).
#      👉 대신 **`ship-check` 가 다시 하드**다 — 사람이 안 볼 것이면 기계가 본다.
#      `--merge-content` 는 받기만 하고 아무 일도 안 한다.
#
# 쓰는 법:
#   ./scripts/branch-finish.sh                        # push + PR + 머지 (게이트 통과 시)
#   ./scripts/branch-finish.sh --no-merge             # PR 까지만 (사람이 볼 게 남았을 때)
#   ./scripts/branch-finish.sh --merge-content        # (무력 — ADR-0177 이 걷었다)
#   ./scripts/branch-finish.sh --title "제목" --body-file b.md
#   ./scripts/branch-finish.sh --draft                # 아직 이르면 draft 로 (머지 안 함)
#   ./scripts/branch-finish.sh --push-only            # PR 은 나중에
set -euo pipefail

cd "$(git rev-parse --show-toplevel)"

TITLE=""; BODY_FILE=""; DRAFT=""; PUSH_ONLY=0; NO_MERGE=0; MERGE_CONTENT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --title) TITLE="${2:-}"; shift 2 ;;
    --body-file) BODY_FILE="${2:-}"; shift 2 ;;
    --draft) DRAFT="--draft"; shift ;;
    --push-only) PUSH_ONLY=1; shift ;;
    --no-merge) NO_MERGE=1; shift ;;
    # 🔴 무력이다 (ADR-0177 이 ⓓ 를 걷었다). 죽이지는 않되 **말은 한다** — 안 그러면
    #    낡은 문서를 따라온 사람이 「명시했으니 넘어갔겠지」로 읽는다. 2026-09-03 에
    #    CLAUDE.md 가 이걸 세 곳에서 시키고 있었고, 아무도 그게 no-op 인 줄 몰랐다.
    --merge-content)
      echo "🔺 --merge-content 는 2026-09-02 부터 아무 일도 안 합니다 (ADR-0177)."
      echo "   편 산출물도 자동 머지되고, 대신 ship-check 가 하드입니다."
      echo "   더 볼 게 남았으면 --no-merge 를 쓰세요."
      MERGE_CONTENT="--merge-content"; shift ;;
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

# ── ⓪-b 산출물을 집으로 보낸다 (2026-09-03 신설 · ADR-0236) ─────────
# 🔴 «끝 = 도착»에는 **산출물의 도착**도 들어간다. 커밋만 main 에 가고 편의 이진
#    산출물(`scenes/*.png`·`clips/*.mp4`·`voice/*.mp3`)이 이 워크트리에만 남으면,
#    워크트리를 지우는 날 그 편은 **다시 못 굽는 편**이 된다. 실측(2026-09-03):
#    예약된 릴스 세 편이 그렇게 됐고 커버 규격(ADR-0210)을 못 입혔다.
# 🔴 **판정보다 앞에 둔다.** 게이트가 막히든 `--no-merge` 로 끝내든 산출물은 집에
#    가야 한다 — 잃는 사고는 «머지했나»와 무관하게 «워크트리를 지웠나»에서 난다.
# 🔴 **막지 않는다.** 이미 있는 파일은 안 덮고, 실패해도 `branch-finish` 를 안 세운다 —
#    되돌릴 수 있는 상태를 되돌릴 수 없는 상태로 바꾸지 않는다(§① 의 그 교훈).
if [ -x scripts/return-artifacts.sh ]; then
  scripts/return-artifacts.sh || echo "   🔺 산출물 회수가 실패했습니다 — ./scripts/return-artifacts.sh 로 손으로 하세요"
fi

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

# ── ② base 를 «합친다» (2026-09-02 개정 — 전에는 경고만 했다) ───────
# 🔴 왜 경고에서 «통합»으로 올렸나 (2026-09-02 실측):
#   PR #118 은 양쪽 브랜치가 각자 게이트 초록이었는데 **합친 결과를 아무도 안 돌려 봤다.**
#   ADR 셋을 파일명만 0161~0163 으로 옮기고 속(frontmatter `adr:`)은 안 옮겨서, 머지된
#   origin/main 에서 `check-harness.py` 가 C7 로 실패했다. 사람이 우연히 발견했다.
#   **두 브랜치가 각자 초록인 것은 합집합이 초록이라는 뜻이 아니다.**
#   그래서 게이트를 «내 브랜치»가 아니라 **«합친 상태»**에서 돌린다 — 합치는 게 먼저다.
BEHIND="$(git rev-list --count HEAD..origin/main)"
if [ "$BEHIND" -gt 0 ]; then
  echo "▶ origin/main 이 $BEHIND 커밋 앞서 있습니다 — 게이트를 «합친 상태»에서 돌리려고 먼저 합칩니다"
  ./scripts/merge-guard.sh claim >/dev/null 2>&1 || true
  if ! git merge origin/main --no-edit >/tmp/lt-mrg-$$.log 2>&1; then
    echo "🔴 origin/main 병합에 충돌이 났습니다 — **여기서 멈춥니다.**"
    git diff --name-only --diff-filter=U | sed 's/^/     /'
    echo "   판정은 사람이 합니다. 풀고 나서 다시 부르세요:"
    echo "     git status  →  풀기  →  git add <파일>  →  git merge --continue"
    echo "   (병합 주인은 ./scripts/merge-guard.sh status 로 보입니다)"
    exit 1
  fi
  ./scripts/merge-guard.sh release >/dev/null 2>&1 || true
  echo "   ✅ 합쳤습니다 — 이제부터의 판정은 «합집합» 기준입니다"
fi
# 🔴 §③(ship-check)은 여기서 **없앴다.** premerge-check.sh 로 옮겼다. 두 가지 이유다:
#   ⓐ 그 게이트는 **이 레포에서 한 번도 안 걸렸다.** `git diff --name-only` 가 한글 경로를
#      따옴표+8진 이스케이프로 내서 `^output/drafts/` grep 이 한 줄도 못 잡았다(2026-09-02
#      실측 · 편 폴더가 전부 한글이다). 실패가 아니라 **헛돌았고 「통과」처럼 보였다.**
#   ⓑ 그리고 자리가 틀렸다 — 그 실패는 **PR 을 막을 게 아니라 머지를 막을 것**이다.
#      안 밀린 작업이 제일 비싸다(절대룰 8 의 취지). 이제 PR 은 열리고 머지만 멈춘다.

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
      _N="$(git rev-list --count origin/main..HEAD)"
      echo "🔺 이 브랜치의 PR #$PR_NUM 는 이미 **$PR_STATE** 입니다 — 닫힌 PR 은 새 커밋을 안 실어 갑니다."
      echo "   커밋 $_N 개가 갈 길이 없습니다. **옮겨 심습니다.**"
      # ── 🔴 예전엔 여기서 «이렇게 하세요»만 찍고 죽었다 (2026-09-30 개정) ──
      #    그 안내가 옳았지만, **스크립트가 이미 아는 것을 사람에게 시키는 자리**였다.
      #    실측(2026-09-30): 안정화 작업 하루에 **다섯 번** 걸렸고 매번 사람이
      #    branch-start + cherry-pick 을 손으로 쳤다. 절대룰 8 이 «끝은 도착»이라고
      #    한 뒤로 머지가 PR 을 닫으므로, 이 자리는 **한 브랜치에 커밋을 두 번 얹을
      #    때마다** 걸린다 — 드문 사고가 아니라 **평시 경로**다.
      #    👉 아는 것은 기계가 한다. 실패하면 옛 안내로 되돌아간다(아래 else).
      _OLDPR="$PR_NUM"
      _NEW=""
      _i=2
      while [ "$_i" -lt 30 ]; do
        _cand="$BR-$_i"
        if ! git show-ref --verify --quiet "refs/heads/$_cand" \
           && ! git show-ref --verify --quiet "refs/remotes/origin/$_cand"; then
          _NEW="$_cand"; break
        fi
        _i=$((_i + 1))
      done
      # 🔴 **옮길 커밋에서 머지 커밋을 뺀다** — 이 스크립트가 바로 위에서 origin/main 을
      #    합쳐 두므로 범위에 머지가 섞인다. cherry-pick 은 그걸 못 집는다.
      _PICKS="$(git log --no-merges --reverse --format=%H origin/main..HEAD)"
      if [ -n "$_NEW" ] && [ -n "$_PICKS" ] && git switch -c "$_NEW" origin/main >/dev/null 2>&1; then
        _ok=1
        for _c in $_PICKS; do
          if ! git cherry-pick "$_c" >/dev/null 2>&1; then _ok=0; break; fi
        done
        if [ "$_ok" = "1" ]; then
          BR="$_NEW"
          # 🔴 **옛 PR 을 잊는다** (2026-09-30 · 이 회전 기능이 낸 사고를 같은 날 고쳤다).
          #    $PR_STATE 는 아직 **옛 브랜치의** MERGED 다. 안 지우면 아래 ⑥ 의
          #    `MERGED|CLOSED)` 칸이 「이 커밋들은 이미 origin/main 에 있습니다」를 찍고
          #    **exit 0 으로 끝난다** — 새 브랜치엔 PR 이 없으니 그건 거짓이다.
          #    실측: `chore/two-early-sends-are-gone-2` 가 push 까지 되고 «끝»이라고
          #    답했는데 커밋은 main 에 없었다. ⑥ 머리의 주석이 경고한 **바로 그
          #    거짓 성공**(PR #21 로 회수한 그 사고)을 이 기능이 되살린 것이다.
          #    ⑥ 의 「나쁜 경우는 ④ 가 이미 걸렀다」는 전제가 회전으로 깨졌다 —
          #    ④ 는 이제 «거르는» 게 아니라 **«고치는»** 자리다.
          PR_NUM=""; PR_STATE=""
          echo "   ✅ $BR 로 옮겼습니다 (origin/main 에서 새로 땄고 커밋 $(echo "$_PICKS" | grep -c .) 개를 얹었습니다)"
          echo "   🔺 옛 브랜치는 그대로 둡니다 — 되돌릴 자리가 필요하면 거기 있습니다."
          echo "   🔺 PR 은 **새로 엽니다** — 옛 PR #$_OLDPR 은 이 커밋을 안 실어 갑니다."
        else
          git cherry-pick --abort >/dev/null 2>&1 || true
          git switch - >/dev/null 2>&1 || true
          git branch -D "$_NEW" >/dev/null 2>&1 || true
          _NEW=""
        fi
      else
        _NEW=""
      fi
      if [ -z "$_NEW" ]; then
        echo "❌ 옮겨 심지 못했습니다 — 손으로 하세요:"
        echo "       ./scripts/branch-start.sh <새이름>"
        echo "       git cherry-pick origin/main..$BR"
        exit 1
      fi
    fi ;;
esac

# ── ④-b 🔴 **올릴 것이 없으면 밀지 않는다** (2026-10-01 신설) ──────
# 왜 생겼나: 위 ④ 의 되살리기는 `HEAD` 가 `origin/main` 의 조상이 **아닐 때만** 돈다.
#   그래서 **완전히 머지된 브랜치**(조상이다)에서는 ④ 가 그냥 지나가고, 아래 ⑤ 의
#   `git push -u origin "$BR"` 이 **조건 없이** 돌아 머지 때 지웠던 원격 브랜치를
#   **되살렸다.** 그러고도 ⑥ 의 `MERGED|CLOSED)` 칸이 「이미 origin/main 에 있습니다」를
#   찍고 **exit 0** 으로 끝났다 — 화석을 하나 남기면서 «성공»이라고 말한 것이다.
#   그 화석이 §커밋 위생 6 이 경고하는 자리다: 다른 세션이 fetch 하면 「머지됐는데 살아
#   있는 브랜치」로 보이고, 그 위에서 갈라지면 같은 값을 다시 친다.
#
# 🔴 같은 상태에서 §① 가드도 사람을 못 막는다 — «내 범위»가 `origin/main...HEAD` 라
#   커밋이 0이면 **빈 배열**이고, staged 도 아닌 내 수정은 `others`(경고만)로 떨어진다.
#   그래서 여기서 한 번 더 본다: 올릴 게 없는데 미커밋이 있으면 **그게 요점일 수 있다.**
#   (커밋을 하나라도 얹으면 HEAD 가 조상이 아니게 되어 ④ 가 깨어나 옮겨 심는다.)
if git merge-base --is-ancestor HEAD origin/main 2>/dev/null; then
  echo "✅ 올릴 커밋이 없습니다 — 이 브랜치의 커밋은 **이미 origin/main 에 있습니다.**"
  # 화석이 이미 있으면 알린다. 🔴 **지우지는 않는다** — 남의 PR 이 걸려 있을 수 있고,
  #    되돌리기 어려운 일은 사람이 고른다(이 스크립트가 머지 «뒤에» 지우는 것과 다른 자리다).
  if [ -n "$(git ls-remote --heads origin "$BR" 2>/dev/null)" ]; then
    echo "   🔺 그런데 원격에 origin/$BR 가 **남아 있습니다** — 머지된 브랜치의 찌꺼기입니다."
    echo "      다른 세션이 「머지됐는데 살아 있는 브랜치」로 봅니다(§커밋 위생 6)."
    echo "      치우려면: git push origin --delete $BR"
  fi
  if [ -s "$LT_TMP/others" ]; then
    echo "   🔴 안 커밋된 변경이 $(wc -l < "$LT_TMP/others" | tr -d ' ')개 있습니다:"
    head -5 "$LT_TMP/others" | sed 's/^/     /'
    echo "      🔴 커밋이 0이라 §① 의 «내 범위»가 비어서 **당신 파일도 여기 섞입니다.**"
    echo "      내가 만든 게 있으면 그 파일만 골라 **커밋하고 다시 부르세요** —"
    echo "      커밋을 얹으면 ④ 가 새 브랜치로 옮겨 심고 평소 경로로 이어갑니다."
    echo "      (남의 것뿐이면 치울 게 없습니다 — 이 종료 코드는 «아무것도 도착 안 했다»는 뜻입니다.)"
    exit 1
  fi
  exit 0
fi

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
    gh pr view "$PR_NUM" --json url --jq .url ;;
  MERGED|CLOSED)
    # 🔴 나쁜 경우(main 에 못 가는 커밋)는 ④ 가 **밀기 전에** 고쳤고(새 브랜치로 옮겨 심고
    #    `PR_STATE` 를 지운다), 그러면 여기 안 온다. 그래서 이 칸까지 왔다는 것은
    #    **올릴 것이 없다**는 뜻이다 — 회전이 돌았으면 `*)` 로 가서 PR 을 새로 연다.
    #    🔴 2026-09-30: 회전이 `PR_STATE` 를 안 지워서 이 칸이 «끝났다»고 거짓말했다.
    echo "✅ PR #$PR_NUM 는 $PR_STATE 이고, 이 커밋들은 이미 origin/main 에 있습니다"
    exit 0 ;;
  *)
    [ -n "$TITLE" ] || TITLE="$(git log -1 --pretty=%s)"
    if [ -n "$BODY_FILE" ]; then
      gh pr create --base main --head "$BR" --title "$TITLE" --body-file "$BODY_FILE" $DRAFT
    else
      gh pr create --base main --head "$BR" --title "$TITLE" \
        --body "$(git log origin/main..HEAD --pretty='- %s')

🤖 Generated with [Claude Code](https://claude.com/claude-code)" $DRAFT
    fi
    PR_NUM="$(gh pr list --head "$BR" --state open --json number --jq '.[0].number' 2>/dev/null || true)"
    ;;
esac

# ── ⑦ 머지 — «끝»은 «갈 길이 있다»가 아니라 «도착»이다 ─────────────
# 🔴 왜 한 칸 더 올렸나 (2026-09-02 · 사용자 「머지도 시스템이 해야해」):
#   「끝 = push + PR」이면 게이트를 다 통과한 작업이 **PR 로 쌓인 채** 사람 손을 기다린다.
#   그 사이 다른 세션이 낡은 base 에서 갈라지고 같은 값을 다시 친다 — 절대룰 8 이 «로컬에서
#   멈추지 마라»로 세운 그 문제가 한 칸 뒤에서 그대로 재발한다.
# 🔴 심판은 게이트뿐이다 — 이 레포엔 CI 도 사람 리뷰어도 없다. 그래서 판정 로직을 여기
#   적지 않는다. `premerge-check.sh` 한 곳에 두고 여기서는 **그 결과에 따르기만** 한다.
if [ -n "$DRAFT" ]; then
  echo "🔺 draft PR 입니다 — 머지하지 않습니다. 준비되면 draft 를 풀고 다시 부르세요."
  exit 0
fi
if [ "$NO_MERGE" = "1" ]; then
  echo "🔺 --no-merge — PR 까지만 했습니다. **아직 main 에 안 갔습니다.**"
  exit 0
fi

echo
set +e
./scripts/premerge-check.sh $MERGE_CONTENT
PMRC=$?
set -e
if [ "$PMRC" != "0" ]; then
  echo
  echo "🔺 머지하지 않았습니다 — PR #${PR_NUM:-?} 는 **열려 있습니다.**"
  [ "$PMRC" = "3" ] && echo "   (정지 신호가 걸려 있습니다 — ./scripts/halt.sh status)"
  exit "$PMRC"
fi

# 🔴 경합 — 판정과 머지 «사이»에 다른 세션이 main 을 옮길 수 있다. 옮겼으면 방금 판정은
#    낡았다(합집합이 달라졌다). 낡은 판정으로는 안 넣는다. 이 레포는 세션이 여럿이라
#    이 창이 실제로 열린다 — 오늘도 #122 가 #121 앞으로 끼어들었다.
git fetch -q origin
if ! git merge-base --is-ancestor origin/main HEAD; then
  echo "🔺 판정 뒤에 origin/main 이 움직였습니다 — 머지하지 않습니다."
  echo "   다시 부르면 합치고 **다시 잽니다** (낡은 판정으로는 안 넣습니다)."
  exit 1
fi

echo "▶ 머지"
# 🔴 `--delete-branch` 를 안 쓴다 (2026-09-02 실측으로 배웠다).
#   그 옵션은 **로컬 체크아웃을 `main` 으로 옮기고** 로컬 브랜치를 지운다. 이 레포는
#   워크트리를 여럿 쓰므로 둘 다 사고다:
#     ⓐ 다른 워크트리가 `main` 을 잡고 있으면 **머지 자체가 실패한다** —
#        「fatal: 'main' is already used by worktree at ...」. 게이트를 다 통과하고 나서
#        마지막 한 줄에서 죽는다.
#     ⓑ 안 죽어도 **내 워크트리가 말없이 main 으로 바뀐다.** 방금까지 보던 자리가 사라진다.
#   그래서 원격 브랜치만 지우고 **로컬은 건드리지 않는다.** 머지된 로컬 브랜치는
#   `branch-start.sh` 가 다음에 알아서 치운다.
if ! gh pr merge "$PR_NUM" --merge; then
  # 🔴 **gh 의 종료 코드만 믿지 않는다 — 양쪽 다.** D5 는 «성공이라는 말»을 안 믿었는데,
  #   «실패라는 말»도 똑같이 안 믿어야 한다. 실측(2026-09-02 · PR #124): `--delete-branch`
  #   가 붙어 있던 판에서 **머지는 됐는데 뒷정리가 죽어** gh 가 non-zero 를 냈고, 이 자리가
  #   「❌ 머지 실패」라고 보고했다. 사람이 그 말을 믿고 다시 밀려다 §④ 에 막혔다.
  #   틀린 실패 보고는 틀린 성공 보고만큼 비싸다 — 상태를 **재고** 말한다.
  git fetch -q origin
  if git merge-base --is-ancestor HEAD origin/main 2>/dev/null; then
    echo "   🔺 gh 는 실패라고 했지만 **머지는 됐습니다** — 뒷정리만 실패한 것입니다"
  else
    echo "❌ 머지 실패 — PR #$PR_NUM 는 열려 있습니다"
    exit 1
  fi
fi
git push origin --delete "$BR" >/dev/null 2>&1 \
  && echo "   ✅ 원격 브랜치 정리" \
  || echo "   🔺 원격 브랜치가 안 지워졌습니다 (머지는 됐습니다) — 나중에 치우세요"

# 🔴 «gh 가 성공이라고 했다»를 성공으로 삼지 않는다 — 도달을 실측한다.
#    §⑥ 이 적어 둔 그 사고(«성공이라고 말했는데 main 에 없었다»)의 같은 자리다.
git fetch -q origin
if git merge-base --is-ancestor HEAD origin/main; then
  echo
  echo "✅ 끝났습니다 — main 에 **도착**했습니다 (PR #$PR_NUM · $(git rev-parse --short origin/main))"
else
  echo "🔴 gh 는 성공이라는데 origin/main 에서 이 커밋이 안 보입니다 — 사람이 봐야 합니다"
  exit 1
fi
