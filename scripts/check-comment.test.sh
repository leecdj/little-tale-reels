#!/usr/bin/env bash
# 캡션·첫 댓글 검사기를 검사한다 — 「답을 아는 표본」에 대 본다 (2026-08-27 신설).
#
# 🔴 왜 있나: 이 검사기는 **사용자가 직접 쓴 원고를 세 번 반려했다.** 세 번 다 원인이
#   검사기 쪽이었다 — ①「A인가요, B인가요」를 B5 보기로 못 알아봄(2026-08-26)
#   ②「부모님에게는」·존대 종결을 A3 호명으로 못 알아봄(2026-08-26)
#   ③ ADR-0087 이 고백을 캡션으로 옮겼는데 A2「카드뉴스 훅부는 질문 1줄」이 남아
#     사용자가 Buffer 에 직접 쓴 카드뉴스 캡션을 반려함(2026-08-27 · 이 시험의 계기).
#   셋 다 «규격이 바뀐 걸 검사기만 몰랐다»이고, 셋 다 **다음 편을 쓸 때야** 드러났다.
#   답을 모르는 채로 재는 도구를 고치면 도구가 틀렸는지 원고가 틀렸는지 알 수 없다.
#   그래서 답이 정해진 표본을 박아 두고 검사기가 그 답을 내는지 먼저 본다.
#
# 표본은 `tests/fixtures/caption/` 에 있다 — **본보기가 아니라 시험지다**(그 폴더의 README).
set -uo pipefail
cd "$(dirname "$0")/.."
FIX="tests/fixtures/caption"
PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }

# run <pass|fail> <기대 문구 또는 -> <폴더…>
run(){
  local want="$1" needle="$2"; shift 2
  local d out rc got
  for d in "$@"; do
    [ -d "$d" ] || { ng "표본이 없습니다: $d"; return; }
  done
  out="$(python3 scripts/check-comment.py "$@" 2>&1)"; rc=$?
  got=pass; [ "$rc" -ne 0 ] && got=fail
  local label; label="$(basename "$1")"; [ "$#" -gt 1 ] && label="$label + $(basename "$2")"
  if [ "$got" != "$want" ]; then
    ng "$label — $want 이어야 하는데 $got 로 판정했습니다. 검사기가 틀렸습니다"
    printf '%s\n' "$out" | sed 's/^/      /'
    return
  fi
  # 🔴 «실패했다»만 보면 **엉뚱한 이유로 실패한 것**을 통과로 센다. 규칙을 못 박는다.
  if [ "$needle" != "-" ] && ! printf '%s' "$out" | grep -qF -- "$needle"; then
    ng "$label — $got 은 맞는데 이유가 다릅니다 (기대: «$needle»)"
    printf '%s\n' "$out" | sed 's/^/      /'
    return
  fi
  ok "$label → $got"
}

[ -d "$FIX" ] || { echo "❌ 표본 폴더가 없습니다: $FIX"; exit 1; }

echo "── 합격이어야 하는 것"
# 🔴 이게 이 시험의 이유다 — 사용자가 Buffer 에 직접 쓴 카드뉴스 캡션(ADR-0087 고백 골격).
#    2026-08-27 실측: post 6a8f0c3633bdae0f299c5d25 · ImageAsset 8개 · firstComment 빈칸.
run pass - "$FIX/pass-고백캡션"
# 옛 편은 첫 댓글이 아직 있다. 소급해서 조르지 않는다 (ADR-0087 조항 3).
# 🔴 이 표본은 캡션 질문과 착지 질문이 **글자까지 같다** — ADR-0074 가 시키는 그대로다.
#    한 편의 두 면이 서로를 «중복»으로 신고하면 안 된다.
run pass - "$FIX/pass-옛편-첫댓글있음"

echo "── 불합격이어야 하는 것"
# 첫 댓글도 없고 캡션도 질문 한 줄 = 7층 고백이 통째로 증발했다.
run fail "A2 캡션 훅부가 1덩어리" "$FIX/fail-고백이없다"
run fail "A2 묻는 물음표가 3개"   "$FIX/fail-물음표셋"
run fail "서명 블록이 없다"        "$FIX/fail-서명없음"
# B3 중복 — **폴더를 둘 이상 줘야만 돈다.** 한 편만 주면 절대 안 잡히는 종류다.
run fail "편을 가로지르는 중복"    "$FIX/dup-편ㄱ" "$FIX/dup-편ㄴ"

