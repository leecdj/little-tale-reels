#!/usr/bin/env python3
"""PreToolUse(Bash) 가드 — 남의 작업을 내 커밋에 쓸어담는 두 표기를 막는다.

🔴 왜 (2026-08-18 실측, 이 레포에서 하루에 두 번):
  ① `git add output/_archive output/drafts` → 다른 세션의 미커밋 42개 파일이 같이 커밋됐다.
     경로로 짚었으니 정확하다고 믿었지만 **디렉터리 인자는 그 아래 전부**라 `add -A` 와 같다.
     settings.json 의 deny 는 `-A` · `--all` · `.` · `:/` 만 막아 이 표기가 열려 있었다.
  ② `git add <파일>` 뒤의 맨 `git commit` → 인덱스는 작업 디렉터리 단위로 **세션끼리 공유**된다.
     내 파일만 짚어 add 해도 남이 스테이징해 둔 것까지 같이 커밋된다(재현 확인).
     `git commit -- <파일들>` 은 인덱스를 건드리지 않고 그 경로만 커밋한다.

🔴 **병합·체리픽·되돌리기 중에는 커밋을 안 막는다** (2026-08-27 실측):
  그 상태의 커밋은 **인덱스 전체를 담는 것이 정의**다 — git 이 `git commit -- <경로>` 를
  아예 거부한다(`fatal: cannot do a partial commit during a merge`). 그래서 옛 판에서는
  훅이 `git commit` 을 막고, 훅이 시킨 대안은 git 이 막아 **길이 둘 다 없었다.**
  세션은 훅이 안 보는 `git merge --continue` 로 돌아갔다 — 즉 막지도 못하면서 길만
  없앤 가드였다. «쓸어담기»는 여기서 일어나지 않는다(병합 인덱스는 내가 고른 게 아니라
  병합 결과다). 대신 그 자리는 `warn-merge-owner.py` 가 «이게 네 병합이 맞나»로 본다.

판정 불가(따옴표 미종결·jq 실패 등)는 통과시킨다 — 이건 보안 경계가 아니라 위생 가드라
세션을 벽돌로 만드는 쪽이 더 나쁘다.
"""
import json
import os
import subprocess
import sys

# 🔴 셸 명령 읽기는 `_git_cmd.py` 한 곳에만 있다 (2026-08-26 에 뺐다).
#    `guard-worktree-add.py` 가 같은 파서를 필요로 했는데, 복사하면 한쪽만 고치는
#    사고가 난다 — §「세션이 여럿이다」 9 가 적어 둔 병이다.
#    같이 얻은 것: `walk()` 는 `cd <워크트리> && git ...` 도 따라간다(§8 실측 함정).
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


def add_pathspecs(args):
    """`git add` 의 경로 인자만. `--` 뒤는 전부 경로다."""
    paths, after_ddash = [], False
    for tok in args:
        if not after_ddash and tok == "--":
            after_ddash = True
            continue
        if not after_ddash and tok.startswith("-"):
            continue
        paths.append(tok)
    return paths


# 🔴 병합 계열 상태 — 여기서는 «부분 커밋»이라는 선택지가 없다.
#    `rebase-merge`/`rebase-apply` 도 같이 본다: `git rebase --continue` 로 가는 중간
#    커밋도 경로를 못 준다.
_MERGE_MARKS = ("MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD",
                "rebase-merge", "rebase-apply")


def in_merge(cwd):
    """이 체크아웃이 병합·체리픽·되돌리기·리베이스 중인가. 판정 불가면 False."""
    try:
        proc = subprocess.run(
            ["git", "rev-parse", "--git-dir"],
            cwd=cwd, capture_output=True, text=True, timeout=5,
        )
    except Exception:
        return False
    if proc.returncode != 0:
        return False
    gitdir = proc.stdout.strip()
    if not gitdir:
        return False
    if not os.path.isabs(gitdir):
        gitdir = os.path.join(cwd, gitdir)
    return any(os.path.exists(os.path.join(gitdir, m)) for m in _MERGE_MARKS)


def staged_files(cwd):
    try:
        proc = subprocess.run(
            ["git", "-c", "core.quotepath=false", "diff", "--cached", "--name-only"],
            cwd=cwd, capture_output=True, text=True, timeout=5,
        )
    except Exception:
        return None
    if proc.returncode != 0:
        return None
    return [line for line in proc.stdout.splitlines() if line.strip()]


def main():
    try:
        payload = json.load(sys.stdin)
    except Exception:
        allow()
    command = (payload.get("tool_input") or {}).get("command") or ""
    if "git" not in command:
        allow()

    base_cwd = payload.get("cwd") or os.getcwd()

    for sub, args, cwd in walk(command, base_cwd):
        if sub == "add":
            dirs = []
            for spec in add_pathspecs(args):
                target = spec if os.path.isabs(spec) else os.path.join(cwd, spec)
                if os.path.isdir(target):
                    dirs.append(spec)
            if dirs:
                deny(
                    "🔴 `git add` 에 디렉터리를 줬습니다: " + " ".join(dirs) + "\n"
                    "디렉터리 인자는 그 아래 «전부»를 담습니다 — `git add -A` 와 범위가 같습니다.\n"
                    "이 레포는 세션이 여럿이라 남의 미커밋 작업이 딸려갑니다 "
                    "(2026-08-18: 그렇게 42개 파일이 남의 커밋에 들어갔습니다).\n"
                    "→ 파일을 하나씩 나열하세요. 무엇이 바뀌었는지는 "
                    "`git status --short` 로 먼저 확인하고, 자기가 만진 것만 고르세요."
                )

        elif sub == "commit":
            if any(tok == "--" for tok in args):
                continue                      # 경로를 명시한 형태 — 이게 권장형이다
            if in_merge(cwd):
                continue                      # 병합 계열 — 부분 커밋이 애초에 불가능하다
            staged = staged_files(cwd)
            if not staged:
                continue                      # 인덱스가 비었으면 쓸어담을 게 없다
            shown = "\n".join("  · " + f for f in staged[:12])
            more = "" if len(staged) <= 12 else "\n  … 외 %d개" % (len(staged) - 12)
            deny(
                "🔴 경로 없는 `git commit` 은 «인덱스 전체»를 커밋합니다.\n"
                "인덱스는 작업 디렉터리 단위라 이 레포의 다른 세션과 공유됩니다 — "
                "내 파일만 짚어 add 했어도 남이 스테이징해 둔 것까지 같이 나갑니다.\n"
                "지금 스테이징된 것:\n" + shown + more + "\n"
                "→ `git commit -m \"...\" -- <내 파일들>` 로 커밋하세요. "
                "그 형태는 인덱스를 건드리지 않고 나열한 경로만 담습니다.\n"
                "위 목록이 전부 자기 작업이 맞다면 그대로 나열하면 됩니다.\n"
                "⚠️ 새 파일(untracked)은 git 이 모르는 경로라 `commit -- <경로>` 가 거부합니다. "
                "**파일 단위로** `git add` 를 먼저 하세요 — 여기서 디렉터리로 뭉뚱그리면 처음 사고로 돌아갑니다."
            )

    allow()


if __name__ == "__main__":
    main()
