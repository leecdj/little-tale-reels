#!/usr/bin/env bash
# check-harness.py 동작 검증
#
# 🔴 이 테스트가 증명해야 하는 것은 하나다: **2026-08-25 에 실제로 난 사고를 잡는가.**
#    「쓰는 쪽이 사라지고 주석만 남았는데 읽는 쪽은 그대로」 — 그게 통과하면 이 스크립트는
#    있으나 마나다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
# 🔴 치우는 자리는 **한 곳**이다 — `trap ... EXIT` 은 스택이 아니라 한 칸이라, 뒤에서
#    다시 걸면 앞의 것이 조용히 **날아간다.** 2026-10-05 까지 이 파일이 그 꼴이었다:
#    C9 가 `trap 'rm -rf "$ORPH"'` 로 이 줄을 덮고, C8-b 가 또 덮고, 끝에 `trap - EXIT`
#    으로 **통째로 지워서** `$TMPD`·`$ORPH` 가 매 실행 남았다. 임시 폴더는 전부 `$TMPD`
#    밑에 파고 트랩은 이 줄 하나만 둔다.
TMPD="$(mktemp -d)"; trap 'rm -rf "$TMPD"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

echo "▶ 지금 레포는 통과해야 한다"
OUT="$(python3 scripts/check-harness.py 2>&1)"; RC=$?
t "전부 통과" "$OUT" "✅ 하네스 계약 통과"
t "C21 ADR 경로 링크 전수 실존" "$OUT" "ADR 경로 링크 — 전수 실존"
t "C22 보관함 프런트매터 완결" "$OUT" "보관함 프런트매터"
t "C7 부분 갈음은 partially-superseded-by 로 짝이 선다" "$OUT" "갈음 사슬"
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
# 🔴 라벨의 «C1»·«C3» 리터럴은 장식이 아니라 **측정 등록**이다 (2026-09-01 · P1 게이트
#    감사 §3-④). 이 시험은 규칙을 행위 단위(헬퍼 직접 호출)로 재므로 단언 문구에 규칙
#    번호가 없고, C5 의 문구 매칭 규약은 그걸 «안 잰다»로 세었다. 스킵 목록(자기 예외)
#    대신 라벨에 번호를 박는다 — 예외는 «안전한 척하는 가드»의 씨앗이다 (CLAUDE.md §8).
t "C1 주석만 남으면 «안 쓴다»로 잡는다 (오늘의 사고)" "$OUT" "SICK None"
t "C1 변수에 담아 쓰면 인정한다"                      "$OUT" "WELL [0-9]+"
t "C1 셸→파이썬 환경변수 전파도 따라간다"             "$OUT" "SHELL [0-9]+"
t "C3 git ls-files 루프를 잡는다"                     "$OUT" "SWEEP True"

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
# 🔴 2026-09-02: 발급이 `branch-start.sh:next_adr()` 에서 `_adr_number.sh` 로 옮겼다
#    (ADR-0174). 이 시험은 **옮긴 걸 몰라서 sed 가 빈 문자열을 뽑고 있었다** — 두 항목이
#    「받음: ''」로 조용히 죽어 있었다. CLAUDE.md §9 가 부르는 그 병이고, 발급 겹침을
#    막으려고 세운 시험이 정작 발급을 안 재고 있었다.
RESV="$(git rev-parse --git-common-dir)/adr-reserved"; mkdir -p "$RESV"
. scripts/_adr_number.sh
BEFORE="$(lt_adr_known_max)"
printf 'test\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$RESV/9998"
AFTER="$(lt_adr_known_max)"
rm -f "$RESV/9998"
t "예약된 번호를 피한다 (커밋 전이어도)" "$AFTER" "^9998$"
t "예약을 지우면 되돌아온다"             "$(lt_adr_known_max)" "^$BEFORE$"
# 다른 워크트리의 **미커밋** ADR 파일도 봐야 한다 — 예약을 안 거친 손 작업이 그렇다
t "워크트리 목록을 훑는다" "$(cat scripts/_adr_number.sh)" "git worktree list"
t "원격 예약도 본다 (안 밀린 브랜치)"     "$(cat scripts/_adr_number.sh)" "refs/adr-claims"

echo "▶ 규칙 번호 발급 — ADR 과 같은 자리에 같은 장치가 있는가 (ADR-0193)"
# 🔴 2026-09-02 실측: ADR 은 «받는데» 규칙 번호는 아직 «세고» 있었다. 그래서 S73·S74 가
#    각각 두 규칙이 됐고, 8월엔 S61 이 같은 병을 앓았다.
. scripts/_rule_number.sh
RRESV="$(lt_rule_resv_dir)"; mkdir -p "$RRESV"
RBEFORE="$(lt_rule_known_max S)"
printf 'test\t%s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" > "$RRESV/S-997"
RAFTER="$(lt_rule_known_max S)"
rm -f "$RRESV/S-997"
t "규칙: 예약된 번호를 센다 (커밋 전이어도)" "$RAFTER" "^997$"
t "규칙: 예약을 지우면 되돌아온다"           "$(lt_rule_known_max S)" "^$RBEFORE$"
t "규칙: 지금 검사기의 최댓값을 읽는다"      "$RBEFORE" "^[1-9][0-9]"
# 🔴 옛 판은 `git show` 를 grep 했는데, 훑기가 `git grep` 한 번으로 바뀌자 빨개졌다
#    (2026-09-30 · ADR-0562). «문자열이 있나»를 재는 시험은 구현을 바꾸면 거짓 반려를 낸다 —
#    여기서는 «안 머지된 브랜치 끝과 **문서 원장**을 보는가»를 잰다.
t "규칙: 안 머지된 브랜치 끝을 본다"         "$(cat scripts/_rule_number.sh)" "no-merged"
t "규칙: 문서 원장도 본다 (ADR-0562)"        "$(cat scripts/_rule_number.sh)" "_LT_RULE_DOC_DIR"
t "규칙: 원격 예약도 본다"                   "$(cat scripts/_rule_number.sh)" "refs/rule-claims"
t "규칙: 모르는 접두어는 거부한다"           "$(lt_rule_claim ZZ test 2>&1)" "모르는 접두어"
t "규칙: 접두어↔검사기 표가 대본을 안다"     "$(lt_rule_file S)" "check-storyboard.py"

