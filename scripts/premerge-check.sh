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
#   ./scripts/premerge-check.sh --merge-content   # (무력 — ADR-0177 이 걷었다. 받기만 한다)
#   ./scripts/premerge-check.sh --base origin/main
#
# exit: 0 머지 가능 · 1 아직 아님(이유 출력) · 3 정지 신호(halt)
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1

BASE="origin/main"
MERGE_CONTENT=0
while [ $# -gt 0 ]; do
  case "$1" in
    # 🔴 2026-09-02 오후부터 **아무 일도 안 한다** (ADR-0177 이 ⓓ 를 걷었다).
    #    그래도 «모르는 인자»로 죽이지는 않는다 — 문서·기억에 남은 명령이 갑자기
    #    실패하면 사람은 생짜 git 으로 돌아간다(CLAUDE.md §커밋 위생 8 의 그 교훈).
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
# ── 제작 스프린트 ⓘ (2026-09-08 ~ 09-21 · ADR-0348 D1) ────────────────────────
# 스프린트 중엔 새 ADR·새 규칙이 0 이어야 한다. **막지 않는다** — 막는 기계를 또 만들지
# 않기로 한 결정이다. 새 결정 파일이나 새 규칙 머리글이 보이면 ⓘ 로 알리고 지나간다.
_today="$(date +%Y-%m-%d)"
if [[ "$_today" > "2026-09-07" && "$_today" < "2026-09-22" ]]; then
  for f in ${CHANGED[@]+"${CHANGED[@]}"}; do
    case "$f" in
      docs/decisions/0348-*) ;;
      docs/decisions/[0-9]*.md)
        git cat-file -e "origin/main:$f" 2>/dev/null || note "ⓘ 스프린트 중 새 ADR: $f — 편이 막혀서 생긴 것이어야 한다 (ADR-0348 D1)";;
      scripts/check-*.py|scripts/*-prompt.py)
        git cat-file -e "origin/main:$f" 2>/dev/null && \
          { git diff "origin/main" -- "$f" | grep -qE '^\+# ── [A-Z]+[0-9]+' && note "ⓘ 스프린트 중 새 규칙 머리글: $f (ADR-0348 D1)"; } ;;
    esac
  done
fi

# 편 산출물 폴더 추리기
# 🔴 **두 벌이다** (2026-09-21 · ADR-0472):
#      EPISODES   = 이 머지가 «싣고 가는» 편 — 알림(ⓓ)용. 캡션만 고쳐도 여기엔 뜬다.
#      BUILD_EPS  = 그중 **빌드 입력이 바뀐** 편 — 하드 게이트(ⓖ ship-check)는 이쪽만 본다.
#    ship-check 가 보는 것은 «A 를 고쳤는데 파생 B 가 낡았나»다(그 스크립트 머리 주석).
#    `caption.txt` 와 메모(`*.md`)에는 **파생이 하나도 없다** — 렌더도 합성도 그것을 안 읽는다.
#    그 둘만 바뀐 편에 ship-check 를 거는 것은 이 게이트의 목적 밖이고, 값은 컸다:
#    2026-09-21 실측 — 예약된 9편의 캡션만 고치는 브랜치가 막혔는데, 실패 내용은 전부
#    **캡션과 무관한 기존 결함**이었다(잘그렸네 14건 · 저리가 5건 · 산출물을 다 채운 뒤에도).
#    통과시키려면 **이미 승인되고 예약된 영상을 다시 구워야** 한다 —
#    「완성본은 잘라 쓴다, 다시 굽지 않는다」가 막는 바로 그 일이다.
#    🔺 ADR-0177 을 **뒤집지 않는다.** 빌드 입력이 하나라도 바뀌면 여기는 그대로 하드다.
EPISODES=""
BUILD_EPS=""
for f in ${CHANGED[@]+"${CHANGED[@]}"}; do
  case "$f" in
    output/drafts/*)
      d="${f#output/drafts/}"; d="output/drafts/${d%%/*}"
      case "$EPISODES" in *"|$d|"*) ;; *) EPISODES="${EPISODES}|$d|" ;; esac
      _build=1
      case "$f" in
        */caption.txt|*.md) _build=0 ;;
        */storyboard.json)
          # 연구 메타(meta.research · meta.captionResearch)만 바뀌었으면 렌더되는 게 없다.
          # 판정은 `_sb_build_diff.py` 가 하고 **fail-closed** 다 — 모르면 빌드 입력이다.
          python3 scripts/_sb_build_diff.py "$BASE" "$f" 2>/dev/null && _build=0 ;;
      esac
      if [ "$_build" = 1 ]; then
        case "$BUILD_EPS" in *"|$d|"*) ;; *) BUILD_EPS="${BUILD_EPS}|$d|" ;; esac
      fi ;;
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

