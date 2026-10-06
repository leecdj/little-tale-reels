#!/usr/bin/env python3
"""묶음 판정표 7개 + auto-keep 65편을 verdicts.tsv 하나로 — 그리고 스키마를 전수 검증한다.

🔴 검증이 통과해야만 쓴다. 안 쓰면 다음 단계(검토 화면·집행기)가 반쪽 표를 받는다.
   본다: ⓐverdict 어휘 ⓑabsorbed/incident 의 lives_in 실존 ⓒsuperseded_by 실존
         ⓓevidence 없는 비-keep(→keep 으로 강제) ⓔone_line 120자 ⓕ묶음 ↔ 판정 1:1
사용법: python3 docs/audits/2026-10-05-doc-diet/merge-verdicts.py [--write]
"""
import argparse
import csv
import glob
import os
import re
import sys

D = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(D)))
COLS = ["id", "verdict", "lives_in", "superseded_by", "one_line", "evidence"]
VERDICTS = ("keep", "absorbed", "superseded", "incident")
# 레포 상대경로처럼 생긴 것 — 확장자가 있어야 경로로 센다
# 🔴 교대는 **긴 것부터** — `js` 가 먼저면 `reel-defaults.json` 이 `.js` 로 잘린다(실측).
PATH_RE = re.compile(r"[A-Za-z0-9_./-]+\.(?:json|html|mjs|css|md|py|sh|ts|js)(?![A-Za-z0-9])")


def lives_in_paths(s):
    """`lives_in` 에서 **경로를 뽑아낸다** — 떼내지 않는다.

    🔴 떼내는 방식은 세 번 틀렸다: ⓐ경로가 여럿(` · `) ⓑ괄호 «안»에도 ` · ` 가 온다
       (`check-storyboard.py (RCARD_RUN_MAX · S66)`) ⓒ`§절 이름` 에 공백이 있다
       (`EXTERNAL-FACTS.md §AI 시대 교육 축`). 꼬리를 깎는 규칙을 늘리면 끝이 없으므로
       **«파일처럼 생긴 것»만 집는다.** 판정자가 설명을 어떻게 붙여도 안 깨진다.
    """
    # 🔴 괄호는 **먼저 떼낸다** — 거기엔 규칙 번호·상수·설명이 들고, 때로 «산출물 경로»가
    #    든다(`check-harness.py (voice/.contig.json)`). 그건 lives_in 이 아니라 그 검사기가
    #    보는 파일이다. 떼내지 않으면 없는 파일을 lives_in 으로 집어 반려한다(실측).
    return PATH_RE.findall(re.sub(r"\([^)]*\)", " ", s or ""))


def adr_exists(num):
    return bool(glob.glob(os.path.join(ROOT, "docs/decisions", f"{num}-*.md")) +
                glob.glob(os.path.join(ROOT, "docs/decisions/_archive", f"{num}-*.md")))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true")
    a = ap.parse_args()

    want = {os.path.basename(l.strip())[:4] for l in open(f"{D}/read.txt", encoding="utf-8") if l.strip()}
    rows, bad, forced = [], [], []
    for p in sorted(glob.glob(f"{D}/verdicts/batch-*.tsv")):
        with open(p, encoding="utf-8", newline="") as f:
            rd = csv.DictReader(f, delimiter="\t")
            if rd.fieldnames != COLS:
                bad.append((os.path.basename(p), "-", f"머리가 다르다: {rd.fieldnames}"))
                continue
            for r in rd:
                n, v = (r["id"] or "").strip(), (r["verdict"] or "").strip()
                where = lives_in_paths(r.get("lives_in") or "")
                if v not in VERDICTS:
                    bad.append((os.path.basename(p), n, f"verdict 어휘 밖: {v!r}")); continue
                if v != "keep" and not (r.get("evidence") or "").strip():
                    forced.append((n, "evidence 없음")); v = "keep"
                if v in ("absorbed", "incident"):
                    missing = [q for q in where if not os.path.exists(os.path.join(ROOT, q))]
                    if not where or missing:
                        bad.append((os.path.basename(p), n,
                                    f"lives_in 에 없는 경로 {missing or ['(빈 칸)']}: {r.get('lives_in')!r}"))
                if v == "superseded" and not adr_exists((r.get("superseded_by") or "").strip()):
                    bad.append((os.path.basename(p), n, f"superseded_by 없음: {r.get('superseded_by')!r}"))
                if len(r.get("one_line") or "") > 120:
                    bad.append((os.path.basename(p), n, f"one_line {len(r['one_line'])}자"))
                r["verdict"] = v
                rows.append(r)

    got = {r["id"] for r in rows}
    if want - got:
        bad.append(("-", "-", f"판정이 빠진 id {len(want-got)}개: {' '.join(sorted(want-got))}"))
    if got - want:
        bad.append(("-", "-", f"묶음에 없는 id {len(got-want)}개: {' '.join(sorted(got-want))}"))

    inv = {r["id"] for r in csv.DictReader(open(f"{D}/inventory.tsv", encoding="utf-8"), delimiter="\t")
           if r["kind"] == "adr" and r["provisional"] == "auto-keep"}
    for n in sorted(inv):
        rows.append({"id": n, "verdict": "keep", "lives_in": "", "superseded_by": "",
                     "one_line": "auto-keep — 커널·살아있는 스킬·REEL-MASTER 가 번호로 가리킨다",
                     "evidence": "inventory.tsv (by_kernel/by_skill>0)"})
    rows.sort(key=lambda r: r["id"])

    from collections import Counter
    c = Counter(r["verdict"] for r in rows)
    print(f"묶음 {len(got)}편 + auto-keep {len(inv)}편 = {len(rows)}편")
    print("  " + " · ".join(f"{k} {c[k]}" for k in VERDICTS))
    for n, why in forced:
        print(f"  ⓘ {n}: {why} → keep 으로 강제")
    for f, n, why in bad:
        print(f"  ✗ {f} {n}: {why}")
    if bad:
        sys.exit("❌ 검증 실패 — 고치고 다시 부른다 (합치지 않았다)")
    if a.write:
        with open(f"{D}/verdicts.tsv", "w", encoding="utf-8", newline="") as f:
            w = csv.DictWriter(f, fieldnames=COLS, delimiter="\t", lineterminator="\n")
            w.writeheader(); w.writerows(rows)
        print(f"→ verdicts.tsv ({len(rows)}편)")
    else:
        print("(검증만 — 쓰려면 --write)")


if __name__ == "__main__":
    main()