echo "▶ C19 예약 원장 ↔ 실물 — 2026-09-30 사고를 재현해 잡는가 (ADR-0562)"
# 🔴 그날 `rule-claim.sh C` 가 C13·C14 를 내줬다. 둘 다 `docs/SCORECARD.md` 가 이미 쓰는
#    번호인데 예약 ref 는 C14 까지였고, 발급기는 **뒤처진 쪽**을 보고 셌다.
#    여기서는 예약을 «C14 까지»로 되돌려 놓고 C19 가 빨개지는지 본다.
OUT="$(python3 - <<'PY'
import importlib.util, re
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)

# ① 뽑개 — 문서 원장 «정의 행»만 센다
print("ROW", ch._DOC_RULE_ROW.match("| **C18** | `HYPOTHESIS` | 저장 |").group(1))
print("CITE", ch._DOC_RULE_ROW.match("C12·C14 는 팔로우를 키운다") is None)
# ② 접두어를 주고 물어야 R11-21 이 안 헷갈린다
print("NS11", ch._ns_num("R11-21", "R11"), ch._ns_num("R11-21", "R"))
# ③ 실물은 SCORECARD 의 C18 을 안다
real = ch._rule_real_max(ch.repo_root())
print("REAL", real["C"] >= 18, real["K"] >= 85)
# ④ 예약이 C14 에서 멈춰 있으면 — 그날 상태 — 빨개져야 한다
ch._rule_claimed_max = lambda: {ns: (14 if ns == "C" else 999) for ns in ch._RULE_NS}
fails, notes = [], []
ch.check_rule_ledger(ch.repo_root(), fails, notes)
print("BEHIND", [f[:60] for f in fails if f.startswith("C19")])
# ⑤ 원격을 못 읽으면 막지 않는다 — 번호를 못 받아 손으로 세는 게 더 나쁘다
ch._rule_claimed_max = lambda: None
fails, notes = [], []
ch.check_rule_ledger(ch.repo_root(), fails, notes)
print("OFFLINE", len(fails), "|".join(notes))
PY
)"
t "C19: 표 첫 칸 «| **C18** |» 을 정의로 읽는다" "$OUT" "ROW C18"
t "C19: 본문 인용은 정의가 아니다"               "$OUT" "CITE True"
t "C19: R11-21 은 R11 의 21 이다 (R 의 11 이 아니라)" "$OUT" "NS11 21 None"
t "C19: 실물이 SCORECARD·검사기를 다 읽는다"     "$OUT" "REAL True True"
# 🔴 «실물 C18» 로 박아 뒀더니 C20 을 받는 순간 이 시험이 깨졌다 — 시험이 «움직이는 값»에
#    묶여 있었다. C19 가 재는 것은 «뒤처짐»이지 특정 번호가 아니다.
t "C19: 예약이 C14 에서 멈추면 반려한다"         "$OUT" "BEHIND.*C19.*«C».*예약 C14 / 실물 C[0-9]+"
t "C19: 오프라인이면 막지 않고 말한다"           "$OUT" "OFFLINE 0 .*오프라인"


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
t "C4 정의 없는 호출을 잡는다 (brTitle)"      "$OUT" "MISSING brTitle"
t "C4 CSS 함수는 안 잡는다 (style 은 안 본다)" "$OUT" "CSS False"

echo "▶ ⑤ 규칙 계약 — 검사기가 내는 문구 ↔ 시험이 단언하는 문구"
# 🔴 2026-08-27~29 에 **세 번** 난 병을 재현한다. 셋 다 «규칙을 바꾸면서 그 규칙의 시험을
#    안 옮긴» 것이고, 셋 다 사람이 빨간 줄을 보고서야 알았다. 아래 픽스처는 그 셋의
#    **모양**을 그대로 베낀다 — 규칙 번호만 Z 로 바꿨다.
#
#    · ADR-0119 — S61 을 「예고 요구」에서 「예고 금지」로 반전, 시험은 그대로
#
#    · ADR-0129 — S68 문구를 「따옴표」에서 「작은따옴표」로 좁힘, 시험은 그대로
#
#    · 커밋 0628760 — check-fonts.py 를 갈랐는데 check-fonts.test.sh 를 안 만짐
#
# 🔴 픽스처를 `$( … )` **밖**에서 굽는다. 안에서 구우면 bash 가 닫는 괄호를 찾느라
#    히어독 본문의 괄호까지 세다가 파일 전체가 파스 에러로 죽는다(2026-08-29 실측).

# 🔴 독스트링에 낡은 문구를 **일부러** 심는다 — 독스트링은 «내는 문구»가 아니다.
#    여기를 세면 폐지된 규칙을 설명만 남겨 둔 검사기가 전부 초록이 된다.
cat > "$TMPD/fake.py" <<'FAKE_PY'
"""가짜 검사기.

   Z9 예고 컷이 없다 — 옛 규칙 설명이 독스트링에 남아 있다.
"""
def go(err, n, kind, off):
    err.append(f"Z9 컷{n} 이 예고 컷(rpeek)이다 — 연구 예고는 뺀다")
    err.append(f"Z8 {kind} 자막 {off}장이 다른 서체로 보입니다")
    err.append("Z7 아무도 안 재는 규칙이다")
FAKE_PY

