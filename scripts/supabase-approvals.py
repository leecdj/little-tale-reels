#!/usr/bin/env python3
"""승인함·캡처 — 제품 Supabase(`mkt_approvals` · `mkt_captures`)에서 pending 을 집고(선점) 닫는다 (ADR-0746 D3 · P4 Task 3 · 2026-10-28).

왜: 러너가 승인을 아티팩트 db 에서만 읽으면 Claude 도구가 없는 예약 세션은 아무것도 못 한다. 여기서는 PostgREST 한 줄로 읽고,
  **선점은 조건부 PATCH 하나**다 — `PATCH ?id=eq.<id>&status=eq.pending` · 반환 0행이면 남이 먼저 집은 것(크레딧이 두 번 안 나간다).
  러너 스킬 §2·§5 가 이걸 먼저 보고, 아티팩트는 뒤에 본다(화면이 /admin 으로 옮겨 갈 때까지 · ADR-0746 D4).

규칙: 🔴 키는 .env 에서만(supabase-mirror.load_env 와 같다) · 키 없음·표 없음(404/PGRST205)은 빈 결과 + 종료 0 · 시험은 가짜 전송.

사용법:
  python3 scripts/supabase-approvals.py pending [--captures] [--table T] [--status S] [--where k=op.v …]   → JSON 배열(없으면 [])
  python3 scripts/supabase-approvals.py claim <id> [--table T] [--from S] [--where …] [--set k=v …]      → 선점한 행 JSON · 못 집었으면 빈 출력 + 종료 3
  python3 scripts/supabase-approvals.py finish <id> --status done|failed [--note ...] [--reply ...] [--table T]
  python3 scripts/supabase-approvals.py sweep [--minutes 45] [--table T] [--field note|reply]   → 끊긴 running 을 failed 로(시간 초과)
  종료코드: 0 · 1 못 읽음/못 씀(401·5xx·연결 — «없음»이 아니다) · 2 사용법 · 3 선점 실패(남이 집었다)

P5 (ADR-0755 · 2026-10-29) — 표·조건 일반화. `mkt_hooks` 의 picked 선점은 **slug 를 채우는 PATCH 하나**다:
  claim <id> --table mkt_hooks --from picked --where slug=is.null --set slug=<slug>   (0행 = 남이 집었다 · 종료 3)
  `mkt_requests` 의 답은 `--reply`(reply 열) — `--note` 와 별도 열이고 없으면 안 보낸다. 쓸기는 `sweep --table mkt_requests --field reply`.
  🔴 `mkt_hooks` 엔 started_at·finished_at·note 가 없다(STAMPLESS) — claim·finish 가 시각을 안 보내고, 실패 메모는 `finish --doc-note "<첫 ❌>"` 가 doc.note 에 얹는다.
  `--where` 는 PostgREST 필터를 그대로 경로에 싣는다(`k=op.v`) · `--status` 는 pending 의 기본값 pending · `--from` 은 claim 의 기본값 pending.
"""
import argparse, datetime as dt, importlib.util, json, os, sys, urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
KST = dt.timezone(dt.timedelta(hours=9))
# 🔴 시각 열이 없는 표 (2026-10-29 실측 · PostgREST 스키마): mkt_hooks 는 started_at·finished_at·note 가 없다 — 보내면 400 으로 선점·닫기가 통째로 죽는다.
#    실패 메모는 doc.note 로(ADR-0755 D2 · finish --doc-note). mkt_requests 는 started_at·finished_at 이 있고 note 대신 reply.
STAMPLESS = {"mkt_hooks"}
# 🔴 정렬 열 — mkt_proposals 엔 at 이 없다(slug·status·doc·updated_at) → order=at 이면 400 으로 «못 읽음»이 된다(리뷰 I2).
ORDER_COL = {"mkt_proposals": "updated_at"}

_spec = importlib.util.spec_from_file_location("sm", os.path.join(HERE, "supabase-mirror.py"))
sm = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(sm)


def _now():
    return dt.datetime.now(KST).isoformat(timespec="minutes")


