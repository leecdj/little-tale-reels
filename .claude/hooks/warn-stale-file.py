#!/usr/bin/env python3
"""PreToolUse(Edit·Write) — «내가 지금 손으로 심으려는 것이 origin/main 에 이미 있다»를 알린다.

🔴 왜 (2026-08-28 실측 · 릴스 두 편 제목 교체 작업):
  사용자 요청은 「제목 바꾸고, 이미 규격화된 커버 흐림을 반영해서, 커버 0.4초로 재합성」
  뿐이었다. 그런데 «규격화한 커밋»을 찾으려고 브랜치 히스토리를 뒤졌고, 찾은 69ac22a
  (스크림 .30)를 CSS·템플릿에 **손으로 이식**했다. 그 사이 `origin/main` 에는 이미
  **.38 + covttl 갈래까지 적용된 최신판**이 있었다 — 손이식은 전부 헛수고였고, 뒤에
  워크트리를 `origin/main` 에서 새로 파면서 통째로 버려졌다.

  원인은 «찾는 순서»다. 규격은 브랜치 히스토리가 아니라 **origin/main** 에 있는데,
  46커밋 낡은 브랜치 위에서 조사를 시작해 그 사실이 안 보였다. CLAUDE.md §6 은
  「브랜치는 origin/main 에서 딴다」를 이미 말하지만, 규칙만 있고 **파일을 고치는
  순간에 걸리는 기계가 없었다.**

🔴 왜 «거부»가 아니라 «경고»인가:
  낡은 base 위에서 고치는 게 늘 틀린 건 아니다(재고 편 산출물·의도된 후속 작업).
  판단은 사람·모델이 하고, 훅은 **모르고 지나가는 것만** 막는다.
  판정 불가는 통과시킨다 — 위생 가드지 보안 경계가 아니다.
"""
import json
import os
import subprocess
import sys

WATCHED = ("Edit", "Write", "NotebookEdit")
BASE = "origin/main"


def allow():
    sys.exit(0)


def git(root, *args, timeout=5):
    return subprocess.run(["git", "-C", root, *args], capture_output=True,
                          encoding="utf-8", errors="replace", timeout=timeout)


def main():
    try:
        payload = json.load(sys.stdin)
    except Exception:
        allow()
    if payload.get("tool_name") not in WATCHED:
        allow()
    path = (payload.get("tool_input") or {}).get("file_path")
    if not path:
        allow()

    cwd = payload.get("cwd") or os.getcwd()
    try:
        root = git(cwd, "rev-parse", "--show-toplevel").stdout.strip()
        if not root:
            allow()
        rel = os.path.relpath(os.path.abspath(path), root)
        if rel.startswith(".."):
            allow()                       # 레포 밖
        # tracked 파일만 본다 — 새로 만드는 파일은 «이미 있을» 리가 없다
        if git(root, "ls-files", "--error-unmatch", "--", rel).returncode != 0:
            allow()
        # 🔴 fetch 하지 않는다 — 훅이 네트워크를 타면 편집이 느려진다.
        #    마지막으로 받아온 origin/main 기준으로만 본다.
        if git(root, "rev-parse", "--verify", "--quiet", BASE).returncode != 0:
            allow()
        n = git(root, "rev-list", "--count", f"HEAD..{BASE}", "--", rel).stdout.strip()
    except Exception as e:
        print(f"🔺 낡은 파일 검사를 못 돌렸습니다({type(e).__name__}) — "
              f"git diff HEAD {BASE} -- <파일> 로 직접 확인하세요.", file=sys.stderr)
        allow()

    if n.isdigit() and int(n) > 0:
        last = git(root, "log", "-1", "--format=%h %s", f"HEAD..{BASE}", "--", rel).stdout.strip()
        print(
            f"🔺 이 파일은 {BASE} 이 {n}커밋 앞섭니다: {rel}\n"
            f"   최신: {last}\n"
            f"   🔴 지금 손으로 심으려는 것이 **거기 이미 있을 수 있습니다** — 옛 커밋을 다시\n"
            f"      이식하면 머지에서 통째로 버려집니다(2026-08-28 실측: 스크림 규격을 낡은\n"
            f"      커밋에서 손이식했는데 origin/main 에는 이미 더 나간 판이 있었다).\n"
            f"   👉 먼저: git diff HEAD {BASE} -- '{rel}'\n"
            f"      새 일이면 ./scripts/branch-start.sh <이름> 으로 origin/main 에서 따세요.",
            file=sys.stderr)
    allow()


if __name__ == "__main__":
    main()