# ── ⓓ 어떤 편이 실려 가는가 (알림 — 막지 않는다) ──────────────────
# 🔴 **2026-09-02 오후에 걷었다** (사용자 지시 · ADR-0177). 아침에 여기에
#    「편 산출물이 걸린 브랜치는 기본이 «머지 안 함»」을 넣은 건 **내가 낸 조건**이었고,
#    사용자 지시는 「머지도 시스템이 해야해」였다. 지시에 없던 관문을 하나 더 세운 것이다.
#    🔴 그리고 이 관문은 **게이트 ② 를 대신하지 못했다.** 게이트 ② 는 «사용자가 완성본을
#    봤는가»인데, 여기서 막아 봐야 사람이 보는 자리는 여전히 파이프라인 밖이고
#    막힌 것은 «머지»뿐이다 — 승인은 승인대로 안 받고 브랜치만 쌓인다. 그게 이 레포가
#    제일 비싸게 겪은 상태다(안 밀린 36커밋 · CLAUDE.md §커밋 위생 7).
#    👉 그래서 여기서는 **무엇이 나가는지 적기만** 하고, 편의 품질은 아래 ⓖ 가 하드로 본다.
if [ -n "$EPISODES" ]; then
  EPS="$(printf '%s' "$EPISODES" | tr '|' '\n' | grep -v '^$' | sort -u)"
  echo "   📦 이 머지가 싣고 가는 편:"
  echo "$EPS" | sed 's/^/     /'
  # 🔴 **빌드 입력이 안 바뀐 편은 여기서 말하고 지나간다** (ADR-0472). 조용히 건너뛰면
  #    다음 사람이 «ship-check 가 돌았다»고 믿는다 — 헛도는 게이트와 겉이 같아진다.
  for _d in $EPS; do
    case "$BUILD_EPS" in *"|$_d|"*) ;; *)
      note "ⓘ $_d — 빌드 입력이 안 바뀌어 ship-check 를 건너뜁니다 (캡션·메모만)";;
    esac
  done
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
# 🔴 규칙은 하나다: `X.py`·`X.sh`(`ops/` 는 `X.html` 도)를 만졌으면 옆의 `X.test.sh` 를 돌린다.
#    C7 을 고칠 때 사람이 손으로 한 판정이 이것이다 — 기계로 옮긴다.
# 🔴 2026-10-16 — `scripts/` 밖으로 넓혔다. 그날부터 `ops/` 에 짝 시험이 생겼는데
#    (ops/room.test.sh · ops/install-schedule.test.sh · ops/runner.test.sh · ops/cockpit/index.test.sh)
#    여기가 `scripts/*` 만 봐서 머지 때 **한 번도 안 돌았다** — 실패가 아니라 «무성한 통과»
#    (CLAUDE.md §세션이 여럿이다 8). 시험은 premerge-check.test.sh 「ⓕ 짝 시험은 scripts/ 밖도 본다」.
#    case 의 `*` 는 `/` 도 삼키므로 `ops/*.sh` 는 깊이를 안 가린다 — `scripts/*` 와 같은 뜻이다.
SEEN=""; RAN=0
for f in ${CHANGED[@]+"${CHANGED[@]}"}; do
  case "$f" in scripts/*.py|scripts/*.sh|ops/*.py|ops/*.sh|ops/*/*.html) ;; *) continue ;; esac
  stem="${f%.py}"; stem="${stem%.sh}"; stem="${stem%.html}"; stem="${stem%.test}"
  # 🔴 보관(`scripts/_archive/`)은 레포 검사 밖이다 — check-harness ⑧ 과 같은 기준 (2026-09-07 · ADR-0348).
  #    옮긴 파일은 «바뀐 파일»로 잡히지만 그 짝 시험은 옮겨진 원본을 부르므로 돌릴 수 없다.
  case "$f" in scripts/_archive/*) continue ;; esac
  t="${stem}.test.sh"
  [ -f "$t" ] || continue
  case "$SEEN" in *"|$t|"*) continue ;; esac
  SEEN="${SEEN}|$t|"; RAN=$((RAN + 1))
  echo "▶ $t"
  lg="/tmp/lt-pm-$(basename "$stem")-$$.log"
  if LT_IN_PREMERGE=1 bash "$t" >"$lg" 2>&1; then note "✅ 통과"; ck "$t (내가 만진 검사기의 짝 시험)"; else fail "$t 실패"; note "로그: $lg"; fi
done
[ "$RAN" = 0 ] && note "(바뀐 검사기 없음 — 돌릴 짝 시험이 없습니다)"

# ── ⓖ 편이 걸렸으면 ship-check (하드) ─────────────────────────────
# 🔴 이 게이트는 한글 경로 때문에 **한 번도 안 걸렸다**(위 머리말 · e3 세션 제보).
#    이제 진짜로 걸린다.
# 🔴 **2026-09-02 오후: 탈출구를 없앴다** (사용자 지시 · ADR-0177).
#    오전 판은 `--merge-content` 로 사람이 승인했으면 «알리되 막지 않는다»였다.
#    그 논리의 전제는 «사람이 완성본을 보고 승인한다»였는데, 같은 지시로 자동 머지가
#    열리면서 **그 사람이 없어졌다.** 알릴 상대가 없는 경고는 로그일 뿐이다.
#    👉 사람이 안 볼 것이면 기계가 봐야 한다. 여기는 다시 하드다.
#    🔴 대가를 미리 적어 둔다: 재고 5편이 전부 실패 상태다(2026-09-02 실측 · 4~9건씩).
#    그 편들을 만지는 브랜치는 **고치기 전엔 못 머지한다.** 그게 이 선택의 값이고,
#    남는 일은 ADR-0170 「남는 것」이 아니라 ADR-0177 이 받는다.
# 🔴 **BUILD_EPS 다 — EPISODES 가 아니다** (ADR-0472 · 위 «두 벌이다» 주석).
if [ -n "$BUILD_EPS" ] && [ -x scripts/ship-check.sh ]; then
  for d in $(printf '%s' "$BUILD_EPS" | tr '|' '\n' | grep -v '^$' | sort -u); do
    [ -f "$d/storyboard.json" ] || continue
    echo "▶ ship-check: $d"
    lg="/tmp/lt-pm-ship-$$.log"
    if ./scripts/ship-check.sh "$d" >"$lg" 2>&1; then
      note "✅ 통과"; ck "ship-check $d"
    else
      fail "ship-check 실패 $(grep -cE '❌' "$lg")건 — $d"
      grep -E "❌" "$lg" | head -6 | sed 's/^/     /'
      note "전체 로그: $lg"
    fi
  done
fi

# ── ⓘ 규칙 번호 겹침 — base 와 «둘 다 새로 심었나» ────────────────
# 🔴 2026-09-02 실측 (ADR-0193). 두 브랜치가 각각 `S73`·`S74` 를 새로 심었고 **둘 다
#    머지됐다.** 각자 브랜치에선 겹칠 게 없었고, 합쳐진 뒤에야 같은 번호가 두 규칙이 됐다.
#    ⓔ 의 `check-harness` C8 이 그 상태를 잡지만, 여기서 **먼저** 잡으면 «어느 규칙과
#    부딪혔는지»를 base 쪽 제목까지 붙여 말할 수 있다 — 고치는 사람이 알아야 하는 게
#    그거다. (ce 요청 · 「예약만으로는 재발합니다」)
echo "▶ 규칙 번호 — $BASE 와 겹치는 새 규칙"
_RN="$(python3 - "$BASE" <<'RN_EOF'
import re, subprocess, sys
BASE = sys.argv[1]
HEAD_RE = re.compile(r"^\s*#\s*──\s*([A-Z]{1,3}[0-9]{1,3}(?:-[a-z][a-z0-9]*)?)\.\s+(.*)$")
DROP = re.compile(r"ADR-[0-9]{4}|[0-9]{4}-[0-9]{2}-[0-9]{2}|[0-9]+")

def bigrams(t):
    t = re.split(r"──|\(", t)[0]
    t = re.sub(r"[^0-9A-Za-z가-힣]+", "", DROP.sub(" ", t))
    return {t[i:i + 2] for i in range(len(t) - 1)}

def defs(text):
    out = {}
    for ln in text.split("\n"):
        m = HEAD_RE.match(ln)
        if m:
            out.setdefault(m.group(1), []).append(m.group(2).strip())
    return out

def show(ref, path):
    r = subprocess.run(["git", "show", "%s:%s" % (ref, path)],
                       capture_output=True, text=True)
    return r.stdout if r.returncode == 0 else ""

files = subprocess.run(["git", "diff", "--name-only", "%s...HEAD" % BASE],
                       capture_output=True, text=True).stdout.split()
bad = 0
for p in files:
    if not (p.startswith("scripts/") and p.endswith(".py")):
        continue
    mine, base = defs(show("HEAD", p)), defs(show(BASE, p))

    def same(a, b):
        ga, gb = bigrams(a), bigrams(b)
        if not ga or not gb:
            return True
        return len(ga & gb) / min(len(ga), len(gb)) >= 0.4

    for rule, titles in sorted(mine.items()):
        if rule not in base:
            continue                       # base 가 안 쓰는 번호 — 겹칠 게 없다
        # 🔴 «내가 **새 뜻**을 이 번호에 얹었나»를 본다. base 에 이미 있는 뜻이면
        #    겹침이 아니다 — 번호를 **비운** 경우(이중 정의를 풀어 내 규칙을 옮긴 경우)가
        #    정확히 그 모양이고, 그걸 반려하면 고치는 쪽을 막는다. 실측: ADR-0193 작업이
        #    처음에 자기 자신한테 걸렸다.
        for t in titles:
            if any(same(t, bt) for bt in base[rule]):
                continue
            bad += 1
            print("DUP\t%s\t%s\t%s\t%s" % (p, rule, t[:40], base[rule][0][:40]))
print("N %d" % bad)
RN_EOF
)"
if echo "$_RN" | grep -q '^N 0$'; then
  note "✅ 겹침 0건"; ck "규칙 번호 — $BASE 가 이미 쓰는 번호로 새 규칙을 심지 않았다"
else
  # 🔴 `... | while read` 는 서브셸이라 FAIL_N 이 안 오른다 (bash 3.2 에도 해당).
  #    임시 파일로 받아 **바깥 셸에서** 돈다 — 안 그러면 «실패를 찍고도 통과»한다.
  _RNF="/tmp/lt-pm-rulenum-$$.tsv"
  echo "$_RN" | grep '^DUP' > "$_RNF" || true
  while IFS="$(printf '\t')" read -r _ f r mine base; do
    [ -n "${r:-}" ] || continue
    fail "규칙 번호 «$r» 이 $f 에서 겹칩니다 — 내 것 「$mine」 ↔ $BASE 「$base」. \
\`./scripts/rule-claim.sh $(echo "$r" | sed 's/[0-9].*//')\` 로 새 번호를 받아 옮기세요 (ADR-0193)"
  done < "$_RNF"
  rm -f "$_RNF"
