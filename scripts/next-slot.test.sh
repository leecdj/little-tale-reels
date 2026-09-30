#!/usr/bin/env bash
# next-slot.py 동작 검증 (실행 기반 — 이 저장소엔 테스트 프레임워크가 없다)
#
# 🔴 왜 생겼나: 슬롯 계산은 «순수 계산인데 규칙이 꼬여 있는» 자리다. 릴스 비연속 판정을
#    달력으로 하면 **금요일 릴스 + 월요일 릴스**가 통과한다 — 달력으로는 3일 떨어져 있지만
#    보는 사람에게는 연속으로 나온 두 편이다. 눈으로는 안 잡히고 발행되고 나서야 보인다.
#
# 🔴 `--now` 로 «지금»을 주입한다. 테스트가 오늘 날짜에 따라 결과가 달라지면 안 된다
#    (Date.now() 를 못 박는 것과 같은 이유).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 받음: '$2'"; FAIL=1; else echo "  ✓ $1"; fi; }

# 큐 원장을 만든다. 형식은 publish-buffer.sh 가 쓰는 것과 같다:
#   <적재일>\t<슬러그>\t<종류>\t<post_id>\t<dueAt UTC>
log() { printf '%s\n' "$@" > "$TMP/queued.log"; echo "$TMP/queued.log"; }
# 🔴 **표준출력과 stderr 를 가른다** (2026-09-02). 간격 규칙이 «막기»에서 «알리기»로
#    내려가면서 stderr 에 🔺 줄이 생겼는데, 옛 `2>&1` 은 그걸 슬롯 값에 섞어
#    `tn`(안 들어 있어야 한다) 판정을 오염시켰다 — 경고 줄에 날짜가 들어 있어서다.
slot()     { python3 scripts/next-slot.py --kind "$1" --log "$2" --now "$3" 2>/dev/null; }
slot_err() { python3 scripts/next-slot.py --kind "$1" --log "$2" --now "$3" 2>&1 >/dev/null; }

# 기준 시각: 2026-08-18 (화) 12:00 KST = 03:00 UTC
NOW="2026-08-18T03:00:00Z"

echo "▶ next-slot.py"

# ── 빈 큐 ──────────────────────────────────────────────────────────────────
L="$(log)"
OUT="$(slot cardnews "$L" "$NOW")"
t "빈 큐면 내일(수) 20:00 KST"        "$OUT" "2026-08-19T11:00:00"
# 밀리초까지 낸다 — publish-buffer.sh 의 --at 규격이 `2026-08-19T10:00:00.000Z` 다
t "UTC 로 낸다 (20시 KST = 11시 UTC)"  "$OUT" "11:00:00\.000Z"

# ── 주말은 건너뛴다 ─────────────────────────────────────────────────────────
# 🔴 금요일 다음은 **토요일**이다 (2026-09-02 사용자 확정 — 일요일만 뺀다).
#    옛 규칙은 월~금이라 월요일(8/24)을 기대했다. 지시가 「항상 제일 이른 날,
#    다만 일요일에는 안 올린다」로 바뀌면서 토요일이 열렸다.
L="$(log)"
OUT="$(slot cardnews "$L" "2026-08-21T03:00:00Z")"   # 8/21 금
t "금요일 다음 슬롯은 토요일(8/22)"    "$OUT" "2026-08-22T11:00:00"

# 🔴 토요일 다음은 **월요일** — 일요일은 건너뛴다 (양방향: 토는 열고 일은 닫는다)
L="$(log)"
OUT="$(slot cardnews "$L" "2026-08-22T03:00:00Z")"   # 8/22 토
t "토요일 다음 슬롯은 월요일(8/24) — 일요일 건너뜀" "$OUT" "2026-08-24T11:00:00"

