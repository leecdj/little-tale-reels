#!/usr/bin/env python3
"""커밋·주석이 인용한 ADR 번호가 «그 내용을 담은 문서»를 가리키는지 본다.

🔴 왜 있나 (2026-08-29 · 하루에 셋):
커밋 메시지와 코드 주석이 `(ADR-XXXX)` 를 다는데 **그 문서엔 그 내용이 없는** 자리가
셋 나왔다. 이 레포에서 `docs/decisions/` 는 «결정의 유일한 권위»라(CLAUDE.md 지식 배선),
번호가 틀리면 사람이 **없는 결정을 근거로 판단한다.** 실패하지 않고 조용히 틀린다.

근인은 대개 **묶은 커밋**이다 — 무관한 여러 수정을 한 메시지에 담으면 그중 하나가 받은
번호를 나머지가 빌려 쓰고, 주석이 그걸 그대로 물려받는다.

이 검사가 **못 하는 것**: 인용이 «옳은지»는 못 본다 — 의미 판정은 기계가 못 한다.
  그래서 낱말이 안 맞으면 «신뢰 낮음»으로만 알린다. 오탐으로 지치게 하면 소음이 된다.
**할 수 있는 것** (전부 기계로 확실하다):
  ⓐ 없는 번호를 인용한다              → 🔴 하드 실패
  ⓑ 인용한 쪽 낱말이 문서에 하나도 없다 → 🔺 신뢰 낮음 (경고)
  ⓒ 낱말 일부가 문서에 없다            → 🔸 일부만 확인 (경고)
  ⓓ 문서가 인용보다 «먼저 굳었다»      → ⏱ 표시 (내용이 나중에 안 들어갔다는 신호)

🔴 `git log`·`git ls-files` 를 셸 루프에 넣지 않는다 — 이 레포는 경로가 한글이라
   그 병이 «가끔»이 아니라 **항상**이다(CLAUDE.md §9 ②). 전부 파이썬에서 돈다.
🔴 전수 검사가 0건이면 그 자체가 실패다 — 헛도는 검사는 «통과»처럼 보인다.

사용법:
  python3 scripts/check-adr-citations.py            # 전수
  python3 scripts/check-adr-citations.py --json     # 기계용
  python3 scripts/check-adr-citations.py --paths F… --decisions DIR --no-commits
"""
import argparse
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ADR_RE = re.compile(r"ADR-(\d{4})")

# 주석을 볼 «소스» 확장자. 문서(.md)는 보지 않는다 — ADR 끼리의 상호 참조는 정상이고,
# 여기서 보려는 건 «코드가 근거로 든 번호»다.
HASH_EXT = {".py", ".sh", ".bash", ""}
SLASH_EXT = {".js", ".mjs", ".ts"}
BLOCK_EXT = {".css", ".js", ".mjs", ".ts"}
HTML_EXT = {".html", ".htm"}
CODE_EXT = HASH_EXT | SLASH_EXT | BLOCK_EXT | HTML_EXT

# 코드처럼 생긴 낱말 — 인용한 쪽이 «무엇에 대해» 말하는지를 가장 잘 나타낸다.
TOKEN_RES = [
    re.compile(r"[A-Za-z_][A-Za-z0-9]*(?:_[A-Za-z0-9]+)+"),   # snake_case · SCREAMING_SNAKE
    re.compile(r"\b[a-z][a-z0-9]*(?:[A-Z][A-Za-z0-9]*)+"),     # camelCase
    re.compile(r"\b[A-Z]{3,}[A-Z0-9]*\b"),                     # ALLCAPS
    re.compile(r"\b\d+[A-Za-z]{2,}\b"),                        # 24fps · 1080p
    re.compile(r"\b[A-Z]\d{1,3}\b"),                           # 규칙 번호 S38 · K15 · P8
]
# 🔴 지역 변수(`_want`)는 낱말로 안 센다 — 구현 쪽 이름이라 결정 문서에 없는 게 정상이다.
#    규칙 번호(S40·S50)는 **센다**: 이 레포는 결정을 규칙 번호로 부르고, 사례 ③
#    (ADR-0032 ← `S40`·`S50` 의 «생일»)은 그 낱말 말고는 대조할 것이 없다.
RULE_ID_RE = re.compile(r"^[A-Z]\d{1,3}$")
BACKTICK_RE = re.compile(r"`([^`\n]{1,60})`")
MDLINK_RE = re.compile(r"\]\([^)]*\)")

