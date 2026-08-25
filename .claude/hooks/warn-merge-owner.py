#!/usr/bin/env python3
"""PreToolUse(Bash) — 남의 병합을 대신 커밋하기 직전에 알린다.

🔴 왜 (2026-08-25 실측):
  세션 하나가 `origin/main` 병합 충돌 35 hunk 를 판정하던 중 컨텍스트 요약으로 끊겼다.
  다른 세션이 `.git/MERGE_HEAD` 를 보고 「주인 없이 한 시간 떠 있던 병합」이라 판단해
  인수해 커밋했다. 판정 12개 중 11개는 살았지만 하나가 반대로 갈렸고 셋이 깨졌다.

  🔴 **인수한 쪽이 틀린 게 아니다.** `.git/MERGE_HEAD` 에는 주인이 안 적힌다 —
     한 시간 조용하면 누구라도 버려진 걸로 본다. 없던 건 정보다.

🔴 왜 «거부»가 아니라 «경고»인가 (두 세션 합의):
  세션은 죽고 이름은 바뀐다(그날 하루에 두 번). 강제로 막으면 **주인이 죽은 병합을
  아무도 못 치우는** 반대 사고가 난다. 그래서 알리기만 하고, 인수는 명시적으로 한다:
      ./scripts/merge-guard.sh takeover

  판정 불가는 통과시킨다 — 위생 가드지 보안 경계가 아니다.
"""
import calendar
import json
import os
import subprocess
import sys
import time


def allow():
    sys.exit(0)


def main():
    try:
        payload = json.load(sys.stdin)
    except Exception:
        allow()
    if payload.get("tool_name") != "Bash":
        allow()
    cmd = (payload.get("tool_input") or {}).get("command") or ""
    if "git commit" not in cmd and "git merge --continue" not in cmd:
        allow()

    cwd = payload.get("cwd") or os.getcwd()
    try:
        gitdir = subprocess.run(["git", "-C", cwd, "rev-parse", "--absolute-git-dir"],
                                capture_output=True, text=True, timeout=5).stdout.strip()
    except Exception:
        allow()
    if not gitdir or not os.path.exists(os.path.join(gitdir, "MERGE_HEAD")):
        allow()

    owner_f = os.path.join(gitdir, "MERGE_OWNER")
    me = os.environ.get("CLAUDE_SESSION_NAME") or os.environ.get("USER") or "unknown"

    if not os.path.exists(owner_f):
        # 주인이 안 적힌 병합 — 오늘 사고의 정확한 모양이다
        print("🔴 진행 중인 병합에 **주인 표시가 없습니다.**\n"
              "   당신이 시작한 병합이면:  ./scripts/merge-guard.sh claim\n"
              "   아니라면 커밋 전에 다른 세션에 물어보세요 (ListAgents → SendMessage).\n"
              "   2026-08-25 에 «주인 없어 보이는 병합»을 인수해 판정 하나가 뒤집혔고,\n"
              "   거기서 «안 터지고 조용히 틀리는» 사고가 셋 났습니다.", file=sys.stderr)
        allow()

    try:
        who, when = open(owner_f, encoding="utf-8").read().split("\t")[:2]
    except Exception:
        allow()
    if who.split("@")[0] == me.split("@")[0]:
        allow()

    mins = ""
    try:
        # 🔴 기록은 UTC 다 — `mktime` 은 지역시로 읽으므로 `timegm` 을 쓴다.
        #    첫 판이 `time.timezone` 으로 보정하려다 KST 에서 1080분이 나왔다.
        t = calendar.timegm(time.strptime(when.strip(), "%Y-%m-%dT%H:%M:%SZ"))
        mins = f" · {int((time.time() - t) / 60)}분 경과"
    except Exception:
        pass
    print(f"🔴 이 병합의 주인은 당신이 아닙니다 — **{who}**{mins}\n"
          f"   지금 커밋하면 그 세션이 판정 중인 결과를 대신 확정하게 됩니다.\n"
          f"   먼저 물어보세요. 그 세션이 죽었다면 명시적으로 인수하세요:\n"
          f"       ./scripts/merge-guard.sh takeover", file=sys.stderr)
    allow()


if __name__ == "__main__":
    main()
