#!/usr/bin/env bash
# 검사 규칙 번호(`S77`·`P9`·`R11-16` …)를 **센다**가 아니라 **받는다** — 발급의 유일한 자리.
#
# 🔴 왜 생겼나 (2026-09-02 실측 · ADR-0193):
#   ADR 번호는 `_adr_number.sh` 로 **예약**하는데 **규칙 번호는 아직 «세고» 있었다.**
#   그래서 같은 날 두 브랜치가 각각 `S73`·`S74` 를 새로 심었고 **둘 다 머지됐다** —
#   `check-storyboard.py` 에 같은 번호가 두 번 정의된 채로.
#     S73 = 줄 단위 화자(ADR-0169)   ↔  S73 = 연구 선생님 해설 톤(ADR-0180)
#     S74 = 판은 호명 컷에만(ADR-0171) ↔ S74 = 연구 구간 쉬운 말(ADR-0173)
#   같은 병이 **8월에도 이미 났다** — `S61` 이 「인용이 하나는 있어야 한다」(08-23)와
#   「예고 컷 금지」(08-24) 둘이다. 아무도 못 봤다: 시험은 규칙 번호를 grep 으로 재는데
#   **번호가 같으면 남의 시험이 내 증거가 된다.** 양쪽이 서로를 만족시켰다.
#
# 🔴 «세기»가 왜 못 막나 — 세는 순간 남의 브랜치는 **안 밀려 있다.** 밀린 뒤에 봐도
#   늦다(둘 다 머지된 뒤에야 겹침이 드러난다). ADR 이 이미 배운 것을 그대로 옮긴다:
#   **원격 ref 가 심판이다** (`refs/rule-claims/<NS>/<NNN>`). 이미 있으면 push 가 거부된다.
#
# 🔴 받은 번호는 **계속 당신 것**이다. 더 큰 번호가 생겨도 버리지 마라 —
#   필요한 건 «최댓값»이 아니라 «유일성»이다.
#
# 쓰는 쪽: scripts/rule-claim.sh
#   . "$ROOT_DIR/scripts/_rule_number.sh"
#   NUM="$(lt_rule_claim S "<주인>")"      # → 77 (숫자만. 접두어는 부르는 쪽이 붙인다)

# ── 어느 검사기가 어느 접두어를 쓰나 ────────────────────────────────
# 🔴 여기 없는 접두어는 발급을 거부한다 — 「어디 규칙인지 모르는 번호」가 제일 위험하다.
#   새 검사기를 만들면 여기에 한 줄 적는다(안 적으면 rule-claim.sh 가 그렇게 말한다).
lt_rule_file() {
  case "$1" in
    S)   echo "scripts/check-storyboard.py" ;;
    P)   echo "scripts/check-prompts.py" ;;
    R11) echo "scripts/check-render.py" ;;
    R)   echo "scripts/check-render.py" ;;
    C)   echo "scripts/check-harness.py" ;;
    A|B|Q) echo "scripts/check-comment.py" ;;
    K)   echo "scripts/check-clip-motion.py" ;;
    # 🔴 간판(프로필) 검사기 — 2026-10-01 신설. 전에는 `P` 를 썼는데 그 접두어가
    #    **세 가지 뜻**이었다: 그림 프롬프트(check-prompts) · 간판(check-profile) ·
    #    문서 원칙(docs/PRINCIPLES.md P0~P8). 시험이 규칙을 **번호로 grep** 하므로
    #    번호가 같으면 **남의 시험이 내 규칙의 증거**가 된다(S61 이 그 병으로 열흘
    #    넘게 안 보였다). 간판을 `N` 으로 떼어 낸다 (ADR-0580).
    N)   echo "scripts/check-profile.py" ;;
    # 🔴 자막↔장면 대조 검사기 — 2026-10-01 신설. 전에는 `S` 를 써서 대본 검사기의
    #    S1~S5 와 **같은 번호가 다른 뜻**이었다 (ADR-0580).
    D)   echo "scripts/check-scene-subtitle.py" ;;
    # 🆕 브리프 트랙(AI 시대 교육 카드뉴스) 계약 — 2026-09-03 신설 (ADR-0258)
    E)   echo "scripts/check-brief.py" ;;
    *)   echo "" ;;
  esac
}

