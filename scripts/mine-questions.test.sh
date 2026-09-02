#!/usr/bin/env bash
# mine-questions.py — 답을 아는 표본에 대 본다.
# 🔴 검사기와 마찬가지로 이 채굴기도 «조용히 0건»이 제일 위험하다. 그래서 «몇 개 나오나»가
#    아니라 «무엇이 나오고 무엇이 안 나오나»를 못 박는다.
set -uo pipefail
cd "$(dirname "$0")/.."
FIX="tests/fixtures/mine"
CORPUS="$FIX/corpus"
PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }
J(){ python3 -c "import json,sys;print(json.load(open(sys.argv[1],encoding='utf-8'))$1)" "$2"; }

TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT     # 🔴 고정 이름을 안 쓴다 (CLAUDE.md §4)

echo "── 키워드"
cp -R "$FIX/편-storyboard있음" "$TMP/2026-09-01-한글편"
python3 scripts/mine-questions.py "$TMP/2026-09-01-한글편" --corpus-root "$CORPUS" >/dev/null 2>&1
Q="$TMP/2026-09-01-한글편/caption-question.json"
[ -f "$Q" ] && ok "caption-question.json 이 생겼다" || ng "caption-question.json 이 없다"
if J "['keywords']" "$Q" | grep -q "글자"; then ok "storyboard 에서 «글자» 를 뽑았다"
else ng "storyboard 키워드 실패: $(J "['keywords']" "$Q")"; fi

cp -R "$FIX/편-storyboard없음" "$TMP/2026-09-01-퇴근편"
# 🔴 --no-collect: 이 표본은 코퍼스와 안 겹쳐 후보가 0개다 — 여기서 보는 건
#    「storyboard 없이도 도나」이지 「부족하면 수집하나」가 아니다(그건 아래 별도 절).
python3 scripts/mine-questions.py "$TMP/2026-09-01-퇴근편" --corpus-root "$CORPUS" --no-collect >/dev/null 2>&1
if [ -f "$TMP/2026-09-01-퇴근편/caption-question.json" ]; then
  ok "storyboard 없는 편도 돈다 (해시태그·slug 로)"
else ng "storyboard 없는 편에서 죽었다"; fi

echo "── 버리는 것"
T="$(J "[c['text'] for c in json.load(open(sys.argv[1],encoding='utf-8'))['candidates']]" "$Q" 2>/dev/null || python3 - "$Q" <<'PY'
import json,sys
print([c["text"] for c in json.load(open(sys.argv[1],encoding="utf-8"))["candidates"]])
PY
)"
case "$T" in
  *탈모약*) ng "육아 무관(탈모약)이 후보에 남았다" ;;
  *)        ok "육아 무관을 버렸다" ;;
esac
case "$T" in
  *협찬*|*체험단*) ng "광고가 후보에 남았다" ;;
  *)               ok "광고를 버렸다" ;;
esac
case "$T" in
  *초3*) ng "4~8세 밖(초3)이 후보에 남았다" ;;
  *)     ok "나이 밖을 버렸다" ;;
esac
case "$T" in
  *정상인가요*|*병원*) ng "임상·진단이 후보에 남았다 (절대룰 7)" ;;
  *)                   ok "임상·진단을 버렸다" ;;
esac
case "$T" in
  *"되나요"*) ng "닫힌형(«되나요»)이 후보에 남았다" ;;
  *)          ok "닫힌형을 버렸다" ;;
esac

# 🔴 위 다섯은 "그 말이 후보에 없다"만 본다 — 엉뚱한 이유로 버려져도 통과한다
# (예: 「되나요」 행이 닫힌형이 아니라 다른 필터에 먼저 걸려 있어도 이 검사는 못 잡는다).
# 각 사유별 계수가 실제로 1 이상인지 덧붙여 본다 — «버려졌다»와 «올바른 이유로
# 버려졌다»는 다른 말이다.
D(){ python3 - "$Q" "$1" <<'PY'
import json, sys
print(json.load(open(sys.argv[1], encoding="utf-8"))["corpus"]["dropped"][sys.argv[2]])
PY
}
# 🔴 `norelevance` 는 2026-08-31 전체 리뷰에서 들어왔다 — **제일 큰 손실에 칸이 없었다.**
#    실측으로 필터를 다 통과한 375행이 `kept` 30개가 되는데(≈345개가 «편과 무관»으로
#    사라진다) 계수가 없어서 「후보 0개」의 원인을 사람이 구분할 수 없었다.
#    표본의 「5세 아이 잠투정 다들 어떻게 하세요?」가 그 자리다 — 필터는 다 통과하고
#    이 편(한글·그림책) 키워드에는 하나도 안 걸린다.
for r in context ad age clinical closed norelevance; do
  [ "$(D $r)" -ge 1 ] && ok "«$r» 로 버린 게 있다 ($(D $r)개)" \
                      || ng "«$r» 계수가 0 — 그 필터가 헛돌고 있다"
