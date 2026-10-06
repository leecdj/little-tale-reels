#!/usr/bin/env python3
"""ADR 경로 링크를 실존 파일로 다시 잇는다 — 보관함으로 내린 번호를 쫓아간다.

🔴 왜 있나 (2026-10-05 · ADR-0634): 10-02 에 78편을 `_archive/` 로 내렸을 때 **경로 링크는
   아무도 안 고쳤다** — 실측 1,255곳 중 652곳이 없는 파일을 가리킨 채 사흘을 지났고 어떤
   검사기도 안 울렸다. 번호 인용(`ADR-0634`)은 `check-adr-citations` 가 보관함까지 읽어
   멀쩡했지만, 사람이 클릭하는 **경로**는 다른 자다. 이 스크립트가 고치고, `check-harness`
   C21 이 같은 `scan()` 으로 지킨다(자는 한 곳에).

판정은 **번호**로 한다 — 슬러그가 아니라(파일명이 바뀐 자리도 낫는다). 같은 번호가 본 폴더와
보관함에 둘 있으면(C7 이 잡는 사고) 고르지 않고 알린다.
🔴 `docs/decisions` 아래로 **풀리는** 링크만 본다 — `specs/2026-09-03-x.md` 같은 날짜 파일명도
   `\\d{4}-` 로 시작해 겉이 같다. 링크 글자가 아니라 «어디로 풀리나»(상위 폴더)로 가른다.
🔴 **코드 울타리(```) 안은 안 본다.** 거기 있는 링크는 사람이 클릭하는 길이 아니라 계획서·문서의
   **픽스처 문자열**이다. 실측(2026-10-05): 첫 실행이 이 계획서의 시험 픽스처를 고쳐 놨고,
   그 줄은 «없는 파일을 가리켜야» 시험이 성립하는 줄이었다 — 고치면 시험이 거짓 초록이 된다.

사용법:
  python3 scripts/adr-relink.py            # **세기만** 한다 · 깨진 곳을 나열 · 있으면 exit 1
  python3 scripts/adr-relink.py --fix      # 실제로 고친다 · 못 고친 곳 있으면 exit 1
  python3 scripts/adr-relink.py --root DIR # 시험용 뿌리 (레포 밖이면 os.walk 로 .md 를 모은다)
"""
import argparse
import glob
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEC = os.path.join("docs", "decisions")
# ]( 접두어 NNNN-슬러그.md [#앵커] )
LINK = re.compile(r"(\]\()([^)\s#]*?)(\d{4})-([A-Za-z0-9._-]+?\.md)((?:#[^)\s]*)?\))")


# ``` 또는 ~~~ 로 여닫는 울타리 (앞에 공백 들여쓰기 허용)
FENCE = re.compile("^[ \t]*(`{3,}|~{3,})")


def fenced_lines(text):
    """울타리 «안»인 줄 번호(1-based) 집합. 여는 표식과 닫는 표식 줄도 안으로 센다."""
    inside, marker, out = False, "", set()
    for i, ln in enumerate(text.split("\n"), 1):
        m = FENCE.match(ln)
        if m and not inside:
            inside, marker = True, m.group(1)[0]
            out.add(i)
        elif m and inside and m.group(1)[0] == marker:
            inside = False
            out.add(i)
        elif inside:
            out.add(i)
    return out


def adr_index(root):
    """번호 → [레포 상대경로…] · 파일명 → [레포 상대경로…]. 본 폴더와 보관함을 같이 센다."""
    idx, by_name = {}, {}
    for d in (DEC, os.path.join(DEC, "_archive")):
        for p in glob.glob(os.path.join(root, d, "[0-9][0-9][0-9][0-9]-*.md")):
            rel = os.path.relpath(p, root)
            idx.setdefault(os.path.basename(p)[:4], []).append(rel)
            by_name.setdefault(os.path.basename(p), []).append(rel)
    return idx, by_name


# 🔴 **`.md` 만 보면 코드 주석의 ADR 링크가 영구히 안 보인다** (2026-10-06 실측):
#    `band-shift.py`·`ship-check.sh`·`storyboard.json` 등 **8곳**이 깨진 채 C21 의 「전수 실존 ✓」을
#    받고 있었고, 그중 셋은 바로 앞 보관이 깨뜨린 것이었다. 자가 보는 범위가 좁으면
#    «막는 게이트»가 «헛도는 게이트»가 된다(CLAUDE.md §11).
LINK_EXT = (".md", ".py", ".sh", ".bash", ".js", ".mjs", ".ts", ".json", ".html", ".css", ".txt")
# 🔴 **짝 시험과 이 묶음의 소스는 안 본다** — 다섯 번째 자기참조다(2026-10-06).
#    `.sh` 를 읽기 시작하자 이 스크립트가 **자기 짝 시험의 픽스처 문자열 셋**을 고쳐 놨다.
#    그 줄들은 「없는 파일을 가리켜야」 시험이 성립하는 줄이라, 고쳐지면 **거짓 초록**이 된다.
#    울타리 가드(```)는 `.md` 에서만 도니 코드 파일엔 다른 자가 필요하다.
SELF_EXEMPT = ("adr-relink.py", "adr-archive.py", "adr-inventory.py")