# 🔴 자리마다 한 줄씩 — 규칙 문구가 **셋째 인자에만 있는 게 아니다.** ⑥⑦이 그 자리고,
#    둘 다 2026-08-29 에 첫 판이 놓쳤다. ⑧은 반대 방향 — 픽스처 «값»은 문구가 아니다.
#
#    · ⑥ 은 S68 단언이 서 있던 자리다 (헬퍼의 grep 패턴)
#
#    · ⑦ 은 두 번째 S61 단언이 서 있던 자리다 (따옴표로 이어진 줄의 끝)
cat > "$TMPD/fake.test.sh" <<'FAKE_SH'
t "①반전된 규칙을 안 따라감"   "$o" "Z9 예고 컷이 없다"
t "②좁아진 문구를 안 따라감"   "$o" "Z8 자막 4장이 다른 서체로 보입니다"
t "③맞는 단언"                 "$o" "Z9 컷3 이 예고 컷"
t "④홀을 건너뛰는 맞는 단언"   "$o" "Z8 연기 자막 4장이 다른 서체로 보입니다"
t "⑤규칙번호로 안 시작하면 안 본다" "$o" "계약 통과"
t "⑥헬퍼의 grep 패턴도 본다" "$(cnt 'Z9 헬퍼가 재는 없는 문구' "$o")" "^1$"
t "⑦따옴표로 이어지는 줄" "$(run "$(mk x 'y=1
z=2' )")" "Z9 이어진 줄의 없는 문구"
python3 - <<'PY'
d = {"pillar": "Z9 히어독 값은 문구가 아니다"}
PY
FAKE_SH

OUT="$(python3 - "$TMPD" <<'RC_EOF'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
d = sys.argv[1]
py, sh = os.path.join(d, "fake.py"), os.path.join(d, "fake.test.sh")
stale = ch.stale_assertions(sh, py)
print("STALE", "|".join(sorted(pat for _, pat, _ in stale)) or "none")
print("NSTALE", len(stale))
print("EMITTED", ",".join(sorted(ch.emitted_rules(py))))
print("UNTESTED", ",".join(sorted(ch.untested_rules(py, [sh]))))

# 🔴 짝 시험이 **아예 없는** 검사기 — 「어느 .test.sh 도 안 잰다」만 보면 이게 안 보인다.
#    규칙 번호는 검사기끼리 겹치므로(G1 이 score-rules.test.sh 에도 있다) 남의 파일이
#    내 규칙을 재는 것처럼 보인다. 실측: check-cardnews-reel.py 는 짝 시험이 없는데
#    G1~G3 이 그 겹침에 가려 3개만 보고됐다.
open(os.path.join(d, "orphan.py"), "w", encoding="utf-8").write(
    'def go(err):\n'
    '    err.append("Y1 짝 시험이 없는 규칙이다")\n'
    '    err.append("Y2 이것도 마찬가지다")\n')
orph = ch.unpaired_rule_checkers([os.path.join(d, "orphan.py"), py])
print("ORPHAN", ",".join(sorted(os.path.basename(k) for k in orph)))
print("ORPHANRULES", ",".join(sorted(orph.get(os.path.join(d, "orphan.py"), {}))))
RC_EOF
)"
t "C5 ①반전된 규칙(S61 꼴)을 잡는다"        "$OUT" "STALE.*Z9 예고 컷이 없다"
t "C5 ②좁아진 문구(F2 꼴)를 잡는다"          "$OUT" "STALE.*Z8 자막 4장이 다른 서체로"
t "⑥헬퍼의 grep 패턴(S68 꼴)도 잡는다"    "$OUT" "STALE.*Z9 헬퍼가 재는 없는 문구"
t "⑦따옴표로 이어진 줄(S61 꼴)도 잡는다"  "$OUT" "STALE.*Z9 이어진 줄의 없는 문구"
t "③④맞는 단언과 ⑧히어독 값은 안 잡는다" "$OUT" "^NSTALE 4$"
t "검사기가 내는 규칙을 전부 센다"        "$OUT" "EMITTED Z7,Z8,Z9"
t "아무 시험도 안 재는 규칙을 잡는다"      "$OUT" "UNTESTED Z7"
t "짝 시험이 아예 없는 검사기를 잡는다"    "$OUT" "^ORPHAN orphan.py$"
t "그 검사기의 규칙을 전부 센다"          "$OUT" "ORPHANRULES Y1,Y2"

# 🔴 부정 헬퍼는 이름이 **둘**이다 — `tn` 77곳 · `nt` 6곳 (2026-10-05 실측).
#    첫 판은 `n?t` 라 `tn` 을 **못 알아봤고**, 그래서 `tn` 줄에서 둘이 한꺼번에 샜다:
#      ⓐ 「안 나와야 한다」 건너뛰기가 안 걸린다 (부정 단언이 전부 오탐 후보가 된다)
#      ⓑ 「첫 큰따옴표 덩이 = 시험 이름」 pop 이 안 돈다 → **제목**이 패턴으로 읽힌다
#    그래서 `tn "S130 은 6컷을 안 잡는다"` 처럼 제목을 규칙 번호로 열면 🔺 C5 가 떴다.
#    기존 `tn` 77곳이 전부 다른 낱말로 시작한 건 규율이 아니라 **그 버그를 피한 흔적**이고,
#    아무도 왜인지 안 적어 뒀다 — 그래서 ADR-0616 이 그 자리를 한 번 밟았다.
cat > "$TMPD/tn.test.sh" <<'TN_SH'
t  "맞는 단언"                 "$o" "Z9 컷3 이 예고 컷"
tn "Z9 는 6컷을 안 잡는다"     "$o" "Z9 낡은 문구는 안 나온다"
nt "Z8 도 안 되살아난다"       "$o" "Z8 폐지된 문구"
TN_SH

OUT="$(python3 - "$TMPD" <<'TN_EOF'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
d = sys.argv[1]
py, sh = os.path.join(d, "fake.py"), os.path.join(d, "tn.test.sh")
print("TNGREPS", "|".join(sorted(g for _, g in ch.rule_greps(sh) if g[:1] in "YZ")))
print("TNSTALE", len(ch.stale_assertions(sh, py)))
TN_EOF
)"
t "C5 tn 의 제목이 패턴으로 안 읽힌다"     "$OUT" "^TNGREPS Z9 컷3 이 예고 컷$"
t "C5 tn·nt 둘 다 «안 나와야 한다»로 뺀다" "$OUT" "^TNSTALE 0$"

echo "▶ ⑤ 지금 레포 — 절이 실제로 돌고 있는가 (헛돌면 이 절도 위 셋과 같은 병이다)"
OUT="$(python3 scripts/check-harness.py 2>&1)"
t "절이 출력에 있다"        "$OUT" "⑤ 규칙 계약"
t "한 짝이라도 실제로 쟀다"  "$OUT" "규칙 단언 [0-9]+건 전부 검사기에 있다"
t "⑥ 절도 출력에 있다"     "$OUT" "⑥ 합성 경로 계약"

