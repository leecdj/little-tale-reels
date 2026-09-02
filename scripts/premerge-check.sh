#!/usr/bin/env bash
# 🔴 머지 자격을 판정한다 — 이 레포엔 CI 도 사람 리뷰어도 없으므로 **여기가 유일한 심판이다.**
#
# 왜 생겼나 (2026-09-02 · 사용자 지시 「머지도 시스템이 해야해」):
#   「끝 = push + PR」이었다. 게이트를 다 통과한 작업이 **PR 로 쌓인 채** 사람 손을 기다렸고,
#   그 사이 다른 세션이 낡은 base 에서 갈라졌다. 절대룰 8 을 한 칸 더 올린다 — **main 도착.**
#
# 🔴 **게이트를 «내 브랜치»가 아니라 «origin/main 을 합친 상태»에서 돌린다.**
#   근거는 같은 날 난 사고다: PR #118 은 양쪽 브랜치가 각자 멀쩡했는데 **합친 결과를 아무도
#   안 돌려 봤다.** ADR 셋을 파일명만 0161~0163 으로 옮기고 속(frontmatter `adr:`)은 안
#   옮겨서, 머지된 origin/main 에서 `check-harness.py` 가 C7 로 실패했다.
#   **두 브랜치가 각자 초록인 것은 합집합이 초록이라는 뜻이 아니다.**
#
# 🔴 이 스크립트는 **아무것도 바꾸지 않는다.** 판정만 한다.
#   통합(`git merge origin/main`)은 부르는 쪽(`branch-finish.sh`)이 한다. 검사가 트리를
#   고치면 「검사했는데 뭐가 달라졌지」가 되고, 실패했을 때 되돌릴 자리가 흐려진다.
#
# 🔴 판정 «로직»을 여기 복사하지 않는다. 기존 검사기를 **부르기만** 한다.
#   사본이 둘이면 한쪽이 낡는다(CLAUDE.md §9). 면제(WAIVABLE)·BGM 규칙 같은 것의 권위는
#   계속 그 검사기에 있고, 그쪽이 바뀌면 여기 손 안 대도 따라온다.
#
# 🔴 **경로는 전부 `-z`(NUL) 로 받는다.** 이 레포는 편 폴더가 전부 한글이라, `git diff
#   --name-only` 는 경로를 **따옴표로 감싸고 8진 이스케이프**한다. 그래서 `^output/drafts/`
#   같은 grep 이 **한 줄도 못 잡는다.** 실측(2026-09-02 · e3 세션 제보): `branch-finish.sh`
#   §③ 의 ship-check 게이트가 그 이유로 **이 레포에서 한 번도 안 걸렸다** — 실패가 아니라
#   헛돌았고, 「통과」처럼 보였다. CLAUDE.md §9 ②가 적어 둔 그 병의 같은 얼굴이다.
#   그리고 `$(...)` 에 담지 않는다 — 명령 치환은 NUL 을 **먹는다**(전부 한 줄이 된다).
#
# 🔴 bash 3.2 에서 돈다 (macOS 기본). `mapfile -d`(4.4+)·`declare -A`(4+) 안 쓴다.
#
# 쓰는 법:
#   ./scripts/premerge-check.sh                   # 판정만
#   ./scripts/premerge-check.sh --merge-content   # 편 산출물을 «사람이 승인했다»고 명시
#   ./scripts/premerge-check.sh --base origin/main
#
# exit: 0 머지 가능 · 1 아직 아님(이유 출력) · 3 정지 신호(halt)
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1

BASE="origin/main"
MERGE_CONTENT=0
while [ $# -gt 0 ]; do
  case "$1" in
    --merge-content) MERGE_CONTENT=1; shift ;;
    --base) BASE="${2:-origin/main}"; shift 2 ;;
    -h|--help) sed -n '1,45p' "$0"; exit 0 ;;
    *) echo "❌ 모르는 인자: $1"; exit 1 ;;
  esac
done