# ── 이미 찬 슬롯은 건너뛴다 ─────────────────────────────────────────────────
L="$(log "2026-08-18	가	cardnews	p1	2026-08-19T11:00:00Z")"
OUT="$(slot cardnews "$L" "$NOW")"
t "수요일이 차 있으면 목요일"          "$OUT" "2026-08-20T11:00:00"

# ── 🔴 릴스 간격은 «막기»에서 «알리기»로 내려갔다 (2026-09-02 사용자 확정) ────────
#    지시: 「버퍼는 항상 **제일 이른 날** 저녁 8시, 다만 일요일에는 안 올린다」.
#    예외를 일요일 하나로 못박았으므로 간격 규칙이 그보다 위에 설 수 없다.
#    🔴 규칙을 **지우지는 않았다** — 걸렀을 자리면 stderr 에 찍는다(아래로 확인).
L="$(log "2026-08-18	가	reel	p1	2026-08-19T11:00:00Z")"
OUT="$(slot reel "$L" "$NOW")"
t  "수요일이 릴스여도 목요일을 준다 (제일 이른 날)"  "$OUT" "2026-08-20T11:00:00"
WHY="$(slot_err reel "$L" "$NOW")"
t  "그 자리를 «옛 간격 규칙이면 걸렀다»고 알린다"    "$WHY" "옛 간격 규칙이면 걸렀을 자리"

# 🔴 금 → 월. 달력으로는 3일이지만 발행 순서로는 연속이다.
#    앞 슬롯(수·목)을 카드뉴스로 채워야 «금요일 다음 자리»가 실제로 월요일이 된다 —
#    안 채우면 수요일이 그냥 비어서 이 규칙을 안 밟는다.
L="$(log "2026-08-18	가	cardnews	p1	2026-08-19T11:00:00Z" \
         "2026-08-18	나	cardnews	p2	2026-08-20T11:00:00Z" \
         "2026-08-18	다	reel	p3	2026-08-21T11:00:00Z")"
OUT="$(slot reel "$L" "$NOW")"
t  "찬 날만 건너뛰고 토요일(8/22)을 준다"  "$OUT" "2026-08-22T11:00:00"

# 카드뉴스는 연속 제약이 없다
L="$(log "2026-08-18	가	cardnews	p1	2026-08-19T11:00:00Z")"
OUT="$(slot cardnews "$L" "$NOW")"
t "카드뉴스는 연속으로 붙어도 된다"     "$OUT" "2026-08-20T11:00:00"

# ── 주당 릴스 2편 상한 ──────────────────────────────────────────────────────
# 8/24~28 주에 릴스 2편(월·수) → 그 주에는 더 못 넣는다
L="$(log "2026-08-18	가	reel	p1	2026-08-24T11:00:00Z" \
         "2026-08-18	나	reel	p2	2026-08-26T11:00:00Z")"
OUT="$(slot reel "$L" "2026-08-23T03:00:00Z")"
t  "그 주에 릴스가 2편이어도 제일 이른 날을 준다" "$OUT" "2026-08-25T11:00:00"
WHY="$(slot_err reel "$L" "2026-08-23T03:00:00Z")"
t  "주당 상한을 넘긴 사실을 알린다"              "$WHY" "상한 2"

# ── 큐 상한 10 (Buffer 무료 = 채널당 동시 대기 10) ──────────────────────────
LINES=(); for i in 1 2 3 4 5 6 7 8 9 10; do
  D=$(python3 -c "import datetime;print((datetime.date(2026,8,19)+datetime.timedelta(days=$i)).isoformat())")
  LINES+=("2026-08-18	e$i	cardnews	p$i	${D}T11:00:00Z")