echo "▶ ⑥ 합성 경로 계약 — 2026-08-29 사고를 재현해 잡는가"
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
t "C6 지금 체인은 통과한다"                          "$OUT" "CLEAN none"
t "C6 합성기가 둘이 되면 잡는다 (v1 이 돌아온 자리)" "$OUT" "TWO True"
t "C6 재합성이 커버를 빠뜨리면 잡는다"               "$OUT" "NOCOVER True"
t "C6 합성 전용 필드가 안 읽히면 잡는다 (clipTail)"  "$OUT" "FIELD True"
t "C6 무자막 합성기는 둘째로 안 센다 (cuts.json)"    "$OUT" "SILENT none"

echo "▶ ⑦ ADR 사슬 계약 (C7) — 픽스처로 잰다"
# 🔴 실레포가 아니라 **모래상자**로 잰다 (2026-09-01 신설). ADR 정규화가 병렬로 진행 중일
#    수 있어 실레포 상태는 이 시험의 소관이 아니다 — 맨 위 「지금 레포는 통과해야 한다」가
#    실레포를 본다. 여기서는 네 규약(①frontmatter+번호 ②양쪽 갈음 ③실존 ④중복 금지)이
#    각각 잡히는지와, 부분 갈음 «NNNN (§n 만)» 꼴이 **안** 잡히는지를 못 박는다.
OUT="$(python3 - <<'ADR_EOF'
import importlib.util, os, tempfile
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)

FM = "---\nadr: {n}\nstatus: accepted\ndate: 2026-09-01\nsupersedes: {s}\nsuperseded-by: {b}\n---\n\n# ADR-{n}: 픽스처\n"
def adr(n, s="", b=""):
    return FM.format(n=n, s=s, b=b)

def run(files):
    d = tempfile.mkdtemp()
    os.makedirs(os.path.join(d, "docs", "decisions"))
    for name, body in files.items():
        open(os.path.join(d, "docs", "decisions", name), "w", encoding="utf-8").write(body)
    f, n = [], []
    ch.check_adr_chain(d, f, n)
    return " | ".join(f)

# 정합 사슬 — 전체 갈음(0002→0001)과 부분 갈음(0003 «0001 (§2 만)») 둘 다 양쪽에 적혔다
base = {
    "0001-old.md":  adr("0001", b="0002, 0003 (§2 만)"),
    "0002-new.md":  adr("0002", s="0001"),
    "0003-part.md": adr("0003", s="0001 (§2 만)"),
}
print("CLEAN", run(dict(base)) or "none")

d = dict(base); d["0004-nofm.md"] = "# ADR-0004: 머리에 블록이 없다\n"
print("NOFM", "frontmatter 가 없다" in run(d))

d = dict(base); d["0005-badnum.md"] = adr("0006")
print("BADNUM", "'0006'" in run(d))

# ② 한쪽에만 적힌 갈음 — 0002 는 「0001 을 갈음했다」는데 0001 은 자기가 죽은 줄 모른다
d = dict(base); d["0001-old.md"] = adr("0001", b="0003 (§2 만)")
_o = run(d)
print("ONEWAY", "superseded-by" in _o and "0002" in _o)

# ③ 없는 번호를 가리킨다
d = dict(base); d["0003-part.md"] = adr("0003", s="0001 (§2 만), 9999")
print("GHOST", "9999" in run(d))

# ④ 같은 번호 파일 둘 — 두 세션이 같은 번호를 받은 흔적 (CLAUDE.md §7 실측 그대로)
d = dict(base); d["0003-dup.md"] = adr("0003")
print("DUP", "파일이 2개" in run(d))
ADR_EOF
)"
t "C7 정합 사슬은 통과한다 (부분 갈음 «§n 만» 포함)" "$OUT" "CLEAN none"
t "C7 frontmatter 없는 번호 파일을 잡는다 (①)"       "$OUT" "NOFM True"
t "C7 adr: 이 파일명 번호와 다르면 잡는다 (①)"        "$OUT" "BADNUM True"
t "C7 한쪽에만 적힌 갈음을 잡는다 (②)"                "$OUT" "ONEWAY True"
t "C7 없는 번호를 가리키면 잡는다 (③)"                "$OUT" "GHOST True"
t "C7 같은 번호 파일 둘을 잡는다 (④)"                 "$OUT" "DUP True"

echo "▶ C8 — 한 번호가 두 규칙이 되는 자리 (2026-09-02 S73·S74 · 8월 S61 실측)"
OUT="$(python3 - <<'C8_EOF'
import importlib.util, os, tempfile
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
d = tempfile.mkdtemp()

def w(name, body):
    p = os.path.join(d, name); open(p, "w", encoding="utf-8").write(body); return p

# ① 실측 그대로 — 다른 두 규칙이 같은 번호를 쓴다 (S61 = 인용 / 예고 컷)
dup = w("dup.py",
        "    # ── S61. 인용이 하나는 있어야 한다 ── (2026-08-23)\n"
        "    x = 1\n"
        "    # ── S61. 예고 컷 = 금지 ── (2026-08-24 · ADR-0119)\n"
        "    y = 2\n")
defs = ch.rule_definitions(dup)
print("DUPN", len(defs.get("S61", [])))
print("DUPDIFF", not ch._same_rule(defs["S61"][0][1], defs["S61"][1][1]))

# ② 같은 규칙을 두 자리에서 강제하는 건 정상이다 (S71 실측)
same = w("same.py",
         "# ── S71. 자막에 «고유어로 읽는 숫자»를 쓰지 않는다 (2026-08-29 · ADR-0137)\n"
         "x = 1\n"
         "            # ── S71. 고유어로 읽는 자리의 숫자 (근거 = 위 주석)\n"
         "            y = 2\n")
sd = ch.rule_definitions(same)
print("SAMEN", len(sd.get("S71", [])))
print("SAMEOK", ch._same_rule(sd["S71"][0][1], sd["S71"][1][1]))

# ③ 전수 검사가 헛돌면 그 자체가 반려다 (CLAUDE.md §9)
fails, notes = [], []
_orig = ch.repo_files
ch.repo_files = lambda **k: []
ch.check_rule_numbers(".", fails, notes)
ch.repo_files = _orig
print("IDLE", any(f.startswith("C8") and "헛돌" in f for f in fails))
C8_EOF
)"
t "C8 같은 번호가 두 번 정의된 걸 센다"        "$OUT" "DUPN 2"
t "C8 제목이 다르면 «다른 규칙»으로 가른다"     "$OUT" "DUPDIFF True"
t "C8 같은 규칙의 둘째 강제 자리도 센다"        "$OUT" "SAMEN 2"
t "C8 제목이 같으면 안 잡는다 (거짓 반려 방지)" "$OUT" "SAMEOK True"
t "C8 절이 헛돌면 그 자체를 반려한다"           "$OUT" "IDLE True"