# 🔴 **재진입 가드** (2026-09-02 · 자기 자신을 돌리다 무한 재귀를 냈다).
#   ⓕ 의 짝 시험 규칙은 「`scripts/X.sh` 를 만졌으면 `scripts/X.test.sh` 를 돌린다」인데,
#   내가 만진 게 **이 파일 자신**이면 `premerge-check.test.sh` 를 부르고, 그 시험은 다시
#   `premerge-check.sh` 를 부른다 — 끝나지 않는다. 실측: 프로세스가 계속 불어났고
#   **실패가 아니라 «영원히 안 끝남»**이었다. 게이트가 멈추는 것보다 나쁜 건 안 멈추는 것이다.
if [ -n "${LT_IN_PREMERGE:-}" ]; then
  echo "   (premerge-check 안에서 다시 불렸습니다 — 재귀를 끊고 건너뜁니다)"
  exit 0
fi

FAIL_N=0
FAIL_MSG=""
fail() { FAIL_N=$((FAIL_N + 1)); FAIL_MSG="${FAIL_MSG}   · $1
"; }
note() { echo "   $*"; }
# 🔴 «무엇이 실제로 확인됐나»를 사람이 볼 수 있게 모은다 (f9 세션 요청 · 2026-09-02).
#    자동화가 늘수록 통과/실패 두 글자만 남는데, 그러면 사람이 **어디에 개입할지**를 모른다.
CHECKED=""
ck() { CHECKED="${CHECKED}     ✓ $1
"; }

# ── ⓐ 정지 신호 ────────────────────────────────────────────────────
HALT="$(dirname "$0")/halt.sh"
if [ -x "$HALT" ] && ! "$HALT" check merge >/dev/null 2>&1; then
  echo "🛑 정지 신호가 걸려 있습니다 (merge) — 머지하지 않습니다"
  "$HALT" status 2>/dev/null || true
  exit 3
fi

BR="$(git rev-parse --abbrev-ref HEAD)"
case "$BR" in
  main|HEAD) echo "❌ 지금 브랜치가 $BR 입니다"; exit 1 ;;
esac
echo "▶ 머지 자격 판정 — $BR (base $BASE)"

# ── 바뀐 파일 (NUL 분리 · 명령 치환에 담지 않는다) ────────────────
CHANGED=()
while IFS= read -r -d '' f; do
  [ -n "$f" ] && CHANGED+=("$f")
done < <(git diff --name-only -z "$BASE"...HEAD 2>/dev/null)
note "바뀐 파일 ${#CHANGED[@]}개"

# 편 산출물 폴더 추리기
EPISODES=""
for f in ${CHANGED[@]+"${CHANGED[@]}"}; do
  case "$f" in
    output/drafts/*)
      d="${f#output/drafts/}"; d="output/drafts/${d%%/*}"
      case "$EPISODES" in *"|$d|"*) ;; *) EPISODES="${EPISODES}|$d|" ;; esac ;;
  esac
done

# ── ⓑ 내 범위의 미커밋 변경 ────────────────────────────────────────
# 🔴 «내 범위»인 이유는 CLAUDE.md §커밋 위생 7 에 있다. 이 레포는 워킹 트리가 늘 더러워서
#    `git status` 전체를 보면 **남의 untracked** 때문에 멈춘다. 옛 가드가 그래서 실패했고
#    사람이 push·PR 을 손으로 밟았다(PR #60). 막는 건 둘뿐이다: 내가 만진 경로 + staged.
DIRTY=0
for f in ${CHANGED[@]+"${CHANGED[@]}"}; do
  if ! git diff --quiet -- "$f" 2>/dev/null; then
    [ "$DIRTY" = 0 ] && echo "🔴 내가 만진 파일에 커밋 안 된 변경이 있습니다:"
    echo "     $f"; DIRTY=1
  fi
done
if [ -n "$(git diff --cached --name-only 2>/dev/null)" ]; then
  echo "🔴 staged 된 채 커밋 안 된 것이 있습니다:"; DIRTY=1
fi
[ "$DIRTY" = 1 ] && fail "커밋 안 된 변경 — 이대로 머지하면 그 변경은 안 올라갑니다"

# ── ⓒ base 를 합친 상태인가 ────────────────────────────────────────
# 🔴 이 판정이 이 스크립트의 존재 이유다 (머리말의 PR #118 사고).
if ! git merge-base --is-ancestor "$BASE" HEAD 2>/dev/null; then
  BEHIND="$(git rev-list --count "HEAD..$BASE" 2>/dev/null || echo '?')"
  fail "$BASE 가 $BEHIND 커밋 앞서 있습니다 — **합친 상태에서 게이트를 돌려야** 합니다"
  note "→ branch-finish.sh 가 통합을 대신 합니다. 손으로: git merge $BASE"
  note "  (합치기 전 초록은 «내 것»만 초록입니다 — 합집합은 아무도 안 돌려 봤습니다)"
fi

# ── ⓓ 사람 승인이 걸린 산출물인가 ─────────────────────────────────
# 🔴 기계 게이트가 전부 파래도 «사용자가 완성본을 봤는가»는 기계가 못 본다.
#    CLAUDE.md 자동화 경계가 「최종 승인 · 게시 = 사람 필요」로 이미 못박아 뒀다.
#    그래서 편 산출물이 걸린 브랜치는 **기본이 «머지 안 함»**이다.
#    🔴 이걸 «--no-merge 를 기억하기»로 두지 않는 이유: 이 레포가 두 번 실패한 모양이
#    「규칙은 있는데 기계가 한 줄도 없다」였다(§커밋 위생 6 · 8). 잊는 날 한 번에 깨진다.
if [ -n "$EPISODES" ]; then
  EPS="$(printf '%s' "$EPISODES" | tr '|' '\n' | grep -v '^$' | sort -u)"
  if [ "$MERGE_CONTENT" = "0" ]; then
    fail "편 산출물이 걸려 있습니다 — **사용자 승인(게이트 ②)** 없이는 자동 머지하지 않습니다"
    echo "$EPS" | sed 's/^/     /'
    note "→ 승인받았으면: branch-finish.sh --merge-content"
  else
    echo "   🔺 편 산출물 머지를 «명시»로 승인했습니다:"
    echo "$EPS" | sed 's/^/     /'
  fi
fi

# 구조 게이트가 깨졌으면 비싼 검사는 안 돌린다 (합치기 전 결과는 어차피 못 믿는다)
if [ "$FAIL_N" -gt 0 ]; then
  echo; echo "❌ 머지 불가 — ${FAIL_N}건:"; printf '%s' "$FAIL_MSG"; exit 1
fi

# ── ⓔ 하네스 계약 ──────────────────────────────────────────────────
echo "▶ check-harness.py"
if python3 scripts/check-harness.py >"/tmp/lt-pm-harness-$$.log" 2>&1; then
  note "✅ 통과"; ck "check-harness.py — 파일·목록·규칙·합성·ADR 사슬 계약"
else
  fail "check-harness.py 실패"
  grep -E '^\s+- ' "/tmp/lt-pm-harness-$$.log" | head -8 | sed 's/^/     /'
  note "전체 로그: /tmp/lt-pm-harness-$$.log"
fi

# ── ⓕ 바뀐 검사기의 «짝 시험» ─────────────────────────────────────
# 🔴 규칙은 하나다: `scripts/X.py`(또는 `X.sh`)를 만졌으면 `scripts/X.test.sh` 를 돌린다.
#    C7 을 고칠 때 사람이 손으로 한 판정이 이것이다 — 기계로 옮긴다.
SEEN=""; RAN=0
for f in ${CHANGED[@]+"${CHANGED[@]}"}; do
  case "$f" in scripts/*.py|scripts/*.sh) ;; *) continue ;; esac
  stem="${f%.py}"; stem="${stem%.sh}"; stem="${stem%.test}"
  t="${stem}.test.sh"
  [ -f "$t" ] || continue
  case "$SEEN" in *"|$t|"*) continue ;; esac
  SEEN="${SEEN}|$t|"; RAN=$((RAN + 1))
  echo "▶ $t"
  lg="/tmp/lt-pm-$(basename "$stem")-$$.log"
  if LT_IN_PREMERGE=1 bash "$t" >"$lg" 2>&1; then note "✅ 통과"; ck "$t (내가 만진 검사기의 짝 시험)"; else fail "$t 실패"; note "로그: $lg"; fi
done
[ "$RAN" = 0 ] && note "(바뀐 검사기 없음 — 돌릴 짝 시험이 없습니다)"

# ── ⓖ 편이 걸렸으면 ship-check ────────────────────────────────────
# 🔴 2026-09-02 재배치: 전에는 이 실패가 **PR 자체를 막게** 돼 있었다(branch-finish §③).
#    그런데 위 머리말대로 그 게이트는 한글 경로 때문에 **한 번도 안 걸렸다.** 이제 진짜로
#    걸리므로, 켜는 순간 재고가 한꺼번에 빨개진다 — 실측(2026-09-02 · origin/main):
#    **편 5개 전부 실패**(4~9건씩). 그래서 두 갈래로 나눈다:
#      · 승인 없이(기본)      → 위 ⓓ 가 이미 막았다
#      · `--merge-content` 로 사람이 승인했으면 → **알리되 막지 않는다**
#    근거: 편 산출물의 최종 권위는 사람이다(CLAUDE.md 자동화 경계). 사람이 완성본을 보고
#    승인했는데 기계가 그 위에 거부권을 갖는 구조면, 승인이라는 말이 뜻을 잃는다.
#    시스템 계약(ⓔ·ⓕ)은 사람이 볼 수 없는 것이라 계속 하드다 — 거기는 안 연다.
if [ -n "$EPISODES" ] && [ -x scripts/ship-check.sh ]; then
  for d in $(printf '%s' "$EPISODES" | tr '|' '\n' | grep -v '^$' | sort -u); do
    [ -f "$d/storyboard.json" ] || continue
    echo "▶ ship-check: $d"
    lg="/tmp/lt-pm-ship-$$.log"
    if ./scripts/ship-check.sh "$d" >"$lg" 2>&1; then
      note "✅ 통과"; ck "ship-check $d"
    elif [ "$MERGE_CONTENT" = "1" ]; then
      note "🔺 ship-check 실패 $(grep -cE '❌' "$lg")건 — **사람이 승인했으므로 막지 않습니다**"
      grep -E "❌" "$lg" | head -6 | sed 's/^/     /'
      note "전체 로그: $lg"
    else
      fail "ship-check 실패 — $d"
      grep -E "❌" "$lg" | head -6 | sed 's/^/     /'
    fi
  done
fi

# ── ⓗ ADR 인용 (하드 실패만) ──────────────────────────────────────
# 🔺·🔸 경고는 사람 판정이라 머지를 막지 않는다. **없는 번호를 인용한 것**만 막는다.
if [ -f scripts/check-adr-citations.py ]; then
  echo "▶ check-adr-citations.py"
  if python3 scripts/check-adr-citations.py >"/tmp/lt-pm-cite-$$.log" 2>&1; then
    note "✅ 하드 실패 없음"; ck "check-adr-citations.py — 없는 ADR 번호 인용 0건"
  else
    fail "check-adr-citations.py 하드 실패 — 없는 ADR 번호를 인용합니다"
    grep -E '🔴' "/tmp/lt-pm-cite-$$.log" | head -6 | sed 's/^/     /'
  fi
fi

echo
if [ "$FAIL_N" -gt 0 ]; then
  echo "❌ 머지 불가 — ${FAIL_N}건:"
  printf '%s' "$FAIL_MSG"
  echo "   🔴 PR 은 열려 있습니다. 고치고 다시 부르면 됩니다."
  exit 1
fi
# 🔴 사람이 볼 요약 — «무엇이 확인됐고 무엇은 안 봤나»
echo "✅ 머지 자격 통과 — 확인된 것:"
printf '%s' "$CHECKED"
echo "     ✓ origin/main 을 합친 상태에서 쟀습니다 (각자 초록 ≠ 합집합 초록)"
echo "   🔺 기계가 «안» 본 것: 카피 품질 · 앵글 판단 · 완성본의 인상."
echo "      그건 사람 몫입니다 — 편 산출물이 걸리면 --merge-content 로 명시해야 넘어갑니다."
exit 0