done
L="$(log "${LINES[@]}")"
# 🔴 **상한을 켜고 시험한다** (2026-08-25). `MAX_QUEUE` 는 이제 기본이 «무제한»이고
#    (Buffer 무료 플랜을 벗어났다) `LT_BUFFER_QUEUE_MAX` 로만 켜진다. 옛 테스트는 그걸
#    안 켜서 «상한에 걸려야 하는데 슬롯이 나온다»로 실패했다 — 규칙은 멀쩡한데
#    테스트가 옛 세상(상한이 늘 켜져 있던 때)을 시험하고 있었다.
OUT="$(LT_BUFFER_QUEUE_MAX=10 slot_err cardnews "$L" "$NOW")"
t "상한을 켜면 큐가 가득 찼다고 말한다"  "$OUT" "10|가득|상한"
LT_BUFFER_QUEUE_MAX=10 python3 scripts/next-slot.py --kind cardnews --log "$L" --now "$NOW" >/dev/null 2>&1
[ $? -ne 0 ] && echo "  ✓ 큐 상한이면 종료 코드가 0이 아니다" \
             || { echo "  ✗ 큐 상한인데 0으로 끝났다"; FAIL=1; }

# ── 지나간 슬롯은 대기로 세지 않는다 ────────────────────────────────────────
# 어제 나간 편이 큐를 차지하면 안 된다
L="$(log "2026-08-10	옛	reel	p0	2026-08-17T11:00:00Z")"
OUT="$(slot reel "$L" "$NOW")"
t "지난 릴스는 인접 판정에서 빠진다"    "$OUT" "2026-08-19T11:00:00"

# ── 원장이 없어도 죽지 않는다 ───────────────────────────────────────────────
OUT="$(slot cardnews "$TMP/없는파일.log" "$NOW")"
t "원장이 없으면 빈 큐로 본다"          "$OUT" "2026-08-19T11:00:00"

# ── 🔴 옛 줄이 섞여도 안 죽는다 (Buffer 세션 요청 · 2026-08-18) ──────────────
# 원장 형식이 4열 → 5열로 바뀌었다. 옛 4열 줄과 `--at` 없이 적재된 `-` 줄이 섞일 수 있다.
# 둘 다 «자리를 모르는 줄»이라 무시한다 — 죽지 않고, 대신 그 자리는 안 보인다.
L="$(log "2026-08-18	옛4열	reel	p0" \
         "2026-08-18	자리모름	reel	p1	-" \
         "2026-08-18	정상	cardnews	p2	2026-08-19T11:00:00Z")"
OUT="$(slot cardnews "$L" "$NOW")"
t "4열 옛 줄이 섞여도 안 죽는다"        "$OUT" "2026-08-20T11:00:00"
tn "자리 모르는 줄은 슬롯을 안 막는다"   "$OUT" "❌"

echo
# 🔴 «못 물으면 조용히 원장으로 떨어지지 않는다» (2026-09-02 · ADR-0197)
#    원장은 «-» 줄과 옛 요청값이 섞여 있어 **틀린 답을 자신 있게** 준다.
#    조용한 폴백은 그 틀린 답을 «계산된 답»처럼 보이게 만든다 — 실측으로 슬롯이 겹쳤다.
echo "▶ --from-buffer 는 못 물으면 멈춘다 (조용한 폴백 금지)"
OUT_FB="$(BUFFER_API_KEY= python3 scripts/next-slot.py --kind reel --from-buffer 2>&1)"
RC_FB=$?
t "키가 없으면 종료 코드가 0 이 아니다" "$RC_FB" "^[1-9]"
t "자리를 «찍지» 않는다 (조용한 폴백 없음)" \
  "$(printf '%s' "$OUT_FB" | grep -cE '^[0-9]{4}-[0-9]{2}-[0-9]{2}T')" "^0$"
t "왜 멈췄는지 말한다" "$OUT_FB" "원장으로 조용히 떨어지지 않습니다"

