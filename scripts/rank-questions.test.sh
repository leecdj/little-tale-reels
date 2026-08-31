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
# 🔴 골든 파트(2026-08-31 추가 · 같은 날 전체 리뷰 I5 로 고침): 공통 필터를
#    `_parent_questions.py` 로 빼는 리팩터링이 주제 순위를 바꾸지 않았음을 고정한다.
#    🔴 **골든은 이제 `tests/fixtures/rank/corpus` 에 대고 잰다.** 첫 판은 본 체크아웃의
#    `data/naver` 에 댔는데 그게 두 가지로 헛돌았다:
#      ① `data/naver` 는 gitignore 라 **워크트리엔 없다** → 「⏭ 건너뜁니다」로 끝났다.
#         CLAUDE.md §8 은 작업을 워크트리에서 하라고 하는데, 리팩터링의 유일한 안전망이
#         **작업하는 장소에서 안 도는** 셈이었다.
#      ② 그 코퍼스는 **gitignore 된 가변 로컬 상태**다. `mine-questions.py` 의 자동
#         수집이 상태를 늘리면 다음 골든이 「리팩터링이 순위를 바꿨습니다」라고
#         **거짓 고발**한다 — 골든이 재는 게 코드가 아니라 로컬 캐시가 된다.
#    표본 코퍼스는 주제 10종·질문 25개를 담아 **순위가 실제로 나온다**(빈손 통과 방지).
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
C=tests/fixtures/rank/corpus
# 🔴 `$$` 로 가른다 — 두 세션이 동시에 돌려도 안 겹친다 (CLAUDE.md §4)
D="$(mktemp -d)"; trap 'rm -rf "$D"' EXIT
if [ ! -d "$C/data/naver" ]; then
  echo "  ❌ 표본 코퍼스가 없습니다: $C/data/naver"; FAIL=1
elif [ ! -f "$G" ]; then
  echo "  ❌ 골든이 없습니다: $G"; FAIL=1
elif [ "$(grep -c "회  " "$G")" -lt 5 ]; then
  # 🔴 «둘 다 빈손»으로 통과하는 게 이 게이트의 옛 실패 방식이었다. 골든에 주제 줄이
  #    여러 개 있어야 순위를 재는 것이다 — 한두 줄이면 순위가 아니라 목록이다.
  echo "  ❌ 골든의 주제 줄이 $(grep -c "회  " "$G")개뿐입니다 — 순위를 재려면 표본을 키우세요"; FAIL=1
else
  OUT="$(python3 scripts/rank-questions.py --corpus-root "$C" --top 40 --min 1 2>&1)"
  if ! printf '%s' "$OUT" | grep -q "회  "; then
    echo "  ✗ 표본 코퍼스인데 주제 줄이 안 나왔습니다 — 필터가 표본을 통째로 버립니다"
    printf '%s\n' "$OUT" | sed 's/^/      /'
    FAIL=1
  elif diff -u "$G" <(printf '%s\n' "$OUT") > "$D/rankdiff" 2>&1; then
    echo "  ✓ 리팩터링 전후 출력이 같습니다 (주제 $(grep -c "회  " "$G")종)"
  else
    echo "  ✗ 출력이 달라졌습니다 — 리팩터링이 순위를 바꿨습니다"
    sed 's/^/      /' "$D/rankdiff"
    FAIL=1
  fi
fi

echo
echo "▶ --corpus-root — 손잡이가 실제로 먹는가 (전체 리뷰 I5)"
# 🔴 옛 판은 루트를 `__file__` 로 고정해서 «다른 코퍼스에 대 보는» 길이 없었다.
#    🔴 종료코드는 **1** 이다 — docstring 과 설계 스펙 §6-1 은 「2」라고 적었지만 코드는
#    `sys.exit("<문구>")` 라서 1 로 끝난다(파이썬이 문자열 인자를 stderr 로 찍고 1 을 낸다).
#    이 브랜치의 빚이 아니라 원래 그랬던 것이므로 **여기서 고치지 않고 실측대로 잰다** —
#    「0 이 아니다 + 안내 문구가 나온다」로 못 박는다(2026-08-31 전체 리뷰에서 보고).
mkdir -p "$D/빈코퍼스/data/naver"
echo '[]' > "$D/빈코퍼스/data/naver/2026-01-01-cafe-빈.json"
OUT2="$(python3 scripts/rank-questions.py --corpus-root "$D/빈코퍼스" 2>&1)"; RC2=$?
if [ "$RC2" -ne 0 ] && printf '%s' "$OUT2" | grep -q "읽을 자료가 없습니다"; then
  echo "  ✓ 빈 코퍼스를 주면 안내와 함께 실패한다 (레포 루트로 안 도망간다 · rc=$RC2)"
else
  echo "  ✗ 빈 코퍼스인데 통과했습니다 (rc=$RC2) — --corpus-root 가 안 먹습니다"
  printf '%s\n' "$OUT2" | sed 's/^/      /'
  FAIL=1
fi

exit $FAIL
