#!/usr/bin/env python3
"""게시 실측 정렬 — 주제 선정(make-reel Phase 1-0)이 처음 읽는 표 (ADR-0114 D1).

`data/insights/*.json` 을 조회수(없으면 도달) 내림차순으로 찍는다. **정렬만 한다** —
가중치·점수화는 표본 20편까지 만들지 않는다(ADR-0114 «하지 않는 것»). 축 판정
(속마음 번역인가)은 사람이 한다: 제목·컨셉이 «아이 행동·말 → 진짜 이유»인가.
배수·1급 지표 읽는 법은 `data/insights/README.md` 가 권위다.

🔴 **기본은 «지금 공개된 편»만 센다** (2026-09-14 · Content OS). 이 계정은 한 편을 여러 번
   올리고 지웠다 — 실측 37편 중 공개는 17편이다. 지워진 판의 숫자는 «그 편의 성적»이
   아니라 «지워지기 전까지의 성적»이고, 대개 하루 이틀짜리 미성숙 표본이라 섞으면
   **모든 축이 아래로 끌려간다.** 전부 보려면 `--all`, 지워진 것만 보려면 `--gone`.
"""
import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def num(x):
    return x if isinstance(x, (int, float)) else None


def latest(d):
    """이 편에서 **가장 나중에 잰** 한 벌을 돌려준다 — 캡처(hand) 아니면 기계(buffer).

    🔴 칸을 섞지 않는다 (2026-09-19). 예전엔 최상위(기계)만 보고 팔로우만 캡처에서
       가져왔는데, 그러면 분자는 20:50 값이고 분모는 06:30 값이라 팔/도달이 **6~26배**
       부풀었다. 한 벌은 한 시각에서 통째로 온다.
    """
    hand = d.get("hand") or {}
    # 🔴 **«우리가 적은 시각»과 «인스타가 센 시각»은 다른 칸이다** (2026-09-19 실측).
    #    `measured_at` 은 수집기를 돌린 시각이라 늘 최신이다 — 그 안의 숫자가 Buffer 의
    #    몇 시간 전 갱신본이어도 그렇다. 그래서 그걸로 견주면 캡처가 언제나 진다.
    #    기계 쪽의 진짜 시각은 마지막 판의 `metrics_at` 이다.
    dm = next((a.get("metrics_at") for a in reversed(d.get("attempts") or [])
               if a.get("metrics_at")), None) or d.get("measured_at")
    hm = hand.get("measured_at")
    use_hand = bool(hand) and (not dm or (hm and hm > dm))
    base = {k: d.get(k) for k in ("views", "reach", "likes", "comments", "sends", "saves",
                                  "avg_watch_sec", "follows", "profile_visits")}
    if use_hand:
        for k, v in hand.items():
            if k in base and v is not None:
                base[k] = v
    # 🔴 **표시값과 비율은 다른 문제다** (2026-09-19).
    #    표시는 «가장 나중에 잰 한 벌»이 맞다. 그러나 `follows` 는 Buffer 가 절대 안 주므로
    #    **언제나 손 실측**이고, 그 짝인 도달도 **같은 캡처**여야 나눌 수 있다.
    #    실측 사고: 친구가안놀아준대가 09-06 구두 어림값(30) ÷ 09-19 Buffer 도달(N)
    #    = 0.58% 로 표에 서 있었다 — §기계 2 를 고치고도 이 갈래가 남아 있었다.
    #    반대로 깜깜한방은 hand 안에 도달·팔로우가 **같은 캡처**로 있으니 셀 수 있다.
    base["_ratio"] = ((num(hand.get("follows")), num(hand.get("reach")))
                      if (num(hand.get("follows")) is not None and num(hand.get("reach")))
                      else (num(d.get("follows")), num(d.get("reach")))
                      if not hand.get("follows") and num(d.get("follows")) is not None and use_hand
                      else (None, None))
    # 🔴 **방문도 같은 자를 쓴다** (2026-10-12). 위 `_ratio` 가 막은 그 사고가 방문 쪽에도
    #    그대로 있다 — `profile_visits` 는 `follows` 와 마찬가지로 **Buffer 가 안 주는 손 실측**
    #    이라 분자는 캡처 시각이고, 도달을 Buffer 값에서 가져오면 **다른 시각을 나눈다.**
    #    2026-09-19 에 팔/도달이 6~26배 부푼 자리와 같은 부류다. 짝이 안 맞으면 «모름»이다.
    base["_vratio"] = ((num(hand.get("profile_visits")), num(hand.get("reach")))
                       if (num(hand.get("profile_visits")) is not None and num(hand.get("reach")))
                       else (num(d.get("profile_visits")), num(d.get("reach")))
                       if not hand.get("profile_visits") and num(d.get("profile_visits")) is not None and use_hand
                       else (num(d.get("profile_visits")), num(d.get("reach")))
                       if not hand and num(d.get("profile_visits")) is not None
                       else (None, None))
    base["_src"] = "캡처" if use_hand else "buffer"
    base["duration_sec"] = d.get("duration_sec")
    return base