# ── C9. 게이트 배선 계약 (2026-09-03 · ADR-0241) ───────────────────────────
#    🔴 이 검사는 «헛돌 뻔한» 이력이 있다 — 첫 판이 `.md` 문서와 `.test.sh` 와
#    **제 허용목록 표 자신**을 「부르는 곳」으로 세어 고아 셋을 전부 통과시켰다.
#    그래서 시험이 넷을 본다: 잡나 · 배선되면 통과하나 · 시험은 안 세나 · 표는 안 세나.
ORPH="$TMPD/orph"; mkdir -p "$ORPH"      # 🔴 트랩을 새로 걸지 않는다 — 위 한 줄이 치운다
mkdir -p "$ORPH/scripts" "$ORPH/.claude"
cp scripts/check-harness.py scripts/_repo_files.py "$ORPH/scripts/"
echo "x=1" > "$ORPH/scripts/check-fake.py"

_wire() { python3 - "$ORPH" "$1" <<'PYW'
import sys, os, importlib.util
root, mode = sys.argv[1], sys.argv[2]
sp = os.path.join(root, "scripts")
for f in ("check-fake.test.sh", "gate.sh"):
    p = os.path.join(sp, f)
    if os.path.exists(p): os.remove(p)
if mode == "test":   open(os.path.join(sp, "check-fake.test.sh"), "w").write("python3 scripts/check-fake.py\n")
if mode == "gate":   open(os.path.join(sp, "gate.sh"), "w").write("python3 scripts/check-fake.py\n")
spec = importlib.util.spec_from_file_location("ch", os.path.join(sp, "check-harness.py"))
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
fails, notes = [], []
m.check_gate_wiring(root, fails, notes)
print("HIT" if any("check-fake.py" in f for f in fails) else "MISS")
PYW
}
t "C9 배선 없는 검사기를 잡는다"                 "$(_wire none)" "HIT"
t "C9 게이트에 걸면 통과한다"                    "$(_wire gate)" "MISS"
t "C9 «짝 시험»은 배선으로 안 센다"              "$(_wire test)" "HIT"


# ── C8-b. 번호가 파일을 건너 겹치는 자리 ── (2026-10-01 · ADR-0580)
#
# 🔴 왜 이 시험이 있나 — C8 본절은 «한 파일 안»만 본다. 그래서 2026-10-01 전수에서
#    **13개**가 파일을 건너 겹쳐 있었는데 아무 검사도 못 봤다(P1·R1·S1~S5 …).
#    🔴 «지금 겹침 0» 만 시험하면 이 절이 헛돌아도 초록이다 — 그래서 **일부러 충돌을
#    만들어 잡는지**를 먼저 본다. 바닥을 «연» 쪽을 재는 tn 과 같은 규율이다.
#
# 🔴 **픽스처를 레포 안에 두지 않는다** (2026-10-05 · 이 시험이 남의 게이트를 빨갛게 했다).
#    옛 판은 `scripts/check-zzc8btest{a,b}.py` 를 레포 안에 «잠깐» 두고 harness 를 통째로
#    돌렸다. 그 몇 초 사이에 **같은 체크아웃을 쓰는** 다른 세션이
#    `python3 scripts/check-harness.py` 를 돌리면 그 픽스처를 **진짜 검사기로 읽어 유령
#    반려**를 받는다(워크트리는 작업 파일을 가르지만 본 체크아웃은 워크트리를 안 판 세션이
#    다 같이 쓰고, `premerge-check.sh` 도 거기서 이걸 돌린다) — 실측(`fix/c5-knows-both-negative-
#    helpers` 세션): 「C8 한 번호가 두 규칙」 + 미배선 2건이 전부 유령이고, **반려가
#    가리키는 파일은 몇 초 뒤 사라져 있다.** 디버깅이 제일 비싼 꼴이다.
#    CLAUDE.md §「세션이 여럿이다」 4 가 적은 그 자리인데 **이 시험 자신에게는 안 걸려 있었다.**
# 🔴 `$$` 로 이름만 가르는 것으론 **안 풀린다** — 이름이 갈려도 그 파일은 여전히 `scripts/`
#    안이고, 남의 harness 는 `check-*.py` 를 glob 으로 센다. 고쳐야 할 건 이름이 아니라 **자리**다.
# 🔴 옛 주석의 「임시 폴더에 복사하면 import 부터 죽는다」는 **틀렸다** — 바로 위 C9 시험이
#    같은 파일을 `mktemp -d` 로 복사해 돌리고 있다. 진짜 제약은 C8 **본절**의
#    `repo_files()`(cwd 의 git 을 본다)였고 그건 C8-b 와 **다른 절**이다. C8-b 는
#    `glob(root/scripts/check-*.py)` 로만 세므로 root 를 주면 임시 폴더로 잰다.
#    👉 그래서 검사기 쪽에서 `check_rule_numbers_cross()` 로 떼었고, 여기선 그걸 부른다.
echo "▶ C8-b 번호가 파일을 건너 겹치는 자리"
C8B_ROOT="$TMPD/c8b"; mkdir -p "$C8B_ROOT/scripts"
C8B_A=check-zzc8btesta.py; C8B_B=check-zzc8btestb.py
printf 'err.append(f"ZZ1 %s")\n' 'x' > "$C8B_ROOT/scripts/$C8B_A"
printf 'err.append(f"ZZ1 %s")\n' 'y' > "$C8B_ROOT/scripts/$C8B_B"
# root 를 받아 그 아래만 세는 절이다 — 레포를 한 글자도 안 건드린다
_c8b() { python3 - "$1" <<'C8B_EOF'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
fails, notes = [], []
ch.check_rule_numbers_cross(sys.argv[1], fails, notes)
print("\n".join(fails + notes))
C8B_EOF
}
C8B_OUT="$(_c8b "$C8B_ROOT")"
t "일부러 만든 충돌(ZZ1)을 잡는다"  "$C8B_OUT" "ZZ1 이 두 검사기에서 다른 뜻"
# 🔴 단언에 파일 이름을 **문자열로 박지 않는다** — 이름을 갈면 시험이 조용히 헛돈다
#    (ADR-0616 §D4 가 다룬 그 병). 픽스처를 만든 **변수**를 그대로 패턴에 넣는다.
t "어느 두 파일인지 말한다"         "$C8B_OUT" "$C8B_A"
t "둘째 파일도 말한다"              "$C8B_OUT" "$C8B_B"
t "지금 레포엔 겹침이 없다"         "$(_c8b "$PWD")" "번호가 파일을 건너 겹치는 자리 없다"
# 🔴 절을 떼면 «부르는 곳»이 사라질 수 있다 — main 배선을 같이 못 박는다(안 하면 이
#    시험만 초록이고 게이트는 그 절을 영원히 안 돈다 · C9 는 파일 단위라 못 잡는다).
t "main 이 C8-b 를 부른다"          "$(grep -c '^    check_rule_numbers_cross(root, fails, notes)$' scripts/check-harness.py)" "^1$"


