#!/usr/bin/env python3
"""스레드 Buffer 자동 발행 **폐지** 가드 (2026-09-29 · 사용자 지시).

왜 기계로 막나:
  이 레포는 여러 세션이 동시에 돈다(CLAUDE.md §세션이 여럿이다). 문서에만 적으면
  낡은 문서를 읽은 세션이 `threads-refill.py` 를 한 줄 치는 것으로 큐가 되살아난다.
  «반복되는 지적 = 기계가 없다» — 그래서 **부르는 자리에서** 막는다.

무엇이 바뀌었나:
  스레드는 이제 **Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 가 스레드에 직접 예약·발행**한다. Buffer 스레드 채널
  (`BUFFER_CHANNEL_THREADS_OLD`)은 안 쓴다. 2026-09-29 에 예약 10건을 지웠고
  매일 20:23 루틴(`threads-queue-refill`)도 껐다. 기존 글은 사용자가 보관했다.

🔴 **되살리지 않는다.** 되살리려면 사용자 지시가 있어야 하고, 그때는 이 파일을
   지우는 게 아니라 **ADR 로 갈음을 적고** 지운다(P3 · 결정은 `docs/decisions/`).

읽는 쪽: threads-write.py · threads-refill.py · publish-threads.py · threads-resync.py
"""
import os, sys

DOC = "CLAUDE.md 「스레드」 · docs/THREADS.md 머리말 (2026-09-29)"


def die_if_retired(what):
    """폐지된 경로면 그 자리에서 멈춘다. `THREADS_BUFFER_OVERRIDE=1` 은 사용자 전용."""
    if os.environ.get("THREADS_BUFFER_OVERRIDE") == "1":
        sys.stderr.write(f"🔺 폐지된 경로를 override 로 엽니다: {what}\n")
        return
    sys.exit(
        f"🔴 **{what} 는 2026-09-29 에 폐지됐습니다 — 스레드 Buffer 자동 발행을 접었습니다.**\n"
        f"   스레드는 이제 **Aside 가 스레드에 직접 예약·발행**합니다.\n"
        f"   Buffer 스레드 채널은 안 씁니다(예약 10건 삭제 · 매일 20:23 루틴 해제).\n"
        f"   근거: {DOC}\n"
        f"   🔴 되살리지 마세요. 사용자 지시가 있으면 ADR 로 갈음을 적고 여는 게 순서입니다."
    )