def load():
    rows = []
    for p in sorted((ROOT / "data" / "insights").glob("*.json")):
        if p.name.startswith("_"):      # `_account.json` 은 편이 아니다 (계정 단위 실측)
            continue
        try:
            rows.append(json.loads(p.read_text(encoding="utf-8")))
        except (json.JSONDecodeError, OSError) as e:
            print(f"⚠️ {p.name}: 못 읽음 ({e})")
    return rows


BY_KEYS = ("test_variable", "ending", "place", "stance", "format")


def by_group(rows, key, n_total):
    """변수별 중앙값 (2026-10-16 · Content OS G5 「어느 변수가 움직였나」).

    🔴 표본 5편 미만은 «모름» — 없는 기준선으로 만든 중앙값은 원시 숫자보다 나쁘다(insights README).
    🔴 칸이 빈 편은 «(없음)» 한 묶음으로 세운다 — 라벨 없는 편이 몇인지 보여야 수집기가 안 나른 것을 안다.
    🔴 점수·가중치는 만들지 않는다(ADR-0114) — 정렬과 중앙값까지다. 변수는 대본 meta 에서 왔고
       `collect-ig-metrics.py` 가 원장으로 나른다(2026-10-16 전엔 0/63 이었다).
    """
    import statistics as st
    groups = {}
    for d in rows:
        groups.setdefault(d.get(key) or "(없음)", []).append(latest(d))

    def med(vals):
        vals = [v for v in vals if v is not None]
        return st.median(vals) if len(vals) >= 5 else None

    print(f"변수별 중앙값 — {key} · 공개 편 {n_total} · 표본 5편 미만은 «모름» (insights README)")
    print(f"  {'값':<16}{'n':>3}  {'도달 중앙':>9}  {'공유율 중앙':>9}  {'팔/도달 중앙(n)':>14}")
    for val, ms in sorted(groups.items(), key=lambda kv: (-len(kv[1]), str(kv[0]))):
        reach = med([num(m.get("reach")) for m in ms])
        sr = med([num(m["sends"]) / num(m["reach"]) * 100 for m in ms
                  if num(m.get("sends")) is not None and num(m.get("reach"))])
        pairs = [f / r * 100 for f, r in (m.get("_ratio", (None, None)) for m in ms) if r and f is not None]
        fr = med(pairs)
        print(f"  {str(val)[:16]:<16}{len(ms):>3}  {(f'{int(reach):,}' if reach is not None else '모름'):>9}  "
              f"{(f'{sr:.2f}%' if sr is not None else '모름'):>9}  {((f'{fr:.2f}%' if fr is not None else '모름') + f'({len(pairs)})'):>14}")
    print(f"\n  변수는 대본 meta.{key} 에서 왔다 — 수집기(collect-ig-metrics.py)가 원장으로 나른다. 점수·가중치는 안 만든다(ADR-0114).")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--all", action="store_true", help="지워진 판까지 전부 (생존 편향을 보고 싶을 때)")
    ap.add_argument("--gone", action="store_true", help="지워진 편만")
    ap.add_argument("--by", choices=BY_KEYS, help="편별 표 대신 이 칸의 값별 중앙값 표 (표본 5 미만은 모름)")
    a = ap.parse_args()

    rows = load()
    # 🔴 `live?` 는 «아직 공개 조회로 확인 못 한 것»이지 «지워진 것»이 아니다.
    #    2026-09-19 에 계정 최고 편(조회 N)이 이 한 글자 때문에 표에서 통째로 빠졌다.
    live = [d for d in rows if str(d.get("status") or "").startswith("live")]
    gone = [d for d in rows if not str(d.get("status") or "").startswith("live")]
    shown = rows if a.all else (gone if a.gone else live)
    # 상태 칸이 아예 없는 옛 원장(수집기 이전)이면 전부 보여준다 — 조용히 0줄을 찍지 않는다
    if not shown and not a.gone:
        shown, note = rows, "🔺 `status` 칸이 없는 옛 원장입니다 — 전부 찍습니다 (collect-ig-metrics.py 를 한 번 돌리세요)"
    else:
        note = None

    if a.by:
        by_group(shown, a.by, len(shown))
        return

    shown.sort(key=lambda d: num(latest(d).get("views")) or num(latest(d).get("reach")) or -1, reverse=True)

    scope = "전부" if a.all else ("지워진 편" if a.gone else "공개 중인 편")
    print(f"게시 실측 — {scope} {len(shown)}편 · 조회수(없으면 도달) 내림차순 · 원장: data/insights/")
    if not a.all and not a.gone:
        print(f"   (원장 {len(rows)}편 중 공개 {len(live)} · 지워짐 {len(gone)} — 지워진 판은 --gone · 전부는 --all)")
    if note:
        print(f"   {note}")
    # 🔴 **팔로우는 «수»가 아니라 «비율»로 견준다** (2026-09-16 사장님 지시 「프로필 방문수
    #    대비 그 포스트로 팔로우한 것도 같이 분석」). 편마다 도달이 3배씩 갈리므로 수를
    #    나란히 놓으면 큰 편이 늘 이긴다. 실측에서 팔로우 33개 중 30개가 한 편에서 나왔는데,
    #    그 편은 도달이 3배인 게 아니라 **비율이 10배**였다 — 수만 보면 그게 안 보인다.
    #    🔴 «팔/프로필»과 «팔/도달»을 **둘 다** 세운다. 릴스에서 프로필을 안 거치고 바로
    #    팔로우하는 길이 있어서(2026-09-15 사장님 지적) 앞엣것만으로는 전환율이 못 된다.
    # 🔴 **관문이 셋이고, 한 편이 셋을 다 딴 적이 없다** (2026-09-19 실측 · ADR-0439).
    #    ①도달 = 커버·첫 줄이 스크롤을 세웠나  ②체류 = 끝까지 갔나  ③팔로우 = 다음 편을
    #    기다릴 이유를 줬나. 실측 9편에서 셋의 1등이 **전부 다른 편**이었다 — 물먹고싶어
    #    (①N · ②25% · ③0.17%) · 잘그렸네(②76% · ③0.11%) · 몰라만해(③0.65% · ①N).
    #    그래서 한 축으로 줄 세우면 «무엇이 부족한 편인지»가 안 보인다. 셋을 같이 세운다.
    # 🔴 표지는 아래 칸 폭을 따라간다 — 칸을 끼우고 표지를 안 늘리면 ③ 이 엉뚱한 칸을 가리킨다.
    #    «방문»과 «방/도달»은 ③팔로우 관문이다(릴스 → 프로필 → 팔로우가 한 깔때기다).
    print(f"── ①도달 ──────────  ── ②체류 ──  ── ③팔로우 ──────────────")
    print(f"{'조회':>6} {'도달':>6} {'공유':>4} {'공유율':>6} {'저장':>4} "
          f"{'체류':>5} {'평균':>5} "
          f"{'방문':>5} {'방/도달':>7} "
          f"{'팔로우':>5} {'팔/도달':>7}  "
          f"{'편':<7}{'형식':<4}{'무대':<12}{'훅문형':<13}{'길이':>6}  슬러그")
    for d in shown:
        m = latest(d)     # 🔴 한 벌은 한 시각에서 통째로 온다 — 칸끼리 섞지 않는다
        cell = lambda k, w: f"{m.get(k):>{w}}" if num(m.get(k)) is not None else f"{'—':>{w}}"
        mark = "" if d.get("status") == "live" else (" ?" if d.get("status") == "live?" else " ⚰")
        _fo, _rc = num(m.get("follows")), num(m.get("reach"))
        _rf, _rr = m.get("_ratio", (None, None))      # 비율은 «같은 캡처의 짝»으로만 센다
        r2 = f"{_rf/_rr*100:6.2f}%" if (_rr and _rf is not None) else f"{'—':>7}"
        # 🔴 **프로필 방문은 릴스와 제품 사이의 유일한 다리다** (2026-10-12 · 설계서
        #    `docs/superpowers/specs/2026-10-12-reel-concept-values-through-story-design.md` §6).
        #    릴스 1순위 행동이 **제품 유입**으로 바뀌었는데 캡션에는 링크를 못 걸어서
        #    «릴스별 클릭»은 끝내 못 잰다 — 쇠사슬을 둘로 끊어 여기서 앞 토막(릴스 → 프로필)을
        #    재고, 뒤 토막(프로필 → 링크)은 바이오 꼬리표가 잰다.
        #    🔴 **칸은 처음부터 있었다** — `log-insight.py --visits` 가 쓴다. 안 보여서
        #    아무도 안 채웠을 뿐이다(2026-10-12 실측: 63편 중 0건). 안 보이는 칸은 안 채워진다.
        _pv = num(m.get("profile_visits"))
        _vf, _vr = m.get("_vratio", (None, None))     # 비율은 «같은 캡처의 짝»으로만 센다
        vr = f"{_vf/_vr*100:6.2f}%" if (_vr and _vf is not None) else f"{'—':>7}"
        _sd = num(m.get("sends"))
        sr = f"{_sd/_rc*100:5.2f}%" if (_rc and _sd is not None) else f"{'—':>6}"
        _aw, _du = num(m.get("avg_watch_sec")), num(m.get("duration_sec"))
        st = f"{_aw/_du*100:4.0f}%" if (_aw and _du) else f"{'—':>5}"
        aw = f"{_aw:4.1f}s" if _aw else f"{'—':>5}"
        print(f"{cell('views', 6)} {cell('reach', 6)} {cell('sends', 4)} {sr} {cell('saves', 4)} "
              f"{st:>5} {aw:>5} "
              f"{str(_pv) if _pv is not None else '—':>5} {vr} "
              f"{str(_fo) if _fo is not None else '—':>5} {r2}  "
              f"{ {'defend-child':'아이','correct-parent':'부모','inform':'정보'}.get(d.get('stance'),'—'):<5}"
              f"{str(d.get('format') or '—'):<4}"
              # 🔴 무대 칸 (2026-09-29 · ADR-0532 D5). 집 안/밖을 원장이 못 세면
              #    8편 2×2 를 돌려도 사람이 손으로 세고, 그러다 틀린다.
              f"{str(d.get('place') or '—')[:11]:<12}"
              f"{str(d.get('hook_formula') or '—'):<13}{cell('duration_sec', 6)}  {d.get('slug', '?')}{mark}")

    print("\n🔴 축 판정은 사람이 한다 — 상위 편의 공통 프레임(속마음 번역)은 ADR-0114 Context.")
    print("   표본 5편 미만 지표는 배수를 만들지 않는다 (insights README).")
    print("   🔴 팔로우·프로필 방문은 Buffer 가 안 준다 — 손 실측(앱 캡처)만 있다. 빈칸은 «0» 이 아니라 «모름»이다.")
    print("      적는 길: scripts/log-insight.py <슬러그> --visits N --follows N  (릴스 인사이트 → 참여 탭)")


if __name__ == "__main__":
    main()
