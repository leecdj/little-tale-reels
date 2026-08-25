#!/usr/bin/env python3
"""추적 파일 목록을 «빠짐없이» 준다 — 전수 검사가 조용히 건너뛰는 걸 막는다.

🔴 왜 있나 (2026-08-25 실측):
   `for f in $(git ls-files)` 로 전수 검사를 돌렸는데, git 이 한글 경로를
   `"output/drafts/2026-08-17-\\352\\261\\260..."` 로 **이스케이프해서** 내보낸다.
   그 문자열은 실제 파일이 아니므로 `[ -f "$f" ]` 가 거짓이 되고 루프가 **조용히
   건너뛴다.** 그리고 같은 목록을 쓴 검증이 「잔여 0건 ✓」이라고 **거짓 보고**했다.
   실제로는 2파일이 안 고쳐진 채 남아 있었다 (ADR 번호 이관 중).

   이 레포는 편 폴더가 **전부 한글**이다. 그래서 이 병은 «가끔»이 아니라 «항상»이다.

🔴 두 번째 병 — `cd <한글경로>` 가 깨져 산출물이 레포 루트에 떨어진다(2026-08-25,
   `.accept` 4개). 그래서 여기서 주는 경로는 **항상 절대경로로 쓸 수 있게** 한다:
   `repo_files(absolute=True)`. 스크립트는 `cd` 하지 말고 절대경로를 쓴다.

쓰는 법:
    from _repo_files import repo_files
    for p in repo_files():            # 레포 루트 기준 상대경로 (NFC 정규화)
        ...
    repo_files(absolute=True)         # 절대경로
    repo_files(under="scripts")       # 하위 경로만

CLI:
    python3 scripts/_repo_files.py [--absolute] [--under PATH]
"""
import os
import subprocess
import sys
import unicodedata

# 워크트리·다른 브랜치 체크아웃은 «이 브랜치의 파일»이 아니다. 전수 검사에서 뺀다.
EXCLUDE_PREFIXES = (".claude/worktrees/",)


def repo_root():
    return subprocess.run(["git", "rev-parse", "--show-toplevel"],
                          capture_output=True, text=True, check=True).stdout.strip()


def repo_files(under=None, absolute=False, include_worktrees=False):
    """추적 파일 목록. `-z` 로 받으므로 이스케이프도 개행도 안 깨진다."""
    root = repo_root()
    cmd = ["git", "-C", root, "ls-files", "-z"]
    if under:
        cmd.append(under)
    out = subprocess.run(cmd, capture_output=True, check=True).stdout
    files = []
    for raw in out.split(b"\0"):
        if not raw:
            continue
        # 🔴 NFC 로 맞춘다 — macOS 파일시스템은 NFD 로 주고 git 은 NFC 로 저장한다.
        #    안 맞추면 «같은 이름»이 문자열 비교에서 다르게 나온다.
        p = unicodedata.normalize("NFC", raw.decode("utf-8", "surrogateescape"))
        if not include_worktrees and p.startswith(EXCLUDE_PREFIXES):
            continue
        files.append(os.path.join(root, p) if absolute else p)
    return files


if __name__ == "__main__":
    args = sys.argv[1:]
    absolute = "--absolute" in args
    under = None
    if "--under" in args:
        under = args[args.index("--under") + 1]
    for p in repo_files(under=under, absolute=absolute):
        print(p)
