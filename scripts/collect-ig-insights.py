#!/usr/bin/env python3
"""인스타 **공식 API**(Instagram API with Instagram Login)로 성과 원장을 채운다 — Buffer 가 못 주는 칸.

왜 (2026-10-16 · 설계서 §2-6 · §3-5): Buffer 를 거쳐 받는 지표엔 계정 일별 순증 팔로워·프로필 방문이 없고,
릴스 평균 시청(체류 관문 ②)도 드문드문이다. 그래서 원장 46편 중 체류 빈칸 29 · 팔로우 빈칸 33 · 프로필 방문
빈칸 46 이 전부 **사람 캡처**로 남아 있었다. 공식 API 는 사장님 계정 하나를 Standard Access 로 읽는 것이라
앱 검수가 필요 없다(Meta 문서 · Overview «Standard Access»).

API 가 주는 것 (Meta · Instagram Platform insights · Media Insights 문서):
  계정 일별  follower_count(순증) · reach · profile_views(metric_type=total_value)        → _account.json["ig_api_daily"]
  릴스 편별  reach · views · saved · shares · likes · comments · total_interactions · ig_reels_avg_watch_time(ms)
             → <슬러그>.json["ig_api"] + 최상위 avg_watch_sec 의 빈 칸
  🔺 문서가 «FEED·STORY 전용»이라 적은 follows · profile_visits, «개발 중» reels_skip_rate 는 **하나씩 따로 쳐 보고**
     오는지 안 오는지를 _account.json["api_capabilities"] 에 적는다(--probe). 이 답이 캡처 손이 사라지는지를 가른다.
  지연 ≤48h · 편 지표 2년 · 계정 일별 90일 보관 → 매일 적재해 우리 원장이 90일 밖까지 든다.

🔴 **빈칸은 null 이다.** API 가 빈 data 를 주면 그 칸은 None 으로 둔다(절대룰 7).
🔴 **손 실측(hand · follows · profile_visits)은 덮지 않는다.** 최상위가 None 일 때만 채우고 출처(`*_source: "ig-api"`)를 적는다.
🔴 **토큰·키는 화면에 찍지 않는다.** 오류는 Meta 의 error.message 160자까지만.
🔴 토큰이 없으면 **조용히 종료 0** — 아침 작업(room.py morning)이 매일 부르므로 터지면 안 된다.
🔴 장기 토큰(60일)은 만료 7일 안이면 `refresh_access_token` 으로 갈아 `.env` 의 IG_ACCESS_TOKEN · IG_TOKEN_EXPIRES 두 줄만 바꿔 쓴다.

사용법:
  python3 scripts/collect-ig-insights.py                 # 계정 일별(7일) + 최근 릴스 50편 적재
  python3 scripts/collect-ig-insights.py --days 30       # 첫 적재 — 일별 30일
  python3 scripts/collect-ig-insights.py --probe         # 최근 릴스 1편에 follows·profile_visits·reels_skip_rate 를 하나씩 — 오는가?
  python3 scripts/collect-ig-insights.py --dry-run       # 안 쓰고 화면에만
.env: IG_ACCESS_TOKEN · (선택) IG_USER_ID · (기계가 씀) IG_TOKEN_EXPIRES.  시험은 LT_ENV_FILE 로 .env 경로를 바꾼다.
"""
import argparse, datetime as dt, glob, json, os, re, sys, urllib.error, urllib.parse, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEDGER = os.path.join(ROOT, "data", "insights")
ACCOUNT = os.path.join(LEDGER, "_account.json")
HOST = "https://graph.instagram.com/v21.0"
KST = dt.timezone(dt.timedelta(hours=9))
REFRESH_WITHIN_DAYS = 7
MEDIA_KEYS = ("views", "reach", "saves", "shares", "likes", "comments", "total_interactions", "avg_watch_sec")
# API 메트릭 이름 → 우리 칸 이름 (원장은 공유를 sends 로 쓰지만 ig_api 블록은 API 낱말을 따른다 · shares)
MEDIA_METRICS = {"views": "views", "reach": "reach", "saved": "saves", "shares": "shares", "likes": "likes",
                 "comments": "comments", "total_interactions": "total_interactions", "ig_reels_avg_watch_time": "avg_watch_sec"}
PROBE_METRICS = {"follows": "follows", "profile_visits": "profile_visits", "reels_skip_rate": "skip_rate"}


# ── .env ─────────────────────────────────────────────────────────────────────
def env_path():
    return os.environ.get("LT_ENV_FILE") or os.path.join(ROOT, ".env")