echo "▶ C10·C11·C12 — 문서 ↔ 코드 계약 (2026-09-30 신설 · ADR-0534 를 쓰다가 드러난 자리)"
OUT="$(python3 - <<'C10_EOF'
import importlib.util, os, pathlib, tempfile
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)

# ── C10 — 없는 스크립트를 시키는 문서를 잡나
d = tempfile.mkdtemp()
(pathlib.Path(d) / "docs").mkdir()
for i in range(12):                       # 10개 문턱을 넘겨 «glob 이 죽었나» 오탐을 피한다
    (pathlib.Path(d) / "docs" / f"D{i}.md").write_text("본문뿐")
(pathlib.Path(d) / "docs" / "BAD.md").write_text("돌려라: `scripts/없는것.sh`\n")
(pathlib.Path(d) / "scripts").mkdir()
(pathlib.Path(d) / "scripts" / "있는것.py").touch()
(pathlib.Path(d) / "docs" / "OK.md").write_text("돌려라: `scripts/있는것.py`\n")
f, n = [], []
ch.check_doc_commands(d, f, n)
print("C10MISS", sum(1 for x in f if x.startswith("C10") and "없는것.sh" in x))
print("C10OK", all("있는것.py" not in x for x in f))

# 🔴 문서가 열 개도 안 읽히면 «glob 이 죽은 것»이라 그것도 실패다 (조용히 통과 방지)
f2, n2 = [], []
ch.check_doc_commands(tempfile.mkdtemp(), f2, n2)
print("C10DEAD", any(x.startswith("C10") and "못 읽었다" in x for x in f2))

# ── C12 — 성과 기록은 있는데 폴더가 없는 편을 잡나
e = tempfile.mkdtemp()
ins = pathlib.Path(e) / "data" / "insights"; ins.mkdir(parents=True)
(ins / "2026-09-29-나간편.json").write_text("{}")      # 폴더 없음 → 걸려야 한다
(ins / "2026-08-19-옛편.json").write_text("{}")        # 소급 면제일 이전 → 안 걸린다
(ins / "_account.json").write_text("{}")               # 계정 단위 → 편이 아니다
(ins / "2026-09-10-있는편.json").write_text("{}")
(pathlib.Path(e) / "output" / "held" / "2026-09-10-있는편").mkdir(parents=True)
f3, n3 = [], []
ch.check_published_episodes(e, f3, n3)
msg = " ".join(f3)
print("C12HIT", "2026-09-29-나간편" in msg)
print("C12OLD", "2026-08-19-옛편" not in msg)
print("C12HELD", "2026-09-10-있는편" not in msg)
print("C12ACC", "_account" not in msg)
C10_EOF
)"
t "C10 없는 스크립트를 시키는 문서를 잡는다"      "$OUT" "C10MISS 1"
t "C10 실재하는 스크립트는 안 잡는다 (거짓 반려)"  "$OUT" "C10OK True"
t "C10 문서를 못 읽으면 그것도 실패다 (조용한 통과 방지)" "$OUT" "C10DEAD True"
t "C12 폴더 없는 발행 편을 잡는다"                 "$OUT" "C12HIT True"
t "C12 소급 면제일 이전 편은 안 잡는다"            "$OUT" "C12OLD True"
t "C12 held/ 에 있으면 통과다"                     "$OUT" "C12HELD True"
t "C12 _account.json 은 편이 아니다"               "$OUT" "C12ACC True"
t "C11 «ADR 없음»이 남아 있으면 반려 문구를 낸다"  "$(grep -c 'C11 코드가 «ADR 없음»' scripts/check-harness.py)" "^1$"