done

echo "── 점수 순서"
TOP="$(python3 - "$Q" <<'PY'
import json,sys
c=json.load(open(sys.argv[1],encoding="utf-8"))["candidates"]
print(c[0]["text"] if c else "")
PY
)"
case "$TOP" in
  *"다들 어떻게 하고 계세요"*) ok "cafe·열린형·«다들»이 1위다 ($TOP)" ;;
  *) ng "1위가 «$TOP» 이다 — cafe 열린형 «다들» 이어야 한다" ;;
esac

echo "── 환경 오류는 조용히 넘어가지 않는다"
python3 scripts/mine-questions.py "$TMP/2026-09-01-한글편" --corpus-root "$TMP/없는곳" >/dev/null 2>&1
[ $? -eq 2 ] && ok "코퍼스 없음 → 종료코드 2" || ng "코퍼스가 없는데 2 가 아니다"

echo "── git 저장소가 아닌 곳"
ROOT="$PWD"
mkdir -p "$TMP/밖/2026-09-01-편"
cp "$FIX/편-storyboard있음/storyboard.json" "$TMP/밖/2026-09-01-편/"
( cd "$TMP/밖" && python3 "$ROOT/scripts/mine-questions.py" "2026-09-01-편" ) >/dev/null 2>&1
[ $? -eq 2 ] && ok "git 저장소 밖 → 종료코드 2" || ng "git 저장소 밖인데 2 가 아니다"

echo "── 한글 경로"
mkdir -p "$TMP/한글 경로/2026-09-01-띄어쓰기편"
cp "$FIX/편-storyboard있음/storyboard.json" "$TMP/한글 경로/2026-09-01-띄어쓰기편/"
python3 scripts/mine-questions.py "$TMP/한글 경로/2026-09-01-띄어쓰기편" --corpus-root "$CORPUS" >/dev/null 2>&1
[ -f "$TMP/한글 경로/2026-09-01-띄어쓰기편/caption-question.json" ] \
  && ok "한글·공백 경로에서 돈다" || ng "한글·공백 경로에서 죽었다"

echo "── 부족하면 수집한다"
mkdir -p "$TMP/빈코퍼스/data/naver"
cp -R "$FIX/편-storyboard있음" "$TMP/2026-09-01-빈편"
cat > "$TMP/fake-collect.sh" <<'EOF'
#!/usr/bin/env bash
echo "COLLECT_CALLED $*" >> "$LT_COLLECT_LOG"
EOF
chmod +x "$TMP/fake-collect.sh"
LT_COLLECT_LOG="$TMP/collect.log" LT_COLLECT_SH="$TMP/fake-collect.sh" \
  python3 scripts/mine-questions.py "$TMP/2026-09-01-빈편" \
          --corpus-root "$TMP/빈코퍼스" >/dev/null 2>&1
if [ -f "$TMP/collect.log" ]; then ok "후보가 부족하니 수집을 불렀다"
else ng "후보가 0인데 수집을 안 불렀다"; fi
# 🔴 재귀 금지 — 수집해도 여전히 0이면 **한 번만** 부른다
N="$(grep -c COLLECT_CALLED "$TMP/collect.log" 2>/dev/null || echo 0)"
[ "$N" -le 2 ] && ok "수집을 한 번만 불렀다 (kin+cafe = 2회)" \
               || ng "수집을 $N 회 불렀다 — 재귀하고 있다"

echo "── 키가 없으면 조용히 0건이 아니다"
LT_COLLECT_LOG="$TMP/c2.log" LT_COLLECT_SH="/bin/false" \
  python3 scripts/mine-questions.py "$TMP/2026-09-01-빈편" \
          --corpus-root "$TMP/빈코퍼스" >/dev/null 2>&1
[ $? -eq 2 ] && ok "수집이 실패하면 종료코드 2" || ng "수집 실패인데 0 으로 끝났다"

echo "── --no-collect 는 수집을 안 부른다"
LT_COLLECT_LOG="$TMP/c3.log" LT_COLLECT_SH="$TMP/fake-collect.sh" \
  python3 scripts/mine-questions.py "$TMP/2026-09-01-빈편" \
          --corpus-root "$TMP/빈코퍼스" --no-collect >/dev/null 2>&1
[ ! -f "$TMP/c3.log" ] && ok "--no-collect 가 먹는다" || ng "--no-collect 인데 수집했다"