def read_env(path):
    out = {}
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            s = line.strip()
            if s and not s.startswith("#") and "=" in s:
                k, v = s.split("=", 1); out[k.strip()] = v.strip().strip('"').strip("'")
    return out


def write_env_keys(path, updates):
    """있는 줄은 그 자리에서 바꾸고 없는 키는 끝에 더한다 — 다른 줄은 글자 그대로."""
    lines = open(path, encoding="utf-8").read().splitlines() if os.path.exists(path) else []
    seen = set()
    for i, line in enumerate(lines):
        for k, v in updates.items():
            if line.startswith(k + "="):
                lines[i] = f"{k}={v}"; seen.add(k)
    for k, v in updates.items():
        if k not in seen:
            lines.append(f"{k}={v}")
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")


# ── HTTP ─────────────────────────────────────────────────────────────────────
def get(path, token, **params):
    params["access_token"] = token
    url = f"{HOST}/{path.lstrip('/')}?{urllib.parse.urlencode(params)}"
    try:
        with urllib.request.urlopen(url, timeout=60) as r:
            return json.loads(r.read().decode()), None
    except urllib.error.HTTPError as e:
        try:
            msg = json.loads(e.read().decode()).get("error", {}).get("message", "?")
        except Exception:  # noqa: BLE001
            msg = "?"
        return None, f"HTTP {e.code} · {str(msg)[:160]}"
    except Exception as e:  # noqa: BLE001
        return None, str(e)[:160]


# ── 파싱 (순수) ──────────────────────────────────────────────────────────────
def _value(row):
    if row.get("values"):
        return row["values"][0].get("value")
    if isinstance(row.get("total_value"), dict):
        return row["total_value"].get("value")
    return None


def parse_media_insights(resp):
    """편별 insights 응답 → 우리 칸. 없는 메트릭·빈 data 는 None. avg_watch 는 ms → 초."""
    out = {k: None for k in MEDIA_KEYS}
    for row in (resp or {}).get("data") or []:
        key = MEDIA_METRICS.get(row.get("name"))
        if not key:
            continue
        v = _value(row)
        if v is None:
            continue
        out[key] = round(v / 1000.0, 2) if key == "avg_watch_sec" else v
    return out


def parse_daily(resp, day=None):
    """계정 insights 응답 → [{"date", <metric>}]. values[] 는 end_time 의 KST 날짜, total_value 는 day."""
    rows = {}
    for row in (resp or {}).get("data") or []:
        name = row.get("name")
        if row.get("values"):
            for v in row["values"]:
                t = v.get("end_time")
                try:
                    d = dt.datetime.fromisoformat(t.replace("Z", "+00:00")).astimezone(KST).strftime("%Y-%m-%d") if t else day
                except ValueError:
                    d = day
                if d and v.get("value") is not None:
                    rows.setdefault(d, {"date": d})[name] = v["value"]
        elif isinstance(row.get("total_value"), dict) and day and row["total_value"].get("value") is not None:
            rows.setdefault(day, {"date": day})[name] = row["total_value"]["value"]
    return [rows[k] for k in sorted(rows)]


def upsert_daily(account, rows):
    daily = account.setdefault("ig_api_daily", {})
    for r in rows:
        d = dict(r); day = d.pop("date")
        daily.setdefault(day, {}).update(d)
    return account


def apply_to_episode(rec, m, extra, at):
    """원장 한 편에 API 값을 얹는다 — ig_api 블록은 전부, 최상위는 **빈 칸만**, 출처를 적는다."""
    rec = dict(rec)
    rec["ig_api"] = {**{k: m.get(k) for k in MEDIA_KEYS}, **{k: extra.get(k) for k in ("follows", "profile_visits", "skip_rate")},
                     "measured_at": at}
    if rec.get("avg_watch_sec") is None and m.get("avg_watch_sec") is not None:
        rec["avg_watch_sec"] = m["avg_watch_sec"]
    for k in ("follows", "profile_visits"):
        if rec.get(k) is None and extra.get(k) is not None:
            rec[k] = extra[k]; rec[k + "_source"] = "ig-api"
    if extra.get("skip_rate") is not None:
        rec["skip_rate"] = extra["skip_rate"]
    return rec