# 어디에나 나오는 상용구 — 인용의 «주제»가 아니라서 판정에서 뺀다.
STOP = {
    "adr", "claude", "todo", "fixme", "http", "https", "www", "com",
    "readme", "docs", "scripts", "json", "jsonl", "yaml", "yml", "png",
    "jpg", "mp4", "mp3", "wav", "svg", "css", "html", "txt", "sec",
    "and", "the", "for", "not", "with", "git", "bash", "python", "sh", "py", "md",
    "eof", "pil", "url", "api", "cli", "env", "tmp", "out", "src", "bin", "dir",
    "init", "insert", "check", "mode", "std", "pre", "post", "run", "test", "main",
}


def sh(args, cwd=ROOT):
    """git 을 파이썬에서 돌린다 (셸 루프 금지 — 한글 경로가 깨진다)."""
    return subprocess.run(
        args, cwd=cwd, capture_output=True, text=True,
        errors="surrogateescape", check=False,
    ).stdout


# ── 낱말 뽑기 ────────────────────────────────────────────────────────────────
def key_tokens(text, generic=frozenset()):
    """인용 문맥에서 «핵심 낱말»을 뽑는다.

    두 갈래다:
      · 코드처럼 생긴 낱말 (snake · camel · ALLCAPS · 규칙번호)
      · 사람이 백틱으로 «코드»라고 표시한 것의 조각
    맨 소문자 산문 낱말은 뽑지 않는다 — 한국어 문서라 대조가 성립하지 않는다.
    """
    text = MDLINK_RE.sub("]", text)          # [ADR-0045](0045-….md) 의 링크 대상 제거
    text = ADR_RE.sub(" ", text)             # 번호 자체는 낱말이 아니다
    toks = set()

    for span in BACKTICK_RE.findall(text):
        for piece in re.split(r"[^A-Za-z0-9_]+", span):
            if len(piece) >= 3 and re.search(r"[A-Za-z]", piece):
                toks.add(piece)

    for rx in TOKEN_RES:
        for m in rx.finditer(text):
            toks.add(m.group(0))

    return {t for t in toks
            if t.lower() not in STOP
            and t not in generic
            and not t.startswith("_")
            and (len(t) >= 4 or "_" in t or RULE_ID_RE.match(t))}


def doc_has(doc_text_lower, token):
    return token.lower() in doc_text_lower


def generic_tokens(docs, cand):
    """결정 문서 여럿에 나오는 낱말은 «공통 어휘»라 판정력이 없다.

    `meta`·`cuts`·`CTA` 같은 것들이다. 이걸 안 걸러내면 «일부만 확인»이 인용의 절반에
    불어 경고 전체가 소음이 된다(실측: 872건 중 406건).
    """
    if not docs:
        return set()
    cut = max(2, int(len(docs) * 0.2))
    out = set()
    for t in cand:
        lo = t.lower()
        if sum(1 for d in docs.values() if lo in d["text"]) >= cut:
            out.add(t)
    return out


def cite_context(text, num, subject_scopes_all=True):
    """인용이 «무엇에» 붙었는지. 문단 단위로 좁힌다.

    🔴 제목 줄에 달린 번호는 **커밋 전체**를 가리킨다(그게 커밋 메시지의 뜻이다).
       본문 깊숙이 한 번 스치는 번호는 그 문단만 가리킨다 — 이걸 구분하지 않으면
       「이 커밋은 열 가지를 고쳤고 그중 하나가 ADR-X」가 통째로 오탐이 된다.
    """
    lines = text.split("\n")
    tag = f"ADR-{num}"
    if subject_scopes_all and lines and tag in lines[0]:
        return text
    paras, cur = [], []
    for ln in lines:
        if not re.sub(r"^[#/*\s]+", "", ln).strip():
            if cur:
                paras.append("\n".join(cur))
            cur = []
        else:
            cur.append(ln)
    if cur:
        paras.append("\n".join(cur))
    hit = [p for p in paras if tag in p]
    return "\n".join(hit) if hit else text