echo "── 채택"
cp -R "$FIX/편-storyboard있음" "$TMP/2026-09-01-채택편"
printf '어제 밤에 책을 폈어요.\n\n부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?\n' \
  > "$TMP/2026-09-01-채택편/caption.txt"
python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" --corpus-root "$CORPUS" >/dev/null 2>&1
python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" --adopt 0 \
        --line "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?" >/dev/null 2>&1
[ $? -eq 0 ] && ok "캡션에 있는 줄은 채택된다" || ng "정상 채택이 거부됐다"

python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" --adopt 0 \
        --line "캡션에 없는 문장이에요?" >/dev/null 2>&1
[ $? -eq 2 ] && ok "캡션에 없는 줄은 거부된다" || ng "캡션에 없는 줄이 통과했다"

python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" \
        --adopt-off-corpus "사용자 리라이트" \
        --line "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?" >/dev/null 2>&1
if [ $? -eq 0 ] && python3 - "$TMP/2026-09-01-채택편/caption-question.json" <<'PY'
import json,sys
c=json.load(open(sys.argv[1],encoding="utf-8"))["chosen"]
sys.exit(0 if c and c["index"] is None and c.get("offCorpus") else 1)
PY
then ok "탈출구(offCorpus)가 기록된다"; else ng "offCorpus 가 기록 안 됐다"; fi

python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" --adopt 0 --line "   " >/dev/null 2>&1
[ $? -eq 2 ] && ok "공백만 준 --line 은 거부된다" || ng "공백만 준 --line 이 통과했다"

python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" --adopt 0 --line "?" >/dev/null 2>&1
[ $? -eq 2 ] && ok "캡션의 조각(«?»)은 거부된다" || ng "조각이 한 줄 행세로 통과했다"

# 🔴 2026-08-31 전체 리뷰 — 여기서 실패한 것들이다. 셋 다 «조용히 틀린» 종류다.
echo "── 재채굴이 채택을 지우지 않는다 (전체 리뷰 C1)"
cp -R "$FIX/편-storyboard있음" "$TMP/2026-09-01-재채굴편"
printf '어제 밤에 책을 폈어요.\n\n부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?\n' \
  > "$TMP/2026-09-01-재채굴편/caption.txt"
RQ="$TMP/2026-09-01-재채굴편/caption-question.json"
python3 scripts/mine-questions.py "$TMP/2026-09-01-재채굴편" --corpus-root "$CORPUS" >/dev/null 2>&1
python3 scripts/mine-questions.py "$TMP/2026-09-01-재채굴편" --adopt 0 \
        --line "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?" >/dev/null 2>&1
# 🔴 채택은 «후보 원문»도 같이 적는다 — `index` 만으론 순위가 바뀌면 다른 문장을 뜻한다
if python3 - "$RQ" <<'PY'
import json, sys
c = json.load(open(sys.argv[1], encoding="utf-8"))["chosen"]
sys.exit(0 if c and c.get("text") else 1)
PY
then ok "채택이 후보 원문(text)을 같이 적는다"; else ng "chosen.text 가 없다 — index 가 유일한 연결고리다"; fi

# 🔴 이게 C1 본체다 — SKILL 이 시키는 재실행이 사람의 채택을 지우고 있었다
python3 scripts/mine-questions.py "$TMP/2026-09-01-재채굴편" --corpus-root "$CORPUS" >/dev/null 2>&1
if python3 - "$RQ" <<'PY'
import json, sys
c = json.load(open(sys.argv[1], encoding="utf-8"))["chosen"]
sys.exit(0 if c and c.get("line") else 1)
PY
then ok "재채굴 뒤에도 chosen 이 살아 있다"; else ng "재채굴이 채택을 지웠다 — 게이트 Q1 이 반려한다"; fi

# 후보가 바뀌면 사람이 알아야 한다 (이어받은 index 가 다른 문장을 가리킬 수 있다)
mkdir -p "$TMP/다른코퍼스/data/naver"
cat > "$TMP/다른코퍼스/data/naver/2026-08-19-cafe-글자.json" <<'EOF'
[
  {"title": "6세 아이 글자공부 다들 어떻게 하고 계세요?", "description": ""},
  {"title": "6세 아이 글자 언제부터 시작하셨어요?", "description": ""},
  {"title": "5세 아이 그림책 어떻게 읽어주시나요", "description": ""}
]
EOF
OUT="$(python3 scripts/mine-questions.py "$TMP/2026-09-01-재채굴편" \
       --corpus-root "$TMP/다른코퍼스" --no-collect 2>&1)"
case "$OUT" in
  *"후보 목록이 바뀌었습니다"*) ok "후보가 바뀌면 출력에 찍는다" ;;
  *) ng "후보가 바뀌었는데 조용하다" ;;
esac

