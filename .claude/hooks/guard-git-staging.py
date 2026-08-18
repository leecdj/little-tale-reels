#!/usr/bin/env python3
"""PreToolUse(Bash) 가드 — 남의 작업을 내 커밋에 쓸어담는 두 표기를 막는다.

🔴 왜 (2026-08-18 실측, 이 레포에서 하루에 두 번):
  ① `git add output/_archive output/drafts` → 다른 세션의 미커밋 42개 파일이 같이 커밋됐다.
     경로로 짚었으니 정확하다고 믿었지만 **디렉터리 인자는 그 아래 전부**라 `add -A` 와 같다.
     settings.json 의 deny 는 `-A` · `--all` · `.` · `:/` 만 막아 이 표기가 열려 있었다.
  ② `git add <파일>` 뒤의 맨 `git commit` → 인덱스는 작업 디렉터리 단위로 **세션끼리 공유**된다.
     내 파일만 짚어 add 해도 남이 스테이징해 둔 것까지 같이 커밋된다(재현 확인).
     `git commit -- <파일들>` 은 인덱스를 건드리지 않고 그 경로만 커밋한다.

판정 불가(따옴표 미종결·jq 실패 등)는 통과시킨다 — 이건 보안 경계가 아니라 위생 가드라
세션을 벽돌로 만드는 쪽이 더 나쁘다.
"""
import json
import os
import shlex
import subprocess
import sys

SEPARATORS = {";", "&&", "||", "|", "&", "(", ")", "\n", ";;"}
# git 전역 옵션 중 «값을 하나 더 먹는» 것들 — 서브커맨드를 찾을 때 건너뛴다
GLOBAL_OPTS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"}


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


def tokenize(command):
    """`;` `&&` `|` 를 독립 토큰으로 끊어서 돌려준다. 못 읽으면 None."""
    try:
        lexer = shlex.shlex(command, posix=True, punctuation_chars=True)
        lexer.whitespace_split = True
        return list(lexer)
    except ValueError:
        return None


def segments(tokens):
    """구분자 기준으로 «명령 하나»씩 자른다."""
    out, cur = [], []
    for tok in tokens:
        if tok in SEPARATORS or (tok and set(tok) <= {";", "&", "|"}):
            out.append(cur)
            cur = []
        else:
            cur.append(tok)
    out.append(cur)
    return [s for s in out if s]


def parse_git(segment):
    """(서브커맨드, 뒤 인자들, -C 로 지정된 디렉터리) — git 명령이 아니면 (None, [], None)."""
    if not segment or os.path.basename(segment[0]) != "git":
        return None, [], None
    chdir, i = None, 1
    while i < len(segment):
        tok = segment[i]
        if tok in GLOBAL_OPTS_WITH_VALUE:
            if tok == "-C" and i + 1 < len(segment):
                chdir = segment[i + 1]
            i += 2
            continue
        if tok.startswith("-"):
            i += 1
            continue
        return tok, segment[i + 1:], chdir
    return None, [], chdir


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
    tokens = tokenize(command)
    if tokens is None:
        allow()

    for segment in segments(tokens):
        sub, args, chdir = parse_git(segment)
        if sub is None:
            continue
        cwd = os.path.join(base_cwd, chdir) if chdir else base_cwd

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
