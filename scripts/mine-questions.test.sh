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
python3 scripts/mine-questions.py "$TMP/2026-09-01-퇴근편" --corpus-root "$CORPUS" >/dev/null 2>&1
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
for r in context ad age clinical closed; do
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

echo; echo "합격 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
