#!/usr/bin/env python3
"""근거 원장(EXTERNAL-FACTS.md)의 «id 가 붙는 표» → data/facts-index.json

왜 있나 (2026-09-03 · ADR-0258):
    브리프 트랙(AI 시대 교육)은 화면의 모든 수치·기관명·인용이 원장 행을 가리켜야 한다.
    사람이 읽는 권위는 여전히 `docs/EXTERNAL-FACTS.md` 하나이고(P2), 이 색인은
    **파생본**이다 — 브랜드 PDF 와 같은 지위다. 어긋나면 문서가 맞다.

    🔴 옛 행(id 없는 표)은 색인하지 않는다. 릴스는 지금처럼 문서를 사람이 읽고,
    브리프만 이 색인을 기계가 읽는다. 그래서 이관 비용이 0 이다.

사용법:
    python3 scripts/index-facts.py            # data/facts-index.json 을 쓴다
    python3 scripts/index-facts.py --check    # 쓰지 않고 형태만 본다 (종료 1 = 실패)
    python3 scripts/index-facts.py --print    # 표준출력으로만

읽는 쪽: scripts/check-brief.py (brief.json 의 fact id 대조)
"""
import argparse
import datetime
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "docs/EXTERNAL-FACTS.md")
OUT = os.path.join(ROOT, "data/facts-index.json")

SECTION = "## AI 시대 교육 축"
ID_RE = re.compile(r"^F-\d{4}$")
DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
URL_RE = re.compile(r"https?://[^\s)\]]+")
VERIFY = {"본문", "초록", "2차일치"}
COLS = 7  # id | tier | 확인 | 주장 | 출처 | 확인일 | 만료일

# 🔴 셀 안의 파이프는 `\|` 로 적는다 (마크다운 표의 규칙). 쪼개기 전에 치워 두지 않으면
#    한 행이 여덟 칸으로 읽히고, 그 순간 «주장»과 «출처»가 한 칸씩 밀린다 — 안 터지고
#    조용히 틀리는 자리라 CLAUDE.md §9 가 말하는 그 병이다.
PIPE = "\x00PIPE\x00"


def _split_row(line):
    body = line.strip()
    body = body[1:] if body.startswith("|") else body
    body = body[:-1] if body.endswith("|") else body
    cells = [c.replace(PIPE, "|").strip() for c in body.replace(r"\|", PIPE).split("|")]
    return cells


def parse(text):
    """id 표의 행만 뽑는다. (rows, errors)"""
    rows, errors = [], []
    lines = text.splitlines()

    start = next((i for i, l in enumerate(lines) if l.startswith(SECTION)), None)
    if start is None:
        return [], [f"«{SECTION}» 절을 못 찾았다 — 원장에 id 표가 없다"]
    end = next((i for i in range(start + 1, len(lines))
                if lines[i].startswith("## ")), len(lines))

    for n in range(start, end):
        line = lines[n]
        if not line.lstrip().startswith("| **F-"):
            continue
        cells = _split_row(line)
        if len(cells) != COLS:
            errors.append(f"{SRC}:{n+1} 칸이 {len(cells)}개다 (필요 {COLS}) — "
                          f"셀 안의 파이프는 `\\|` 로 적는다")
            continue
        rid, tier, verify, claim, src, checked, expires = cells
        rows.append({
            "id": rid.strip("*").strip(),
            "tier": tier,
            "verify": verify,
            "claim": claim,
            "src": src,
            "checked": checked,
            "expires": expires,
            "line": n + 1,
        })
    return rows, errors


def validate(rows, today):
    fails, warns = [], []
    seen = {}
    for r in rows:
        w = f"{SRC}:{r['line']} {r['id']}"
        if not ID_RE.match(r["id"]):
            fails.append(f"{w} — id 형식이 `F-0001` 이 아니다")
        if r["id"] in seen:
            fails.append(f"{w} — id 가 {seen[r['id']]}줄과 겹친다. 번호는 유일해야 한다")
        seen[r["id"]] = r["line"]

        if r["tier"] not in ("1", "2", "3"):
            fails.append(f"{w} — tier 가 {r['tier']!r} (1·2·3 중 하나)")
        elif r["tier"] == "3":
            fails.append(f"{w} — 🔴 tier 3 은 원장에 적재하지 않는다. "
                         f"블로그·집계는 «안 씀» 표에 단서로만 남긴다")

        if r["verify"] not in VERIFY:
            fails.append(f"{w} — 확인 칸이 {r['verify']!r} ({' · '.join(sorted(VERIFY))} 중 하나)")

        if not URL_RE.search(r["src"]):
            fails.append(f"{w} — 출처에 URL 이 없다. 확인할 수 없는 근거는 근거가 아니다")

        if not DATE_RE.match(r["checked"]):
            fails.append(f"{w} — 확인일이 `YYYY-MM-DD` 가 아니다: {r['checked']!r}")
        elif r["checked"] > today:
            fails.append(f"{w} — 확인일이 미래다: {r['checked']}")

        exp = r["expires"]
        if exp.startswith("—") or exp.startswith("-"):
            pass                      # 만료 없음 (동료검토 연구·개념틀)
        elif not DATE_RE.match(exp):
            fails.append(f"{w} — 만료일이 `YYYY-MM-DD` 도 «—» 도 아니다: {exp!r}")
        elif exp <= today:
            warns.append(f"{w} — 🔺 만료됐다({exp}). 재확인 전까지 화면에 못 쓴다")

        if not r["claim"]:
            fails.append(f"{w} — 주장이 비었다")
    return fails, warns


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="쓰지 않고 형태만 본다")
    ap.add_argument("--print", dest="to_stdout", action="store_true")
    ap.add_argument("--src", default=SRC)
    ap.add_argument("--out", default=OUT)
    ap.add_argument("--today", default=datetime.date.today().isoformat(),
                    help="«오늘»을 주입한다 — 시험이 날짜를 타면 안 된다")
    a = ap.parse_args()

    if not os.path.exists(a.src):
        print(f"❌ 원장이 없다: {a.src}"); return 2
    rows, errors = parse(open(a.src, encoding="utf-8").read())
    fails, warns = validate(rows, a.today)
    fails = errors + fails

    for w in warns:
        print(w)
    if fails:
        print(f"\n❌ 근거 원장 {len(fails)}건 실패")
        for f in fails:
            print(f"  · {f}")
        return 1

    live = [r for r in rows if not (DATE_RE.match(r["expires"]) and r["expires"] <= a.today)]
    print(f"✅ 근거 원장 {len(rows)}행 (tier1 {sum(r['tier']=='1' for r in rows)} · "
          f"tier2 {sum(r['tier']=='2' for r in rows)} · 유효 {len(live)})")

    payload = {
        "_": "파생본이다. 권위는 docs/EXTERNAL-FACTS.md — 어긋나면 문서가 맞다 (ADR-0258).",
        "generated_from": os.path.relpath(a.src, ROOT),
        "rows": {r["id"]: {k: r[k] for k in
                           ("tier", "verify", "claim", "src", "checked", "expires")}
                 for r in rows},
    }
    text = json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
    # 산출 경로 — 기본값은 모듈 상수 OUT(data/facts-index.json) 이다
    dest = a.out or OUT
    if a.to_stdout:
        sys.stdout.write(text)
    elif not a.check:
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        open(dest, "w", encoding="utf-8").write(text)
        print(f"   → {os.path.relpath(dest, ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