def is_self(p):
    b = os.path.basename(p)
    return b.endswith(".test.sh") or b in SELF_EXEMPT


def link_files(root):
    if os.path.realpath(root) == os.path.realpath(ROOT):
        from _repo_files import repo_files
        return [p for p in repo_files() if p.endswith(LINK_EXT) and not is_self(p)]
    out = []
    for dp, dn, fn in os.walk(root):
        dn[:] = [d for d in dn if d != ".git"]
        out += [os.path.relpath(os.path.join(dp, f), root)
                for f in fn if f.endswith(LINK_EXT) and not is_self(f)]
    return sorted(out)


def scan(root, fix):
    """(broken, fixed, touched). broken = [(src, lineno, link)] — fix=False 면 고칠 수 있는 것도 broken 이다."""
    idx, by_name = adr_index(root)
    broken, fixed, touched = [], 0, 0
    for src in link_files(root):
        ap = os.path.join(root, src)
        try:
            with open(ap, encoding="utf-8") as f:
                text = f.read()
        except (OSError, UnicodeDecodeError):
            continue
        srcdir = os.path.dirname(src)
        state = {"fixed": 0}
        fenced = fenced_lines(text) if src.endswith(".md") else frozenset()

        def sub(m):
            if text.count("\n", 0, m.start()) + 1 in fenced:
                return m.group(0)                        # 코드 울타리 안 — 클릭하는 링크가 아니다
            path = m.group(2) + m.group(3) + "-" + m.group(4)
            tgt = os.path.normpath(os.path.join(srcdir, path))
            under = tgt == DEC or tgt.startswith(DEC + os.sep)
            if os.path.exists(os.path.join(root, tgt)):
                return m.group(0)                        # 산 링크
            base = m.group(3) + "-" + m.group(4)
            if not under:
                # 🔴 **파일이 한 단 깊어지면 그 안의 ADR 링크는 docs/decisions 아래로 안 풀린다** —
                #    가드가 깨지는 바로 그 순간 눈을 감는다(2026-10-06 실측: 감사 리포트를
                #    보관함으로 옮기자 `../decisions/…` 가 `docs/audits/decisions/…` 가 됐다).
                #    그렇다고 «4자리로 시작하는 깨진 링크»를 다 집으면 날짜 파일명
                #    (`specs/2026-02-02-nope.md`)을 ADR 로 가로챈다. 안전한 자는 하나다 —
                #    **파일명이 실존 ADR 과 글자까지 같을 때만** 쫓아간다.
                if base not in by_name:
                    return m.group(0)
            lineno = text.count("\n", 0, m.start()) + 1
            cands = idx.get(m.group(3), []) if under else by_name.get(base, [])
            if len(cands) != 1 or not fix:
                broken.append((src, lineno, path))
                return m.group(0)
            new = os.path.relpath(cands[0], srcdir or ".").replace(os.sep, "/")
            state["fixed"] += 1
            return m.group(1) + new + m.group(5)

        out = LINK.sub(sub, text)
        if fix and state["fixed"]:
            with open(ap, "w", encoding="utf-8") as f:
                f.write(out)
            fixed += state["fixed"]
            touched += 1
    return broken, fixed, touched


def main():
    ap = argparse.ArgumentParser()
    # 🔴 **기본은 «세기»다 — 쓰려면 `--fix` 를 명시한다** (2026-10-06).
    #    C21 의 처방이 「`adr-relink.py` 로 고친다」였는데 그 명령이 **레포 전체를 다시 쓰므로**
    #    남의 미커밋 파일까지 고친다(CLAUDE.md §2 위반). 상태만 보려고 친 한 줄이 185파일을
    #    고치는 자리이기도 했다. `--check` 는 옛 이름으로 남겨 둔다.
    ap.add_argument("--fix", action="store_true", help="실제로 고친다 (기본은 세기만)")
    ap.add_argument("--check", action="store_true", help="(기본과 같다 · 옛 이름)")
    ap.add_argument("--root", default=ROOT)
    a = ap.parse_args()
    broken, fixed, touched = scan(a.root, fix=a.fix)
    for s, ln, p in broken:
        print(f"  ✗ {s}:{ln} → {p}")
    if not a.fix:
        print(f"ADR 경로 링크 — 깨진 곳 {len(broken)}"
              + ("  (고치려면 --fix)" if broken else ""))
    else:
        print(f"고친 링크 {fixed} · 파일 {touched} · 못 고친 곳 {len(broken)} (번호 파일이 없거나 둘)")
    sys.exit(1 if broken else 0)


if __name__ == "__main__":
    main()