# 규칙 번호를 줄에서 뽑는다 — 머리글(`# ── S77.`) · 반려 문구(`"S77 …"`) · 문서 정의 행.
# 🔴 셋을 다 봐야 한다. 하나만 보면 샌다 — 머리글 없이 문구만 있는 규칙도, 그 반대도,
#    **코드에 한 줄도 없이 문서에만 사는 규칙도** 실제로 있다(아래 `lt_rule_known_max` ⑥).
lt_rule_nums_in() {                      # $1=접두어  (stdin 으로 파일 내용)
  # 🔴 **접두어와 번호 사이의 «-» 를 같이 본다** (2026-09-05 · ADR-0323).
  #    옛 판은 `R11N` 만 봤는데 픽셀 규칙은 처음부터 **`R11-N`** 으로 쓰여 있었다.
  #    그래서 이 함수가 `check-render.py` 에서 **한 건도 못 읽고** R11 최댓값이 0 이었고,
  #    `rule-claim.sh R11` 이 **1 부터** 나눠 줬다 — R11-1(자막 밴드)·R11-2(자막 없음)가
  #    이미 사는 번호다. 실측: R111·R112 두 개가 그렇게 나갔다(둘 다 아직 안 심겼다).
  #    🔴 ADR-0193 이 죽이려던 병이 **ADR-0193 을 구현한 도구 안에서** 살아 있었다.
  #    번호가 겹치면 시험이 규칙을 번호로 grep 하므로 **남의 시험이 내 규칙의 증거**가 된다.
  # 🔴 **세 번째 줄(문서 정의 행)은 2026-09-30 에 붙었다** (ADR-0562). 규칙 원장의 절반은
  #    마크다운 표다 — `docs/SCORECARD.md`(이식 규칙 C·예약 S) · `docs/LESSONS.md`(K) ·
  #    `docs/CAPTION-COMMENT.md`(A·B·Q). 그 표의 **첫 칸**이 번호면 그건 «정의»다.
  #    본문 인용(「C12·C14 는 …」)은 일부러 안 센다 — 그걸 세면 아무 문서의 아무 토큰이
  #    번호를 태우고, 실측에서 E 가 27 → **402** 로 튀었다.
  local ns="$1"
  sed -n \
    -e "s/.*# ── ${ns}-\{0,1\}\([0-9]\{1,3\}\)[.-].*/\1/p" \
    -e "s/.*[\"']${ns}-\{0,1\}\([0-9]\{1,3\}\)[ :].*/\1/p" \
    -e "s/^|[[:space:]]*\**\`\{0,1\}${ns}-\{0,1\}0*\([0-9]\{1,3\}\)\`\{0,1\}\**[[:space:]]*|.*/\1/p"
}

lt_rule_resv_dir() { echo "$(git rev-parse --git-common-dir)/rule-reserved"; }

# ── 규칙 번호가 «실물»로 사는 자리 ──────────────────────────────────
# 🔴 검사기 **한 파일**이 아니다 (2026-09-30 실측 · ADR-0562). 옛 판은 `lt_rule_file` 이
#    준 파일 하나만 훑었고, 그래서 `rule-claim.sh C` 가 **C13·C14 를 내줬다** — 둘 다
#    `docs/SCORECARD.md` 가 이미 쓰는 번호다. 전수로 재니 병이 셋이었다:
#      · `C`  — 검사기 12 / 문서 **18**   (SCORECARD 이식 규칙 원장)
#      · `K`  — 배선된 검사기 2 / 실물 **97** (`check-clip-prompts.py` K84·K85 + LESSONS)
#      · `R`  — 검사기 11 / 문서 **40**   (`_archive/check-slides.py` R24~R40)
#    👉 그래서 **접두어 하나가 파일 하나**라는 전제를 버린다. `lt_rule_file` 은 이제
#       «새 규칙을 어디 심나»를 **안내**할 뿐이고, 발급의 심판은 아래 전수 훑기다.
_LT_RULE_CODE_DIR="scripts"
_LT_RULE_DOC_DIR="docs"

