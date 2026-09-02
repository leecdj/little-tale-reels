#!/usr/bin/env python3
"""다음 발행 슬롯을 계산한다 — 월~토 20:00 KST (일요일 제외) (설계: docs/superpowers/specs/2026-08-18-approval-pipeline-design.md §5)

왜 기계가 하나 (사용자 지시 2026-08-18):
  주 5편(카드뉴스 3~4 + 릴스 1~2)을 내보내는데 **릴스가 연속으로 나오면 안 된다.**
  Buffer 큐는 시간표에 순서대로 꽂을 뿐이라 그냥 넣으면 릴스 두 편이 붙는다.
  «규칙은 있는데 아무도 안 보는» 자리를 안 만들려고 여기서 계산한다.

🔴 인접은 «달력»이 아니라 «슬롯 순서»로 본다.
  금요일 릴스의 다음 슬롯은 월요일이다 — 달력으로 3일 떨어져 있어도 보는 사람에게는
  **연속으로 나온 두 편**이다. 주말을 사이에 뒀다고 다른 편처럼 보이지 않는다.

사용법:
  python3 scripts/next-slot.py --kind reel|cardnews [--log output/queued.log] [--now <ISO8601Z>]
  → 표준출력에 dueAt (UTC ISO8601, 밀리초까지): 2026-08-19T11:00:00.000Z
  종료 코드: 0 = 슬롯 찾음 · 1 = 못 찾음(큐 상한 등)

원장 형식 (탭 구분 5열) — publish-buffer.sh 가 쓰는 것과 같아야 한다:
  <적재일>	<슬러그>	<종류>	<post_id>	<dueAt UTC>
🔴 5열(dueAt)이 없으면 그 줄은 «자리를 모르는 줄»이라 무시한다. 4열짜리 옛 줄이 섞여도
   죽지 않지만, 그 줄이 잡은 슬롯은 안 보이므로 겹칠 수 있다 — 형식을 지켜야 한다.
"""
import argparse
import datetime
import os
import sys

KST = datetime.timezone(datetime.timedelta(hours=9))
UTC = datetime.timezone.utc

POST_HOUR_KST = 20        # 저녁 8시
# 🔴 **10 은 «무료 플랜» 값이다** (EXTERNAL-FACTS: Essentials 가 «대기 10개 한도 해제»).
#    2026-08-20 에 유료 계정으로 12편을 밀다가 11번째부터 이 상수에 걸렸다 —
#    Buffer 가 막은 게 아니라 **우리가 막았다.** 플랜은 환경이지 코드가 아니므로 밖으로 뺀다.
#    0 = 한도 없음. 무료 플랜으로 돌아가면 `LT_BUFFER_QUEUE_MAX=10` 을 준다.
MAX_QUEUE = int(os.environ.get("LT_BUFFER_QUEUE_MAX", "0")) or 10**9
MAX_REELS_PER_WEEK = 2    # 주 5편 중 릴스 1~2
LOOKAHEAD_DAYS = 90       # 무한 루프 방지. 90일이면 슬롯 ~64개


def slot_at(d: datetime.date) -> datetime.datetime:
    """그 날의 20:00 KST 를 UTC 로."""
    return datetime.datetime(d.year, d.month, d.day, POST_HOUR_KST, 0, 0, tzinfo=KST).astimezone(UTC)


def is_weekday(d: datetime.date) -> bool:
    """발행하는 날인가 — **일요일만 뺀다** (2026-09-02 사용자 확정).

    🔴 옛 값은 `d.weekday() < 5`(월~금)였다. 사용자 지시는 「항상 제일 이른 날 저녁
    8시로 올린다, 다만 **일요일에는 안 올린다**」이므로 **토요일이 열린다.**
    이름은 그대로 둔다 — 부르는 곳이 넷이고 뜻은 「발행 요일인가」로 같다.
    """
    return d.weekday() != 6   # 일(6)만 뺀다 — 월~토 발행