# 🔴 v3 (2026-08-27 · ADR-0113) — 셋 다 «다른 건 다 맞는데 이것 하나만 틀린» 표본이다.
#    한 표본이 여러 이유로 떨어지면 «무엇을 재는 검사인지»가 흐려진다.
run fail "A8 고백부에 인용부호가 있다"        "$FIX/fail-인용부호"
run fail "A9 한 줄이 문장을 둘 이상 물고 있다" "$FIX/fail-두문장한줄"
run fail "이모지가 고백부에 0개"              "$FIX/fail-이모지부족"

# 🔴 A6 (ADR-0067 D3) — 규칙은 2026-08-25 에 섰는데 **기계가 없어서 이틀 만에 12편에서
#    사라졌다.** 이 표본이 그 자리를 지킨다. 팔로우 한 줄 말고는 전부 규격대로다.
run fail "A6 팔로우 한 줄이 없다"             "$FIX/fail-팔로우없음"

# 🔴 출처 표기는 겹쳐도 된다 — 두 편이 같은 연구를 지면 서지는 **글자까지 같아야** 맞다.
#    옛 판은 인용 줄 하나 때문에 두 편을 중복으로 반려했다(실측: 아직글을못읽어요 ·
#    이미읽고있어요4 — 문장은 전부 달랐다). 겹침은 «표현»의 문제고 서지는 표현이 아니다.
run pass - "$FIX/cite-편ㄱ" "$FIX/cite-편ㄴ"

echo "── 착지 질문 근거 (ADR-0144 · Q_DATE 2026-08-31)"
run pass - "$FIX/2026-09-01-pass-질문근거있음"
run pass - "$FIX/2026-09-01-pass-탈출구"
run fail "Q1 caption-question.json 이 없다" "$FIX/2026-09-01-fail-근거없음"
run fail "Q3 착지 질문이 아직 «두 갈래»다" "$FIX/2026-09-01-fail-두갈래"
# 🔴 리뷰 1라운드 회귀 — Q3 를 `CHOICE` 로 재면 이 줄이 «두 갈래»로 오탐한다.
#    「A인지, B인지」 정규식이 「어떻게 버티시는지,」 하나에 걸리기 때문이다. 갈림은
#    «나란한 어미 두 개»고, 이 줄은 하나뿐이다 — `FORK` 는 안 걸려야 한다.
run pass - "$FIX/2026-09-01-pass-갈림아님"
# 🔴 소급 면제 — 날짜 없는 옛 표본은 Q 규칙을 안 받는다. 이게 깨지면 기존 편이 전부 반려된다.
run pass - "$FIX/pass-고백캡션"

# 🔴 2026-08-31 전체 리뷰 — 아래는 태스크 경계를 넘어서야 보이던 결함들이다.
echo "── 공백으로 가른 갈림도 갈림이다 (전체 리뷰 I1)"
# 옛 `FORK` 는 구분자가 `[,·?]` 뿐이라 **쉼표 없이 공백으로 가른** 갈림을 놓쳤다.
# 큐 실측: 질문줄 21편 중 갈림 12개인데 7개만 잡혔다(재현율 58%).
run fail "Q3 착지 질문이 아직 «두 갈래»다" "$FIX/2026-09-01-fail-공백갈림"

echo "── 면제여도 근거 파일이 있으면 검사한다 (전체 리뷰 I3)"
# 🔴 소급 면제는 **면제지 강제가 아니다**(스펙 §8-3). 옛 판은 파일 존재를 안 보고 통째로
#    면제해서, 옛 편을 소급 채굴해 근거가 생겨도 아무도 안 읽었다.
run fail "Q1 caption-question.json 의 \`chosen\` 이 비었다" "$FIX/2026-08-30-fail-면제인데근거있음"

