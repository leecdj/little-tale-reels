"""PreToolUse(Bash) 가드가 공유하는 «셸 명령 읽기» — 판정을 한 곳에 둔다.

🔴 왜 뺐나 (2026-08-26):
  `guard-git-staging.py` 가 이 파서를 들고 있었고, 새 가드
  (`guard-worktree-add.py`)가 같은 걸 또 필요로 했다. 복사하면 한쪽만 고치는 사고가
  난다 — CLAUDE.md §「세션이 여럿이다」 9 가 적어 둔 그 병이다
  («같은 병의 반쪽이 두 파일에 나뉘어 있어서 한 번 더 났다»).

🔴 그리고 §8 이 실측으로 적어 둔 함정을 여기서 같이 닫는다:
  전역 훅들이 `-C` 만 보고 **`cd <워크트리> && git ...` 표기를 놓쳐** 엉뚱한
  체크아웃을 읽고 있었다. 그래서 `cd` 도 따라간다 — 「안전한 척만 하는 가드는
  없는 가드보다 나쁘다」.
"""
import os
import shlex

SEPARATORS = {";", "&&", "||", "|", "&", "(", ")", "\n", ";;"}
# git 전역 옵션 중 «값을 하나 더 먹는» 것들 — 서브커맨드를 찾을 때 건너뛴다
GLOBAL_OPTS_WITH_VALUE = {"-C", "-c", "--git-dir", "--work-tree", "--namespace", "--exec-path"}


def tokenize(command):
    """`;` `&&` `|` 를 독립 토큰으로 끊어서 돌려준다. 못 읽으면 None."""
    try:
        lexer = shlex.shlex(command, posix=True, punctuation_chars=True)
        lexer.whitespace_split = True
        return list(lexer)
    except ValueError:
        return None


def segments(tokens):
    """구분자 기준으로 «명령 하나»씩 자른다."""
    out, cur = [], []
    for tok in tokens:
        if tok in SEPARATORS or (tok and set(tok) <= {";", "&", "|"}):
            out.append(cur)
            cur = []
        else:
            cur.append(tok)
    out.append(cur)
    return [s for s in out if s]


def parse_git(segment):
    """(서브커맨드, 뒤 인자들, -C 로 지정된 디렉터리) — git 명령이 아니면 (None, [], None)."""
    if not segment or os.path.basename(segment[0]) != "git":
        return None, [], None
    chdir, i = None, 1
    while i < len(segment):
        tok = segment[i]
        if tok in GLOBAL_OPTS_WITH_VALUE:
            if tok == "-C" and i + 1 < len(segment):
                chdir = segment[i + 1]
            i += 2
            continue
        if tok.startswith("-"):
            i += 1
            continue
        return tok, segment[i + 1:], chdir
    return None, [], chdir


def cd_target(segment):
    """`cd <어디>` 면 그 «어디». 아니면 None.

    🔴 §8 실측: `-C` 만 보는 가드는 `cd <워크트리> && git ...` 를 놓친다.
    """
    if not segment or segment[0] != "cd" or len(segment) < 2:
        return None
    for tok in segment[1:]:
        if not tok.startswith("-"):
            return tok
    return None


def walk(command, base_cwd):
    """명령을 왼쪽부터 훑으며 (서브커맨드, 인자들, 그 시점의 cwd) 를 낸다.

    `cd` 를 만나면 이후 명령의 cwd 가 바뀐다 — `A && B` 는 A 가 성공해야 B 가 돌지만,
    가드는 «돌 수도 있는 것»을 봐야 하므로 낙관적으로 따라간다.
    """
    tokens = tokenize(command)
    if tokens is None:
        return
    cwd = base_cwd
    for segment in segments(tokens):
        target = cd_target(segment)
        if target is not None:
            cwd = target if os.path.isabs(target) else os.path.normpath(os.path.join(cwd, target))
            continue
        sub, args, chdir = parse_git(segment)
        if sub is None:
            continue
        here = cwd
        if chdir:
            here = chdir if os.path.isabs(chdir) else os.path.normpath(os.path.join(cwd, chdir))
        yield sub, args, here