echo "▶ C20 쉘 인용 계약 — bash 실측과 «같은 답»을 내는가 (2026-10-01 신설 · ADR-0603)"
# 🔴 출발점: 2026-10-01 재합성 로그의 `pop: command not found` 세 줄. `python3 -c "` 블록의
#    **파이썬 주석**에 적힌 백틱을 bash 가 명령 치환으로 읽었다.
# 🔴 이 판정기는 «쉘 문법을 흉내냈다»로는 못 믿는다 — 순진한 정규식을 한 번 써 봤더니
#    거짓 양성이 150건이었고 **대부분이 쉘 주석 안의 백틱**(무해한 자리)이었다.
#    그래서 합격선을 **bash 실측**으로 둔다: 꾸민 입력을 실제로 돌려 `pop` 이 몇 번
#    실행되는지 세고, 판정기가 센 수와 같은지 본다. 여덟 자리가 위험하고 여섯이 안전하다.
C20FIX="$TMPD/c20-fixture.sh"
cat > "$C20FIX" <<'C20_FIXTURE'
#!/bin/bash
# 안전 ⓐ 쉘 주석 안의 `pop` — 거짓 양성의 대부분이 여기였다
echo "위험 ① 큰따옴표 속 `pop`"
echo "안전 ⓑ 막아 둔 것 \`pop\`"
echo '안전 ⓒ 작은따옴표 `pop`'
X=$'안전 ⓓ ansi-C `pop`'
python3 - <<'PYQ'
# 안전 ⓔ 막힌 히어독은 글자 그대로다 `pop`
print("`pop`")
PYQ
python3 - <<PYU
# 위험 ② 안 막힌 히어독 `pop`
PYU
cat <<-"EOFQ"
안전 ⓕ 막힌 들여쓰기 히어독 `pop`
EOFQ
V="pre $(echo "위험 ③ 중첩 큰따옴표 `pop`") post"
W="${LT_C20_UNSET:-위험 ④ 기본값 `pop`}"
echo "안전 ⓖ 산술 $(( 1 + 2 ))"
Y=$(python3 -c "
# 위험 ⑤ python 주석 — ADR-0601 이 난 자리 그대로 `pop`
print(1)
")
Z=$(python3 -c '
# 안전 ⓗ 작은따옴표 python `pop`
print(1)
')
echo "위험 ⑥ 여러 줄
큰따옴표 `pop`"
echo "위험 ⑦ 큰따옴표 «안»의 # 은 주석이 아니다 `pop`"
cat <<< "위험 ⑧ 히어스트링 `pop`"
C20_FIXTURE

# bash 가 진실이다 — `pop` 이 실제로 실행된 횟수
C20_BASH="$(bash "$C20FIX" 2>&1 >/dev/null | grep -c 'pop: command not found')"
C20_MINE="$(python3 - "$C20FIX" <<'C20_EOF'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
src = open(sys.argv[1], encoding="utf-8").read()
hits = ch.shell_expanding_backticks(src)
print(len([h for h in hits if h[1].strip() == "pop"]))
C20_EOF
)"
t "C20: bash 가 실제로 «pop» 을 8번 돌린다 (꾸민 입력이 병을 담고 있다)" "$C20_BASH" "^8$"
t "C20: 판정기도 **똑같이 8건**을 센다 (놓침 0 · 거짓 양성 0)"          "$C20_MINE" "^8$"
t "C20: 둘이 같은 수다"                                                 "$C20_MINE" "^$C20_BASH\$"

# 🔴 `bash -n` 으로는 못 잡는다 — 그래서 이 규칙이 따로 있어야 한다.
#    문법은 **통과**하고 런타임에만 조용히 틀린다(CLAUDE.md §9).
bash -n "$C20FIX" 2>/dev/null && C20_SYNTAX=ok || C20_SYNTAX=no
t "C20: «bash -n» 은 이 병을 통과시킨다 (렉서가 따로 필요한 이유)" "$C20_SYNTAX" "^ok$"

OUT="$(python3 - <<'C20B_EOF'
import importlib.util, os, tempfile
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
L = ch.shell_expanding_backticks

# ⓐ 문맥마다 제대로 가리는가 — 종류까지 본다
print("DQ", [k for _, _, k in L('echo "x `pop`"')])
print("HD", [k for _, _, k in L('cat <<PY\n`pop`\nPY\n')])
print("HDQ", L("cat <<'PY'\n`pop`\nPY\n"))
print("CMT", L("# `pop`\n"))
print("ESC", L('echo "\\`pop\\`"'))
print("SQ", L("echo '`pop`'"))
print("ANSI", L("X=$'`pop`'"))
print("PARAM", [k for _, _, k in L('echo "${V:-`pop`}"')])
print("HDASH", L('cat <<-"PY"\n\t`pop`\nPY\n'))
# ⓑ 맨 명령 문맥의 백틱은 안 센다 — 거긴 문법 오류로 바로 터지는 쪽이다
print("BARE", L("echo `date`"))
# ⓒ 줄번호가 맞는가 — 사람이 그 줄을 열어야 한다
print("LINE", [ln for ln, _, _ in L('a\nb\necho "x `pop`"\n')])
# ⓓ 아픈 파일을 넣으면 **반려**하고 처방을 말한다
d = tempfile.mkdtemp()
open(os.path.join(d, "sick.sh"), "w", encoding="utf-8").write('echo "x `pop`"\n')
fails, notes = [], []
ch.repo_files = lambda: ["sick.sh"]
ch.check_shell_backticks(d, fails, notes)
print("SICK", len(fails), "«»" in (fails[0] if fails else ""))
# ⓔ 멀쩡한 파일은 통과하고 «0건»을 찍는다 (조용한 통과가 아니라 긍정 증거)
open(os.path.join(d, "well.sh"), "w", encoding="utf-8").write('echo "x «pop»"\n# `pop`\n')
ch.repo_files = lambda: ["well.sh"]
fails, notes = [], []
ch.check_shell_backticks(d, fails, notes)
print("WELL", len(fails), "0건" in " ".join(notes))
C20B_EOF
)"
t "C20: 큰따옴표 속을 잡는다"                        "$OUT" "DQ \['dq'\]"
t "C20: 안 막힌 히어독 «<<PY» 본문을 잡는다"          "$OUT" "HD \['heredoc<<PY'\]"
t "C20: 막힌 히어독 «<<'PY'» 은 안전하다"             "$OUT" "HDQ \[\]"
t "C20: 쉘 주석 안의 백틱은 무해하다 (거짓 양성 0)"   "$OUT" "CMT \[\]"
t "C20: 막아 둔 \\\` 는 안전하다"                     "$OUT" "ESC \[\]"
t "C20: 작은따옴표는 안전하다"                        "$OUT" "SQ \[\]"
t "C20: \$'...' 는 안전하다"                          "$OUT" "ANSI \[\]"
t "C20: \${V:-...} 기본값도 확장된다"                 "$OUT" "PARAM \['paramexp'\]"
t "C20: <<-\"PY\" 도 막힌 것이다"                     "$OUT" "HDASH \[\]"
t "C20: 맨 명령 문맥의 백틱은 안 센다"                "$OUT" "BARE \[\]"
t "C20: 줄번호를 맞게 집는다"                         "$OUT" "LINE \[3\]"
t "C20: 아픈 파일을 반려하고 «» 처방을 말한다"        "$OUT" "SICK 1 True"
t "C20: 멀쩡한 파일은 «0건» 긍정 증거를 남긴다"       "$OUT" "WELL 0 True"

echo "▶ C23 — littletale-script 스킬이 있으면 4·6번 끝에 피드백 원장 포인터가 서야 한다 (ADR-0755 D4 · P5 Task 6)"
OUT="$(python3 - "$TMPD" <<'PY'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
root = os.path.join(sys.argv[1], "c23"); sk = os.path.join(root, ".claude", "skills", "littletale-script"); os.makedirs(sk)
def run():
    f, n = [], []; ch.check_p5_skill_pointer(root, f, n); return f, n