# ── 후보 줄을 고르는 자 — **접두어와 무관하다** ───────────────────
# 🔴 접두어마다 428개 ref 를 다시 훑으면 같은 일을 열 번 한다(실측: 한 접두어 5초 ·
#    CPU 40초 → 열이면 CPU 7분). 코퍼스를 **한 번** 모아 두고 접두어별 자(`lt_rule_nums_in`)
#    를 대는 게 같은 답에 10분의 1이다.
# 세 꼴만 고른다 — 머리글 · 반려 문구 · 문서 원장 표의 첫 칸. `lt_rule_nums_in` 이 뽑는 것과
# **같은 세 꼴**이라 이 거르개는 답을 바꾸지 않는다(2026-09-30 실측으로 전 접두어 동일 확인).
_LT_RULE_LINE_RX="(──[[:space:]]*[A-Z]{1,3}-?[0-9]{1,3}[.-])|([\"'][A-Z]{1,3}-?[0-9]{1,3}[ :])|(^\|[[:space:]]*\**\`?[A-Z]{1,3}-?[0-9]{1,3}\`?\**[[:space:]]*\|)"

# 한 체크아웃의 검사기·문서에서 후보 줄을 뽑는다 — **안 커밋된 것까지.**
_lt_rule_lines_at() {                    # $1=루트
  { find "$1/$_LT_RULE_CODE_DIR" -name '*.py' -type f 2>/dev/null
    find "$1/$_LT_RULE_DOC_DIR"  -name '*.md' -type f 2>/dev/null
  } | tr '\n' '\0' | xargs -0 grep -hIE -- "$_LT_RULE_LINE_RX" 2>/dev/null
}

# 🔴 코퍼스는 프로세스 안에서 **한 번만** 만든다.
#    **파일이 아니라 변수에 담는다** — 이 파일은 `source` 되므로 `trap` 을 걸 자리가 없고,
#    `.git/` 에 남는 임시 파일은 치울 주인이 없다.
_LT_RULE_CORPUS=""; _LT_RULE_CORPUS_DONE=0
_lt_rule_corpus() {
  local refs w
  if [ "$_LT_RULE_CORPUS_DONE" = 0 ]; then
    # 🔴 **안 머지된 ref 만** 본다 (+ origin/main). 머지된 브랜치의 내용은 이미
    #    origin/main 에 있고, 그건 워킹트리가 안다. 실측: 413 → 50 · 20초 → 1.6초 ·
    #    **번호는 한 접두어도 안 달라졌다.** 이 훑기가 잡으려는 것은 「안 밀린 남의 규칙」뿐이다.
    refs="$( { git for-each-ref --no-merged origin/main --format='%(objectname)' \
                 refs/heads refs/remotes/origin 2>/dev/null
               git rev-parse origin/main 2>/dev/null
             } | sort -u | tr '\n' ' ')"
    _LT_RULE_CORPUS="$(
      {
        # ①③⑥ 본 체크아웃 + **모든 워크트리** — `git worktree list` 첫 줄이 본 체크아웃이다
        git worktree list --porcelain 2>/dev/null | sed -n 's#^worktree ##p' \
          | while read -r w; do _lt_rule_lines_at "$w"; done
        # ② 안 머지된 브랜치 끝 — 남이 안 밀린 채 심은 규칙이 여기 있다
        [ -n "$refs" ] && git grep -hIE -- "$_LT_RULE_LINE_RX" $refs \
            -- "$_LT_RULE_CODE_DIR/*.py" "$_LT_RULE_DOC_DIR/*.md" 2>/dev/null
      } | sort -u
    )"
    _LT_RULE_CORPUS_DONE=1
  fi
  printf '%s\n' "$_LT_RULE_CORPUS"
}