def media_slug(media, ledger):
    """permalink 의 shortcode 를 원장(최상위 shortcode · attempts[].shortcode)에서 찾는다. 없으면 None — 추측하지 않는다."""
    m = re.search(r"/(?:reel|p)/([A-Za-z0-9_-]+)/?", media.get("permalink") or "")
    if not m:
        return None
    sc = m.group(1)
    for slug, rec in ledger.items():
        if rec.get("shortcode") == sc or any(a.get("shortcode") == sc for a in (rec.get("attempts") or [])):
            return slug
    return None


def maybe_refresh_token(path, now, fetch=None):
    """만료 7일 안(또는 만료일 모름)이면 갈아 .env 두 줄을 바꾼다. 갈았으면 True."""
    env = read_env(path)
    tok = env.get("IG_ACCESS_TOKEN")
    if not tok:
        return False
    exp = env.get("IG_TOKEN_EXPIRES")
    if exp:
        try:
            if dt.date.fromisoformat(exp) - now.astimezone(KST).date() > dt.timedelta(days=REFRESH_WITHIN_DAYS):
                return False
        except ValueError:
            pass
    if fetch is None:
        def fetch(url):
            with urllib.request.urlopen(url, timeout=60) as r:
                return json.loads(r.read().decode())
    url = f"{HOST.rsplit('/', 1)[0]}/refresh_access_token?grant_type=ig_refresh_token&access_token={urllib.parse.quote(tok)}"
    try:
        res = fetch(url)
    except Exception as e:  # noqa: BLE001
        print(f"🔺 토큰 갱신 실패 — {str(e)[:120]} (지금 토큰으로 계속)"); return False
    new = res.get("access_token"); ttl = int(res.get("expires_in") or 60 * 86400)
    if not new:
        print("🔺 토큰 갱신 응답에 access_token 이 없다 (지금 토큰으로 계속)"); return False
    write_env_keys(path, {"IG_ACCESS_TOKEN": new,
                          "IG_TOKEN_EXPIRES": (now.astimezone(KST) + dt.timedelta(seconds=ttl)).strftime("%Y-%m-%d")})
    print("✅ 인스타 토큰을 갈았다 (값은 안 찍는다)")
    return True


