#!/usr/bin/env bash
# check-harness.py 동작 검증
#
# 🔴 이 테스트가 증명해야 하는 것은 하나다: **2026-08-25 에 실제로 난 사고를 잡는가.**
#    「쓰는 쪽이 사라지고 주석만 남았는데 읽는 쪽은 그대로」 — 그게 통과하면 이 스크립트는
#    있으나 마나다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMPD="$(mktemp -d)"; trap 'rm -rf "$TMPD"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

echo "▶ 지금 레포는 통과해야 한다"
OUT="$(python3 scripts/check-harness.py 2>&1)"; RC=$?
t "전부 통과" "$OUT" "✅ 하네스 계약 통과"
t "exit 0" "$RC" "^0$"

echo "▶ 역할 판정 — 2026-08-25 사고 재현"
OUT="$(python3 - <<'PY'
import importlib.util, os, tempfile, sys
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
d = tempfile.mkdtemp()

def w(name, body):
    p = os.path.join(d, name)
    open(p, "w", encoding="utf-8").write(body)
    return p

# ① 사고 그대로 — 주석만 남고 쓰는 코드가 사라졌다
sick = w("sick.py", '''
# 🔴 쉼 기록(.gaps.json) — fit-to-voice.py 가 읽는다 (ADR-0057).
def bake():
    out = folder / "voice"
    return out
''')
print("SICK", ch._evidence(sick, "voice/.gaps.json", ch.WRITE_TOKENS))

# ② 고친 뒤 — 변수에 담아 나중에 쓴다 (이 레포의 흔한 꼴)
well = w("well.py", '''
def bake():
    _gp = out / ".gaps.json"
    _gp.write_text(json.dumps(_gaps))
''')
print("WELL", ch._evidence(well, "voice/.gaps.json", ch.WRITE_TOKENS))

# ③ 셸 → 파이썬 히어독 환경변수 전파 (gen-voice.sh 꼴)
shell = w("s.sh", '''
LEDGER="$DIR/voice/.lines.json"
LEDGER="$LEDGER" python3 -c '
p = os.environ["LEDGER"]
p.write(json.dumps(d))
'
''')
print("SHELL", ch._evidence(shell, "voice/.lines.json", ch.WRITE_TOKENS))

# ④ 전수 검사 안전성 — 한글 경로를 건너뛰는 꼴을 잡는가
import re
bad = 'for f in $(git ls-files); do echo "$f"; done'
print("SWEEP", any(re.search(p, bad) for p, _ in ch.SWEEP_BAD))
PY
)"
t "주석만 남으면 «안 쓴다»로 잡는다 (오늘의 사고)" "$OUT" "SICK None"
t "변수에 담아 쓰면 인정한다"                      "$OUT" "WELL [0-9]+"
t "셸→파이썬 환경변수 전파도 따라간다"             "$OUT" "SHELL [0-9]+"
t "git ls-files 루프를 잡는다"                     "$OUT" "SWEEP True"

echo "▶ 전수 목록이 한글 경로를 빠뜨리지 않는다"
OUT="$(python3 - <<'PY'
import importlib.util
spec = importlib.util.spec_from_file_location("rf", "scripts/_repo_files.py")
rf = importlib.util.module_from_spec(spec); spec.loader.exec_module(rf)
fs = rf.repo_files()
ko = [f for f in fs if any("가" <= c <= "힣" for c in f)]
import os
missing = [f for f in ko if not os.path.exists(os.path.join(rf.repo_root(), f))]
print("KO", len(ko), "MISSING", len(missing))
print("WT", sum(1 for f in fs if f.startswith(".claude/worktrees/")))
PY
)"
t "한글 경로가 목록에 있다"           "$OUT" "KO [1-9][0-9]*"
t "그 경로가 전부 실제로 존재한다"    "$OUT" "MISSING 0"
t "워크트리는 빠진다"                 "$OUT" "WT 0"

echo "▶ ADR 번호 발급 — 커밋 전에도 안 겹치는가"
# 🔴 2026-08-25 18:00 실측: branch-start.sh 를 만든 **당일**에 두 세션이 둘 다 0066 을
#    받았다. 둘 다 아직 커밋을 안 했으니 `git log --all` 에 안 보였다. 각자 ADR 파일을
#    쓴 시각 차이는 41초 — 커밋을 기다리면 이미 늦는다.
RESV="$(git rev-parse --git-common-dir)/adr-reserved"; mkdir -p "$RESV"
# 🔴 `source <(...)` 는 bash 에서 함수가 안 잡힌다(zsh 에선 된다) — 임시 파일로 소싱한다
NA="$TMPD/next_adr.sh"; sed -n '/^next_adr() {/,/^}/p' scripts/branch-start.sh > "$NA"; . "$NA"
BEFORE="$(next_adr)"
printf 'test\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$RESV/9998"
AFTER="$(next_adr)"
rm -f "$RESV/9998"
t "예약된 번호를 피한다 (커밋 전이어도)" "$AFTER" "^9999$"
t "예약을 지우면 되돌아온다"             "$(next_adr)" "^$BEFORE$"

