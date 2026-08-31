#!/usr/bin/env bash
# rank-questions.py 판정 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 여기 있는 케이스는 **전부 2026-08-17 에 실제로 틀렸던 것**이다. 같은 뿌리의 실수가
#    세 번 났다 — «부분 문자열은 뜻이 아니다»:
#      · 「떼」   가 「한글 떼기」·「기저귀 떼기」를 떼쓰기로 분류했다
#      · 「아이」 가 「아이폰」·「아이패드」를 육아 맥락으로 통과시켰다 (미디어·영상 1위)
#      · 나이 검사가 없어 「돌 지난 아기」·「초3」이 4~8세 표본에 섞였다
#    네 번째는 다른 종류다 — 원천이 질문판이면 어미 검사를 걸면 안 된다(지식iN).
#
# 🔴 골든 파트(2026-08-31 추가): 공통 필터를 `_parent_questions.py` 로 빼는
#    리팩터링이 주제 순위를 바꾸지 않았음을 고정한다. 골든은 **본 체크아웃**에서
#    떠야 한다 — `data/naver` 는 gitignore 라 워크트리엔 없고, 코퍼스가 0이면
#    이 파트는 «둘 다 빈손»으로 통과해 버린다(조용히 헛도는 게이트).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0

python3 - <<'PY'
import importlib.util, json, os, sys, tempfile

spec = importlib.util.spec_from_file_location("rq", "scripts/rank-questions.py")
rq = importlib.util.module_from_spec(spec)
spec.loader.exec_module(rq)

fail = 0


def t(name, got, want):
    global fail
    if got == want:
        print(f"  ✓ {name}")
    else:
        print(f"  ✗ {name} — 기대 {want!r}, 받음 {got!r}")
        fail += 1


print("▶ rank-questions.py")
print("② 「떼」는 어간까지 붙어야 떼쓰기다")
EMO = "떼쓰기·감정폭발"
t("「한글 떼기」는 떼쓰기가 아니다", rq.topic_of("6세 한글 떼기 잘 되시나요.???") == EMO, False)
t("「기저귀 떼기」는 떼쓰기가 아니다", rq.topic_of("기저귀 떼기를 하는데 쉬하는걸 무서워해요") == EMO, False)
t("「떼를 써요」는 떼쓰기다", rq.topic_of("5세 남아 떼를 너무 써요"), EMO)
t("「떼쓰기」는 떼쓰기다", rq.topic_of("5세 아이 울며 떼쓰기 여전하나요?"), EMO)
t("「생떼」는 떼쓰기다", rq.topic_of("6세 아이가 생떼를 부려요"), EMO)

print("③ 4~8세 밖이 «명시된» 것만 버린다")
t("「돌 지난 아기」 버림", rq.age_out_of_range("돌 지난 아기, 분리불안 어떻게 극복할까?"), True)
t("「초3」 버림", rq.age_out_of_range("초3 아이 편식, 진료 받아야할까요?"), True)
t("「신생아」 버림", rq.age_out_of_range("신생아 잠투정 어떡하죠"), True)
t("「12세」 버림", rq.age_out_of_range("12세 아이 반항이 심해요"), True)
t("「30개월」 버림", rq.age_out_of_range("30개월 아기 말이 늦어요"), True)
t("「53개월」은 4.4세라 통과", rq.age_out_of_range("6세아이 (53개월) 친구 가려서 놀게 해줘야할까요?"), False)
t("「만5세」 통과", rq.age_out_of_range("만5세 아이가 거짓말하는 특징이 무엇인가요?"), False)
t("나이 언급이 없으면 통과", rq.age_out_of_range("아이가 자꾸 질투를 하는데 어떻하죠"), False)
t("범위 안이 하나라도 있으면 통과", rq.age_out_of_range("7세아들이 겁이많아 5세여동생도"), False)

print("④ 「아이」의 거짓 친구는 육아 맥락이 아니다")
t("아이폰·아이패드 거부", rq.in_context("iOS 14, 아이폰 아이패드에서 4K HDR 유튜브 영상 본다?"), False)
t("아이돌 거부", rq.in_context("아이돌 사진?! 대박이네요"), False)
t("아이스크림 거부", rq.in_context("아이스크림 추천해주세요"), False)
t("진짜 아이는 통과", rq.in_context("5세 아이 유튜브 너무 많이 봐요"), True)
t("거짓 친구와 진짜가 같이 있으면 통과", rq.in_context("아이폰 보여달라고 떼쓰는 5세 아이 어떡하죠"), True)

print("⑤ 원천별 취급 — 지식iN은 질문판, 댓글은 기본 제외")
with tempfile.TemporaryDirectory() as d:
    os.makedirs(f"{d}/data/naver")
    os.makedirs(f"{d}/data/comments")
    # 「…는데요」는 어미 질문 검사를 통과하지 못한다 — 지식iN에서만 살아야 한다
    story = [{"title": "6세 아이가 친구를 때리는데요", "link": "x",
              "description": "", "source": "지식iN", "postdate": None}]
    json.dump(story, open(f"{d}/data/naver/2026-01-01-kin-a.json", "w"), ensure_ascii=False)
    json.dump(story, open(f"{d}/data/naver/2026-01-01-cafe-a.json", "w"), ensure_ascii=False)
    json.dump([{"text": "5세 아이 훈육 어떻게 하나요?"}],
              open(f"{d}/data/comments/a.json", "w"), ensure_ascii=False)

    srcs = [s for _, _, s in rq.harvest(d)]
    t("지식iN은 사연형 어미도 질문으로 센다", "지식iN" in srcs, True)
    t("같은 문장이 카페 파일에선 안 잡힌다", srcs.count("naver"), 0)
    t("댓글은 기본으로 안 읽는다", "youtube" in srcs, False)
    t("--include-comments 면 읽는다",
      "youtube" in [s for _, _, s in rq.harvest(d, include_comments=True)], True)

print(f"\n{'❌ 실패 ' + str(fail) + '건' if fail else '✅ 전부 통과'}")
sys.exit(1 if fail else 0)
PY
[ $? -ne 0 ] && FAIL=1

echo
echo "▶ 골든 — 리팩터링 전후 rank-questions.py 출력이 같은가"
G=tests/golden/rank-questions.txt
if [ ! -f "$G" ]; then
  echo "  ❌ 골든이 없습니다: $G"; FAIL=1
elif ! grep -q "회  " "$G"; then
  echo "  ❌ 골든에 주제 줄이 없습니다 — 코퍼스가 안 보이는 곳에서 떴습니다"; FAIL=1
else
  OUT="$(python3 scripts/rank-questions.py --top 40 --min 1 2>&1)"
  if ! printf '%s' "$OUT" | grep -q "회  "; then
    echo "  ⏭  코퍼스가 없어 건너뜁니다 (본 체크아웃에서 돌리세요)"
  elif diff -u "$G" <(printf '%s\n' "$OUT") > /tmp/rankdiff.$$ 2>&1; then
    echo "  ✓ 리팩터링 전후 출력이 같습니다"; rm -f /tmp/rankdiff.$$
  else
    echo "  ✗ 출력이 달라졌습니다 — 리팩터링이 순위를 바꿨습니다"
    sed 's/^/      /' /tmp/rankdiff.$$; rm -f /tmp/rankdiff.$$
    FAIL=1
  fi
fi

exit $FAIL