# ── 주석 뽑기 ────────────────────────────────────────────────────────────────
def comment_blocks(path, text):
    """(시작줄, 문맥) 목록. 이어진 주석은 한 덩이로 본다 — 근거가 여러 줄에 걸린다."""
    ext = os.path.splitext(path)[1].lower()
    lines = text.split("\n")
    out = []

    if ext in HASH_EXT or ext in SLASH_EXT:
        mark = "//" if ext in SLASH_EXT else "#"
        cur = None
        for i, ln in enumerate(lines, 1):
            s = ln.strip()
            is_c = s.startswith(mark) and not s.startswith("#!")
            if is_c:
                if cur is None:
                    cur = [i, [s]]
                else:
                    cur[1].append(s)
                continue
            if cur:
                out.append((cur[0], "\n".join(cur[1])))
                cur = None
            if mark in ln and ADR_RE.search(ln):      # 코드 뒤에 붙은 주석
                out.append((i, ln[ln.index(mark):]))
        if cur:
            out.append((cur[0], "\n".join(cur[1])))

    if ext in BLOCK_EXT or ext in HTML_EXT:
        pat = r"<!--(.*?)-->" if ext in HTML_EXT else r"/\*(.*?)\*/"
        for m in re.finditer(pat, text, flags=re.S):
            out.append((text[: m.start()].count("\n") + 1, m.group(1)))

    return [(n, t) for n, t in out if ADR_RE.search(t)]


def blame_times(path):
    """줄 → 커밋 시각. 주석이 «언제 쓰였나»를 알아야 문서와 선후를 잴 수 있다."""
    out = sh(["git", "blame", "--porcelain", "--", path])
    if not out:
        return {}
    times, commit_t, cur = {}, {}, None
    for ln in out.split("\n"):
        m = re.match(r"^([0-9a-f]{40}) \d+ (\d+)", ln)
        if m:
            cur = (m.group(1), int(m.group(2)))
            continue
        if ln.startswith("committer-time ") and cur:
            commit_t[cur[0]] = int(ln.split()[1])
        if ln.startswith("\t") and cur:
            times[cur[1]] = commit_t.get(cur[0])
            cur = None
    return times


# ── 수집 ─────────────────────────────────────────────────────────────────────
def load_decisions(dec_dir):
    """ADR 본문을 번호로 모은다 — **보관함(`_archive/`)까지 같이 읽는다.**

    🔴 2026-10-02 신설. 쓰지 않는 결정을 `_archive/` 로 내리기 시작했는데, 여기는
       `os.listdir` 로 **한 층만** 보고 있었다. 그대로 옮겼으면 코드 주석이 인용한
       번호가 통째로 «없는 번호»가 되어 **하드 실패**한다 — 보관은 «결정이 사라지는
       것»이 아니라 «지금 길에서 내려오는 것»이고, 인용은 계속 닿아야 한다.
    🔴 보관된 번호도 **재사용 금지**다(ADR-0174: 필요한 건 최댓값이 아니라 유일성).
       여기서 같이 읽는 것이 그 유일성을 지키는 자리이기도 하다.
    """
    docs = {}
    if not os.path.isdir(dec_dir):
        return docs
    dirs = [dec_dir]
    arch = os.path.join(dec_dir, "_archive")
    if os.path.isdir(arch):
        dirs.append(arch)
    for d in dirs:
        for name in sorted(os.listdir(d)):
            m = re.match(r"(\d{4})-.*\.md$", name)
            if not m:
                continue
            p = os.path.join(d, name)
            with open(p, encoding="utf-8", errors="replace") as f:
                docs[m.group(1)] = {"path": p, "text": f.read().lower(), "mtime": None}
    return docs


def decision_mtimes(docs, rel_dir):
    """문서마다 «마지막으로 손댄 커밋» 시각. git log 한 번으로 전부 받는다."""
    out = sh(["git", "log", "--format=%x1e%ct", "--name-only", "--", rel_dir])
    seen = {}
    ts = None
    for ln in out.split("\n"):
        if ln.startswith("\x1e"):
            ts = int(ln[1:] or 0)
        elif ln.strip() and ts is not None:
            seen.setdefault(os.path.basename(ln.strip()), ts)
    for num, d in docs.items():
        d["mtime"] = seen.get(os.path.basename(d["path"]))


