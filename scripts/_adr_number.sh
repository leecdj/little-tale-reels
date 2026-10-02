#!/usr/bin/env bash
# ADR 번호를 **센다**가 아니라 **받는다** — 발급의 유일한 자리.
#
# 🔴 필요한 것은 «최댓값»이 아니라 **«유일성»**이다 (2026-09-02 · 사용자 지시).
#   옛 판은 최댓값을 세서 +1 했다. 그래서 두 가지로 틀렸다:
#     ⓐ 세는 순간과 쓰는 순간 사이에 남이 끼어들면 낡는다 — 실측: 한 세션이 아침에 0164 를
#        받았는데 오후엔 0166~0168 이 생겨 있었다. 그래서 **자기 번호를 버리고 다시 셌다.**
#        🔴 버릴 이유가 없었다. 0164 는 «최댓값»이 아닐 뿐 **여전히 자기 것**이었다.
#        「최댓값이 아니면 틀린 번호」라는 오해가 사고를 만든다.
#     ⓑ 손으로 세면 장부를 안 본다 — 아래 «진짜 원인» 참고.
#
# 🔴 진짜 원인은 «못 보는 브랜치»가 아니었다 (2026-09-02 실측으로 정정).
#   `.git/adr-reserved/` 예약 장부는 이미 있었고 워크트리 전부가 공유하고 있었다. 잘 돌았다.
#   문제는 **브랜치 도중에 번호를 하나 더 받을 길이 없었다**는 것이다. `branch-start.sh`
#   만 발급하니, 두 번째 ADR 이 필요하면 사람이 **손으로 센다.** 손 발급에는 예약이 안
#   붙고 장부도 안 읽는다. 그날 두 세션이 그렇게 겹쳤고(0169), **그걸 고치던 세션이
#   한 시간 뒤 같은 방식으로 남의 예약(0170)을 밟았다.**
#   → 그래서 이 파일이 있고, `scripts/adr-claim.sh` 가 그 자리를 메운다.
#     **막기만 하고 길을 안 내면 사람은 생짜로 돌아간다** (CLAUDE.md §커밋 위생 8).
#
# 🔴 예약은 **원격이 심판**이다. `refs/adr-claims/NNNN` 에 «고유 객체»를 push 한다.
#   이미 있으면 git 이 non-fast-forward 로 **거부**한다 — 서버가 원자적으로 가른다.
#   로컬 장부만으로는 다른 머신·새 클론이 못 본다. (실측 검증: GitHub 이 이 네임스페이스를
#   받고, 다른 객체로 같은 ref 에 밀면 rc=1 로 거부한다.)
#
# 쓰는 쪽: scripts/branch-start.sh · scripts/adr-claim.sh
#   . "$ROOT_DIR/scripts/_adr_number.sh"
#   NUM="$(lt_adr_claim "<주인>")"     # 발급 + 예약. 실패면 비어 있다.

# 예약 장부는 `.git` 안이라 커밋되지 않는다 — 발급 «상태»지 레포 내용이 아니다.
# `--git-common-dir` 라 워크트리 전부가 같은 곳을 본다.
lt_adr_resv_dir() { echo "$(git rev-parse --git-common-dir)/adr-reserved"; }

