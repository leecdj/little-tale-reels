#!/usr/bin/env python3
"""viz-duration.py — 쇼츠 길이 × 조회수 분포 SVG (P0 시각화).

해결하는 것 (SYSTEM-MAP ②-1): 릴스 34~42초 고정의 근거인 "31~45초 골짜기"가
실재하는지, 이상치 몇 개가 만든 착시인지 분포 그림으로 판정한다.
점 하나 = 영상 1편(조회수 로그 스케일), 주황 선 = 5초 구간별 중앙값.
평균은 이상치에 끌려가므로 판정은 중앙값 선으로 한다.

의존성: python3 표준 라이브러리만. 차트 라이브러리 없음(순수 SVG 생성).
PNG가 필요하면: bash viz-render.sh out/duration.svg  (headless Chrome 재사용)

사용:
  python3 viz-duration.py --db data/index.db --out out/duration.svg
  python3 viz-duration.py --db data/index.db --out out.svg --source all --band 31 45
"""
import argparse
import math
import sqlite3

# 색: dataviz 검증기 통과 세트 (light surface #fcfcfb 기준)
C = dict(surface="#fcfcfb", ink="#0b0b0b", ink2="#52514e", muted="#898781",
         grid="#e1e0d9", axis="#c3c2b7", dot="#2a78d6", median="#eb6834",
         band="#f0efec")
FONT = 'system-ui, -apple-system, sans-serif'

W, H = 1000, 640
ML, MR, MT, MB = 76, 40, 96, 78          # 여백


def fmt_views(v):
    if v >= 10**8: return f"{v/10**8:g}억"
    if v >= 10**4: return f"{v/10**4:g}만"
    if v >= 10**3: return f"{v/10**3:g}천"
    return str(int(v))