fi

# ── ⓗ ADR 인용 (하드 실패만) ──────────────────────────────────────
# 🔺·🔸 경고는 사람 판정이라 머지를 막지 않는다. **없는 번호를 인용한 것**만 막는다.
# 🔴 **원장 정합이 게이트에 없었다** (2026-09-19 실측 · ADR-0439 후속).
#    어제 SCORECARD 에 규칙 두 줄을 넣으면서 **없는 상태 어휘를 지어냈고**, 그걸 보는 기계
#    (`score-rules.py`)가 이 게이트에 **한 곳도 안 걸려 있어서** PR #332 가 깨진 원장을
#    싣고 머지됐다. 규칙의 만료일·재판정 표본을 세는 유일한 기계다.
if [ -f scripts/score-rules.py ]; then
  echo "▶ score-rules.py — 규칙 원장 정합 (만료·모순·유령 배선)"
  if python3 scripts/score-rules.py >"/tmp/lt-pm-score-$$.log" 2>&1; then
    echo "   ✅ 원장 정합"
  else
    echo "   ❌ 원장이 깨졌다:"
    sed -n '1,25p' "/tmp/lt-pm-score-$$.log" | sed 's/^/     /'
    # 🔴 **여기 있던 `FAILS="$FAILS …"` 는 게이트를 통째로 죽이고 있었다** (2026-09-29 실측).
    #    이 스크립트의 실패 기록은 `fail()`(FAIL_N·FAIL_MSG)인데 이 한 자리만 `FAILS` 라는
    #    **아무도 안 읽는 변수**를 썼다. 초기화가 없으니 `set -u` 아래서 우변이 unbound 로
    #    터지고, 그 순간 **뒤에 남은 게이트가 한 줄도 안 돈다**(check-adr-citations · ship-check…).
    #    실패 하나가 나머지 판정을 통째로 가려 왔다 — 실패하지 않고 «안 보이는» 자리라
    #    CLAUDE.md §9 가 부르는 그 병이다. 실측: 원장 상한 초과 한 건에 스크립트가 죽었다.
    fail "score-rules.py — 규칙 원장 정합 실패"
  fi
fi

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
echo "      그건 사람 몫입니다 — 더 볼 게 남았으면 --no-merge 로 PR 까지만 하세요."
exit 0
