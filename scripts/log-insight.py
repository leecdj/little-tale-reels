#!/usr/bin/env python3
"""인스타 앱 캡처에서 읽은 값을 성과 원장에 적는다 — 기계가 못 가져오는 칸 전용.

왜 (2026-09-14): Buffer API 가 주는 칸(조회·도달·좋아요·댓글·저장·공유)은
`collect-ig-metrics.py` 가 자동으로 채운다. 그런데 **팔로우 퍼널의 계기판 넷**은 API 에 없다:

  · 건너뛰기 비율 — 편별. 인스타 정의: **「첫 3초 동안 릴스를 건너뛴 사람들의 조회수 비율」**
    (릴스 인사이트 → 개요 → «조회수에 영향을 미치는 요인». 인스타가 «추산치»라고 명시한다)
  · 프로필 방문 — 계정 단위 (인사이트 → 개요 → «프로필 활동»)
  · 조회한 사람 · 반응 — 계정 단위 (같은 화면)
  · 순 팔로워 — 인스타가 «--» 로 안 줄 때가 있다. 그러면 비워 둔다

🔴 **여기 적는 값은 전부 사람이 화면에서 읽은 것이다.** 그래서 `source` 와 `measured_at` 을
   같이 적는다. 기계가 채운 칸(`measure_source: buffer-api`)은 **건드리지 않는다.**

사용법:
  # 편 하나 — 건너뛰기 비율 (릴스 인사이트 → 개요)
  python3 scripts/log-insight.py 2026-09-02-자라고하면 --skip 64.1

  # 계정 30일 (인사이트 → 개요 → 프로필 활동)
  python3 scripts/log-insight.py --account --period 30d \\
      --views N --viewers N --reactions N --profile-visits N --followers N

  python3 scripts/log-insight.py --show          # 지금 원장에 있는 사람 입력 값
"""
import argparse, datetime as dt, glob, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEDGER = os.path.join(ROOT, "data", "insights")
ACCOUNT = os.path.join(LEDGER, "_account.json")
KST = dt.timezone(dt.timedelta(hours=9))


def die(m):
    print(f"❌ {m}", file=sys.stderr); sys.exit(1)


def now():
    return dt.datetime.now(KST).isoformat(timespec="minutes")


def find_episode(slug):
    p = os.path.join(LEDGER, f"{slug}.json")
    if os.path.isfile(p):
        return p
    hits = [q for q in glob.glob(os.path.join(LEDGER, "*.json"))
            if slug in os.path.basename(q) and not os.path.basename(q).startswith("_")]
    if len(hits) == 1:
        return hits[0]
    if not hits:
        die(f"원장에 없는 편: {slug}")
    die(f"여러 편이 걸립니다: {', '.join(os.path.basename(h) for h in hits)}")


def write_episode(slug, skip, note):
    p = find_episode(slug)
    rec = json.load(open(p, encoding="utf-8"))
    if not (0 <= skip <= 100):
        die(f"건너뛰기 비율은 0~100 사이의 % 입니다 (받은 값: {skip})")
    rec["skip_rate"] = skip
    rec["skip_measured_at"] = now()
    rec["skip_source"] = note or "인스타 릴스 인사이트 개요 — 건너뛰기 비율 (앱 캡처)"
    json.dump(rec, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"✅ {os.path.basename(p)} · 건너뛰기 {skip}%")
    d, aw = rec.get("duration_sec"), rec.get("avg_watch_sec")
    if d and aw:
        s = skip / 100
        if s < 1:
            surv = (aw - s * 1.5) / (1 - s)
            print(f"   → 3초 통과자 추정 시청 {surv:.1f}초 / {d}초 = {surv/d*100:.0f}%"
                  f"  (스킵자 평균 1.5초 가정 — 추정치다)")


def write_account(a):
    rec = json.load(open(ACCOUNT, encoding="utf-8")) if os.path.isfile(ACCOUNT) else {"snapshots": []}
    snap = {k: v for k, v in (
        ("period", a.period), ("views", a.views), ("viewers", a.viewers),
        ("reactions", a.reactions), ("profile_visits", a.profile_visits),
        ("followers", a.followers), ("net_followers", a.net_followers),
        ("nonfollower_pct", a.nonfollower_pct),
    ) if v is not None}
    if len(snap) <= 1:
        die("적을 값이 없습니다 — --views/--viewers/--reactions/--profile-visits/--followers 중 하나는 주세요")
    snap["measured_at"] = now()
    snap["source"] = "인스타 인사이트 개요 (앱 캡처)"
    rec.setdefault("snapshots", []).append(snap)
    rec["_"] = ("계정 단위 실측 — 사람이 앱 캡처에서 읽어 적는다. 기계가 못 가져오는 칸이다. "
                "프로필 방문·조회한 사람·반응·순 팔로워. 스냅샷을 덮지 않고 쌓는다.")
    os.makedirs(LEDGER, exist_ok=True)
    json.dump(rec, open(ACCOUNT, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"✅ _account.json · 스냅샷 {len(rec['snapshots'])}개")
    pv, vw = snap.get("profile_visits"), snap.get("viewers")
    if pv and vw:
        print(f"   → 프로필 방문 / 조회한 사람 = {pv/vw*100:.2f}%")
    f = snap.get("followers")
    if pv and f:
        print(f"   → 팔로워 / 프로필 방문 = {f/pv*100:.0f}%  🔴 팔로워가 누적이면 기간이 안 맞는다")


def show():
    if os.path.isfile(ACCOUNT):
        rec = json.load(open(ACCOUNT, encoding="utf-8"))
        print(f"계정 스냅샷 {len(rec.get('snapshots') or [])}개")
        for s in rec.get("snapshots") or []:
            print("  " + " · ".join(f"{k}={v}" for k, v in s.items() if k not in ("source",)))
    else:
        print("계정 스냅샷 없음 — --account 로 적으세요")
    rows = []
    for p in sorted(glob.glob(os.path.join(LEDGER, "*.json"))):
        if os.path.basename(p).startswith("_"):
            continue
        r = json.load(open(p, encoding="utf-8"))
        if r.get("skip_rate") is not None:
            rows.append(r)
    print(f"\n건너뛰기 비율이 적힌 편 {len(rows)}개")
    for r in sorted(rows, key=lambda r: -(r.get("skip_rate") or 0)):
        print(f"  {r['skip_rate']:>5.1f}%  {r['slug']}  ({(r.get('skip_measured_at') or '')[:10]})")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("slug", nargs="?")
    ap.add_argument("--skip", type=float, help="건너뛰기 비율 %% (첫 3초 이탈 · 릴스 인사이트)")
    ap.add_argument("--note", help="출처 메모")
    ap.add_argument("--account", action="store_true", help="계정 단위 스냅샷을 적는다")
    ap.add_argument("--period", default="30d")
    for f in ("views", "viewers", "reactions", "profile-visits", "followers", "net-followers"):
        ap.add_argument(f"--{f}", type=int)
    ap.add_argument("--nonfollower-pct", type=float)
    ap.add_argument("--show", action="store_true")
    a = ap.parse_args()

    if a.show:
        return show()
    if a.account:
        return write_account(a)
    if a.slug and a.skip is not None:
        return write_episode(a.slug, a.skip, a.note)
    ap.print_help()
    print("\n🔴 편별 건너뛰기 비율이 지금 가장 값진 한 칸입니다 — 인스타 정의로 «첫 3초 이탈»이고,"
          "\n   API 에는 없습니다. 릴스 인사이트 → 개요 → «조회수에 영향을 미치는 요인».", file=sys.stderr)
    sys.exit(2)


if __name__ == "__main__":
    main()