def esc(s):
    return (str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default="data/index.db")
    ap.add_argument("--out", default="out/duration.svg")
    ap.add_argument("--source", default="shorts", help="shorts|all")
    ap.add_argument("--band", nargs=2, type=int, default=[31, 45],
                    help="강조 구간(초) — 검증하려는 가설 구간")
    ap.add_argument("--max-seconds", type=int, default=65)
    args = ap.parse_args()

    con = sqlite3.connect(args.db)
    w = "" if args.source == "all" else "AND v.source='shorts'"
    rows = con.execute(f"""
        WITH latest AS (
          SELECT video_id, views,
                 ROW_NUMBER() OVER (PARTITION BY video_id ORDER BY snap_date DESC) rn
          FROM snapshots WHERE views IS NOT NULL)
        SELECT v.seconds, l.views FROM latest l JOIN videos v USING(video_id)
        WHERE l.rn=1 AND v.seconds IS NOT NULL AND v.seconds>0 AND l.views>0 {w}
    """).fetchall()
    snap = con.execute("SELECT MAX(snap_date) FROM snapshots").fetchone()[0]
    if len(rows) < 5:
        raise SystemExit(f"데이터 부족(n={len(rows)}) — 먼저 lt-index.py ingest 실행")

    xs = [s for s, _ in rows]
    ys = [v for _, v in rows]
    x_max = min(max(xs) + 3, args.max_seconds + 5)
    y_lo = 10 ** math.floor(math.log10(min(ys)))
    y_hi = 10 ** math.ceil(math.log10(max(ys)))

    pw, ph = W - ML - MR, H - MT - MB
    X = lambda s: ML + pw * min(s, x_max) / x_max
    Y = lambda v: MT + ph * (1 - (math.log10(v) - math.log10(y_lo)) /
                             (math.log10(y_hi) - math.log10(y_lo)))

    # 5초 구간 중앙값
    bins = {}
    for s, v in rows:
        bins.setdefault(min(s, x_max) // 5 * 5, []).append(v)
    med = []
    for b in sorted(bins):
        vs = sorted(bins[b])
        # 짝수 n엔 중앙 두 값이 있다 — lt-query.sh의 (cnt+1)/2(=하위쪽)와 같은 값을
        # 골라야 차트와 표가 서로 검증 가능하다.
        med.append((b + 2.5, vs[(len(vs) - 1) // 2], len(vs)))

    p = []
    p.append(f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" '
             f'viewBox="0 0 {W} {H}" font-family=\'{FONT}\'>')
    p.append(f'<rect width="{W}" height="{H}" fill="{C["surface"]}"/>')

    # 제목
    src_label = "쇼츠" if args.source == "shorts" else "전체 수집분"
    p.append(f'<text x="{ML}" y="34" font-size="20" font-weight="700" '
             f'fill="{C["ink"]}">{src_label} 길이 × 조회수 분포</text>')
    p.append(f'<text x="{ML}" y="56" font-size="13" fill="{C["ink2"]}">'
             f'점 1개 = 영상 1편 (n={len(rows)}) · 조회수 로그 스케일 · '
             f'최신 스냅샷 {esc(snap)} · 판정은 중앙값 선으로</text>')

    # 범례 (2계열)
    lx = W - MR - 240
    p.append(f'<circle cx="{lx}" cy="30" r="5" fill="{C["dot"]}" fill-opacity="0.6"/>')
    p.append(f'<text x="{lx+12}" y="34" font-size="12" fill="{C["ink2"]}">영상 1편</text>')
    p.append(f'<line x1="{lx+80}" y1="30" x2="{lx+108}" y2="30" '
             f'stroke="{C["median"]}" stroke-width="2.5"/>')
    p.append(f'<text x="{lx+114}" y="34" font-size="12" fill="{C["ink2"]}">5초 구간 중앙값</text>')

    # 가설 구간 밴드 (중립 회색 — 계열색 아님)
    b0, b1 = args.band
    p.append(f'<rect x="{X(b0)}" y="{MT}" width="{X(b1)-X(b0)}" height="{ph}" '
             f'fill="{C["band"]}"/>')
    p.append(f'<text x="{(X(b0)+X(b1))/2}" y="{MT+16}" font-size="12" '
             f'fill="{C["muted"]}" text-anchor="middle">가설 구간 {b0}~{b1}초</text>')

    # 가로 그리드(십진 단위) + Y 라벨
    d = math.log10(y_lo)
    while d <= math.log10(y_hi) + 1e-9:
        v = 10 ** d
        p.append(f'<line x1="{ML}" y1="{Y(v):.1f}" x2="{W-MR}" y2="{Y(v):.1f}" '
                 f'stroke="{C["grid"]}" stroke-width="1"/>')
        p.append(f'<text x="{ML-8}" y="{Y(v)+4:.1f}" font-size="11" fill="{C["muted"]}" '
                 f'text-anchor="end">{fmt_views(v)}</text>')
        d += 1

    # X축
    p.append(f'<line x1="{ML}" y1="{MT+ph}" x2="{W-MR}" y2="{MT+ph}" '
             f'stroke="{C["axis"]}" stroke-width="1"/>')
    for s in range(0, int(x_max) + 1, 10):
        p.append(f'<text x="{X(s)}" y="{MT+ph+20}" font-size="11" fill="{C["muted"]}" '
                 f'text-anchor="middle">{s}초</text>')

    # 구간별 n (표본 크기 — 얇은 구간의 중앙값은 흔들린다)
    for cx, _, n in med:
        p.append(f'<text x="{X(cx)}" y="{MT+ph+40}" font-size="10" fill="{C["muted"]}" '
                 f'text-anchor="middle">n={n}</text>')
    p.append(f'<text x="{ML-8}" y="{MT+ph+40}" font-size="10" fill="{C["muted"]}" '
             f'text-anchor="end">구간 표본</text>')

    # 산점 (겹침 대비: 표면색 1px 링 + 투명도)
    for s, v in rows:
        p.append(f'<circle cx="{X(s):.1f}" cy="{Y(v):.1f}" r="4" fill="{C["dot"]}" '
                 f'fill-opacity="0.55" stroke="{C["surface"]}" stroke-width="1"/>')

    # 중앙값 선 + 직접 라벨
    pts = " ".join(f"{X(cx):.1f},{Y(v):.1f}" for cx, v, _ in med)
    p.append(f'<polyline points="{pts}" fill="none" stroke="{C["median"]}" '
             f'stroke-width="2.5" stroke-linejoin="round"/>')
    for cx, v, _ in med:
        p.append(f'<circle cx="{X(cx):.1f}" cy="{Y(v):.1f}" r="4" fill="{C["median"]}" '
                 f'stroke="{C["surface"]}" stroke-width="2"/>')

    p.append('</svg>')

    import os
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        f.write("\n".join(p))
    print(f"저장: {args.out} (n={len(rows)}, 구간 {len(med)}개)")
    print("표 버전: bash lt-query.sh duration  ← 같은 숫자를 표로 검증 가능")


if __name__ == "__main__":
    main()