# ── 원장 I/O ─────────────────────────────────────────────────────────────────
def load_ledger():
    out = {}
    for f in glob.glob(os.path.join(LEDGER, "*.json")):
        if os.path.basename(f).startswith("_"):
            continue
        try:
            out[os.path.basename(f)[:-5]] = json.load(open(f, encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            continue
    return out


def load_account():
    try:
        return json.load(open(ACCOUNT, encoding="utf-8"))
    except (json.JSONDecodeError, OSError):
        return {}


def save_json(path, obj):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=2); f.write("\n")


# ── 수집 ─────────────────────────────────────────────────────────────────────
def collect_account(token, uid, days, account, now):
    until = now.astimezone(dt.timezone.utc); since = until - dt.timedelta(days=days)
    resp, err = get(f"{uid}/insights", token, metric="follower_count,reach", period="day",
                    since=int(since.timestamp()), until=int(until.timestamp()))
    if err:
        print(f"  🔺 계정 일별(follower_count·reach) 실패 — {err}")
    else:
        upsert_daily(account, parse_daily(resp))
    # profile_views 는 total_value 로만 온다(v18+) — 하루씩 묻는다
    for i in range(days):
        d1 = (until - dt.timedelta(days=i + 1)); d2 = d1 + dt.timedelta(days=1)
        day = d2.astimezone(KST).strftime("%Y-%m-%d")
        resp, err = get(f"{uid}/insights", token, metric="profile_views", period="day", metric_type="total_value",
                        since=int(d1.timestamp()), until=int(d2.timestamp()))
        if err:
            print(f"  🔺 profile_views {day} 실패 — {err}"); break
        upsert_daily(account, parse_daily(resp, day=day))
    me, err = get("me", token, fields="followers_count,username")
    if not err and me:
        account["followers_now"] = {"value": me.get("followers_count"), "username": me.get("username"),
                                    "at": now.isoformat(timespec="minutes"), "source": "ig-api"}
    return account


def probe(token, media, account, now):
    """문서가 «릴스엔 없다»고 한 칸을 하나씩 쳐 본다. 결과를 api_capabilities 에 적는다."""
    caps = {"checked_at": now.isoformat(timespec="minutes"), "media": media.get("permalink")}
    print(f"③ 릴스 한 편 — {media.get('permalink')} · {str(media.get('timestamp'))[:10]}")
    for metric, key in PROBE_METRICS.items():
        resp, err = get(f"{media['id']}/insights", token, metric=metric)
        if err:
            caps["reel_" + key] = False; print(f"   ❌ {metric} → {err}"); continue
        rows = (resp or {}).get("data") or []
        v = _value(rows[0]) if rows else None
        caps["reel_" + key] = v is not None
        print(f"   {'✅' if v is not None else '🔺'} {metric} = {v if v is not None else '빈 응답 (제공 안 함)'}")
    account["api_capabilities"] = caps
    return caps


def collect_media(token, ledger, account, now, dry, limit=50):
    resp, err = get("me/media", token, fields="id,media_product_type,media_type,timestamp,permalink", limit=limit)
    if err:
        print(f"  🔺 미디어 목록 실패 — {err}"); return 0, 0
    reels = [m for m in resp.get("data", []) if m.get("media_product_type") == "REELS"]
    caps = account.get("api_capabilities") or {}
    probe_keys = [(mt, k) for mt, k in PROBE_METRICS.items() if caps.get("reel_" + k, True)]
    written = unknown = 0
    at = now.isoformat(timespec="minutes")
    for media in reels:
        slug = media_slug(media, ledger)
        if not slug:
            unknown += 1; continue
        r, err = get(f"{media['id']}/insights", token, metric=",".join(MEDIA_METRICS))
        if err:
            print(f"  🔺 {slug}: {err}"); continue
        m = parse_media_insights(r)
        extra = {}
        for mt, k in probe_keys:
            r2, e2 = get(f"{media['id']}/insights", token, metric=mt)
            rows = (r2 or {}).get("data") or []
            extra[k] = _value(rows[0]) if (not e2 and rows) else None
        rec = apply_to_episode(ledger[slug], m, extra, at)
        ledger[slug] = rec
        if not dry:
            save_json(os.path.join(LEDGER, f"{slug}.json"), rec)
        written += 1
        print(f"  {'·' if dry else '✓'} {slug:<30} 조회 {m['views']} · 도달 {m['reach']} · 평균시청 {m['avg_watch_sec']}s"
              + (f" · 팔로우 {extra.get('follows')}" if extra.get('follows') is not None else "")
              + (f" · 방문 {extra.get('profile_visits')}" if extra.get('profile_visits') is not None else ""))
    return written, unknown


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--days", type=int, default=7); ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--probe", action="store_true"); ap.add_argument("--limit", type=int, default=50)
    a = ap.parse_args()
    now = dt.datetime.now(KST)
    path = env_path(); env = read_env(path)
    token = env.get("IG_ACCESS_TOKEN")
    if not token:
        print("ⓘ 인스타 API 토큰 없음 — .env 에 IG_ACCESS_TOKEN 이 없어요. 받는 길은 docs/USER-TASKS.md P5. (오늘은 건너뜀)")
        return 0
    if not a.dry_run:
        maybe_refresh_token(path, now); token = read_env(path).get("IG_ACCESS_TOKEN") or token
    uid = env.get("IG_USER_ID")
    if not uid:
        me, err = get("me", token, fields="user_id,username")
        if err:
            print(f"❌ /me 실패 — {err}"); return 2
        uid = me.get("user_id") or me.get("id")
        if not a.dry_run and uid:
            write_env_keys(path, {"IG_USER_ID": str(uid)})
    account = load_account(); ledger = load_ledger()
    print(f"인스타 API 수집 — {now:%m-%d %H:%M} KST · 일별 {a.days}일 · {'dry-run' if a.dry_run else '적재'}")
    if a.probe:
        resp, err = get("me/media", token, fields="id,media_product_type,timestamp,permalink", limit=15)
        reels = [m for m in (resp or {}).get("data", []) if m.get("media_product_type") == "REELS"] if not err else []
        if not reels:
            print(f"🔺 최근 릴스를 못 찾았다 — {err or '15개 안에 릴스 없음'}"); return 2
        probe(token, reels[0], account, now)
        if not a.dry_run:
            save_json(ACCOUNT, account)
        return 0
    account = collect_account(token, uid, a.days, account, now)
    n_days = len(account.get("ig_api_daily") or {})
    written, unknown = collect_media(token, ledger, account, now, a.dry_run, a.limit)
    if not a.dry_run:
        save_json(ACCOUNT, account)
    print(f"끝 — 일별 {n_days}일 · 편 {written} 적재 · 원장에 없는 릴스 {unknown}(shortcode 미등록 — collect-ig-metrics 가 먼저 매핑해야 한다)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
