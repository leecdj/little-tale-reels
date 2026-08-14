#!/usr/bin/env python3
"""viz-coverage.py — 주제 커버리지 맵 SVG (P1 시각화).

해결하는 것 (SYSTEM-MAP ②-2): 기둥 6 × 서브토픽 31 중 어디가 비었는지
표를 눈으로 세지 않고 한 장으로 보게 한다. content-strategist가 다음 주제를
고를 때 이 그림을 근거로 쓴다.

입력 2개:
  --topics TOPICS.md   기둥·서브토픽 지도 (## 헤딩 = 기둥, 표 첫 칼럼 = 서브토픽)
  --log    log.jsonl   기계가 읽는 제작 로그 — 1편 = 1줄 JSON
                       {"date","type","pillar","subtopic","recipe",
                        "casting","palette","title"}
                       (check-slides.py --append-log 가 통과한 편을 자동 추가)

⚠️ 어댑터 지점: 실제 TOPICS.md 표 구조가 다르면 parse_topics() 만 고친다.
의존성: python3 표준 라이브러리만. PNG: bash viz-render.sh out/coverage.svg
"""
import argparse
import json
import re
import sys

C = dict(surface="#fcfcfb", ink="#0b0b0b", ink2="#52514e", muted="#898781",
         border="#e1e0d9",
         c1="#86b6ef", c2="#2a78d6", c3="#104281")  # 서수 램프(1/2/3+) — 검증 통과
FONT = 'system-ui, -apple-system, sans-serif'