def collect_commits():
    out = sh(["git", "log", "--no-merges", "--format=%x1e%H%x1f%ct%x1f%B"])
    cites = []
    for rec in out.split("\x1e"):
        if not rec.strip():
            continue
        h, _, rest = rec.partition("\x1f")
        ct, _, body = rest.partition("\x1f")
        nums = sorted(set(ADR_RE.findall(body)))
        for n in nums:
            cites.append({
                "kind": "커밋", "adr": n, "where": h[:7],
                "when": int(ct or 0),
                "context": cite_context(body.strip(), n),
                "label": body.strip().split("\n")[0][:60],
            })
    return cites


def collect_files(paths):
    cites = []
    for p in paths:
        ext = os.path.splitext(p)[1].lower()
        if ext not in CODE_EXT:
            continue
        full = p if os.path.isabs(p) else os.path.join(ROOT, p)
        if not os.path.isfile(full):
            continue
        if ext == "" and not os.access(full, os.X_OK):
            continue
        try:
            with open(full, encoding="utf-8", errors="replace") as f:
                text = f.read()
        except OSError:
            continue
        blocks = comment_blocks(p, text)
        if not blocks:
            continue
        times = blame_times(p) if not os.path.isabs(p) else {}
        for line, ctx in blocks:
            for n in sorted(set(ADR_RE.findall(ctx))):
                cites.append({
                    "kind": "주석", "adr": n, "where": f"{p}:{line}",
                    "when": times.get(line),
                    "context": cite_context(ctx, n, subject_scopes_all=False),
                    "label": re.sub(r"^[#/*\s]+", "", ctx.split("\n")[0])[:60],
                })
    return cites


def tracked_files():
    raw = sh(["git", "ls-files", "-z"])
    return [p for p in raw.split("\0") if p]


# ── 판정 ─────────────────────────────────────────────────────────────────────
def judge(cites, docs):
    cand = set()
    for c in cites:
        cand |= key_tokens(c["context"])
    generic = generic_tokens(docs, cand)

    missing_doc, low, partial = [], [], []
    for c in cites:
        doc = docs.get(c["adr"])
        if doc is None:
            missing_doc.append(c)
            continue
        toks = key_tokens(c["context"], generic)
        if not toks:
            c["tokens"] = []
            continue
        absent = sorted(t for t in toks if not doc_has(doc["text"], t))
        present = sorted(t for t in toks if doc_has(doc["text"], t))
        c["absent"], c["present"] = absent, present
        c["stale"] = bool(
            doc["mtime"] and c["when"] and doc["mtime"] < c["when"]
        )
        if not absent:
            continue
        (low if not present else partial).append(c)
    return missing_doc, low, partial


ITEM_RE = re.compile(r"(?m)^\s*(?:[①②③④⑤⑥⑦⑧⑨⑩]|\d+[.)]\s)")


def bundled_commits():
    """🔴 근인 — **제목이 번호를 달았는데 항목이 여럿인 커밋.**

    묶으면 그중 하나가 받은 번호를 나머지가 빌려 쓴다. 실측 사례 ①의 근인이
    정확히 이것이다(`b30b69f` — 다섯 항목 중 ④만 ADR-0097 을 받았는데 ②에도 붙었다).
    낱말 대조와 달리 **의미 판정이 없어서 오탐이 거의 없다.**
    """
    out = sh(["git", "log", "--no-merges", "--format=%x1e%H%x1f%ct%x1f%B"])
    hits = []
    for rec in out.split("\x1e"):
        if not rec.strip():
            continue
        h, _, rest = rec.partition("\x1f")
        _ct, _, body = rest.partition("\x1f")
        subj = body.split("\n")[0]
        nums = sorted(set(ADR_RE.findall(subj)))
        items = len(ITEM_RE.findall(body))
        if nums and items >= 3:
            hits.append({"where": h[:7], "items": items,
                         "adrs": nums, "label": subj[:64]})
    return hits


def fmt(c, verbose=False):
    mark = " ⏱" if c.get("stale") else ""
    absent = ", ".join(c["absent"][:6])
    tail = f"  「{c['label']}」" if c["kind"] == "커밋" else ""
    line = f"  ADR-{c['adr']}  {c['kind']} {c['where']}{mark}  없는 낱말: {absent}{tail}"
    if verbose:
        ctx = " ".join(c["context"].split())[:200]
        line += f"\n           {ctx}"
    return line


