#!/usr/bin/env python3
"""PreToolUse(Edit·Write) — 남의 레인 파일을 고치기 직전에 알린다.

🔴 왜 (2026-08-25 실측, 하루치):
  · `brTitle` 한 고장을 **두 세션이 각각** 고쳤다 (PR #16 · feat/reel-continue)
  · 착지 카드 속도·표정도 2026-08-18 에 양쪽이 각각 만들었다
  · 그날 메시지를 30통 넘게 주고받았다 — 그건 성공이 아니라 **비용**이었다
  중복 구현이 제일 비싸다(CLAUDE.md §커밋 위생 5). 그런데 «남이 그 파일을 잡고 있다»는
  걸 알 방법이 채팅밖에 없었고, 채팅은 상대를 알아야 하고 이름이 바뀌면 끊긴다.

🔴 왜 «거부»가 아니라 «경고»인가 (2026-08-25 · 3e·81 합의):
  세션은 죽고 이름은 바뀐다(그날 하루에 두 번). 강제로 막으면 **주인이 죽은 레인의
  파일을 아무도 못 고치는** 반대 사고가 난다. 첫 주는 알리기만 하고, 데이터가 쌓이면
  다시 본다. 판정 불가는 통과시킨다 — 위생 가드지 보안 경계가 아니다.
"""
import json
import os
import subprocess
import sys

WATCHED = ("Edit", "Write", "NotebookEdit")


def allow():
    sys.exit(0)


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
        root = subprocess.run(["git", "-C", cwd, "rev-parse", "--show-toplevel"],
                              capture_output=True, text=True, timeout=5).stdout.strip()
    except Exception:
        allow()
    if not root:
        allow()

    rel = os.path.relpath(os.path.abspath(path), root)
    if rel.startswith(".."):
        allow()                      # 레포 밖 — 레인과 무관하다

    lane = os.path.join(root, "scripts", "lane.sh")
    if not os.path.exists(lane):
        allow()
    try:
        # 🔴 **인코딩을 못 박는다.** 첫 판은 `text=True` 만 줬는데, 로케일이 UTF-8 이
        #    아닌 자리에서 `lane.sh` 의 한글·«» 출력이 UnicodeDecodeError 를 냈다.
        #    그리고 아래 `except` 가 그걸 **조용히 삼켜** 훅이 한 번도 안 짖었다 —
        #    오늘 내내 잡던 「안 터지고 조용히 틀리는」 그 병을 이 훅이 저질렀다.
        r = subprocess.run([lane, "check", rel], capture_output=True,
                           encoding="utf-8", errors="replace", cwd=root, timeout=20)
    except Exception as e:
        # 통과는 시키되 **조용히 넘어가지는 않는다** — 가드가 죽은 걸 알 수 있어야 한다
        print(f"🔺 레인 검사를 못 돌렸습니다({type(e).__name__}) — 겹침을 못 봤습니다. "
              f"./scripts/lane.sh status 로 직접 확인하세요.", file=sys.stderr)
        allow()
    if r.returncode == 4 and (r.stderr or "").strip():
        print(r.stderr.rstrip(), file=sys.stderr)
    allow()


if __name__ == "__main__":
    main()