# 🔴 원격 예약 목록도 한 번만 받는다 — 접두어마다 치면 네트워크 왕복이 열 번이다.
_LT_RULE_REMOTE=""; _LT_RULE_REMOTE_DONE=0
_lt_rule_remote_ls() {
  if [ "$_LT_RULE_REMOTE_DONE" = 0 ]; then
    _LT_RULE_REMOTE="$(git ls-remote origin 'refs/rule-claims/*' 2>/dev/null)"
    _LT_RULE_REMOTE_DONE=1
  fi
  printf '%s\n' "$_LT_RULE_REMOTE"
}

# 🔴 캐시를 버린다 — 예약을 민 **뒤**에 다시 세야 할 때 (`--backfill` 이 그렇다).
lt_rule_cache_drop() {
  _LT_RULE_REMOTE=""; _LT_RULE_REMOTE_DONE=0
  _LT_RULE_CORPUS=""; _LT_RULE_CORPUS_DONE=0
}

# ── 지금까지 «알려진» 최댓값 ────────────────────────────────────────
# 여섯 군데를 본다. 하나라도 빠지면 그 자리가 겹침의 입구다.
#   ① 워킹트리  ② 안 머지된 브랜치 끝  ③ 다른 워크트리의 미커밋
#   ④ 로컬 예약  ⑤ 원격 예약  ⑥ 🆕 **문서 원장**(표 첫 칸)
# 🔴 ⑥ 이 없어서 2026-09-30 에 C13·C14 가 두 번째 주인을 얻었다 (ADR-0562).
lt_rule_known_max() {                    # $1=접두어
  local ns="$1" mx=0 n resv
  resv="$(lt_rule_resv_dir)"
  for n in $(
    _lt_rule_corpus | lt_rule_nums_in "$ns"
    # ④ 로컬 예약 장부
    ls "$resv" 2>/dev/null | sed -n "s#^${ns}-\([0-9]\{1,3\}\)\$#\1#p"
    # ⑤ 🔴 원격 예약 — 안 밀린 브랜치도 «예약»은 여기 있다
    _lt_rule_remote_ls | sed -n "s#.*refs/rule-claims/${ns}/0*\([0-9]\{1,3\}\)\$#\1#p"
  ); do
    n=$((10#$n)); [ "$n" -gt "$mx" ] && mx=$n
  done
  echo "$mx"
}

# 🔴 접두어를 여럿 물을 때는 **이걸로** 묻는다 — `$(lt_rule_known_max …)` 는 매번
#    서브셸이라 캐시가 안 산다. 열 번 물으면 코퍼스를 열 번 만든다.
lt_rule_known_max_all() {                # → "접두어 최댓값" 줄들
  local ns
  _lt_rule_corpus >/dev/null; _lt_rule_remote_ls >/dev/null   # 캐시를 이 프로세스에 세운다
  for ns in $(lt_rule_prefixes); do printf '%s %s\n' "$ns" "$(lt_rule_known_max "$ns")"; done
}

lt_rule_remote_up() { git ls-remote --exit-code origin HEAD >/dev/null 2>&1; }

lt_rule_try_claim() {                    # $1=접두어 $2=번호 $3=주인 $4=온라인?
  local ns="$1" num="$2" owner="$3" online="$4" resv obj
  resv="$(lt_rule_resv_dir)"; mkdir -p "$resv"
  [ -e "$resv/${ns}-${num}" ] && return 1
  if [ "$online" = "1" ]; then
    # 🔴 «고유» 객체여야 한다 — 두 세션이 같은 객체를 밀면 git 은 no-op 성공으로 받아
    #    둘 다 이겼다고 믿는다 (`_adr_number.sh` 가 같은 자리에서 배운 것).
    obj="$(git commit-tree "$(git hash-object -t tree -w /dev/null)" \
            -m "rule-claim ${ns}${num} · $owner · $(date -u +%Y-%m-%dT%H:%M:%SZ) · pid$$·$RANDOM" \
            </dev/null 2>/dev/null)" || return 1
    # 🔴 **«이 번호는 남의 것»과 «여기선 예약을 못 쓴다»는 다른 실패다** (2026-09-19 · ADR-0439).
    #    `_adr_number.sh` 가 같은 자리에서 배운 것인데 **이 파일엔 안 옮겨져 있었다** —
    #    원격 컨테이너(폰·웹)의 git 프록시가 `refs/rule-claims/*` push 를 403 으로 막고,
    #    옛 판은 그걸 «남의 것»으로 읽어 50개 후보를 전멸시켰다(mx=105 에서 S106~S155).
    #    번호를 못 받으면 사람은 손으로 센다 — 이 시스템이 막으려던 바로 그 사고다.
    if ! out="$(git push origin "${obj}:refs/rule-claims/${ns}/$(printf '%04d' "$num")" 2>&1)"; then
      case "$out" in
        *403*|*"hung up"*|*"Permission denied"*|*"not authorized"*|*"pre-receive hook declined"*)
          return 2 ;;    # 쓰기 자체가 막혔다 — 다음 번호를 시도해도 같다
        *) return 1 ;;   # 이 번호는 남이 잡았다 — 다음 번호로
      esac
    fi
  fi
  printf '%s\t%s\n' "$owner" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$resv/${ns}-${num}"
  return 0
}

