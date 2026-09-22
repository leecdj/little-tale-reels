#!/usr/bin/env python3
"""운영실 ← wonder-words-ai admin 연결 확인.
.env 를 «스크립트가» 읽는다. 키는 화면에 안 찍는다."""
import json, os, sys, urllib.request, urllib.error

def load_env():
    for p in (os.path.expanduser("~/dev/little-tale-marketing/.env"), ".env"):
        if os.path.exists(p):
            out = {}
            for line in open(p, encoding="utf-8"):
                line = line.strip()
                if line and not line.startswith("#") and "=" in line:
                    k, v = line.split("=", 1)
                    out[k.strip()] = v.strip().strip('"').strip("'")
            return out, p
    return {}, None

env, path = load_env()
url = env.get("WWAI_SUPABASE_URL", "").strip().rstrip("/")
# 프로젝트 ref 만 적혀 있어도 받아준다 (xxxx → https://xxxx.supabase.co)
if url and not url.startswith(("http://", "https://")):
    url = f"https://{url}" if "." in url else f"https://{url}.supabase.co"
key = env.get("WWAI_SUPABASE_SERVICE_KEY", "")
print(f"·  .env  : {path or '못 찾음'}")
print(f"·  URL   : {'있음 ' + url.split('//')[-1][:24] + '…' if url else '❌ 없음'}")
print(f"·  KEY   : {'있음 (' + str(len(key)) + '자)' if key else '❌ 없음'}")
if not url or not key:
    print("\n🔴 두 줄이 다 있어야 합니다: WWAI_SUPABASE_URL · WWAI_SUPABASE_SERVICE_KEY")
    sys.exit(1)

RPCS = [
    ("admin_kpi_summary",     {"p_days":30,"p_from":None,"p_to":None,"p_market":None}, "매출·주문·동화수·오늘비용"),
    ("admin_source_stats",    {"p_days":30,"p_from":None,"p_to":None},                 "유입원별 전환 (인스타 다리)"),
    ("admin_unit_economics",  {"p_days":90},                                            "재구매율·LTV"),
    ("admin_daily_trend",     {"p_days":30,"p_from":None,"p_to":None,"p_market":None}, "일별 방문·결제·책"),
    ("admin_error_feed",      {"p_days":7,"p_from":None,"p_to":None},                  "오류 (터지면 알림용)"),
]
ok = 0
for fn, args, why in RPCS:
    req = urllib.request.Request(
        f"{url}/rest/v1/rpc/{fn}",
        data=json.dumps(args).encode(),
        headers={"apikey": key, "Authorization": f"Bearer {key}",
                 "Content-Type": "application/json"},
        method="POST")
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            body = json.loads(r.read().decode() or "null")
        n = len(body) if isinstance(body, list) else (len(body) if isinstance(body, dict) else 0)
        print(f"  ✅ {fn:24s} {why:26s} → {'행 '+str(n) if isinstance(body,list) else '필드 '+str(n)}")
        if fn == "admin_kpi_summary" and isinstance(body, dict):
            pay = body.get("payment") or {}; st = body.get("stories") or {}
            print(f"       매출 {pay.get('revenue',0):,}원 · 주문 {pay.get('orders',0)} · 확정 {pay.get('confirmed',0)}"
                  f" | 동화 생성 {st.get('created',0)} · 완료 {st.get('completed',0)} · 결제 {st.get('paid',0)}"
                  f" | 오늘비용 {body.get('cost_today_krw',0):,}원")
        if fn == "admin_unit_economics" and isinstance(body, dict):
            print(f"       구매자 {body.get('buyers',0)} · 재구매 {body.get('repeat_buyers',0)}"
                  f" · 재구매율 {body.get('repeat_rate')} · LTV {body.get('ltv_krw',0):,}원")
        if fn == "admin_source_stats" and isinstance(body, list) and body:
            for row in body[:5]:
                print(f"       {str(row.get('source'))[:18]:18s} 방문 {row.get('visits',0):>5} → 결제 {row.get('payments',0):>3} ({row.get('conversion')})")
        ok += 1
    except urllib.error.HTTPError as e:
        msg = e.read().decode()[:150]
        print(f"  ❌ {fn:24s} HTTP {e.code} — {msg}")
    except Exception as e:
        print(f"  ❌ {fn:24s} {type(e).__name__}: {str(e)[:90]}")
print(f"\n{'✅' if ok==len(RPCS) else '🔺'} {ok}/{len(RPCS)} 통과")
