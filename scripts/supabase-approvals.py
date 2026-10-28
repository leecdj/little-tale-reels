#!/usr/bin/env python3
"""승인함·캡처 — 제품 Supabase(`mkt_approvals` · `mkt_captures`)에서 pending 을 집고(선점) 닫는다 (ADR-0746 D3 · P4 Task 3 · 2026-10-28).

왜: 러너가 승인을 아티팩트 db 에서만 읽으면 Claude 도구가 없는 예약 세션은 아무것도 못 한다. 여기서는 PostgREST 한 줄로 읽고,
  **선점은 조건부 PATCH 하나**다 — `PATCH ?id=eq.<id>&status=eq.pending` · 반환 0행이면 남이 먼저 집은 것(크레딧이 두 번 안 나간다).
  러너 스킬 §2·§5 가 이걸 먼저 보고, 아티팩트는 뒤에 본다(화면이 /admin 으로 옮겨 갈 때까지 · ADR-0746 D4).

규칙: 🔴 키는 .env 에서만(supabase-mirror.load_env 와 같다) · 키 없음·표 없음(404/PGRST205)은 빈 결과 + 종료 0 · 시험은 가짜 전송.

사용법:
  python3 scripts/supabase-approvals.py pending [--captures]            → JSON 배열(없으면 [])
  python3 scripts/supabase-approvals.py claim <id> [--captures]         → 선점한 행 JSON · 못 집었으면 빈 출력 + 종료 3
  python3 scripts/supabase-approvals.py finish <id> --status done|failed [--note ...] [--captures]
  python3 scripts/supabase-approvals.py sweep [--minutes 45]                         → 끊긴 running 을 failed 로(시간 초과)
  종료코드: 0 · 1 못 읽음/못 씀(401·5xx·연결 — «없음»이 아니다) · 2 사용법 · 3 선점 실패(남이 집었다)
"""
import argparse, datetime as dt, importlib.util, json, os, sys, urllib.parse

HERE = os.path.dirname(os.path.abspath(__file__))
KST = dt.timezone(dt.timedelta(hours=9))

_spec = importlib.util.spec_from_file_location("sm", os.path.join(HERE, "supabase-mirror.py"))
sm = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(sm)


def _now():
    return dt.datetime.now(KST).isoformat(timespec="minutes")


class Approvals:
    def __init__(self, url, key, transport=None):
        self.c = sm.Supa(url, key, transport=transport)

    def pending(self, table="mkt_approvals", limit=10):
        """pending 행 목록. 표 없음 → [] · 🔴 401/5xx/연결 실패 → None (리뷰 I2: «없음»과 «못 읽음»을 가른다)."""
        status, text = self.c._call("GET", f"{table}?status=eq.pending&order=at.asc&limit={limit}")
        if sm.missing_table(status, text):
            return []
        if status >= 300 or status == 0:
            return None
        try:
            rows = json.loads(text or "[]")
        except json.JSONDecodeError:
            return []
        return rows if isinstance(rows, list) else []

    def claim(self, id_, table="mkt_approvals", now=None):
        """status=pending 인 동안만 running 으로 — 0행이면 None(남이 집었다)."""
        body = json.dumps({"status": "running", "started_at": now or _now()}, ensure_ascii=False)
        status, text = self.c._call("PATCH", f"{table}?id=eq.{id_}&status=eq.pending", body, prefer="return=representation")
        if sm.missing_table(status, text):
            return None
        if status >= 300 or status == 0:
            return "error"                                   # 리뷰 I2 — 남이 집은 것(None)과 다르다
        try:
            rows = json.loads(text or "[]")
        except json.JSONDecodeError:
            return None
        return rows[0] if isinstance(rows, list) and rows else None

    def finish(self, id_, status_, table="mkt_approvals", note=None, now=None):
        data = {"status": status_, "finished_at": now or _now()}
        if note is not None:                                  # 없으면 안 보낸다 — 있는 메모를 null 로 덮지 않게
            data["note"] = note
        status, text = self.c._call("PATCH", f"{table}?id=eq.{id_}", json.dumps(data, ensure_ascii=False), prefer="return=minimal")
        return not (status >= 300 or status == 0 or sm.missing_table(status, text))

    def sweep(self, table="mkt_approvals", minutes=45, now=None):
        """끊긴 running 쓸기(리뷰 I3): started_at 이 minutes 전보다 이르면 failed + 시간 초과 메모. 반환 = 바꾼 행 수 · 오류면 None."""
        now_dt = sm.parse_ts(now) if hasattr(sm, "parse_ts") else None
        now_dt = now_dt or (dt.datetime.fromisoformat(now) if now else dt.datetime.now(KST))
        if now_dt.tzinfo is None:
            now_dt = now_dt.replace(tzinfo=KST)
        cutoff = (now_dt - dt.timedelta(minutes=minutes)).isoformat(timespec="minutes")
        body = json.dumps({"status": "failed", "finished_at": now_dt.isoformat(timespec="minutes"),
                           "note": "시간 초과 — 러너 세션이 끊겼어요. 조종간에서 다시 누르면 이어서 해요(공정은 멱등)"}, ensure_ascii=False)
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
    ap.add_argument("--captures", action="store_true"); ap.add_argument("--table", help="mkt_approvals(기본) · mkt_captures · mkt_proposals …"); ap.add_argument("--status", choices=("done", "failed")); ap.add_argument("--note")
    ap.add_argument("--minutes", type=int, default=45)
    a = ap.parse_args()
    table = a.table or ("mkt_captures" if a.captures else "mkt_approvals")
    url, key = sm.load_env()
    if not url:
        print("[]" if a.cmd == "pending" else ""); return 0
    ap_ = Approvals(url, key)
    if a.cmd == "pending":
        rows = ap_.pending(table=table)
        if rows is None:
            print(f"🔺 {table} 을 못 읽었어요(401/5xx/연결) — 키·주소를 봐 주세요", file=sys.stderr); return 1
        print(json.dumps(rows, ensure_ascii=False)); return 0
    if a.cmd == "sweep":
        n = ap_.sweep(table=table, minutes=a.minutes)
        if n is None:
            print(f"🔺 {table} 쓸기를 못 했어요(401/5xx/연결)", file=sys.stderr); return 1
        print(f"✓ 끊긴 running {n}건 → failed (>{a.minutes}분)"); return 0
    if not a.id:
        print("❌ id 가 필요합니다", file=sys.stderr); return 2
    if a.cmd == "claim":
        row = ap_.claim(a.id, table=table)
        if row == "error":
            print(f"🔺 {table} 선점을 못 했어요(401/5xx/연결) — 남이 집은 게 아니라 못 읽은 거예요", file=sys.stderr); return 1
        if row is None:
            return 3
        print(json.dumps(row, ensure_ascii=False)); return 0
    if not a.status:
        print("❌ finish 에는 --status 가 필요합니다", file=sys.stderr); return 2
    return 0 if ap_.finish(a.id, a.status, table=table, note=a.note) else 1


if __name__ == "__main__":
    sys.exit(main())