def esc(s):
    return (str(s).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;"))


def parse_topics(path):
    """## P<n> 헤딩 아래 markdown 표의 첫 칼럼 = 서브토픽.

    ⚠️ `## ` 를 만나면 기둥이 아닌 한 cur 을 끊어야 한다. 안 끊으면 `## 진행 상황`
    같은 뒷 섹션의 표가 마지막 기둥으로 흡수된다(2026-08-06: P6에 유령 4칸).

    ⚠️ 헤딩에 `⏸ 보류` 가 있으면 그 기둥은 커버리지에서 통째로 제외한다 — 이 표시
    하나로 명시 판정한다(취소선 `~~` 같은 마크다운 서식 우연에 기대지 않는다. 2026-08-15).
    """
    pillars = []  # [(pid, pname, [subtopics])]
    cur = None
    for line in open(path, encoding="utf-8"):
        if line.startswith("## "):
            if "⏸ 보류" in line:
                cur = None
                continue
            m = re.match(r"^##\s+(P\d)[.\s]*(.*)$", line)
            cur = (m.group(1), m.group(2).strip(), []) if m else None
            if cur:
                pillars.append(cur)
            continue
        if cur and line.startswith("|"):
            cells = [c.strip() for c in line.strip().strip("|").split("|")]
            first = cells[0]
            if first and not set(first) <= set("-: ") and first not in ("서브토픽",):
                cur[2].append(first)
    return pillars


def load_counts(path):
    counts = {}
    if not path:
        return counts
    for i, line in enumerate(open(path, encoding="utf-8"), 1):
        line = line.strip()
        if not line:
            continue
        try:
            e = json.loads(line)
        except json.JSONDecodeError:
            print(f"  (경고) log.jsonl {i}행 JSON 파싱 실패 — 건너뜀", file=sys.stderr)
            continue
        key = (e.get("pillar", ""), e.get("subtopic", ""))
        counts[key] = counts.get(key, 0) + 1
    return counts


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--topics", required=True)
    ap.add_argument("--log", default=None)
    ap.add_argument("--out", default="out/coverage.svg")
    ap.add_argument("--list-gaps", action="store_true",
                    help="아직 0편인 서브토픽만 텍스트로 출력하고 끝낸다 "
                         "(content-strategist 의 주제 선정 근거)")
    args = ap.parse_args()

    pillars = parse_topics(args.topics)
    if not pillars:
        raise SystemExit("TOPICS 파싱 결과 0개 — parse_topics()를 실제 표 구조에 맞출 것")
    counts = load_counts(args.log)

    # 그림은 사람이 보는 것이고, 이 목록은 에이전트가 읽는 것이다. 같은 판정을 두 형태로 낸다.
    if args.list_gaps:
        gaps = [(pid, s) for pid, _, subs in pillars for s in subs
                if counts.get((pid, s), 0) == 0]
        for pid, s in gaps:
            print(f"{pid}\t{s}")
        print(f"# 공백 {len(gaps)}칸 / 전체 "
              f"{sum(len(subs) for _, _, subs in pillars)}칸", file=sys.stderr)
        return

    # 로그에 있지만 지도에 없는 항목은 조용히 사라지면 안 된다
    known = {(pid, s) for pid, _, subs in pillars for s in subs}
    for key, n in counts.items():
        if key not in known:
            print(f"  (경고) 로그의 '{key[0]}/{key[1]}' {n}편이 TOPICS에 없음 — 표기 불일치 확인", file=sys.stderr)

    # ── 레이아웃 ──
    CELL_W, CELL_H, GAP, PER_ROW = 200, 44, 8, 4
    LABEL_W, ML, MT = 118, 28, 96
    total = sum(len(subs) for _, _, subs in pillars)
    made = sum(1 for k in known if counts.get(k, 0) > 0)
    episodes = sum(counts.get(k, 0) for k in known)

    rows_per_pillar = [max(1, -(-len(subs) // PER_ROW)) for _, _, subs in pillars]
    H = MT + sum(r * (CELL_H + GAP) + 18 for r in rows_per_pillar) + 30
    W = ML + LABEL_W + PER_ROW * (CELL_W + GAP) + 20

    p = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" '
         f'viewBox="0 0 {W} {H}" font-family=\'{FONT}\'>',
         f'<rect width="{W}" height="{H}" fill="{C["surface"]}"/>',
         f'<text x="{ML}" y="36" font-size="20" font-weight="700" fill="{C["ink"]}">'
         f'주제 커버리지 맵</text>',
         f'<text x="{ML}" y="58" font-size="13" fill="{C["ink2"]}">'
         f'서브토픽 {total}개 중 {made}개 제작 (초안 포함 총 {episodes}편) · '
         f'빈 칸 = 아직 0편</text>']

    # 범례
    lx = W - 320
    for i, (label, fill, tcol) in enumerate([
            ("0편", C["surface"], C["muted"]), ("1편", C["c1"], C["ink"]),
            ("2편", C["c2"], "#ffffff"), ("3편+", C["c3"], "#ffffff")]):
        x = lx + i * 72
        extra = f' stroke="{C["border"]}" stroke-dasharray="3,3"' if i == 0 else ''
        p.append(f'<rect x="{x}" y="24" width="30" height="20" rx="3" fill="{fill}"{extra}/>')
        p.append(f'<text x="{x+36}" y="39" font-size="12" fill="{C["ink2"]}">{label}</text>')

    y = MT
    for (pid, pname, subs) in pillars:
        p.append(f'<text x="{ML}" y="{y+27}" font-size="14" font-weight="700" '
                 f'fill="{C["ink"]}">{esc(pid)}</text>')
        p.append(f'<text x="{ML}" y="{y+44}" font-size="11" fill="{C["muted"]}">'
                 f'{esc(pname)}</text>')
        for i, sub in enumerate(subs):
            cx = ML + LABEL_W + (i % PER_ROW) * (CELL_W + GAP)
            cy = y + (i // PER_ROW) * (CELL_H + GAP)
            n = counts.get((pid, sub), 0)
            if n == 0:
                fill, tcol, extra = C["surface"], C["muted"], \
                    f' stroke="{C["border"]}" stroke-dasharray="3,3"'
            elif n == 1:
                fill, tcol, extra = C["c1"], C["ink"], ''
            elif n == 2:
                fill, tcol, extra = C["c2"], "#ffffff", ''
            else:
                fill, tcol, extra = C["c3"], "#ffffff", ''
            p.append(f'<rect x="{cx}" y="{cy}" width="{CELL_W}" height="{CELL_H}" '
                     f'rx="4" fill="{fill}"{extra}/>')
            name = sub if len(sub) <= 13 else sub[:12] + "…"
            p.append(f'<text x="{cx+12}" y="{cy+27}" font-size="12" fill="{tcol}">'
                     f'{esc(name)}</text>')
            if n > 0:
                p.append(f'<text x="{cx+CELL_W-12}" y="{cy+27}" font-size="12" '
                         f'font-weight="700" fill="{tcol}" text-anchor="end">{n}</text>')
        y += rows_per_pillar[pillars.index((pid, pname, subs))] * (CELL_H + GAP) + 18

    p.append('</svg>')

    import os
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    with open(args.out, "w", encoding="utf-8") as f:
        f.write("\n".join(p))
    print(f"저장: {args.out} — 서브토픽 {total} · 제작된 칸 {made} · 공백 {total-made}")


if __name__ == "__main__":
    main()