# ── Buffer 페이지네이션 (ADR-0263) ─────────────────────────────────────────
# 🔴 왜 시험이 필요한가: 옛 판은 `posts` 를 **한 번만** 불렀고 Buffer 기본 쪽 크기가
#    10 이라 계정의 최근 10건만 봤다. 실측(2026-09-04)에서 전체 75건·대기 19건인데
#    첫 쪽엔 대기가 6건뿐이었다 — 이미 찬 자리를 «빈 자리»로 내주면서 **안 터진다.**
#    그래서 «두 쪽짜리 응답을 주면 두 쪽을 다 세는가»를 기계로 잰다.
echo "▶ Buffer 응답이 여러 쪽이면 끝까지 받는다"
OUT_PG="$(python3 - <<'PGPY'
import datetime, importlib.util
spec = importlib.util.spec_from_file_location("ns", "scripts/next-slot.py")
ns = importlib.util.module_from_spec(spec); spec.loader.exec_module(ns)

PAGES = [
    {"pageInfo": {"hasNextPage": True, "endCursor": "CUR1"},
     "edges": [{"node": {"dueAt": "2026-09-04T11:00:00.000Z", "channelId": "c", "status": "scheduled"}}]},
    {"pageInfo": {"hasNextPage": False, "endCursor": None},
     "edges": [{"node": {"dueAt": "2026-09-05T11:00:00.000Z", "channelId": "c", "status": "scheduled"}}]},
]
calls = []
def fake_gql(query, key):
    if "organizations" in query:
        return {"data": {"account": {"organizations": [{"id": "org1"}]}}}
    calls.append(query)
    return {"data": {"posts": PAGES[len(calls) - 1]}}
ns._gql = fake_gql
now = datetime.datetime(2026, 9, 3, 0, 0, tzinfo=ns.UTC)
taken = ns.buffer_taken(now, key="dummy")
print("pages=%d days=%d" % (len(calls), len(taken or {})))
print("first_has_size=%s" % ("first:" in calls[0]))
print("second_has_cursor=%s" % ("CUR1" in calls[1] if len(calls) > 1 else False))
PGPY
)"
t "두 쪽을 다 받는다"            "$OUT_PG" "pages=2"
t "두 쪽의 예약을 다 센다"        "$OUT_PG" "days=2"
t "쪽 크기를 명시한다 (기본 10 금지)" "$OUT_PG" "first_has_size=True"
t "둘째 쪽에 커서를 넘긴다"        "$OUT_PG" "second_has_cursor=True"

# 🔴 채널을 안 가르면 다른 채널이 이 채널의 슬롯을 먹는다 (2026-09-19 실측 · 9/22 → 10/1)
echo "▶ 채널이 섞이면 말한다"
OUT_CH="$(python3 - <<'CHPY' 2>&1
import datetime, importlib.util
spec = importlib.util.spec_from_file_location("ns", "scripts/next-slot.py")
ns = importlib.util.module_from_spec(spec); spec.loader.exec_module(ns)
PAGE = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "edges": [
    {"node": {"dueAt": "2026-09-21T11:00:00.000Z", "channelId": "insta",  "status": "scheduled"}},
    {"node": {"dueAt": "2026-09-22T11:00:00.000Z", "channelId": "threads", "status": "scheduled"}},
]}
def fake_gql(query, key):
    if "organizations" in query:
        return {"data": {"account": {"organizations": [{"id": "org1"}]}}}
    return {"data": {"posts": PAGE}}
ns._gql = fake_gql
now = datetime.datetime(2026, 9, 20, 0, 0, tzinfo=ns.UTC)
mixed = ns.buffer_taken(now, key="dummy")                      # 채널 안 줌 → 경고 + 둘 다 셈
one   = ns.buffer_taken(now, channel="insta", key="dummy")     # 채널 줌 → 인스타만
print("mixed_days=%d one_day=%d" % (len(mixed or {}), len(one or {})))
CHPY
)"
t "채널 안 주면 다른 채널도 센다" "$OUT_CH" "mixed_days=2"
t "채널 주면 그 채널만 센다"     "$OUT_CH" "one_day=1"
t "섞였으면 사람에게 말한다"     "$OUT_CH" "채널이 2개 섞여"