# ── 아는 접두어 전부 ────────────────────────────────────────────────
lt_rule_prefixes() { echo "S P R11 R C A B Q K E"; }

# ── 지금 «실물»로 쓰이는 번호 전부 (최댓값이 아니라 집합) ──────────
# 본 체크아웃만 본다 — 메우기는 «지금 main 이 아는 것»을 원장에 옮기는 일이라
# 남의 안 밀린 브랜치까지 끌어오면 남의 번호를 내 이름으로 예약하게 된다.
lt_rule_inuse() {                        # $1=접두어
  _lt_rule_lines_at "$PWD" | lt_rule_nums_in "$1" | sort -n -u
}

# ── 원장 메우기 — 실물에 있는데 예약이 없는 번호를 채운다 ──────────
# 🔴 왜 필요한가 (2026-09-30 · ADR-0562): 예약 원장과 실물이 갈려 있었다.
#    `refs/rule-claims/C/*` 는 **C14 까지**인데 `docs/SCORECARD.md` 는 **C18** 까지 가 있었고,
#    그 갈림 위에서 발급기가 C13·C14 를 다시 내줬다. 원장이 실물을 못 따라가면
#    «받는다»가 «센다»로 되돌아간다 — ADR-0193 이 막으려던 자리다.
# 🔴 예약은 **한 번의 push** 로 민다. 번호마다 한 번씩 밀면 227개가 2분이고,
#    도중에 끊기면 «반쯤 메운» 원장이 남는다. push 는 기본이 비원자적이라
#    남이 이미 잡은 번호만 거부되고 나머지는 들어간다.
lt_rule_backfill() {                     # $1=--dry-run(선택)
  local dry="${1:-}" ns nums n resv have refspecs=0 obj
  resv="$(lt_rule_resv_dir)"; mkdir -p "$resv"
  : > "$resv/.backfill.$$"; : > "$resv/.show.$$"
  for ns in $(lt_rule_prefixes); do
    have="$(_lt_rule_remote_ls \
              | sed -n "s#.*refs/rule-claims/${ns}/0*\([0-9]\{1,3\}\)\$#\1#p" | sort -n -u)"
    nums="$(lt_rule_inuse "$ns")"
    for n in $nums; do
      n=$((10#$n))
      case " $(echo "$have" | tr '\n' ' ') " in *" $n "*) continue ;; esac
      echo "${ns} ${n}" >> "$resv/.backfill.$$"
      # 🔴 보여줄 때는 접두어가 숫자로 끝나면 «-» 를 낀다 — `R11 3` 을 «R113» 으로
      #    붙여 놓으면 사람이 세 자리 번호로 읽는다(실제 ref 는 R11/0003 이다).
      case "$ns" in *[0-9]) echo "${ns}-${n}" ;; *) echo "${ns}${n}" ;; esac >> "$resv/.show.$$"
      refspecs=$((refspecs + 1))
    done
  done
  if [ "$refspecs" = 0 ]; then
    rm -f "$resv/.backfill.$$" "$resv/.show.$$"; echo "✅ 메울 것 없음 — 예약 원장이 실물을 다 안다"; return 0
  fi
  echo "▶ 실물에 있는데 예약이 없는 번호 ${refspecs}개"
  tr '\n' ' ' < "$resv/.show.$$" | fold -s -w 78 | sed 's/^/   /'; echo
  if [ "$dry" = "--dry-run" ]; then
    rm -f "$resv/.backfill.$$" "$resv/.show.$$"; echo "   (--dry-run — 밀지 않았습니다)"; return 0
  fi
  set --
  while read -r ns n; do
    # 🔴 «고유» 객체여야 한다 — 같은 객체를 두 세션이 밀면 git 이 no-op 으로 받아
    #    둘 다 이겼다고 믿는다 (`lt_rule_try_claim` 이 같은 자리에서 배운 것).
    obj="$(git commit-tree "$(git hash-object -t tree -w /dev/null)" \
            -m "rule-backfill ${ns}${n} · $(date -u +%Y-%m-%dT%H:%M:%SZ) · pid$$·$RANDOM" \
            </dev/null 2>/dev/null)" || continue
    set -- "$@" "${obj}:refs/rule-claims/${ns}/$(printf '%04d' "$n")"
    printf '%s\t%s\n' "backfill" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$resv/${ns}-${n}"
  done < "$resv/.backfill.$$"
  rm -f "$resv/.backfill.$$" "$resv/.show.$$"
  git push origin "$@" 2>&1 | tail -5
  lt_rule_cache_drop           # 방금 민 예약을 다음 셈이 봐야 한다
  echo "✅ ${refspecs}개를 원장에 올렸습니다"
}

