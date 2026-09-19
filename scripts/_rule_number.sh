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
    # 🆕 브리프 트랙(AI 시대 교육 카드뉴스) 계약 — 2026-09-03 신설 (ADR-0258)
    E)   echo "scripts/check-brief.py" ;;
    *)   echo "" ;;
  esac
}

# 규칙 번호를 한 파일에서 뽑는다 — 머리글(`# ── S77.`)과 반려 문구(`"S77 …"`) 둘 다.
# 🔴 한쪽만 보면 샌다: 머리글 없이 문구만 있는 규칙도, 그 반대도 실제로 있다.
lt_rule_nums_in() {                      # $1=접두어  (stdin 으로 파일 내용)
  # 🔴 **접두어와 번호 사이의 «-» 를 같이 본다** (2026-09-05 · ADR-0323).
  #    옛 판은 `R11N` 만 봤는데 픽셀 규칙은 처음부터 **`R11-N`** 으로 쓰여 있었다.
  #    그래서 이 함수가 `check-render.py` 에서 **한 건도 못 읽고** R11 최댓값이 0 이었고,
  #    `rule-claim.sh R11` 이 **1 부터** 나눠 줬다 — R11-1(자막 밴드)·R11-2(자막 없음)가
  #    이미 사는 번호다. 실측: R111·R112 두 개가 그렇게 나갔다(둘 다 아직 안 심겼다).
  #    🔴 ADR-0193 이 죽이려던 병이 **ADR-0193 을 구현한 도구 안에서** 살아 있었다.
  #    번호가 겹치면 시험이 규칙을 번호로 grep 하므로 **남의 시험이 내 규칙의 증거**가 된다.
  local ns="$1"
  sed -n \
    -e "s/.*# ── ${ns}-\{0,1\}\([0-9]\{1,3\}\)[.-].*/\1/p" \
    -e "s/.*[\"']${ns}-\{0,1\}\([0-9]\{1,3\}\)[ :].*/\1/p"
}

lt_rule_resv_dir() { echo "$(git rev-parse --git-common-dir)/rule-reserved"; }

# ── 지금까지 «알려진» 최댓값 ────────────────────────────────────────
# 여섯 군데를 본다. 하나라도 빠지면 그 자리가 겹침의 입구다.
lt_rule_known_max() {                    # $1=접두어
  local ns="$1" f mx=0 n resv r
  f="$(lt_rule_file "$ns")"; resv="$(lt_rule_resv_dir)"
  for n in $(
    # ① 지금 워킹트리
    cat "$f" 2>/dev/null | lt_rule_nums_in "$ns"
    # ② 🔴 **모든 브랜치 끝의** 같은 파일 — 안 머지된 남의 규칙이 여기 있다
    for r in $(git for-each-ref --format='%(refname)' \
                 refs/heads refs/remotes/origin 2>/dev/null); do
      git show "$r:$f" 2>/dev/null | lt_rule_nums_in "$ns"
    done
    # ③ 다른 워크트리의 **안 커밋된** 것 (브랜치 끝에도 없는 손 작업)
    git worktree list --porcelain 2>/dev/null | sed -n 's#^worktree ##p' \
      | while read -r w; do cat "$w/$f" 2>/dev/null | lt_rule_nums_in "$ns"; done
    # ④ 로컬 예약 장부
    ls "$resv" 2>/dev/null | sed -n "s#^${ns}-\([0-9]\{1,3\}\)\$#\1#p"
    # ⑤ 🔴 원격 예약 — 안 밀린 브랜치도 «예약»은 여기 있다
    git ls-remote origin "refs/rule-claims/${ns}/*" 2>/dev/null \
      | sed -n "s#.*refs/rule-claims/${ns}/0*\([0-9]\{1,3\}\).*#\1#p"
  ); do
    n=$((10#$n)); [ "$n" -gt "$mx" ] && mx=$n
  done
  echo "$mx"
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