echo "── 채택 플래그 없는 --line 은 조용히 무시되지 않는다 (전체 리뷰 C1b)"
python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" \
        --line "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?" >/dev/null 2>&1
[ $? -eq 2 ] && ok "--line 단독은 거부된다" || ng "--line 단독이 재채굴로 빠졌다 — 채택한 줄 알고 넘어간다"

echo "── --adopt 와 --adopt-off-corpus 를 같이 주면 거부한다 (이월 #9)"
python3 scripts/mine-questions.py "$TMP/2026-09-01-채택편" --adopt 0 \
        --adopt-off-corpus "이유" --line "x" >/dev/null 2>&1
[ $? -eq 2 ] && ok "상호배타 — 종료코드 2" || ng "둘을 같이 줬는데 조용히 하나를 골랐다"

echo "── 쓰는 쪽이 읽는 쪽보다 넓지 않다 (전체 리뷰 I9)"
# 🔴 옛 판은 `--line` 이 캡션의 **어느 줄이든**(서명 블록 포함) 맞으면 받았고, 게이트 Q1 은
#    «훅부의 마지막 질문 줄»과 같아야 했다. 실측으로 서명 줄이 ✅ 를 받고 게이트가 반려했다.
cp -R "$FIX/편-storyboard있음" "$TMP/2026-09-01-자맞추기편"
cat > "$TMP/2026-09-01-자맞추기편/caption.txt" <<'EOF'
어제 밤에 책을 폈어요.

부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?

—
매일 밤 한 편, 리틀테일 (@littletale_official)

동화를 읽는 아이에서,
동화를 만드는 아이로.
EOF
python3 scripts/mine-questions.py "$TMP/2026-09-01-자맞추기편" --corpus-root "$CORPUS" >/dev/null 2>&1
python3 scripts/mine-questions.py "$TMP/2026-09-01-자맞추기편" --adopt 0 \
        --line "동화를 만드는 아이로." >/dev/null 2>&1
[ $? -eq 2 ] && ok "서명 블록의 줄은 채택되지 않는다" || ng "게이트가 반려할 줄을 쓰는 쪽이 받았다"
python3 scripts/mine-questions.py "$TMP/2026-09-01-자맞추기편" --adopt 0 \
        --line "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요?" >/dev/null 2>&1
[ $? -eq 0 ] && ok "훅부의 착지 질문 줄은 채택된다" || ng "정상 착지 질문이 거부됐다"

echo "── 채굴기가 남의 브랜치 스크립트를 실행하지 않는다 (전체 리뷰 I6)"
# 🔴 `collect()` 가 `root`(=본 체크아웃 · **다른 브랜치** · 항상 더러운 트리)의
#    `scripts/collect-naver.sh` 를 불렀다. 코퍼스만 공유하려던 결정이 코드까지 공유했고
#    CLAUDE.md §2 가 금지한 「남의 미커밋 변경」을 코드가 대신 밟았다.
#    🔴 실제로 API 를 때리지 않도록 `subprocess.run` 을 바꿔 끼고 «무엇을 부르는가»만 본다.
if python3 - <<'PY'
import importlib.util, os, sys, tempfile
spec = importlib.util.spec_from_file_location("mq", "scripts/mine-questions.py")
mq = importlib.util.module_from_spec(spec); spec.loader.exec_module(mq)
calls = []


class R:
    returncode, stdout, stderr = 0, "", ""


mq.subprocess.run = lambda cmd, **kw: (calls.append((cmd, kw)), R())[1]
here = os.path.dirname(os.path.abspath("scripts/mine-questions.py"))
bad = []
with tempfile.TemporaryDirectory() as d:
    os.makedirs(os.path.join(d, "scripts"))
    decoy = os.path.join(d, "scripts", "collect-naver.sh")
    open(decoy, "w").write("#!/bin/sh\n")            # 남의 체크아웃에 놓인 미끼
    mq.collect(d, ["한글"])
    if not calls:
        bad.append("수집기를 아예 안 불렀다")
    for cmd, kw in calls:
        if decoy in cmd:
            bad.append(f"남의 체크아웃 스크립트를 불렀다: {decoy}")
        if os.path.join(here, "collect-naver.sh") not in cmd:
            bad.append(f"내 체크아웃의 수집기가 아니다: {cmd}")
        if kw.get("cwd") != d:
            bad.append(f"출력이 코퍼스 쪽(cwd)에 안 간다: {kw.get('cwd')}")
for b in bad:
    print("      " + b)
sys.exit(1 if bad else 0)
PY
then ok "실행 파일은 내 체크아웃 · 출력만 코퍼스(cwd)"
else ng "수집기 경로가 남의 체크아웃을 가리킨다"; fi

echo; echo "합격 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
