#!/usr/bin/env python3
"""승인된 ADR 을 보관함으로 내린다 — 이동 · 프런트매터 · 색인 한 줄 · 링크 재배선을 한 번에.

🔴 왜 있나 (2026-10-05 · ADR-0634 D3): 손으로 옮기면 넷 중 하나를 빠뜨린다. 10-02 는 이동만
   했고 프런트매터(보관함 79편 중 67편이 아직 `accepted`)·링크(559곳)·색인을 안 했다.
   이 스크립트는 **판정하지 않는다** — 판정표(approved.tsv)를 받아 집행만 한다.
   그리고 `auto-keep`(커널·살아있는 스킬·REEL-MASTER 가 번호로 가리키는 것)은 **거부한다** —
   표에 섞여 들어와도 안 옮긴다(`--override-keep` 를 명시해야 한다). 10-02 의 함정이 그 자리다.

판정표(TSV · 머리 있음): id  verdict  lives_in  superseded_by  one_line  evidence
  verdict ∈ keep | absorbed | superseded | incident   (keep 행은 건너뛴다)

사용법:
  python3 scripts/adr-archive.py docs/audits/2026-10-05-doc-diet/approved.tsv --dry-run
  python3 scripts/adr-archive.py docs/audits/2026-10-05-doc-diet/approved.tsv
  python3 scripts/adr-archive.py X.tsv --root DIR --inventory INV.tsv --date YYYY-MM-DD   # 시험용
"""
import argparse
import csv
import datetime
import glob
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEC = os.path.join("docs", "decisions")
VERDICTS = ("keep", "absorbed", "superseded", "incident")
WHY_KO = {"absorbed": "흡수", "superseded": "갈음", "incident": "사고 기록"}
FM_RE = re.compile(r"---\n(.*?)\n---\n", re.S)
_NUM = re.compile(r"\d{4}")

ARCH_README_HEAD = """# 보관된 결정 (docs/decisions/_archive)

지운 게 아니다 — **번호는 영구히 그 결정 것**이고 인용(`ADR-NNNN`)·발급기·`check-harness` C7 ·
`check-adr-citations` 가 여기까지 읽는다. 지금 길에서 내려온 결정이다. 되살리려면
`git mv` 로 올리고 `status:` 를 되돌린 뒤 `python3 scripts/adr-relink.py` 를 돌린다.
`lives-in:` 이 「지금 그 내용이 어디에 사나」다 — 되살리기 전에 거기를 먼저 본다.

| ADR | 무엇을 정했었나 | 왜 내렸나 | 지금 어디에 사나 |
|---|---|---|---|
"""


def read_tsv(p):
    with open(p, encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f, delimiter="\t"))


def adr_file(root, num, archived=False):
    d = os.path.join(root, DEC, "_archive") if archived else os.path.join(root, DEC)
    hits = glob.glob(os.path.join(d, f"{num}-*.md"))
    return hits[0] if len(hits) == 1 else None


def fm_get(text, key):
    m = FM_RE.match(text)
    if not m:
        return ""
    for ln in m.group(1).split("\n"):
        k, sep, v = ln.partition(":")
        if sep and k.strip() == key:
            return v.strip()
    return ""


def set_fm(text, updates):
    """있는 키는 바꾸고 없는 키는 닫는 `---` 앞에 더한다. 본문은 안 건드린다."""
    m = FM_RE.match(text)
    if not m:
        raise ValueError("frontmatter 없음")
    lines = m.group(1).split("\n")
    seen = set()
    for i, ln in enumerate(lines):
        k = ln.partition(":")[0].strip()
        if k in updates:
            lines[i] = f"{k}: {updates[k]}".rstrip()
            seen.add(k)
    for k, v in updates.items():
        if k not in seen:
            lines.append(f"{k}: {v}".rstrip())
    return "---\n" + "\n".join(lines) + "\n---\n" + text[m.end():]


