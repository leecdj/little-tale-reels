#!/usr/bin/env python3
"""조종간 거울 → 제품 Supabase (`mkt_*` 표) — 스크립트가 **직접** 쓴다. Claude 는 데이터 길에 없다 (ADR-0746 D2 · P4 Task 2 · 2026-10-28).

왜: 아티팩트 db 는 Claude 도구로만 쓸 수 있어 아침 시계가 못 쓰고, 예약 세션에 그 도구가 없던 날 거울이 멈췄다(10-24~26 실측).
  여기서는 `episodes.json`(export-episodes.py 의 파생물 · `episodes`·`judgments`·`account` 포함)을 PostgREST upsert 로 옮긴다.
  표 꼴은 ops/supabase/marketing-ops.sql — 문서 본문은 `doc` jsonb 한 칸이라 페이지의 순수 함수가 그대로 산다.

규칙:
  🔴 키는 .env 에서만 읽고(room.py 와 같은 두 변수) 어디에도 찍지 않는다. 시험은 가짜 전송을 주입한다(LT_ENV_FILE=/nonexistent).
  🔴 키가 없거나 표가 아직 없으면(404 · PGRST205) **조용히 건너뛴다**(종료 0 · 한 줄 ⓘ) — 아침·러너가 그것 때문에 멈추지 않는다.
  🔴 NaN 이 든 행은 못 보낸다(jsonb 가 거절) — 그 행만 건너뛰고 센다(allow_nan=False).
  · upsert 는 PK 충돌 병합(`Prefer: resolution=merge-duplicates` · `on_conflict=<pk>`) · 200행씩 자른다.

사용법:
  python3 scripts/supabase-mirror.py --from-episodes data/episodes.json [--strip strip.json] [--events-day 2026-10-28 --events items.json] [--proposal p.json] [--hooks rows.json] [--dry-run]
  `--hooks` 는 hooks-pack.py 의 행 배열을 `mkt_hooks` 에 id 로 병합한다(ADR-0755 D1 · 월요 제안자).
"""
import argparse, datetime as dt, json, os, sys, urllib.error, urllib.request

KST = dt.timezone(dt.timedelta(hours=9))
CHUNK = 200
ENV_KEYS = ("WWAI_SUPABASE_URL", "WWAI_SUPABASE_SERVICE_KEY")
PK = {"mkt_episodes": "slug", "mkt_judgments": "slug", "mkt_account": "id", "mkt_proposals": "slug",
      "mkt_approvals": "id", "mkt_captures": "id", "mkt_strip": "id", "mkt_events": "day",
      "mkt_hooks": "id", "mkt_requests": "id"}      # P5 (ADR-0755) — 첫마디 후보 · 지시함


def _now():
    return dt.datetime.now(KST).isoformat(timespec="minutes")


# ── 환경 ─────────────────────────────────────────────────────────────────────
def load_env():
    """(url, key) — 환경변수 → LT_ENV_FILE → ~/dev/little-tale-marketing/.env → ./.env. 둘 다 있어야 (url, key), 아니면 (None, None). 값은 절대 찍지 않는다."""
    vals = {k: os.environ.get(k) for k in ENV_KEYS}
    if not all(vals.values()):
        cands = [os.environ.get("LT_ENV_FILE")] if os.environ.get("LT_ENV_FILE") else [os.path.expanduser("~/dev/little-tale-marketing/.env"), ".env"]
        for p in cands:
            if p and os.path.isfile(p):
                for line in open(p, encoding="utf-8"):
                    line = line.strip()
                    if line and not line.startswith("#") and "=" in line:
                        k, v = line.split("=", 1)
                        if k.strip() in ENV_KEYS and not vals.get(k.strip()):
                            vals[k.strip()] = v.strip().strip('"').strip("'")
                break
    url, key = vals["WWAI_SUPABASE_URL"], vals["WWAI_SUPABASE_SERVICE_KEY"]
    if not url or not key:
        return None, None
    url = url.strip().rstrip("/")
    if not url.startswith("http"):
        url = f"https://{url}" if "." in url else f"https://{url}.supabase.co"
    return url, key


