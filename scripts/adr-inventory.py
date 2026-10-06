#!/usr/bin/env python3
"""ADR·문서·감사 전수 재고 — «누가 가리키나»를 기계로 붙인다. 읽지 않는다.

🔴 왜 있나 (2026-10-05 · ADR-0634): 세 번째 다이어트다. 10-02 의 둘째(`ae5fb086`)가
   제목 낱말로 가른 1차 분류를 버렸다 — 32편 중에 그날 만든 0607 과 커널이 「살아 있다」고
   못박은 0266 이 들어 있었다. 그래서 이 스크립트는 **판정하지 않는다.** 둘만 한다:
   ⓐ 커널·살아있는 스킬·`docs/REEL-MASTER.md` 가 번호로 가리키면 `auto-keep`
   ⓑ 나머지는 전부 `read` — 사람(또는 읽기 묶음)이 본다. `auto-archive` 칸은 **없다.**
   인용 0 ≠ 죽음이다(0266 이 그 증거 — 번호로는 아무도 안 부르는데 내용은 커널에 산다).

사용법:
  python3 scripts/adr-inventory.py                 # docs/audits/2026-10-05-doc-diet/inventory.tsv
  python3 scripts/adr-inventory.py --out X.tsv --summary
"""
import argparse
import csv
import glob
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _repo_files import repo_files  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADR_RE = re.compile(r"ADR-(\d{4})")
TEXT_EXT = (".md", ".py", ".sh", ".js", ".mjs", ".ts", ".html", ".css", ".json")
BUCKETS = ("kernel", "skill", "code", "doc", "adr", "archived")
# 이 다이어트 묶음의 소스 — 주석·docstring 이 문서 이름을 적으므로 층으로 안 센다.
SELF_EXEMPT = {"adr-inventory.py", "adr-relink.py", "adr-archive.py"}
# 🔴 **네 번째 자기참조** (2026-10-06 리뷰): 소스만 뺐더니 이번엔 **이 묶음의 산출물**
#    (자·계획서·판정표·리포트)이 「문서가 부른다」로 세어졌다. 실측: `by_doc` 이 64편에서
#    달라졌고 **0266 의 `only_archived` 가 뒤집혔다** — 0266 은 이 자의 대표 예시인데
#    자기 계획서가 그 번호를 적는 바람에 「보관함만이 부르는 것」 칸에서 사라진다.
#    처방은 ADR-0634 의 셋(울타리·짝 시험·자기 소스)에 **⓸ 이 묶음의 산출물**을 더한 것이다.
SELF_DIRS = ("docs/audits/2026-10-05-doc-diet/",)
SELF_FILES = ("docs/superpowers/specs/2026-10-05-doc-diet.md",
              "docs/superpowers/plans/2026-10-05-doc-diet.md")
COLS = ["kind", "id", "path", "lines", "date", "topic", "status"] + \
       [f"by_{b}" for b in BUCKETS] + ["only_archived", "provisional"]


def bucket_of(p):
    """인용한 쪽이 어느 층인가. 보관함(어디든 `_archive/`)은 산 인용이 아니다."""
    # 🔴 **짝 시험과 이 다이어트 도구 자신은 어느 층도 아니다.** 거기 적힌 문서 이름은
    #    계약이 아니라 **픽스처·단정·주석**이다. 실측(2026-10-05): 짝 시험이 「이 문서는
    #    인용 0 이다」를 단정하려고 그 이름을 적었고, 커밋되어 추적되자 **자기 단정을
    #    거짓으로 만들었다**(코드가 부르는 문서로 세어져 auto-keep). 그 주석을 쓰다가
    #    같은 함정을 **한 번 더** 밟았다 — 설명이 이름을 다시 적었기 때문이다.
    #    👉 레포 전체에서 이름을 찾는 기계는 **자기 소스를 세는 대상에서 뺀다.**
    if p.endswith(".test.sh") or os.path.basename(p) in SELF_EXEMPT:
        return None
    if p.startswith(SELF_DIRS) or p in SELF_FILES:
        return None
    if "/_archive/" in p or p.startswith(("docs/_archive/", "scripts/_archive/", ".claude/_archive/")):
        return "archived"
    if p == "CLAUDE.md":
        return "kernel"
    if p.startswith("docs/decisions/"):
        return "adr"
    if p.startswith(".claude/"):
        return "skill"
    if p.startswith(("scripts/", "brand/")):
        return "code"
    if p.startswith("docs/"):
        return "doc"
    return None


def _names(text, name):
    """🔴 **경계 없는 부분문자열은 남의 인용을 가로챈다** (2026-10-06 리뷰 실측):
       `CTA-VARIANTS.md` 가 `REEL-CTA-VARIANTS.md` 를 부르는 줄 넷을 자기 것으로 셌고
       (글자까지 맞는 인용은 하나뿐), 그래서 아무도 안 부르는 문서가 auto-keep 으로 앉았다.
       `TOPICS.md ⊂ F3-TOPICS.md` 도 같은 꼴이다. 앞 글자가 이름의 일부면 안 센다."""
    for m in re.finditer(re.escape(name), text):
        before = text[m.start() - 1] if m.start() else ""
        if before not in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_":
            return True
    return False


