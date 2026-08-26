#!/usr/bin/env python3
"""PreToolUse(Bash) 가드 — 생짜 `git worktree add` 를 막는다.

🔴 왜 (2026-08-26):
  CLAUDE.md §「세션이 여럿이다」 8 은 «워크트리는 레포 안 `.claude/worktrees/` 에 판다»를
  2026-08-25 에 적었는데, **규칙에 기계가 한 줄도 없었다.** 실측으로 워크트리 10개 중
  2개(`pr-wt` · `urlrev`)가 `scratchpad` 에 파여 있었고 — 거기선 이 레포의
  `.claude/settings.json`·훅이 하나도 안 걸린다(`git add -A` 금지 포함).
  같은 날 `.env` 도 같은 병으로 드러났다: gitignore 라 워크트리에 안 따라와서
  `gen-scenes.sh` 가 컷마다 `❌` 만 찍었다. **격리하면 강제도 설정도 같이 격리된다.**

  §6 이 「규칙이 틀린 게 아니라 규칙에 기계가 없었다」로 이미 한 번 적은 모양이다.
  그래서 이번엔 기계를 같이 넣는다.

무엇을 막고 무엇을 여나 — **막기만 하면 사람은 생짜 명령으로 돌아간다:**
  · 새 브랜치        → `./scripts/branch-start.sh <이름> --worktree`
  · 이미 있는 브랜치  → `./scripts/worktree-attach.sh <브랜치>`   (PR 검토·이어받기)
  둘 다 레포 안에 파고 `.env` 를 링크로 잇는다.

`worktree list` · `remove` · `prune` 은 안 본다 — 만드는 것만 본다.
판정 불가(따옴표 미종결 등)는 통과시킨다. 위생 가드지 보안 경계가 아니다.
"""
import json
import os
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _git_cmd import walk  # noqa: E402


def allow():
    sys.exit(0)


def deny(reason):
    print(json.dumps({
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": reason,
        }
    }, ensure_ascii=False))
    sys.exit(0)


ROUTES = (
    "→ 새 브랜치면:        ./scripts/branch-start.sh <이름> --worktree\n"
    "→ 이미 있는 브랜치면: ./scripts/worktree-attach.sh <브랜치>   (PR 검토·이어받기)\n"
    "둘 다 레포 안 `.claude/worktrees/` 에 파고 `.env` 를 링크로 이어 줍니다."
)

# `git worktree add` 옵션 중 «값을 하나 더 먹는» 것들.
# 🔴 이걸 안 건너뛰면 `-b <이름>` 의 브랜치 이름을 **경로로 읽고** 엉뚱한 곳을 판정한다.
ADD_OPTS_WITH_VALUE = {"-b", "-B", "--reason", "--lock-reason"}


def add_target(args):
    """`git worktree add` 의 첫 경로 인자. 못 찾으면 None."""
    i = 0
    while i < len(args):
        tok = args[i]
        if tok == "--":
            i += 1
            continue
        if tok in ADD_OPTS_WITH_VALUE:
            i += 2
            continue
        if tok.startswith("-"):
            i += 1
            continue
        return tok
    return None


def repo_worktrees_dir(cwd):
    """이 레포가 워크트리를 파야 하는 곳. 레포가 아니거나 못 읽으면 None."""
    try:
        proc = subprocess.run(["git", "rev-parse", "--git-common-dir"],
                              cwd=cwd, capture_output=True, text=True, timeout=5)
    except Exception:
        return None
    if proc.returncode != 0:
        return None
    common = proc.stdout.strip()
    if not common:
        return None
    if not os.path.isabs(common):
        common = os.path.join(cwd, common)
    main = os.path.dirname(os.path.abspath(common))
    return os.path.join(main, ".claude", "worktrees")


def main():
    try:
        payload = json.load(sys.stdin)
    except Exception:
        allow()
    command = (payload.get("tool_input") or {}).get("command") or ""
    if "worktree" not in command:
        allow()

    base_cwd = payload.get("cwd") or os.getcwd()

    for sub, args, cwd in walk(command, base_cwd):
        if sub != "worktree" or not args or args[0] != "add":
            continue

        target = add_target(args[1:])
        wt_dir = repo_worktrees_dir(cwd)

        # ── 레포 «밖»에 파려는 경우 — §8 이 이름을 대고 금지한 것 ──────────────
        if target is not None and wt_dir is not None:
            abs_target = target if os.path.isabs(target) else os.path.join(cwd, target)
            abs_target = os.path.normpath(os.path.abspath(abs_target))
            inside = abs_target == wt_dir or abs_target.startswith(wt_dir + os.sep)
            if not inside:
                deny(
                    "🔴 워크트리를 레포 밖에 파려 합니다: " + target + "\n"
                    "밖에 파면 이 레포의 `.claude/settings.json`·훅이 **하나도 안 걸립니다** — "
                    "`git add -A` 금지도, 커밋 가드도 같이 사라집니다 "
                    "(CLAUDE.md §「세션이 여럿이다」 8).\n"
                    "2026-08-26 실측: 워크트리 10개 중 2개가 `scratchpad` 에 파여 그 상태였습니다.\n"
                    + ROUTES
                )

        # ── 위치가 맞아도 생짜 명령은 «키»와 «기준점»을 빠뜨린다 ──────────────
        deny(
            "🔴 `git worktree add` 를 직접 치지 않습니다.\n"
            "생짜로 파면 ①`.env` 가 gitignore 라 안 따라와 **API 키가 하나도 없고** "
            "(2026-08-26: `gen-scenes.sh` 가 컷마다 `❌` 만 찍었습니다) "
            "②기준점이 `origin/main` 이 아닐 수 있고 ③ADR 번호·레인 등록을 건너뜁니다.\n"
            + ROUTES
        )

    allow()


if __name__ == "__main__":
    main()