class Approvals:
    def __init__(self, url, key, transport=None):
        self.c = sm.Supa(url, key, transport=transport)

    def pending(self, table="mkt_approvals", limit=10, status="pending", where=None):
        """status 행 목록(기본 pending · `any` 면 상태 필터 없음 — 리뷰 I3). where = PostgREST 필터 문자열들(`slug=is.null`) 그대로.
        표 없음 → [] · 🔴 401/5xx/연결 실패 → None (리뷰 I2: «없음»과 «못 읽음»을 가른다)."""
        conds = ([] if status == "any" else [f"status=eq.{status}"]) + list(where or [])
        path = f"{table}?" + "&".join(conds + [f"order={ORDER_COL.get(table, 'at')}.asc", f"limit={limit}"])
        status, text = self.c._call("GET", path)
        if sm.missing_table(status, text):
            return []
        if status >= 300 or status == 0:
            return None
        try:
            rows = json.loads(text or "[]")
        except json.JSONDecodeError:
            return []
        return rows if isinstance(rows, list) else []

    def claim(self, id_, table="mkt_approvals", now=None, from_status="pending", where=None, set_=None):
        """status=from_status(기본 pending) 인 동안만 running 으로 — 0행이면 None(남이 집었다).
        where 는 조건에 더 붙고(`slug=is.null`) set_ 은 본문에 더 실린다(`{"slug": …}`) — P5 의 picked 선점이 이 한 PATCH 다."""
        now = now or _now()
        data = {"status": "running", "updated_at": now}        # updated_at — /admin 의 「1시간 넘게 running = 멈춤 ⚠️」 표시가 이 열을 본다(2026-10-29 화면 계약)
        if table not in STAMPLESS:
            data["started_at"] = now
        data.update(set_ or {})
        body = json.dumps(data, ensure_ascii=False)
        path = f"{table}?id=eq.{id_}&status=eq.{from_status}" + "".join(f"&{w}" for w in (where or []))
        status, text = self.c._call("PATCH", path, body, prefer="return=representation")
        if sm.missing_table(status, text):
            return None
        if status >= 300 or status == 0:
            return "error"                                   # 리뷰 I2 — 남이 집은 것(None)과 다르다
        try:
            rows = json.loads(text or "[]")
        except json.JSONDecodeError:
            return None
        return rows[0] if isinstance(rows, list) and rows else None

    def finish(self, id_, status_, table="mkt_approvals", note=None, now=None, reply=None, doc_note=None):
        now = now or _now()
        data = {"status": status_, "updated_at": now}
        if table not in STAMPLESS:
            data["finished_at"] = now
        if note is not None:                                  # 없으면 안 보낸다 — 있는 메모를 null 로 덮지 않게
            data["note"] = note
        if reply is not None:                                 # P5 — mkt_requests 의 답 열. note 와 별도
            data["reply"] = reply
        if doc_note is not None:                              # P5 — mkt_hooks 의 실패 메모는 doc.note (열이 없다). 있는 doc 을 읽어 note 만 얹는다
            st, tx = self.c._call("GET", f"{table}?id=eq.{id_}&select=doc&limit=1")
            cur = None
            if st == 200:
                try:
                    cur = json.loads(tx or "[]")
                except json.JSONDecodeError:
                    cur = None
            if isinstance(cur, list) and cur and isinstance(cur[0], dict):   # 🔴 리뷰 I4 — GET 이 실패했으면 doc 를 보내지 않는다(통째로 지우는 것보다 메모를 포기한다)
                doc = cur[0].get("doc")
                doc = dict(doc) if isinstance(doc, dict) else {}
                doc["note"] = doc_note
                data["doc"] = doc
            else:
                print(f"🔺 {table} {id_} 의 doc 을 못 읽어({st}) 메모를 못 얹었어요 — status 만 닫아요", file=sys.stderr)
        status, text = self.c._call("PATCH", f"{table}?id=eq.{id_}", json.dumps(data, ensure_ascii=False), prefer="return=minimal")
        return not (status >= 300 or status == 0 or sm.missing_table(status, text))

    def sweep(self, table="mkt_approvals", minutes=45, now=None, field="note"):
        """끊긴 running 쓸기(리뷰 I3): started_at 이 minutes 전보다 이르면 failed + 시간 초과 메모(field 열 · mkt_requests 는 reply). 반환 = 바꾼 행 수 · 오류면 None."""
        now_dt = sm.parse_ts(now) if hasattr(sm, "parse_ts") else None
        now_dt = now_dt or (dt.datetime.fromisoformat(now) if now else dt.datetime.now(KST))
        if now_dt.tzinfo is None:
            now_dt = now_dt.replace(tzinfo=KST)
        cutoff = (now_dt - dt.timedelta(minutes=minutes)).isoformat(timespec="minutes")
        body = json.dumps({"status": "failed", "finished_at": now_dt.isoformat(timespec="minutes"), "updated_at": now_dt.isoformat(timespec="minutes"),
                           field: "시간 초과 — 러너 세션이 끊겼어요. 조종간에서 다시 누르면 이어서 해요(공정은 멱등)"}, ensure_ascii=False)
        status, text = self.c._call("PATCH", f"{table}?status=eq.running&started_at=lt.{urllib.parse.quote(cutoff, safe='')}", body, prefer="return=representation")
        if status >= 300 or status == 0 or sm.missing_table(status, text):
            return None
        try:
            return len(json.loads(text or "[]"))
        except json.JSONDecodeError:
            return None


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("cmd", choices=("pending", "claim", "finish", "sweep")); ap.add_argument("id", nargs="?")
    ap.add_argument("--captures", action="store_true"); ap.add_argument("--table", help="mkt_approvals(기본) · mkt_captures · mkt_proposals · mkt_hooks · mkt_requests")
    ap.add_argument("--status", help="finish: done|failed · pending: 집을 상태(기본 pending · 예 picked·requested · any=상태 무관)"); ap.add_argument("--note"); ap.add_argument("--reply", help="finish: mkt_requests 의 답(reply 열)")
    ap.add_argument("--doc-note", help="finish: mkt_hooks 의 메모 — doc.note 에 얹는다(그 표엔 note·finished_at 열이 없다)")
    ap.add_argument("--field", default="note", choices=("note", "reply"), help="sweep: 시간 초과 메모를 적을 열(mkt_requests 는 reply)")
    ap.add_argument("--from", dest="from_status", default="pending", help="claim: 이 상태인 동안만 선점(기본 pending · 예 picked·requested)")
    ap.add_argument("--where", action="append", default=[], metavar="k=op.v", help="pending·claim: PostgREST 필터를 그대로(예 slug=is.null) · 여러 번")
    ap.add_argument("--set", action="append", default=[], metavar="k=v", help="claim: 선점 본문에 더 실을 칸(예 slug=2026-11-03-엄마미워) · 여러 번")
    ap.add_argument("--minutes", type=int, default=45)
    a = ap.parse_args()
    set_ = {}
    for kv in a.set:
        if "=" not in kv:
            print(f"❌ --set 은 k=v 꼴이어야 합니다 (받음: {kv})", file=sys.stderr); return 2
        k, v = kv.split("=", 1); set_[k] = v
    table = a.table or ("mkt_captures" if a.captures else "mkt_approvals")
    url, key = sm.load_env()
    if not url:
        print("[]" if a.cmd == "pending" else ""); return 0
    ap_ = Approvals(url, key)
    if a.cmd == "pending":
        rows = ap_.pending(table=table, status=a.status or "pending", where=a.where)
        if rows is None:
            print(f"🔺 {table} 을 못 읽었어요(401/5xx/연결) — 키·주소를 봐 주세요", file=sys.stderr); return 1
        print(json.dumps(rows, ensure_ascii=False)); return 0
    if a.cmd == "sweep":
        n = ap_.sweep(table=table, minutes=a.minutes, field=a.field)
        if n is None:
            print(f"🔺 {table} 쓸기를 못 했어요(401/5xx/연결)", file=sys.stderr); return 1
        print(f"✓ 끊긴 running {n}건 → failed (>{a.minutes}분)"); return 0
    if not a.id:
        print("❌ id 가 필요합니다", file=sys.stderr); return 2
    if a.cmd == "claim":
        row = ap_.claim(a.id, table=table, from_status=a.from_status, where=a.where, set_=set_)
        if row == "error":
            print(f"🔺 {table} 선점을 못 했어요(401/5xx/연결) — 남이 집은 게 아니라 못 읽은 거예요", file=sys.stderr); return 1
        if row is None:
            return 3
        print(json.dumps(row, ensure_ascii=False)); return 0
    if a.status not in ("done", "failed"):
        print("❌ finish 에는 --status done|failed 가 필요합니다", file=sys.stderr); return 2
    return 0 if ap_.finish(a.id, a.status, table=table, note=a.note, reply=a.reply, doc_note=a.doc_note) else 1


if __name__ == "__main__":
    sys.exit(main())