# ── 지금까지 «알려진» 최댓값 ────────────────────────────────────────
# 네 군데를 본다. 하나라도 빠지면 그 자리가 겹침의 입구가 된다.
lt_adr_known_max() {
  local mx=0 n resv
  resv="$(lt_adr_resv_dir)"
  for n in $(
    # ① 레포 전체의 커밋된 ADR (머지 안 된 브랜치 포함)
    git log --all --name-only --pretty=format: -- 'docs/decisions/*.md' 2>/dev/null \
      | sed -n 's#.*/\([0-9]\{4\}\)-.*#\1#p'
    # ② 지금 워킹트리 — 🔴 **보관함(`_archive/`)까지 본다** (2026-10-02).
    #    보관은 «번호가 풀린다»가 아니다. 쓰지 않는 결정도 번호는 영구히 그 결정 것이다
    #    (ADR-0174: 필요한 건 최댓값이 아니라 유일성). 한 층만 보면 보관된 번호를 다시 내준다.
    ls docs/decisions/ docs/decisions/_archive/ 2>/dev/null | sed -n 's#^\([0-9]\{4\}\)-.*#\1#p'
    # ③ 다른 워크트리의 안 커밋된 것 (예약을 안 거친 손 작업)
    git worktree list --porcelain 2>/dev/null | sed -n 's#^worktree ##p' \
      | while read -r w; do ls "$w/docs/decisions" 2>/dev/null; done \
      | sed -n 's#^\([0-9]\{4\}\)-.*#\1#p'
    # ④ 로컬 예약 장부
    ls "$resv" 2>/dev/null | sed -n 's#^\([0-9]\{4\}\).*#\1#p'
    # ⑤ 🔴 원격 예약 — 안 밀린 브랜치도 «예약»은 여기 있다
    git ls-remote origin 'refs/adr-claims/*' 2>/dev/null \
      | sed -n 's#.*refs/adr-claims/\([0-9]\{4\}\).*#\1#p'
  ); do
    n=$((10#$n)); [ "$n" -gt "$mx" ] && mx=$n
  done
  echo "$mx"
}

# ── 원격이 살아 있나 (한 번만 묻는다) ──────────────────────────────
# 🔴 네트워크가 죽었는데 50번 재시도하면 «거부»와 구분이 안 된다. 먼저 가른다.
lt_adr_remote_up() {
  git ls-remote --exit-code origin HEAD >/dev/null 2>&1
}

# ── 번호 하나를 «잡아 본다» — 성공하면 0 ───────────────────────────
# 로컬 장부 → 원격 ref 순. 원격이 심판이고 로컬은 같은 머신의 빠른 거름망이다.
lt_adr_try_claim() {
  local num="$1" owner="$2" online="$3" resv obj
  resv="$(lt_adr_resv_dir)"
  mkdir -p "$resv"
  [ -e "$resv/$num" ] && return 1          # 같은 머신에서 이미 나갔다

  if [ "$online" = "1" ]; then
    # 🔴 «고유» 객체여야 한다. 두 세션이 같은 객체를 밀면 git 은 no-op 성공으로 받아
    #    둘 다 이겼다고 믿는다. 메시지에 주인·시각·PID 를 넣어 반드시 갈라지게 한다.
    obj="$(git commit-tree "$(git hash-object -t tree -w /dev/null)" \
            -m "adr-claim $num · $owner · $(date -u +%Y-%m-%dT%H:%M:%SZ) · pid$$·$RANDOM" \
            </dev/null 2>/dev/null)" || return 1
    # 🔴 **«이 번호는 남의 것»과 «여기선 예약을 못 쓴다»는 다른 실패다** (2026-09-19 실측).
    #    원격 컨테이너(폰·웹 세션)의 git 프록시는 `refs/adr-claims/*` push 를 **403** 으로
    #    막는다. 옛 판은 둘을 같은 `return 1` 로 뭉쳐서, 50개 후보를 전부 «남의 것»으로
    #    읽고 **번호를 아예 못 주고 죽었다**(mx=438 에서 0439~0488 전멸). 그러면 사람은
    #    손으로 센다 — 이 시스템이 막으려던 바로 그 사고다(CLAUDE.md §커밋 위생 8).
    if ! out="$(git push origin "${obj}:refs/adr-claims/${num}" 2>&1)"; then
      case "$out" in
        *403*|*"hung up"*|*"Permission denied"*|*"not authorized"*|*"pre-receive hook declined"*)
          LT_ADR_REMOTE_RW=0 ; return 2 ;;   # 쓰기 자체가 막혔다 — 다음 번호를 시도해도 같다
        *) return 1 ;;                        # 이 번호는 남이 잡았다 — 다음 번호로
      esac
    fi
  fi

  printf '%s\t%s\n' "$owner" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$resv/$num"
  return 0
}

# ── 발급 — 이 파일의 유일한 공개 함수 ──────────────────────────────
# 성공: 번호를 stdout 으로. 실패: 빈 문자열 + rc≠0. 안내는 stderr 로 (섞이면 안 된다).
lt_adr_claim() {
  local owner="${1:-unknown}" online=0 mx cand i
  if lt_adr_remote_up; then
    online=1
  else
    echo "   🔺 origin 에 못 닿아 **로컬로만** 예약합니다 — 다른 머신과 겹칠 수 있습니다." >&2
    echo "      (번호를 못 받아 작업이 멈추는 게 더 나쁘므로 막지 않습니다)" >&2
  fi
  mx="$(lt_adr_known_max)"
  LT_ADR_REMOTE_RW=1
  for i in $(seq 1 50); do
    cand="$(printf '%04d' $((mx + i)))"
    lt_adr_try_claim "$cand" "$owner" "$online"; rc=$?
    if [ "$rc" = "0" ]; then
      echo "$cand"
      return 0
    fi
    if [ "$rc" = "2" ]; then
      # 원격 예약이 이 환경에서는 안 열린다 — 로컬 장부로 내려가되 **말한다.**
      # 막고 죽는 것보다 겹칠 위험을 안고 나아가는 게 낫다(위 ⓐ 와 같은 판단).
      echo "   🔺 origin 이 refs/adr-claims 쓰기를 거부합니다(403) — **로컬로만** 예약합니다." >&2
      echo "      원격 세션(폰·웹)의 git 프록시가 이 네임스페이스를 막습니다. 다른 머신과" >&2
      echo "      겹칠 수 있으니, 이 번호로 PR 을 낼 때 premerge-check ⓘ 를 꼭 보세요." >&2
      online=0
      lt_adr_try_claim "$cand" "$owner" 0 && { echo "$cand"; return 0; }
    fi
  done
  echo "   ❌ 50번 시도했는데 빈 번호를 못 잡았습니다 (mx=$mx)" >&2
  return 1
}
