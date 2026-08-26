#!/usr/bin/env bash
# 🔴 워크트리에 `.env` 를 잇는다 — **한 군데서만 한다.**
#
# 왜 여기 있나 (2026-08-26):
#   `.env` 는 gitignore 라 `git worktree add` 가 안 가져온다 → 새 워크트리엔 API 키가
#   하나도 없다. CLAUDE.md §「세션이 여럿이다」 8 과 같은 병 — 격리하면 설정도 같이 격리된다.
#   워크트리를 파는 길이 둘(`branch-start.sh` · `worktree-attach.sh`)이라 판정을 파일로
#   뺐다. 둘에 각각 적으면 한쪽만 고치는 사고가 난다(§9 — 같은 병의 반쪽이 두 파일에 나뉜다).
#
# 쓰는 법:  . "$(dirname "$0")/_link-env.sh"   →  lt_link_env <워크트리경로>

# 본 체크아웃 경로. `--show-toplevel` 은 워크트리 안에서 돌리면 그 워크트리를 가리키므로
# `--git-common-dir`(워크트리 전부가 공유한다) 에서 거슬러 올라간다.
lt_main_checkout() {
  local cmn
  cmn="$(git rev-parse --git-common-dir)" || return 1
  case "$cmn" in /*) ;; *) cmn="$PWD/$cmn" ;; esac
  (cd "$(dirname "$cmn")" && pwd)
}

# lt_link_env <워크트리경로>
#   · 본 체크아웃에 `.env` 가 없으면 조용히 넘어간다 (이을 게 없는 것뿐이다)
#   · 이미 `.env` 가 있으면 안 건드린다 — 다른 세션이 자기 손으로 둔 것일 수 있다 (§커밋 위생 2)
#   · 복사가 아니라 **링크**다: 키를 돌리면 워크트리 전부가 같이 따라간다
lt_link_env() {
  local wt="$1" main
  main="$(lt_main_checkout)" || return 0
  [ -f "$main/.env" ] || return 0
  if [ -e "$wt/.env" ] || [ -L "$wt/.env" ]; then
    echo "   ⏭  .env 가 이미 있습니다 — 안 건드립니다"
    return 0
  fi
  ln -s "$main/.env" "$wt/.env" || { echo "   🔺 .env 링크 실패 — 손으로 이으세요"; return 0; }
  # 🔴 «잇고 나서도 무시되나»를 그 자리에서 본다. 시크릿이 추적 대상이 되는 건
  #    조용히 틀리면 안 되는 자리다 (.gitignore 2번째 줄이 `.env` 다).
  if git -C "$wt" check-ignore -q .env; then
    echo "   🔑 .env → $main/.env (링크 · gitignore 라 커밋되지 않습니다)"
  else
    echo "   🔴 .env 를 이었는데 **gitignore 가 안 잡습니다** — 커밋되기 전에 .gitignore 를 고치세요"
  fi
}