echo "── 깨진 근거 파일 하나가 검사기 전체를 죽이지 않는다 (전체 리뷰 I4)"
# 🔴 옛 판은 `json.loads` 예외만 잡고 꼴은 안 봐서 아래 다섯이 전부 `AttributeError`
#    트레이스백으로 **실행을 중단**시켰다 — 그 편 하나가 아니라 뒤 편이 전부 안 검사됐다.
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT      # 🔴 고정 이름을 안 쓴다 (CLAUDE.md §4)
cp -R "$FIX/2026-09-01-pass-질문근거있음" "$TMP/2026-09-02-깨진근거"
cp -R "$FIX/2026-09-01-pass-탈출구"       "$TMP/2026-09-03-뒤에오는편"
i=0
for BROKEN in 'null' '[]' '"x"' '{"chosen":"abc"}' '{"chosen":[1]}'; do
  i=$((i+1))
  printf '%s' "$BROKEN" > "$TMP/2026-09-02-깨진근거/caption-question.json"
  OUT="$(python3 scripts/check-comment.py "$TMP/2026-09-02-깨진근거" \
         "$TMP/2026-09-03-뒤에오는편" 2>&1)"; RC=$?
  if printf '%s' "$OUT" | grep -q "Traceback"; then
    ng "깨진 근거 ⑤$i «$BROKEN» — 트레이스백으로 죽었다"
    printf '%s\n' "$OUT" | sed 's/^/      /'
  elif [ "$RC" -eq 0 ]; then
    ng "깨진 근거 ⑤$i «$BROKEN» — 조용히 통과했다"
  elif ! printf '%s' "$OUT" | grep -q "2026-09-03-뒤에오는편"; then
    ng "깨진 근거 ⑤$i «$BROKEN» — 뒤 편이 검사되지 않았다 (실행이 중단됐다)"
  else
    ok "깨진 근거 ⑤$i «$BROKEN» — 그 편만 실패하고 뒤 편은 검사된다"
  fi
done

echo "── 닫힌형 착지는 Q2 경고를 받는다 (warn — 사람 원고를 막지 않는다)"
# 🔴 Q2 는 «뜻»을 재는 자라 `warn` 이다(스펙 §8-2). 그래서 실패로는 안 잡히고 —
#    이 단언이 없으면 Q2 가 통째로 사라져도 시험이 초록불이다(CLAUDE.md §9).
cp -R "$FIX/2026-09-01-pass-질문근거있음" "$TMP/2026-09-04-닫힌형착지"
CLOSED="부모님들은 아이가 글자를 못 읽을 때 그냥 두시나요? 🥹"
python3 - "$TMP/2026-09-04-닫힌형착지" "$CLOSED" <<'PY'
import json, os, sys
d, closed = sys.argv[1], sys.argv[2]
cap = os.path.join(d, "caption.txt")
t = open(cap, encoding="utf-8").read().replace(
    "부모님들은 아이가 글자를 못 읽을 때 어떻게 하세요? 🥹", closed)