f, n = run(); print("ABSENT", len(f), any("ⓘ" in x and "littletale-script" in x for x in n))
body = "---\nname: littletale-script\n---\n# 속마음 동화\n## 1. 형식\n표\n## 4. 금지\n| 금지 |\n## 5. 배우\nx\n## 6. 승인본\n**아빠 죽어**\n## 7. 작업 순서\n1. x\n"
open(os.path.join(sk, "SKILL.md"), "w", encoding="utf-8").write(body)
f, n = run(); print("NOPOINTER", len(f), all("C23" in x for x in f), "4" in (f[0] if f else ""), "6" in (f[0] if f else ""))
body2 = body.replace("| 금지 |\n", "| 금지 |\n> `data/script-feedback/*.jsonl` 을 먼저 읽어라\n").replace("**아빠 죽어**\n", "**아빠 죽어**\n> `data/script-feedback/*.jsonl` 도 읽어라\n")
open(os.path.join(sk, "SKILL.md"), "w", encoding="utf-8").write(body2)
f, n = run(); print("POINTED", len(f), any("C23" in x for x in n))
body3 = body.replace("## 7. 작업 순서\n", "## 7. 작업 순서\n`data/script-feedback/*.jsonl`\n")
open(os.path.join(sk, "SKILL.md"), "w", encoding="utf-8").write(body3)
f, n = run(); print("WRONGPLACE", len(f))
PY
)"
t "C23: 스킬 파일이 없으면 ⓘ 만 (막지 않는다)"              "$OUT" "ABSENT 0 True"
t "C23: 포인터 없는 4·6번은 ❌ 하나로 둘을 말한다"           "$OUT" "NOPOINTER 1 True True True"
t "C23: 4·6번 끝에 포인터가 서면 ✓"                         "$OUT" "POINTED 0 True"
t "C23: 다른 절(7번)에만 있으면 4·6번은 여전히 ❌"           "$OUT" "WRONGPLACE 1"

echo "▶ C24 — 조종간 스킬 셋의 P5 배선 (ADR-0755 · P5 Task 7): 러너 request-apply 스냅샷·settle · 스킬 검사가 선점보다 먼저 · 제안자 hooks-pack·--hooks · 주간 커밋 원장 둘 · ArtifactData 호출 0"
OUT="$(python3 - "$TMPD" <<'PY'
import importlib.util, os, sys
spec = importlib.util.spec_from_file_location("ch", "scripts/check-harness.py")
ch = importlib.util.module_from_spec(spec); spec.loader.exec_module(ch)
root = os.path.join(sys.argv[1], "c24")
def put(name, body):
    d = os.path.join(root, ".claude", "skills", name); os.makedirs(d, exist_ok=True); open(os.path.join(d, "SKILL.md"), "w", encoding="utf-8").write(body)
def run():
    f, n = [], []; ch.check_p5_skill_wiring(root, f, n); return f, n
put("cockpit-runner", "# runner\n## 2\nclaim <id> --table mkt_hooks --from picked --where slug=is.null --set slug=x\n## 3\n")
put("cockpit-propose", "# propose\n매일 3편\n")
put("cockpit-ledger-commit", "# ledger\ndata/insights data/judgments data/episodes.json\n")
f, n = run(); print("BARE", len(f), all("C24" in x for x in f), any("--snapshot" in x for x in f), any("--settle" in x for x in f), any("hooks-pack" in x for x in f), any("--hooks" in x for x in f), any("script-feedback" in x for x in f), any("hook-material" in x for x in f), any("선점" in x for x in f))
put("cockpit-runner", "# runner\n## 2\n.claude/skills/littletale-script/SKILL.md 가 없으면 집지 않는다\nclaim <id> --table mkt_hooks --from picked --where slug=is.null --set slug=x\n## 3\nrequest-apply.py <폴더> --cut n --snapshot before.json\nrequest-apply.py <폴더> --settle before.json\n")
put("cockpit-propose", "# propose\nhooks-pack.py --week\nsupabase-mirror.py --hooks rows.json\n")
put("cockpit-ledger-commit", "# ledger\ndata/insights data/judgments data/episodes.json data/hook-material data/script-feedback\n")
f, n = run(); print("WIRED", len(f), any("C24" in x for x in n))
put("cockpit-propose", "# propose\nhooks-pack.py --week\nsupabase-mirror.py --hooks rows.json\nArtifactData 로 proposals/x 를 set 한다\n")
f, n = run(); print("ARTIFACT", len(f), any("ArtifactData" in x for x in f))
put("cockpit-propose", "# propose\nhooks-pack.py --week\nsupabase-mirror.py --hooks rows.json\n🔴 ArtifactData 는 부르지 않는다(ADR-0753)\n")
f, n = run(); print("NEGATION", len(f))
put("cockpit-runner", "# runner\n## 2\nclaim <id> --table mkt_hooks --from picked --where slug=is.null --set slug=x\n.claude/skills/littletale-script/SKILL.md 가 없으면 집지 않는다\n## 3\nrequest-apply.py <폴더> --cut n --snapshot before.json\nrequest-apply.py <폴더> --settle before.json\n")
f, n = run(); print("ORDER", len(f), any("선점" in x and "먼저" in x for x in f))
PY
)"
t "C24: 맨 스킬 셋 → 여덟 가지 빠짐을 전부 말한다"             "$OUT" "BARE [1-9] True True True True True True True True"
t "C24: 다 배선되면 ✓"                                        "$OUT" "WIRED 0 True"
t "C24: ArtifactData 를 «부르는» 줄은 ❌"                     "$OUT" "ARTIFACT 1 True"
t "C24: 「부르지 않는다」 같은 부정문은 통과"                  "$OUT" "NEGATION 0"
t "C24: 스킬 파일 검사가 선점 뒤에 오면 ❌ (되돌릴 길이 없다)" "$OUT" "ORDER 1 True"

# 🔴 판정은 **맨 끝**이다. 2026-10-01 까지 이 줄이 487행에 박혀 있어서, 그 뒤에 붙은
#    C10·C11·C12 시험은 `✗` 를 찍고도 **exit 0** 이었다 — 「막는 게이트」와 「헛도는
#    게이트」는 겉이 같다(CLAUDE.md §11). 새 시험은 이 줄 **위에** 붙인다.
[ "$FAIL" = "0" ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
