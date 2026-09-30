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
  python3 scripts/next-slot.py --kind reel|cardnews [--now <ISO8601Z>]
    기본은 **Buffer 에 묻는다**(ADR-0197 ②). 원장으로 세려면 --from-log 또는 --log <경로>.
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
# 🔴 Buffer `posts` 페이지 크기·상한 (ADR-0263). 기본 10 이라 **반드시 명시**한다.
BUFFER_PAGE = 100
BUFFER_MAX_PAGES = 20      # 2,000건 — 커서가 안 움직이는 서버 버그의 무한 루프 방지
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


# ── Buffer 가 진실이다 — 원장은 «우리가 쓰는 것»이다 (2026-09-02 신설 · ADR-0197) ──
# 🔴 왜: 이 계산기는 `output/queued.log` 를 읽는다. 그런데 그 원장과 Buffer 는 갈린다:
#      ① `--at` 없이 넣으면 5열이 «-» 다 — 그날 뭐가 있는지 **원장만으로는 못 본다**
#      ② 옛 `publish-buffer.sh` 는 «요청한 --at» 을 적었다. Buffer 는
#         `schedulingType: automatic` 이라 그대로 안 쓴다(실측: 요청 09-05 → 실제 09-03).
#         그 줄들은 지금도 원장에 거짓으로 남아 있다.
#    원장이 틀리면 이 계산기가 **틀린 답을 자신 있게** 준다 — 제일 나쁜 실패다.
#    실측 사고(2026-09-02): 사람이 손으로 9/5 를 골랐는데 그 자리에 이미 다른 편이 있었다.
# 🔴 **못 물으면 조용히 원장으로 안 떨어진다.** 어느 출처를 썼는지 stderr 에 반드시 찍는다 —
#    조용한 폴백이 위 ②를 만든 모양 그 자체다.
BUFFER_API = "https://api.buffer.com"   # 🔴 루트다. `/2/graphql` 은 빈 응답을 준다(실측)


# 🔴 **일시적인 HTTP 실패는 «못 물었다»가 아니다** (2026-09-30 실측).
#    Buffer 를 기본 출처로 올린 그날, 같은 세션에서 많이 묻다 **429 Too Many Requests** 를
#    받았고 자리 계산이 통째로 멈췄다. 같은 날 `check-voice-align` 은 Gemini **503** 으로
#    죽어 머지 게이트를 헛 실패시켰다 — **두 번 다 재시도 한 번이면 지나갈 자리**였다.
#    👉 429·5xx 는 물러서서 다시 묻는다. 그래도 안 되면 그때 None 이다(조용한 폴백은 여전히 없다).
_RETRY_CODES = (429, 500, 502, 503, 504)
_RETRY_WAITS = (1, 3, 8)   # 초 · 마지막 시도 뒤에는 안 기다린다


def _gql(query, key):
    import json as _json, urllib.request, urllib.error, time
    req = urllib.request.Request(
        BUFFER_API, method="POST",
        data=_json.dumps({"query": query}).encode(),
        headers={"Content-Type": "application/json", "Authorization": f"Bearer {key}"})
    last = None
    for i, wait in enumerate(_RETRY_WAITS):
        try:
            with urllib.request.urlopen(req, timeout=20) as r:
                return _json.loads(r.read().decode())
        except urllib.error.HTTPError as e:
            last = e
            if e.code not in _RETRY_CODES:
                raise
            # 🔴 서버가 얼마나 기다리라고 하면 그 말을 듣는다 (상한 30초 — 그 위는 사람이 볼 일)
            ra = (e.headers or {}).get("Retry-After")
            try:
                wait = min(30, max(wait, int(ra))) if ra else wait
            except ValueError:
                pass
            if i == len(_RETRY_WAITS) - 1:
                break
            print(f"🔺 Buffer {e.code} — {wait}초 뒤 다시 묻습니다 "
                  f"({i + 2}/{len(_RETRY_WAITS)})", file=sys.stderr)
            time.sleep(wait)
    raise last