# ── 발급 — 이 파일의 유일한 공개 함수 ──────────────────────────────
# 성공: 번호를 stdout 으로. 실패: 빈 문자열 + rc≠0. 안내는 stderr 로.
lt_rule_claim() {                        # $1=접두어 $2=주인
  local ns="$1" owner="${2:-unknown}" online=0 mx cand i
  [ -n "$(lt_rule_file "$ns")" ] || {
    echo "   ❌ 모르는 접두어 «$ns» — \`scripts/_rule_number.sh\` 의 lt_rule_file 에 적어라" >&2
    return 1; }
  if lt_rule_remote_up; then online=1; else
    echo "   🔺 origin 에 못 닿아 **로컬로만** 예약합니다 — 다른 머신과 겹칠 수 있습니다." >&2
    echo "      (번호를 못 받아 작업이 멈추는 게 더 나쁘므로 막지 않습니다)" >&2
  fi
  mx="$(lt_rule_known_max "$ns")"
  for i in $(seq 1 50); do
    cand=$((mx + i))
    lt_rule_try_claim "$ns" "$cand" "$owner" "$online"; rc=$?
    if [ "$rc" = "0" ]; then echo "$cand"; return 0; fi
    if [ "$rc" = "2" ]; then
      # 원격 예약이 이 환경에서는 안 열린다 — 로컬 장부로 내려가되 **말한다**.
      echo "   🔺 origin 이 refs/rule-claims 쓰기를 거부합니다(403) — **로컬로만** 예약합니다." >&2
      echo "      원격 세션(폰·웹)의 git 프록시가 이 네임스페이스를 막습니다. 다른 머신과" >&2
      echo "      겹칠 수 있으니, 이 번호로 PR 을 낼 때 premerge-check ⓘ 를 꼭 보세요." >&2
      online=0
      lt_rule_try_claim "$ns" "$cand" "$owner" 0 && { echo "$cand"; return 0; }
    fi
  done
  echo "   ❌ 50번 시도했는데 빈 번호를 못 잡았습니다 (mx=$mx)" >&2
  return 1
}