def title_of(text):
    m = re.search(r"^#\s*ADR-\d{4}\s*[:—-]*\s*(.+)$", text, re.M)
    return m.group(1).strip() if m else ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("approved")
    ap.add_argument("--root", default=ROOT)
    ap.add_argument("--inventory", default=None,
                    help="auto-keep 기준표 (기본: approved 와 같은 폴더의 inventory.tsv)")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--override-keep", action="store_true",
                    help="auto-keep 번호도 옮긴다 — 커널이 가리키는 것을 묻는 일이다")
    ap.add_argument("--date", default=datetime.date.today().isoformat())
    a = ap.parse_args()
    root = a.root
    rows = read_tsv(a.approved)
    inv = a.inventory or os.path.join(os.path.dirname(os.path.abspath(a.approved)), "inventory.tsv")
    keep = set()
    if os.path.exists(inv):
        keep = {r["id"] for r in read_tsv(inv)
                if r.get("kind") == "adr" and r.get("provisional") == "auto-keep"}

    bad = [r["id"] for r in rows if r.get("verdict") not in VERDICTS]
    if bad:
        sys.exit(f"❌ verdict 어휘 밖: {bad} — {VERDICTS} 중 하나여야 한다")
    todo = [r for r in rows if r["verdict"] != "keep"]
    clash = [r["id"] for r in todo if r["id"] in keep]
    if clash and not a.override_keep:
        sys.exit(f"❌ auto-keep 번호가 판정표에 있다: {clash} — 커널·스킬·REEL-MASTER 가 번호로 "
                 f"가리킨다. 정말 옮기려면 --override-keep (그리고 그 인용부터 고친다)")
    for r in todo:
        if r["verdict"] == "superseded":
            if not re.fullmatch(r"\d{4}", r.get("superseded_by", "")):
                sys.exit(f"❌ {r['id']}: superseded 인데 superseded_by 가 4자리 번호가 아니다")
            if not (adr_file(root, r["superseded_by"]) or adr_file(root, r["superseded_by"], True)):
                sys.exit(f"❌ {r['id']}: superseded_by {r['superseded_by']} 의 파일이 없다 — "
                         f"없는 결정을 갈음할 수는 없다")
        if r["verdict"] in ("absorbed", "incident") and not (r.get("lives_in") or "").strip():
            sys.exit(f"❌ {r['id']}: {r['verdict']} 인데 lives_in 이 비었다")

    moved = []
    for r in todo:
        src = adr_file(root, r["id"])
        if not src:
            if adr_file(root, r["id"], archived=True):
                print(f"  · {r['id']} 이미 보관함")
                continue
            sys.exit(f"❌ {r['id']}: 본 폴더에 파일이 없다 (0개 또는 2개)")
        dst = os.path.join(root, DEC, "_archive", os.path.basename(src))
        with open(src, encoding="utf-8") as f:
            text = f.read()
        upd = {"status": "superseded" if r["verdict"] == "superseded" else "archived",
               "archived": a.date, "archived-why": r["verdict"]}
        if r["verdict"] == "superseded":
            upd["superseded-by"] = r["superseded_by"]
        if r.get("lives_in"):
            upd["lives-in"] = r["lives_in"]
        where = r.get("lives_in") or (f"ADR-{r['superseded_by']}"
                                      if r["verdict"] == "superseded" else "")
        line = (f"| [{r['id']}](./{os.path.basename(src)}) | {title_of(text) or '(제목 없음)'} | "
                f"{WHY_KO[r['verdict']]} — {r.get('one_line', '')} | {where} |\n")
        print(f"  {'(dry) ' if a.dry_run else ''}{r['id']} → _archive/  [{r['verdict']}]")
        if a.dry_run:
            continue
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        subprocess.run(["git", "-C", root, "mv",
                        os.path.relpath(src, root), os.path.relpath(dst, root)], check=True)
        with open(dst, "w", encoding="utf-8") as f:
            f.write(set_fm(text, upd))
        if r["verdict"] == "superseded":        # 갈음한 쪽에도 적는다 — C7 이 양방향을 본다
            tp = adr_file(root, r["superseded_by"]) or adr_file(root, r["superseded_by"], True)
            with open(tp, encoding="utf-8") as f:
                tt = f.read()
            cur = fm_get(tt, "supersedes")
            if r["id"] not in _NUM.findall(cur):
                with open(tp, "w", encoding="utf-8") as f:
                    f.write(set_fm(tt, {"supersedes": (cur + " " + r["id"]).strip()}))
        readme = os.path.join(root, DEC, "_archive", "README.md")
        if not os.path.exists(readme):
            with open(readme, "w", encoding="utf-8") as f:
                f.write(ARCH_README_HEAD)
        with open(readme, "a", encoding="utf-8") as f:
            f.write(line)
        idx = os.path.join(root, DEC, "README.md")   # 산 색인은 줄을 긋는다 (경로는 relink 가 고친다)
        if os.path.exists(idx):
            with open(idx, encoding="utf-8") as f:
                it = f.read()
            pat = re.compile(r"^(- (?:🆕 )?)(?!~~)(\[ADR-" + re.escape(r["id"]) + r"\]\([^)]*\))(.*)$", re.M)
            it2 = pat.sub(lambda m: f"{m.group(1)}~~{m.group(2)}~~ — "
                                    f"보관 {a.date} ({WHY_KO[r['verdict']]}){m.group(3)}", it)
            if it2 != it:
                with open(idx, "w", encoding="utf-8") as f:
                    f.write(it2)
        moved.append(r["id"])

    if not a.dry_run and moved:
        rl = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "adr-relink.py"),
                             "--root", root], capture_output=True, text=True)
        print(rl.stdout.strip())
        if rl.returncode != 0:
            sys.exit("❌ 재배선이 다 안 됐다 — 위 줄을 손으로 본다")
    print(f"{'(dry) ' if a.dry_run else ''}보관 {len(todo) if a.dry_run else len(moved)}편")


if __name__ == "__main__":
    main()