def buffer_taken(now, channel=None, key=None):
    """Buffer 에 «예약된» 편만 → {날짜(KST): 종류}. 못 물으면 None (조용한 0 이 아니다).

    🔴 `sent` 는 안 센다 — 나간 자리는 비어 있다(`read_queue` 와 같은 판정).
    🔴 채널을 주면 그 채널만 본다. 한 계정만 쓰는 지금은 같지만, 영문 계정이 붙으면
       «한국 큐가 찼다»를 영문 편이 물려받으면 안 된다.

    🔴 **`posts` 는 페이지로 준다 — 기본 10건이다** (2026-09-04 실측 · ADR-0263).
       옛 판은 `posts(input:{...})` 한 번만 불렀다. 그 순간 이 함수는 계정의 **최근 10건**
       만 보고 «비어 있다»고 답했다 — 실측에서 전체 75건 · 대기 19건인데 첫 쪽에 대기가
       6건만 들어 있었다. 그러면 이미 찬 자리를 «빈 자리»로 내준다. **터지지 않는다.**
       ADR-0197 이 「슬롯은 원장이 아니라 버퍼에 묻는다」로 세운 그 기계가, 버퍼에 묻고도
       틀린 답을 자신 있게 주고 있었다.
       👉 `first:100` + `after`(`pageInfo.endCursor`)로 **끝까지** 받는다.
       스키마상 인자는 `posts(first:, after:, input:)` 다 — 페이지 인자는 `input` 안이
       아니라 **필드 인자**다(`after` 를 input 에 넣으면 «not defined by type PostsInput»).
       🔴 쪽 수에 상한을 둔다 — 커서가 안 움직이는 서버 버그에서 무한 루프가 되면
       발행 파이프라인이 통째로 멈춘다. 상한에 닿으면 **조용히 자르지 않고** 알린다.
    ⚠️ 옛 주석은 「`posts(input:)` 은 `channelIds`·`status` 를 안 받는다」였는데 지금은
       `PostsFiltersInput` 에 둘 다 있다(2026-09-04 introspection). 그래도 **여기서 거른다** —
       enum 값을 추측하느니 받아서 파이썬으로 세는 편이 깨질 자리가 적다.
    """
    key = key or os.environ.get("BUFFER_API_KEY", "").strip()
    if not key:
        return None
    try:
        org = _gql("query { account { organizations { id } } }", key)
        oid = (((org.get("data") or {}).get("account") or {}).get("organizations") or [{}])[0].get("id")
        if not oid:
            return None
        edges, after, pages = [], None, 0
        while True:
            _a = ', after:"%s"' % after if after else ""
            res = _gql('query { posts(first:%d%s, input:{organizationId:"%s"}) '
                       "{ pageInfo { hasNextPage endCursor } "
                       "edges { node { dueAt channelId status } } } }"
                       % (BUFFER_PAGE, _a, oid), key)
            posts = ((res.get("data") or {}).get("posts") or {})
            edges += posts.get("edges") or []
            pages += 1
            info = posts.get("pageInfo") or {}
            if not info.get("hasNextPage"):
                break
            if pages >= BUFFER_MAX_PAGES:
                print("🔺 Buffer 쪽 수 상한(%d쪽 · %d건)에 닿아 끊었습니다 — "
                      "그 뒤 대기가 있으면 이 계산이 자리를 겹칠 수 있습니다."
                      % (BUFFER_MAX_PAGES, len(edges)), file=sys.stderr)
                break
            after = info.get("endCursor")
            if not after:
                break
    except Exception:
        return None
    out = {}
    # 🔴 **채널을 안 가르면 다른 채널이 이 채널의 슬롯을 먹는다** (2026-09-19 실측).
    #    스레드는 매일 나가고 인스타는 격일인데, `--channel` 없이 부르면 스레드 예약이
    #    «찬 날»이 되어 인스타 자리가 계속 밀린다 — 실측으로 **9/22 가 10/1 로** 밀렸다.
    #    `publish-buffer.sh` 는 채널을 넘기므로 안전하다. 손으로 부를 때가 위험하다.
    #    막지는 않는다(계정이 하나뿐일 수도 있다) — 대신 **섞였다는 걸 말한다.**
    if not channel:
        _chans = {n.get("channelId") for e in edges
                  for n in [(e or {}).get("node") or {}]
                  if str(n.get("status") or "").lower() == "scheduled" and n.get("channelId")}
        if len(_chans) > 1:
            print(f"   🔺 채널이 {len(_chans)}개 섞여 있습니다 — 다른 채널 예약이 «찬 날»로 셉니다.",
                  file=sys.stderr)
            print(f"      이 채널만 보려면 --channel <id> (인스타는 docs/ACCOUNTS.md).", file=sys.stderr)
    for e in edges:
        n = (e or {}).get("node") or {}
        if str(n.get("status") or "").lower() != "scheduled":
            continue
        if channel and n.get("channelId") != channel:
            continue
        raw = n.get("dueAt")
        if not raw:
            continue
        try:
            due = datetime.datetime.fromisoformat(str(raw).replace("Z", "+00:00"))
        except ValueError:
            continue
        if due.tzinfo is None:
            due = due.replace(tzinfo=UTC)
        if due <= now:
            continue
        out[due.astimezone(KST).date()] = "reel"   # 종류는 Buffer 가 모른다
    return out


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
    # 🔴 `--log <경로>` 를 **주면 그것이 곧 «원장으로 세라»는 뜻**이다 — 기본값을
    #    안 둔 이유다. 플래그를 따로 붙이게 하면 «경로는 줬는데 Buffer 를 보는» 자리가
    #    생기고, 그게 이 스크립트가 고치려는 모양 그 자체다.
    ap.add_argument("--log", default=None,
                    help="이 원장으로 «찬 날»을 센다 (주면 Buffer 대신 원장을 본다)")
    ap.add_argument("--now", default=None,
                    help="«지금»을 주입한다 (ISO8601 UTC). 테스트가 오늘 날짜에 안 흔들리게.")
    ap.add_argument("--why", action="store_true", help="고른 이유를 stderr 에 적는다")
    # 🔴 **Buffer 가 기본이다** (2026-09-30 · ADR-0197 ②를 «기본값»으로 배선했다).
    #    그 결정은 「자리 판정은 Buffer 에 묻는다」인데 **기본값이 반대였다.** 그래서
    #    `--from-buffer` 를 붙인 호출부(publish-buffer.sh)만 옳은 답을 받고, 사람이
    #    복사하는 줄(ship-check 인계 명령 · 스킬 문서)은 전부 원장을 봤다.
    #    실측(2026-09-30 20:2x): 원장은 **10-10**, Buffer 는 **10-03** 이라고 답했다 —
    #    원장에 이미 나간 편 아홉 줄이 «찬 자리»로 남아 이레를 밀어냈다.
    ap.add_argument("--from-buffer", action="store_true",
                    help="(기본값이라 붙일 필요 없다 — 옛 호출부 호환용으로 남긴다)")
    ap.add_argument("--from-log", action="store_true",
                    help="🔺 원장(queued.log)으로 센다 — 낡은 줄이 섞여 있어 틀린 답을 "
                         "자신 있게 준다. Buffer 를 못 물을 때만, 확인하고 쓴다")
    ap.add_argument("--channel", default=os.environ.get("BUFFER_CHANNEL_ID", "") or None,
                    help="그 채널만 본다 — 계정이 둘이면 필수")
    a = ap.parse_args()

    if a.now:
        now = datetime.datetime.fromisoformat(a.now.replace("Z", "+00:00"))
        if now.tzinfo is None:
            now = now.replace(tzinfo=UTC)
    else:
        now = datetime.datetime.now(UTC)

    # 🔴 출처를 **말한다.** 어느 쪽을 봤는지 안 찍으면, 원장이 틀렸을 때 사람이
    #    「계산기가 이상하다」로 읽는다(실제로 그렇게 30분을 썼다).
    taken, src = None, "원장"
    if a.from_log or a.log:
        taken = read_queue(a.log or "output/queued.log", now)
        print("🔺 원장으로 셌습니다 — 이미 나간 편의 낡은 줄이 «찬 자리»로 남아 있을 수 "
              "있습니다. 이 답은 Buffer 화면과 견주고 쓰세요 (ADR-0197 ③).", file=sys.stderr)
    else:
        taken = buffer_taken(now, a.channel)
        if taken is None:
            print("❌ Buffer 큐를 못 물었습니다 (BUFFER_API_KEY / 네트워크). "
                  "원장으로 조용히 떨어지지 않습니다 — 원장은 «-» 줄과 옛 요청값이 섞여 "
                  "있어 틀린 답을 자신 있게 줍니다. 원장으로 세야 한다면 `--from-log` 를 "
                  "**명시**하고, 그 답은 **확인하고** 쓰세요.", file=sys.stderr)
            return 1
        src = f"Buffer{'(' + a.channel[:8] + '…)' if a.channel else ''}"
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
        print(f"   출처={src} · 찬 날 {sorted(taken)[:6]}", file=sys.stderr)
        print(f"   {kst:%Y-%m-%d}({'월화수목금토일'[kst.weekday()]}) 20:00 KST "
              f"· 대기 {len(taken)}/{MAX_QUEUE}", file=sys.stderr)
    print(slot.strftime("%Y-%m-%dT%H:%M:%S.000Z"))
    return 0


if __name__ == "__main__":
    sys.exit(main())