open(cap, "w", encoding="utf-8").write(t)
p = os.path.join(d, "caption-question.json")
j = json.load(open(p, encoding="utf-8"))
j["chosen"]["line"] = closed
json.dump(j, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
PY
run pass "Q2 착지 질문이 열린형이 아니다" "$TMP/2026-09-04-닫힌형착지"

echo "── 열린형 표지·착지 질문 자는 한 곳에 있다 (전체 리뷰 I2·I9·이월 #12)"
if python3 - <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("cs", "scripts/_caption_shape.py")
cs = importlib.util.module_from_spec(spec); spec.loader.exec_module(cs)
bad = []
# 🔴 우리 캡션 착지 질문 55줄 중 12줄이 이 꼴이다 — 옛 6개 목록으로는 하나도 안 걸렸다
for q in ("부모님들은 뭐라고 해주시나요?", "책 넘기기 전에 무슨 질문을 하세요?"):
    if not cs.is_open(q):
        bad.append(f"열린형인데 닫힌형으로 봤다: {q}")
if cs.is_open("이런 경우, 부모도 사과해야 할까요?"):
    bad.append("닫힌형인데 열린형으로 봤다")
# 이월 #12 — 따옴표 안의 «?» 는 장면이지 질문이 아니다 (`_asking_marks` 와 같은 자)
hook = '어젯밤에 아이가 "엄마, 나 못해?" 하고 물었어요.\n\n부모님들은 어떻게 하세요?'
if cs.last_question(hook) != "부모님들은 어떻게 하세요?":
    bad.append(f"착지 질문을 잘못 골랐다: {cs.last_question(hook)!r}")
if cs.last_question('아이가 "왜?" 하고 물었어요.') != "":
    bad.append("인용만 있는 줄을 착지 질문으로 봤다")
# 게이트가 자기 목록을 안 갖는다 (사전 두 벌 금지)
src = open("scripts/check-comment.py", encoding="utf-8").read()
if '"어디까지"' in src:
    bad.append("check-comment.py 가 열린형 표지 목록을 또 들고 있다")
for b in bad:
    print("      " + b)
sys.exit(1 if bad else 0)
PY
then ok "OPEN_MARK·last_question 이 «_caption_shape.py» 한 곳에서 나온다"
else ng "공유 모듈이 갈렸다 — 사전을 두 벌 두면 한쪽만 고치는 사고가 난다"; fi

# 🔴 2026-09-01 (P1 게이트 감사 §3-③) — B5·B7 이 «어느 시험도 안 재는» 규칙이었다.
#    B5 는 회귀 이력이 실재한다: «인가요» 꼴을 CHOICE 가 못 받아 **사용자가 Buffer 에서
#    직접 고친 정상 원고 4편을 반려**했다 (check-comment.py CHOICE ④ · 2026-08-26).
#    정규식 한 줄이 네 갈래를 감당하므로 네 갈래 + 반려됐던 실문장을 여기 못 박는다.
echo "── B5 «보기» 네 갈래 (CHOICE ①~④ · 2026-08-26 «인가요» 회귀)"
# mkc <폴더이름> <착지 질문부> — 다른 규칙은 전부 통과하는 첫 댓글에 질문부만 바꿔 끼운다.
mkc() {
  local d="$TMP/$1"; mkdir -p "$d"
  printf '어젯밤에도 현관 앞에서 삼십 분을 서 있었어요.\n달래도 안 되고, 혼내도 안 되고요.\n\n솔직히 그날은 그냥 나가버리고 싶었어요.\n\n%s\n' "$2" > "$d/comment.txt"
  echo "$d"
}
b5c() { python3 scripts/check-comment.py "$1" 2>&1 | grep -c 'B5 질문 뒤에'; }

D="$(mkc b5-1-인지 '부모님들은 먼저 다가가시는지, 그냥 기다리시는지 궁금해요?')"
[ "$(b5c "$D")" = 0 ] && ok "①「A인지, B인지」를 B5 보기로 알아본다" \
                      || ng "①「A인지, B인지」를 B5 보기로 못 알아봤다"
D="$(mkc b5-2-나요 '부모님들은 먼저 달래시나요, 다 울게 두시나요?')"
[ "$(b5c "$D")" = 0 ] && ok "②「A하시나요, B하시나요」를 B5 보기로 알아본다" \
                      || ng "②「A하시나요, B하시나요」를 B5 보기로 못 알아봤다"
D="$(mkc b5-3-본보기 '그날 밤 다들 어떻게 넘기셨어요?
"그때 나는 이렇게 했다" 하는 경험담 좀 풀어주세요.')"
[ "$(b5c "$D")" = 0 ] && ok "③ 답의 본보기 문장을 B5 보기로 알아본다 (사용자 원고 2026-08-20 꼴)" \
                      || ng "③ 본보기 문장을 B5 보기로 못 알아봤다"
# 🔴 ④ 회귀의 실문장 — 사용자가 Buffer 에서 고친 원고 그대로다 (내일이면 · 못하면어떡해).
#    옛 CHOICE ② 의 «나요,…나요» 가 이 둘을 못 받아 정상 원고를 반려했다.
D="$(mkc b5-4-인가요 '부모님에게는 위로인가요, 아쉬움인가요?')"
[ "$(b5c "$D")" = 0 ] && ok "④「A인가요, B인가요」를 B5 보기로 알아본다 (내일이면 실문장)" \
                      || ng "④「인가요」 B5 회귀 — 반려됐던 실문장을 또 반려한다"
D="$(mkc b5-4-편인가요 '일부러 들려주는 편인가요, 되도록 숨기는 편인가요?')"
[ "$(b5c "$D")" = 0 ] && ok "④「A편인가요, B편인가요」를 B5 보기로 알아본다 (못하면어떡해 실문장)" \
                      || ng "④「편인가요」 B5 회귀 — 반려됐던 실문장을 또 반려한다"
D="$(mkc b5-4-물음표 '그 자리에서 바로 잡아주시나요? 나중에 따로 말하시나요?')"
[ "$(b5c "$D")" = 0 ] && ok "④ 물음표로 가른 「A하시나요? B하시나요?」도 B5 보기로 받는다" \
                      || ng "④ 물음표 구분자를 B5 보기로 못 알아봤다"
# 🔴 양방향 — 보기가 정말 없으면 경고가 떠야 한다. 이 단언이 없으면 CHOICE 가 통째로
#    사라져도(모든 질문을 보기로 인정해도) 위 여섯이 전부 초록이다 (CLAUDE.md §9).
D="$(mkc b5-보기없음 '부모님들은 다들 어떻게 하고 계세요?')"
[ "$(b5c "$D")" = 1 ] && ok "보기 없는 질문에는 B5 경고가 뜬다 (양방향)" \
                      || ng "보기 없는 질문이 B5 경고 없이 지나갔다 — 규칙이 죽었다"
run fail "B5 열린 질문이 없다" "$(mkc b5-질문없음 '오늘도 다들 고생 많으셨어요.')"

echo "── B7 시대 분기 (ADR-0014 첫 댓글 3~5개 ↔ ADR-0031 캡션 맨 끝 · 경계 2026-08-19)"
# 🔴 하드 실패 규칙인데(err) 시대 분기가 있어 조용히 틀리기 좋은 자리다 (감사 §3-③).
#    폴더명 날짜가 규격을 정한다 — 같은 첫 댓글이 날짜에 따라 통과/반려가 갈려야 한다.
OLDQ='부모님들은 먼저 달래시나요, 다 울게 두시나요?

#육아일상 #네살아이 #부모마음 #떼쓰기'
D="$(mkc 2026-08-16-옛편정상 "$OLDQ")"
[ "$(python3 scripts/check-comment.py "$D" 2>&1 | grep -c 'B7')" = 0 ] \
  && ok "옛 편(ADR-0014)의 첫 댓글 해시태그 4개는 B7 이 통과시킨다" \
  || ng "옛 편의 정상 해시태그를 B7 이 반려했다"
run fail "B7 해시태그가 2개 — 3~5개다 (ADR-0014 시절 편)" \
  "$(mkc 2026-08-16-옛편두개 '부모님들은 먼저 달래시나요, 다 울게 두시나요?

#육아일상 #부모마음')"
# 🔴 소급 면제는 면제지 강제가 아니다 (2026-08-24 사용자 «첫 댓글이 없는 게 좋은 거고») —
#    옛 편을 오늘 다시 쓰면 태그 0개가 정답이다. 실측: 거짓말(08-17) 편이 이걸로 반려됐었다.
D="$(mkc 2026-08-16-옛편무태그 '부모님들은 먼저 달래시나요, 다 울게 두시나요?')"
[ "$(python3 scripts/check-comment.py "$D" 2>&1 | grep -c 'B7')" = 0 ] \
  && ok "옛 편의 해시태그 0개도 B7 이 통과시킨다 (면제지 강제가 아니다)" \
  || ng "옛 편에 B7 이 옛 규격을 강요했다 — 2026-08-24 에 고친 자리가 되살아났다"
run fail "B7 첫 댓글에 해시태그 4개" \
  "$(mkc 2026-08-26-새편태그 "$OLDQ")"
# 캡션 쪽 — ADR-0031 이후 편은 해시태그가 캡션 맨 끝 3~5개다. 모자라면 잡는다.
cp -R "$FIX/pass-고백캡션" "$TMP/2026-09-05-캡션태그부족"
python3 - "$TMP/2026-09-05-캡션태그부족/caption.txt" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding="utf-8").read().replace(
    "#부부육아 #결혼생활 #육아동지 #부모마음", "#부부육아 #결혼생활")
open(p, "w", encoding="utf-8").write(t)
PY
run fail "B7 캡션 해시태그가 2개" "$TMP/2026-09-05-캡션태그부족"

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" -eq 0 ]