def missing_table(status, text):
    """404 이거나 PostgREST 의 PGRST205(표를 못 찾음)면 «표 없음» — 마이그레이션 전이다. 500 같은 건 아니다."""
    return status == 404 or "PGRST205" in (text or "")


# ── 전송 ─────────────────────────────────────────────────────────────────────
def _urllib_transport(method, url, body, headers):
    req = urllib.request.Request(url, data=body.encode("utf-8") if body else None, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode("utf-8", "replace")
    except (urllib.error.URLError, OSError) as e:   # DNS·거부·타임아웃 — traceback 이 아니라 (0, 이유) 로 돌려 오류로 센다 (리뷰 I4)
        return 0, f"연결 실패: {getattr(e, 'reason', e)}"


def _fake_status_transport(status):
    """LT_SUPA_FAKE_STATUS=<n> — 시험 전용. 전송 없이 그 상태를 돌려준다(CLI 의 오류 경로를 네트워크 없이 밟기 위해)."""
    def t(method, url, body, headers):
        return int(status), '{"message":"fake"}'
    return t


class Supa:
    def __init__(self, url, key, transport=None):
        self.url, self.key = url, key
        fake = os.environ.get("LT_SUPA_FAKE_STATUS")
        self.transport = transport or (_fake_status_transport(fake) if fake else _urllib_transport)

    def _headers(self, prefer=None):
        h = {"apikey": self.key, "Authorization": f"Bearer {self.key}", "Content-Type": "application/json"}
        if prefer:
            h["Prefer"] = prefer
        return h

    def _call(self, method, path, body=None, prefer=None):
        return self.transport(method, f"{self.url}/rest/v1/{path}", body, self._headers(prefer))

    def upsert(self, table, rows, on_conflict=None, chunk=CHUNK):
        """행 배열을 200개씩 upsert. 반환 {sent, skipped, requests, missing_table, errors[]}. NaN 행은 건너뛴다."""
        pk = on_conflict or PK.get(table, "slug")
        good, skipped = [], 0
        for r in rows:
            try:
                good.append(json.dumps(r, ensure_ascii=False, allow_nan=False))
            except ValueError:
                skipped += 1
        out = {"sent": 0, "skipped": skipped, "requests": 0, "missing_table": False, "errors": []}
        for i in range(0, len(good), chunk):
            body = "[" + ",".join(good[i:i + chunk]) + "]"
            status, text = self._call("POST", f"{table}?on_conflict={pk}", body, prefer="resolution=merge-duplicates,return=minimal")
            out["requests"] += 1
            if missing_table(status, text):
                out["missing_table"] = True
                break
            if status >= 300:
                out["errors"].append(f"{status} {text[:160]}")
                continue
            out["sent"] += len(good[i:i + chunk])
        return out


# ── 행 만들기 (순수) ─────────────────────────────────────────────────────────
def rows_from_episodes(doc, now=None):
    now = now or _now()
    eps = [{"slug": e["slug"], "state": e.get("state"), "status": e.get("status"), "doc": e, "updated_at": now}
           for e in (doc.get("episodes") or []) if e.get("slug")]
    js = [{"slug": j["slug"], "verdict": j.get("verdict"), "gate": j.get("gate"), "doc": j, "updated_at": now}
          for j in (doc.get("judgments") or []) if j.get("slug")]
    acc = [{"id": "snapshots", "doc": doc["account"], "updated_at": now}] if doc.get("account") else []
    return {"mkt_episodes": eps, "mkt_judgments": js, "mkt_account": acc}


def rows_from_proposal(doc, now=None):
    """proposal-pack.py 의 제안 문서 하나 → mkt_proposals 행 (제안자 이중 쓰기 · ADR-0746 D3 · 페이지가 /admin 으로 갈 때까지 아티팩트와 둘 다)."""
    now = now or _now()
    return [{"slug": doc["slug"], "status": doc.get("status") or "pending", "doc": doc, "updated_at": now}] if doc.get("slug") else []


def rows_from_strip(strip, now=None):
    now = now or _now()
    return [{"id": "today", "alerts": strip.get("alerts") or [], "generated_at": strip.get("generated_at"), "by": strip.get("by"), "updated_at": now}]


def rows_from_events(day, items, now=None):
    now = now or _now()
    return [{"day": day, "items": items or [], "updated_at": now}]


def rows_from_hooks(rows, now=None):
    """hooks-pack.py 의 행을 그대로 — updated_at 만 지금으로(id 가 있는 행만 · ADR-0755 D1)."""
    now = now or _now()
    return [dict(r, updated_at=now) for r in (rows or []) if isinstance(r, dict) and r.get("id")]


# ── CLI ──────────────────────────────────────────────────────────────────────
def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--from-episodes", metavar="JSON"); ap.add_argument("--strip", metavar="JSON")
    ap.add_argument("--events-day"); ap.add_argument("--events", metavar="JSON"); ap.add_argument("--proposal", metavar="JSON")
    ap.add_argument("--hooks", metavar="JSON", help="hooks-pack.py 의 행 배열 → mkt_hooks (id 병합)")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    url, key = load_env()
    if not url:
        print("ⓘ Supabase 키가 없어요(.env 의 WWAI_SUPABASE_URL · WWAI_SUPABASE_SERVICE_KEY) — 거울을 건너뛰어요")
        return 0
    batches = {}
    if a.from_episodes:
        doc = json.load(open(a.from_episodes, encoding="utf-8"))
        batches.update(rows_from_episodes(doc))
    if a.strip:
        batches["mkt_strip"] = rows_from_strip(json.load(open(a.strip, encoding="utf-8")))
    if a.events and a.events_day:
        batches["mkt_events"] = rows_from_events(a.events_day, json.load(open(a.events, encoding="utf-8")))
    if a.proposal:
        batches["mkt_proposals"] = rows_from_proposal(json.load(open(a.proposal, encoding="utf-8")))
    if a.hooks:
        batches["mkt_hooks"] = rows_from_hooks(json.load(open(a.hooks, encoding="utf-8")))
    if not batches:
        ap.print_help(); return 2
    if a.dry_run:
        print("(dry) " + " · ".join(f"{t} {len(r)}" for t, r in batches.items()))
        return 0
    c = Supa(url, key)
    summary, missing, n_err = [], False, 0
    for table, rows in batches.items():
        if not rows:
            continue
        r = c.upsert(table, rows)
        if r["missing_table"]:
            missing = True; break
        n_err += len(r["errors"])
        summary.append(f"{table} {r['sent']}" + (f"(NaN {r['skipped']} 건너뜀)" if r["skipped"] else "") + (f" 🔺오류 {len(r['errors'])}" if r["errors"] else ""))
        for e in r["errors"][:3]:
            print(f"  🔺 {table}: {e}")
    if missing:
        print("ⓘ Supabase 에 mkt_* 표가 아직 없어요 — wonder-words-ai 가 ops/supabase/marketing-ops.sql 을 마이그레이션으로 적용해야 해요. 거울을 건너뛰어요")
        return 0
    # 🔴 리뷰 I1 (2026-10-28): 401/5xx/연결 실패에 ✓ 를 찍고 0 으로 끝나면 아침 로그는 성공처럼 보이고 표는 영영 안 찬다 — «안 터지고 조용히 틀리는» 자리.
    #    오류가 하나라도 있으면 🔺 로 말하고 1 로 끝낸다(room.py step 이 🔺 로 보여 준다 · 러너는 띠에 warn).
    if n_err:
        print("🔺 Supabase 거울 일부 실패 — " + " · ".join(summary) + " · 키(401)·주소·연결을 봐 주세요")
        return 1
    print("✓ Supabase 거울 — " + " · ".join(summary))
    return 0


if __name__ == "__main__":
    sys.exit(main())