def frontmatter(text):
    fm = {}
    m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    if m:
        for ln in m.group(1).split("\n"):
            k, sep, v = ln.partition(":")
            if sep:
                fm[k.strip()] = v.strip()
    return fm


def _read(root, rel):
    try:
        with open(os.path.join(root, rel), encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return None


def _row(kind, ident, path, text, fm, cites, citers, live_if):
    c = cites or {}
    return {"kind": kind, "id": ident, "path": path, "lines": text.count("\n"),
            "date": fm.get("date", ""), "topic": fm.get("topic", ""), "status": fm.get("status", ""),
            **{f"by_{b}": c.get(b, 0) for b in BUCKETS},
            "only_archived": int(bool(c) and set(c) <= {"archived"}),
            "provisional": "auto-keep" if live_if(c, citers or set()) else "read"}


def build(root):
    files = [p for p in repo_files() if p.endswith(TEXT_EXT)]
    docs = sorted(os.path.basename(p) for p in glob.glob(os.path.join(root, "docs", "*.md")))
    audits = sorted(p for p in files if p.startswith("docs/audits/") and p.endswith(".md"))
    adr_cites, adr_citers, name_refs = {}, {}, {}
    for p in files:
        b = bucket_of(p)
        if b is None:
            continue
        t = _read(root, p)
        if t is None:
            continue
        own = os.path.basename(p)[:4] if p.startswith("docs/decisions/") else None
        for n in set(ADR_RE.findall(t)):
            if n == own:
                continue
            adr_cites.setdefault(n, {}).setdefault(b, 0)
            adr_cites[n][b] += 1
            adr_citers.setdefault(n, set()).add(p)
        base = os.path.basename(p)
        for d in docs:
            if d != base and _names(t, d):
                name_refs.setdefault(d, {}).setdefault(b, 0)
                name_refs[d][b] += 1
        for a in audits:
            if a != p and _names(t, a):
                name_refs.setdefault(a, {}).setdefault(b, 0)
                name_refs[a][b] += 1

    def adr_live(c, citers):
        return c.get("kernel", 0) > 0 or c.get("skill", 0) > 0 or "docs/REEL-MASTER.md" in citers

    def name_live(c, _):
        return any(c.get(b, 0) for b in ("kernel", "skill", "code"))

    rows = []
    for p in sorted(glob.glob(os.path.join(root, "docs", "decisions", "[0-9]*.md"))):
        rel = os.path.relpath(p, root)
        num = os.path.basename(p)[:4]
        t = _read(root, rel) or ""
        rows.append(_row("adr", num, rel, t, frontmatter(t), adr_cites.get(num), adr_citers.get(num), adr_live))
    for d in docs:
        rel = "docs/" + d
        rows.append(_row("doc", d, rel, _read(root, rel) or "", {}, name_refs.get(d), None, name_live))
    for a in audits:
        rows.append(_row("audit", a, a, _read(root, a) or "", {}, name_refs.get(a), None, name_live))
    return rows


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=os.path.join(ROOT, "docs", "audits", "2026-10-05-doc-diet", "inventory.tsv"))
    ap.add_argument("--summary", action="store_true")
    a = ap.parse_args()
    rows = build(ROOT)
    # 🔴 재고는 **보관 전 스냅샷**이다. 다음 라운드가 이 표를 그대로 쓰면 auto-keep 가드가
    #    옛 커널의 인용으로 판정한다(2026-10-06 리뷰 I5). 뽑은 커밋을 박아 둔다.
    head = subprocess.run(["git", "-C", ROOT, "rev-parse", "--short", "HEAD"],
                          capture_output=True, text=True).stdout.strip()
    os.makedirs(os.path.dirname(a.out), exist_ok=True)
    with open(os.path.join(os.path.dirname(a.out), ".inventory-stamp"), "w", encoding="utf-8") as f:
        f.write(f"{head}\n")
    with open(a.out, "w", encoding="utf-8", newline="") as f:
        # 🔴 `lineterminator` 를 안 주면 csv 가 CRLF 로 쓴다 — 마지막 칸마다 `\r` 가 붙어
        #    셸(awk·cut)이 읽는 쪽에서 조용히 틀린다. 이 표는 awk 로도 읽는다.
        w = csv.DictWriter(f, fieldnames=COLS, delimiter="\t", lineterminator="\n")
        w.writeheader()
        w.writerows(rows)
    if a.summary:
        for k in ("adr", "doc", "audit"):
            r = [x for x in rows if x["kind"] == k]
            keep = sum(1 for x in r if x["provisional"] == "auto-keep")
            print(f"{k:5s} {len(r):4d}  auto-keep {keep:3d}  read {len(r) - keep:3d}")
    print(f"→ {os.path.relpath(a.out, ROOT)} ({len(rows)}행)")


if __name__ == "__main__":
    main()