def main():
    ap = argparse.ArgumentParser(description="ADR 인용이 그 내용을 담은 문서를 가리키는지 본다")
    ap.add_argument("--json", action="store_true")
    ap.add_argument("--verbose", action="store_true", help="인용 문맥까지 찍는다")
    ap.add_argument("--paths", nargs="*", default=None, help="이 파일들만 본다(시험용)")
    ap.add_argument("--decisions", default=None, help="ADR 폴더(시험용)")
    ap.add_argument("--no-commits", action="store_true")
    a = ap.parse_args()

    dec_dir = a.decisions or os.path.join(ROOT, "docs", "decisions")
    docs = load_decisions(dec_dir)
    if a.decisions is None:
        decision_mtimes(docs, "docs/decisions")

    cites = []
    bundled = []
    if not a.no_commits:
        cites += collect_commits()
        bundled = bundled_commits()
    cites += collect_files(a.paths if a.paths is not None else tracked_files())

    missing_doc, low, partial = judge(cites, docs)
    low.sort(key=lambda c: (c["adr"], c["kind"], c["where"]))
    partial.sort(key=lambda c: (c["adr"], c["kind"], c["where"]))

    if a.json:
        json.dump({"citations": cites, "missing_doc": missing_doc,
                   "low": low, "partial": partial, "bundled": bundled},
                  sys.stdout, ensure_ascii=False, default=str)
        print()
        return 1 if (missing_doc or not cites) else 0

    n_commit = sum(1 for c in cites if c["kind"] == "커밋")
    n_file = len(cites) - n_commit
    n_stale = sum(1 for c in cites if c.get("stale"))
    print("▶ 전수 수집")
    print(f"  커밋 인용 {n_commit}건 · 주석 인용 {n_file}건 · 결정 문서 {len(docs)}건")
    fail = False
    if not cites:
        print("  ✗ 인용을 한 건도 못 뽑았다 — 이 검사가 헛돌고 있다")
        fail = True

    print("\n▶ 🔴 없는 번호를 인용한다 — 하드 실패")
    if missing_doc:
        fail = True
        for c in missing_doc:
            print(f"  🔴 {c['kind']} {c['where']} → ADR-{c['adr']} 문서가 없다  「{c['label']}」")
    else:
        print("  ✓ 없음")

    print(f"\n▶ 🔶 묶은 커밋이 번호를 빌려준다 ({len(bundled)}건)")
    print("  제목이 번호를 달았는데 항목이 여럿이다 — 번호를 못 받은 항목이 그 번호를 물려받는다.")
    for b in bundled:
        print(f"  🔶 {b['where']}  항목 {b['items']}개 · 번호 {', '.join('ADR-' + x for x in b['adrs'])}")
        print(f"       「{b['label']}」")
    if not bundled:
        print("  ✓ 없음")

    print(f"\n▶ 🔺 신뢰 낮음 — 인용한 쪽 낱말이 그 문서에 하나도 없다 ({len(low)}건)")
    for c in low:
        print(fmt(c, a.verbose))
    if not low:
        print("  ✓ 없음")

    print(f"\n▶ 🔸 일부만 확인 — 낱말 일부가 그 문서에 없다 ({len(partial)}건)")
    for c in partial:
        print(fmt(c, a.verbose))
    if not partial:
        print("  ✓ 없음")

    print(f"\n  ⏱ = 그 문서가 인용보다 «먼저 굳었다» ({n_stale}건). 내용이 나중에 안 들어갔다는 신호다.")
    print(
        "\n🔴 근인은 대개 «묶은 커밋»이다 — 무관한 수정을 한 메시지에 담으면"
        "\n   그중 하나가 받은 번호를 나머지가 빌려 쓴다. 번호는 항목마다 단다."
        "\n   고치는 길은 둘: 인용을 지우거나, 그 내용을 문서에 적는다."
        "\n🔺·🔸 는 «틀렸다»가 아니라 «사람이 봐라»다 — 의미 판정은 기계가 못 한다."
    )
    if fail:
        print("\n❌ 하드 실패")
        return 1
    print("\n✅ 하드 실패 없음 (위 경고는 사람이 판단한다)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