# 다른 워크트리의 **미커밋** ADR 파일도 봐야 한다 — 예약을 안 거친 손 작업이 그렇다
WTA="$(git worktree list --porcelain | sed -n 's#^worktree ##p' | head -1)"
t "워크트리 목록을 훑는다" "$(sed -n '/^next_adr() {/,/^}/p' scripts/branch-start.sh)" "git worktree list"

echo "▶ 이름 계약 — 오늘의 사고를 재현해 잡는가"
# 🔴 2026-08-25 실측 재현: 병합이 `brTitle` **정의만** 지우고 호출 2개를 남겼다.
#    `node --check` 는 통과시켰고 픽셀 게이트는 「빈 프레임」이라고만 했다 —
#    커버가 12KB 백지로 나갔고, 사람이 굽고 눈으로 봐서야 찾았다.
CP="$TMPD/tpl.html"
printf '<style>a{width:var(--x);}</style>\n<script>\nconst ttl = brTitle(t);\n</script>\n' > "$CP"
OUT="$(python3 - "$CP" <<'PYEOF'
import importlib.util, re, sys
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
raw = open(sys.argv[1], encoding="utf-8").read()
src = "\n".join(re.findall(r"<script[^>]*>(.*?)</script>", raw, re.S | re.I))
called = set(re.findall(r"\b([a-z_]\w{2,})\s*\(", src))
missing = [n for n in called if n not in ch.JS_GLOBALS
           and not re.search(rf"(function\s+{n}\b|\b(const|let|var)\s+{n}\s*=)", src)]
print("MISSING", ",".join(sorted(missing)) or "none")
print("CSS", "var" in called)
PYEOF
)"
t "정의 없는 호출을 잡는다 (brTitle)"      "$OUT" "MISSING brTitle"
t "CSS 함수는 안 잡는다 (style 은 안 본다)" "$OUT" "CSS False"

echo "▶ ⑤ 합성 경로 계약 — 2026-08-29 사고를 재현해 잡는가"
# 🔴 재현할 사고: `recompose-reel.sh` ⑦ 이 v1(compose-reel.sh)을 불렀다. v1 은
#    `cuts[].clipTail` 을 모르므로 «피하려던 구간»이 다시 화면에 나왔고 **스크립트는
#    성공으로 끝났다.** 이 검사가 그걸 못 잡으면 있으나 마나다 (ADR-0138).
#    진짜 파일을 얕게 복제한 모래상자에 «사고»만 심는다 — 경로 구조가 그대로여야 성립한다.
OUT="$(python3 - <<'CHAIN'
import importlib.util, os, shutil, tempfile
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)

def sandbox():
    d = tempfile.mkdtemp()
    os.makedirs(d + "/scripts")
    os.makedirs(d + "/.claude/skills/make-reel")
    for f in set(ch.COMPOSE_CHAIN["steps"]) | {"recompose-reel.sh"}:
        shutil.copy("scripts/" + f, d + "/scripts/" + f)
    shutil.copy(".claude/skills/make-reel/SKILL.md",
                d + "/.claude/skills/make-reel/SKILL.md")
    return d

def run(d):
    f, n = [], []
    ch.check_compose_chain(d, f, n)
    return " ".join(f)

print("CLEAN", run(sandbox()) or "none")

# ① 옛 합성기가 경로로 돌아온다 = 대본을 굽는 합성기가 둘이 된다
d = sandbox()
open(d + "/scripts/compose-reel.sh", "w").write('SRC="$DIR/storyboard.json"')
print("TWO", "합성기가" in run(d))

# ② 재합성이 커버를 안 붙인다 (2026-08-29 까지의 실제 상태)
d = sandbox()
p = d + "/scripts/recompose-reel.sh"
open(p, "w").write(open(p, encoding="utf-8").read().replace("prepend-cover.sh", "cover-x.sh"))
print("NOCOVER", "prepend-cover.sh" in run(d))

# ③ 합성 전용 필드를 합성기가 더 이상 안 읽는다 (clipTail 이 사라진 자리)
d = sandbox()
p = d + "/scripts/compose-reel-v2.sh"
open(p, "w").write(open(p, encoding="utf-8").read().replace("clipTail", "tailOfClip"))
print("FIELD", "clipTail(" in run(d))

# ④ 무자막 합성기(cuts.json)는 «둘째 합성기»로 안 세어진다 — 다른 포맷이다
d = sandbox()
shutil.copy("scripts/compose-silent-reel.sh", d + "/scripts/compose-silent-reel.sh")
print("SILENT", run(d) or "none")
CHAIN
)"
t "지금 체인은 통과한다"                          "$OUT" "CLEAN none"
t "합성기가 둘이 되면 잡는다 (v1 이 돌아온 자리)" "$OUT" "TWO True"
t "재합성이 커버를 빠뜨리면 잡는다"               "$OUT" "NOCOVER True"
t "합성 전용 필드가 안 읽히면 잡는다 (clipTail)"  "$OUT" "FIELD True"
t "무자막 합성기는 둘째로 안 센다 (cuts.json)"    "$OUT" "SILENT none"

[ "$FAIL" = "0" ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