# 🔴 **기본 출처가 Buffer 인가** (2026-09-30 · ADR-0197 ②를 기본값으로 배선했다)
#    그 결정은 「자리는 Buffer 에 묻는다」인데 **기본값이 원장이었다.** 그래서
#    `--from-buffer` 를 붙인 publish-buffer.sh 만 옳은 답을 받고, 사람이 복사하는 줄
#    (ship-check 인계 명령 · 스킬 문서)은 전부 원장을 봤다.
#    실측: 원장 **10-10** vs Buffer **10-03** — 나간 편 아홉 줄이 이레를 밀어냈다.
echo "▶ 기본 출처는 Buffer 다 (원장으로 조용히 안 떨어진다)"
OUT_DEF="$(BUFFER_API_KEY= python3 scripts/next-slot.py --kind reel --now "$NOW" 2>&1)"
[ $? -ne 0 ] && echo "  ✓ 인자 없이 부르면 Buffer 를 본다 (키 없으니 멈춘다)" \
             || { echo "  ✗ 인자 없이 불렀는데 답을 줬다 — 원장으로 떨어졌다"; FAIL=1; }
tn "자리를 «찍지» 않는다 (기본 경로)" "$OUT_DEF" "T11:00:00.000Z"
t "원장으로 세려면 명시하라고 말한다" "$OUT_DEF" "from-log"
# `--log <경로>` 는 그 자체가 «원장으로 세라»는 뜻이다 — 플래그를 또 붙이게 하면
# «경로는 줬는데 Buffer 를 보는» 자리가 생긴다
t "--log 를 주면 원장으로 센다" "$(slot reel "$L" "$NOW")" "T11:00:00.000Z"

# 🔴 **일시적 HTTP 실패는 «못 물었다»가 아니다** (2026-09-30 · 같은 날 429 와 503 에 두 번 데였다)
echo "▶ 429·5xx 는 물러서서 다시 묻는다"
OUT_RT="$(python3 - <<'RTPY' 2>&1
import datetime, importlib.util, urllib.error, io
spec = importlib.util.spec_from_file_location("ns", "scripts/next-slot.py")
ns = importlib.util.module_from_spec(spec); spec.loader.exec_module(ns)
ns._RETRY_WAITS = (0, 0, 0)          # 시험은 안 기다린다
tries = {"n": 0}
def flaky(req, timeout=None):
    tries["n"] += 1
    if tries["n"] <= 2:
        raise urllib.error.HTTPError(ns.BUFFER_API, 429, "Too Many Requests", {}, None)
    class R:
        def __enter__(self): return self
        def __exit__(self, *a): return False
        def read(self): return b'{"data":{"ok":true}}'
    return R()
import urllib.request
urllib.request.urlopen = flaky
got = ns._gql("query { ok }", "dummy")
print("tries=%d ok=%s" % (tries["n"], got.get("data", {}).get("ok")))

# 재시도할 코드가 아니면 바로 올린다 (401 을 세 번 물으면 사람이 이유를 못 본다)
tries["n"] = 0
def unauth(req, timeout=None):
    tries["n"] += 1
    raise urllib.error.HTTPError(ns.BUFFER_API, 401, "Unauthorized", {}, None)
urllib.request.urlopen = unauth
try:
    ns._gql("query { ok }", "dummy")
    print("auth_raised=False")
except urllib.error.HTTPError as e:
    print("auth_raised=%s auth_tries=%d" % (e.code == 401, tries["n"]))
RTPY
)"
t "429 를 넘기고 답을 받는다"        "$OUT_RT" "tries=3 ok=True"
t "재시도 아닌 코드는 바로 올린다"   "$OUT_RT" "auth_raised=True"
t "401 을 세 번 묻지 않는다"        "$OUT_RT" "auth_tries=1"

[ "$FAIL" = 0 ] && echo "✅ next-slot.py 통과" || echo "❌ 실패 있음"

exit "$FAIL"