def read_queue(path, now):
    """대기 중인 편만 돌려준다 — {날짜(KST): 종류}.

    🔴 지나간 슬롯은 «대기»가 아니다. 발행되면 Buffer 큐에서 자리가 도니까
       (동시 대기 10개는 총량이 아니다), 지난 줄까지 세면 큐가 영영 가득 찬 것으로 보인다.
    """
    out = {}
    if not path or not os.path.exists(path):
        return out
    with open(path, encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").split("\t")
            if len(parts) < 5 or not parts[4].strip():
                continue                      # 자리를 모르는 줄 — 무시
            try:
                due = datetime.datetime.fromisoformat(parts[4].strip().replace("Z", "+00:00"))
            except ValueError:
                continue
            if due.tzinfo is None:
                due = due.replace(tzinfo=UTC)
            if due <= now:
                continue                      # 지나갔다
            out[due.astimezone(KST).date()] = (parts[2].strip() or "cardnews")
    return out


def neighbours(d: datetime.date, taken):
    """슬롯 순서상 바로 앞·바로 뒤의 «평일» 날짜. 주말은 슬롯이 아니라 건너뛴다."""
    prev = d - datetime.timedelta(days=1)
    while not is_weekday(prev):
        prev -= datetime.timedelta(days=1)
    nxt = d + datetime.timedelta(days=1)
    while not is_weekday(nxt):
        nxt += datetime.timedelta(days=1)
    return prev, nxt


def next_slot(kind, taken, now):
    if len(taken) >= MAX_QUEUE:
        raise RuntimeError(
            f"큐가 가득 찼어요 — 대기 {len(taken)}/{MAX_QUEUE} (Buffer 무료 플랜 상한). "
            "발행되면 자리가 돌아옵니다. 지금 넣으려면 대기 중인 편 하나를 빼세요."
        )

    # 🔴 «내일»부터 본다. 당일 발행은 안 한다 — 확정하고 몇 시간 뒤에 나가면
    #    사람이 첫 댓글을 준비할 시간이 없다.
    start = now.astimezone(KST).date() + datetime.timedelta(days=1)

    for i in range(LOOKAHEAD_DAYS):
        d = start + datetime.timedelta(days=i)
        if not is_weekday(d):
            continue
        if d in taken:
            continue
        # 🔴 **간격 규칙은 이제 «막지» 않고 «알린다»** (2026-09-02 사용자 확정).
        #    지시: 「버퍼는 항상 **제일 이른 날** 저녁 8시로 올린다, 다만 일요일에는 안 올린다」.
        #    예외를 일요일 하나로 못박았으므로, 릴스 간격(연달아 금지 · 주당 상한)이
        #    그보다 위에 설 수 없다. 편성 리듬이 «주 2편»에서 «일요일 빼고 매일»로 바뀌면
        #    릴스가 연달아 붙는 건 규칙 위반이 아니라 **새 리듬의 당연한 결과**다.
        #    🔴 그래도 지우지 않고 **찍는다** — 무엇을 넘겼는지 안 보이면 다음 사람이
        #    「간격 규칙이 있었다」는 사실 자체를 잃는다(PRINCIPLES P7: 폐기가 아니라 보류).
        if kind == "reel":
            prev, nxt = neighbours(d, taken)
            year, week, _ = d.isocalendar()
            same_week_reels = sum(
                1 for dd, kk in taken.items()
                if kk == "reel" and dd.isocalendar()[:2] == (year, week)
            )
            why = []
            if taken.get(prev) == "reel" or taken.get(nxt) == "reel":
                why.append("바로 옆날이 릴스")
            if same_week_reels >= MAX_REELS_PER_WEEK:
                why.append(f"그 주 릴스 {same_week_reels}편(상한 {MAX_REELS_PER_WEEK})")
            if why:
                print(f"   🔺 {d}({'월화수목금토일'[d.weekday()]}) — 옛 간격 규칙이면 걸렀을 자리다"
                      f" ({' · '.join(why)}). «제일 이른 날» 지시가 위다 (2026-09-02)",
                      file=sys.stderr)
        return slot_at(d)

    raise RuntimeError(f"{LOOKAHEAD_DAYS}일 안에 조건에 맞는 슬롯이 없어요 — 편성 규칙을 다시 보세요.")


def main():
    ap = argparse.ArgumentParser(description="다음 발행 슬롯 (월~토 20:00 KST · 일요일 제외)")
    ap.add_argument("--kind", required=True, choices=["reel", "cardnews"])
    ap.add_argument("--log", default="output/queued.log")
    ap.add_argument("--now", default=None,
                    help="«지금»을 주입한다 (ISO8601 UTC). 테스트가 오늘 날짜에 안 흔들리게.")
    ap.add_argument("--why", action="store_true", help="고른 이유를 stderr 에 적는다")
    a = ap.parse_args()

    if a.now:
        now = datetime.datetime.fromisoformat(a.now.replace("Z", "+00:00"))
        if now.tzinfo is None:
            now = now.replace(tzinfo=UTC)
    else:
        now = datetime.datetime.now(UTC)

    taken = read_queue(a.log, now)
    try:
        slot = next_slot(a.kind, taken, now)
    except RuntimeError as e:
        # 🔴 **stderr 에만 찍는다.** 전에는 «호출부가 stdout 만 볼 때도 이유가 보이게»
        #    양쪽에 찍었는데, 이 스크립트의 stdout 은 **값**(dueAt)을 나르는 채널이다.
        #    호출부가 `AT=$(next-slot.py …)` 로 받으면 그 오류 문장이 **시각이 되어**
        #    Buffer 로 나간다 — 실측(2026-08-20):
        #      ❌ createPost 실패: DateTime cannot represent an invalid date-time-string
        #    이유를 보이게 하려던 것이 이유를 **값으로 둔갑**시켰다.
        #    호출부는 **종료코드 1** 로 알면 된다(`[ -z "$AT" ]` 가 아니라 `|| continue`).
        print(f"❌ {e}", file=sys.stderr)
        return 1

    if a.why:
        kst = slot.astimezone(KST)
        print(f"   {kst:%Y-%m-%d}({'월화수목금토일'[kst.weekday()]}) 20:00 KST "
              f"· 대기 {len(taken)}/{MAX_QUEUE}", file=sys.stderr)
    print(slot.strftime("%Y-%m-%dT%H:%M:%S.000Z"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
