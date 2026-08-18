#!/usr/bin/env python3
"""부모가 **실제로 묻는 것**을 빈도순으로 세운다 — F3 정보성 리스트의 주제 공급기.

🔴 왜 생겼나 (2026-08-17):
릴스 F3(정보성 리스트)의 주제를 「자동 수집」으로 정하기로 했다(사용자 확정).
그런데 수집기는 **이미 다 있었다** — `collect-naver.sh`(맘카페·블로그) ·
`collect-comments.sh`(유튜브 댓글 본문) · `collect-youtube.sh`. 없던 건 모은 걸
**질문으로 뽑아 세는 조각**이다. 그래서 새 수집기를 짓지 않고 이것만 만든다.

🔴 무엇을 세는가 — **답이 없는 주제**를 센다:
반응 수(업보트·댓글)는 「잘 만든 콘텐츠」가 아니라 「답이 없는 주제」의 신호다
(`trend-scout` 트랙 C 원칙). 같은 질문이 여러 곳에서 반복되면 그건 수요다.

🔴 이 스크립트가 **하지 않는 것**:
  · 사실 판정 — 여기서 나온 건 «무엇을 궁금해하나»(수요)일 뿐 «그게 맞나»(사실)가 아니다.
    항목의 근거는 별도로 붙인다 (T1 공공기관 · T2 전문의 · T3 검증된 육아 상식).
    이 둘을 섞으면 **인기 있지만 근거 없는 주장**이 나온다 — 육아 브랜드에서 제일 위험하다.
  · 크롤링 — 공식 API 산출물(`data/naver`)만 읽는다.
    유튜브 댓글(`data/comments`)은 **기본 제외**다 — `--include-comments` 로만 켜진다.
    수율 0.16%에 노이즈가 순위를 뒤집었다 (2026-08-17 실측, `harvest` docstring 참고).

사용법:
  rank-questions.py                        # data/ 전체에서 상위 20
  rank-questions.py --top 40 --min 2       # 2회 이상 나온 것만 40개
  rank-questions.py --out data/trends/2026-08-17-questions.md

종료 코드: 0 = 성공 · 2 = 읽을 자료가 없다
"""
import argparse
import glob
import json
import os
import re
import sys
from collections import Counter

# 질문처럼 생긴 줄 — 물음표가 없어도 한국어는 어미로 질문이 된다
# 🔴 «어떻게»·«왜» 를 뺐다 — 문장 중간에 흔해서 사연을 통째로 끌고 왔다(실측).
Q_END = ("나요", "까요", "은가요", "인가요", "을까요", "할까요", "가요",
         "뭐예요", "뭔가요", "괜찮나요", "정상인가요", "맞나요", "어떡하죠", "어쩌죠")
Q_MARK = "?"

# 아이·육아 맥락이 아니면 버린다 (제품 후기·광고가 섞여 들어온다)
# 🔴 «떼» 를 «떼쓰» 로 좁혔다 (2026-08-17) — 맨 «떼» 는 「한글 떼기」·「기저귀 떼기」를
# 육아 맥락으로 통과시켰다. 「떼기」는 «뗀다»(습득·중단)이고 「떼쓰기」는 «생떼»다. 다른 말이다.
CTX = ("아이", "아기", "우리 애", "딸", "아들", "육아", "부모", "엄마", "아빠",
       "유치원", "어린이집", "네 살", "다섯 살", "여섯 살", "일곱 살", "훈육", "떼쓰")

# 🔴 «아이» 의 거짓 친구들 (2026-08-17 실측). 「iOS 14, 아이폰 아이패드에서 4K HDR 유튜브
# 영상 본다?」가 육아 맥락으로 통과해 `미디어·영상` 1위를 차지했다 — 「아이폰」의 «아이» 였다.
# CTX 검사 전에 이 말들을 지운다. 「떼」→「떼쓰」와 같은 종류의 실수다: **부분 문자열은 뜻이 아니다.**
CTX_FALSE = ("아이폰", "아이패드", "아이맥", "에어팟", "아이돌", "아이스", "아이라인",
             "아이섀도", "아이디", "아이콘", "아이템", "아이큐", "아이피", "아이오닉")

# 광고·후기 신호 — 네이버 블로그 검색에는 협찬 글이 많다
AD = ("협찬", "제공받아", "체험단", "쿠폰", "할인", "공구", "구매", "내돈내산",
      "추천드려요", "링크", "이벤트")

# 우리 독자는 4~8세 부모다 (제품 정의). 그 밖이 **명시된** 질문은 버린다.
# 🔴 2026-08-17: 「돌 지난 아기, 분리불안」·「초3 아이 편식」이 통과하고 있었다.
# 나이 언급이 **아예 없으면 통과**시킨다 — 수집 키워드가 이미 「5세」「6세」로 좁혀져 있고,
# 여기서 더 버리면 「아이가 자꾸 질투를 하는데 어떻하죠」 같은 진짜 질문을 잃는다.
AGE_OUT = ("돌 지난", "돌지난", "돌 아기", "돌아기", "신생아", "백일", "이앓이",
           "초등", "초1", "초2", "초3", "초4", "초5", "초6", "중학", "고등", "사춘기")
AGE_RE = re.compile(r"(\d{1,2})\s*세")
MONTH_RE = re.compile(r"(\d{1,3})\s*개월")
AGE_MIN, AGE_MAX = 4, 8


def age_out_of_range(t):
    """4~8세 밖이 **명시된** 것만 True. 나이 언급이 없으면 False(통과)."""
    if any(w in t for w in AGE_OUT):
        return True
    years = [int(n) for n in AGE_RE.findall(t)]
    if years and not any(AGE_MIN <= y <= AGE_MAX for y in years):
        return True
    # 개월로 쓰는 사람이 있다 — 「6세아이 (53개월)」. 4세=48개월 ~ 8세=107개월.
    months = [int(n) for n in MONTH_RE.findall(t)]
    if months and not any(AGE_MIN * 12 <= m <= AGE_MAX * 12 + 11 for m in months):
        return True
    return False

# 주제 묶음 — 질문 문장을 그대로 세면 전부 1회가 된다. **주제어로 묶어야** 빈도가 보인다.
# 🔴 이 목록이 곧 «우리가 볼 수 있는 주제의 한계»다. 새 주제가 보이면 여기 추가한다.
#
# 🔴 «한계»는 경고가 아니라 실측된 손실이었다 (2026-08-18). 사전 13종이 질문 712개 중
#    160개(23%)만 덮었고 나머지 552개를 **조용히 버리고 있었다** — 그중 행정·기관
#    (보육료·입소·교사)은 22개뿐이고 530개가 우리 영역이었다. 아래 5종을 실측에서 뽑아
#    넣으니 42%로 올랐고, **상위 7개 중 5개가 새로 들어온 주제**로 바뀌었다.
#    그래서 이제 미분류도 버리지 않고 센다(`main()` 이 «사전 밖» 비율을 찍는다).
#
# 🔴 순서가 곧 우선순위다 — `topic_of` 는 **처음 걸리는 것**을 쓴다. 좁은 주제를 위에 둔다:
#    「유치원 적응을 어려워합니다(포천 분리불안)」은 «분리불안» 이지 «기관 적응» 이 아니다.
TOPICS = {
    # 🔴 맨 «떼» 금지 (2026-08-17 실측). 「6세 한글 떼기」·「기저귀 떼기」가 여기로 들어왔다.
    # 「X 떼기」는 습득·중단이고 우리가 세려는 건 생떼다 — 어간까지 붙여야 갈린다.
    "떼쓰기·감정폭발": ("떼쓰", "떼써", "떼를", "생떼", "떼부리", "떼 부리",
                        "울음", "짜증", "화내", "분노", "드러누", "소리 질러"),
    "말·언어발달":    ("말이 늦", "말 안 해", "발음", "어휘", "말문", "옹알"),
    "분리불안":        ("분리불안", "떨어지기 싫", "등원 거부", "안 떨어지려"),
    # 🆕 2026-08-18 실측. 수요 2위(36회)인데 사전에 없어서 통째로 안 세어졌다.
    #    🔴 «분리불안» 아래에 둔다 — 그쪽이 더 좁은 진단명이다.
    "기관 적응":       ("적응", "등원", "안 가려", "안가려", "가기 싫", "가기싫"),
    "잠·수면":         ("잠", "수면", "밤에 깨", "잠투정", "낮잠"),
    "먹기·식습관":     ("안 먹", "편식", "밥", "식습관", "먹이"),
    "친구·사회성":     ("친구", "사회성", "같이 안 놀", "따돌", "양보"),
    "훈육·혼내기":     ("훈육", "혼내", "야단", "체벌", "버릇"),
    "거짓말·고집":     ("거짓말", "고집", "말 안 들", "반항"),
    "형제·질투":       ("동생", "형제", "질투", "첫째", "둘째"),
    "미디어·영상":     ("유튜브", "영상", "핸드폰", "미디어", "스마트폰", "티비"),
    "책·읽기":         ("책", "독서", "읽어주", "그림책", "한글"),
    "불안·두려움":     ("무서워", "겁", "불안", "악몽", "어둠"),
    "자존감·자신감":   ("자존감", "자신감", "위축", "소심"),
    # 🆕 2026-08-18 실측으로 들어온 넷. 전부 사전 밖에서 버려지던 것들이다.
    # 🔴 «성격·기질» 은 «자존감» 아래다 — 「소심」은 자존감 쪽이 더 구체적이다.
    "집중력·산만":     ("집중력", "산만", "주의력", "오래 못 앉", "가만히 못"),
    "성격·기질":       ("성격", "기질", "예민", "내성적", "활발"),
    # 🔴 «생활습관» 은 «먹기·식습관» 아래다 — 「식습관」이 「습관」에 먼저 걸리면 안 된다.
    "생활습관":        ("습관", "정리", "양치", "배변", "기저귀"),
    "학습 압박":       ("영어유치원", "학원", "선행", "공부 시켜", "사교육", "교육비"),
    # 🔴 «재되 만들지는 않는» 주제다. 표본이 틱·우울·학교폭력 같은 임상 영역이라 우리가
    #    근거 없이 들어갈 자리가 아니다(절대룰 7). 그래도 **사전에는 넣는다** — 안 넣으면
    #    사전 밖으로 숨어서 「수요가 없다」로 잘못 읽힌다. 편성 제외는 문서가 한다.
    "스트레스·마음":   ("스트레스", "우울", "틱", "강박", "눈치를"),
}


def looks_like_question(t):
    """🔴 «물음표가 어딘가 있다»로는 안 된다 (2026-08-17 실측).
    유튜브 댓글에는 농담·수다 안에 물음표가 널려 있어서, 그 기준으로는 질문이 아닌
    긴 사연이 대부분 통과했다. **끝이 질문이어야** 질문이다."""
    s = t.strip().rstrip(" ㅎㅋ~!.,")
    tail = s[-12:]
    return s.endswith(Q_MARK) or any(tail.endswith(e) for e in Q_END)


def in_context(t):
    s = t
    for w in CTX_FALSE:
        s = s.replace(w, "")
    return any(w in s for w in CTX)


def is_ad(t):
    return any(w in t for w in AD)


def topic_of(t):
    """질문이 속한 주제. 없으면 None — 주제어 사전이 못 덮는 영역이다."""
    for name, words in TOPICS.items():
        if any(w in t for w in words):
            return name
    return None


def harvest(root, include_comments=False):
    """(주제, 원문) 목록. 공식 API 산출물만 읽는다.

    include_comments: 유튜브 댓글(`data/comments`)까지 읽는다. **기본 꺼짐.**
    🔴 왜 껐나 (2026-08-17 실측 2회): 댓글 수율은 4,461건 → 7건(0.16%)으로 지식iN 의
    1/72 인데, 그 7건이 「iOS 14, 아이폰 아이패드에서 4K HDR 유튜브 영상 본다?」처럼
    노이즈여서 `미디어·영상` 버킷 1위를 차지했다. 표본이 적을 때 **노이즈가 순위를 뒤집는다**.
    LESSONS 「유튜브 댓글은 부모가 묻는 것의 원천이 못 된다」의 배선판 결론이다.
    지우지 않고 플래그로 남긴 이유: 나중에 «부모가 실제 한 말»(질문이 아닌 어투·표현)을
    뽑을 때는 여전히 쓸 자료다.
    """
    out = []
    seen = set()

    def add(text, src, always_question=False):
        """always_question: 원천 자체가 질문판일 때 어미 검사를 건너뛴다.

        🔴 왜 필요한가 (2026-08-17 실측): 지식iN 은 **구조적으로 전부 질문**인데
        `looks_like_question` 이 진짜 질문을 버렸다 — 「6세 선생님으로 봉사하고 있는데요」
        처럼 지식iN 제목은 «…는데요»·«…가요» 로 끝나는 사연형 서술이 흔하다. 어미 검사는
        질문과 글이 **섞이는** 원천(카페·블로그·댓글)을 위한 장치이므로 여기 쓰면 해가 된다.
        맥락(`in_context`)·광고(`is_ad`) 검사는 그대로 둔다 — 지식iN 에도 육아 무관 글이 온다.
        """
        t = re.sub(r"<[^>]+>", "", str(text or "")).strip()
        t = re.sub(r"\s+", " ", t)
        # 긴 글은 질문이 아니라 사연이다 — 실측으로 120 → 60 으로 좁혔다
        if len(t) < 6 or len(t) > 60:
            return
        if not always_question and not looks_like_question(t):
            return
        if not in_context(t) or is_ad(t) or age_out_of_range(t):
            return
        key = re.sub(r"[^가-힣]", "", t)[:24]
        if not key or key in seen:
            return
        seen.add(key)
        # 🔴 사전에 안 걸려도 **버리지 않는다** (2026-08-18). 전에는 여기서 `if tp:` 로
        #    떨궈서 77%가 소리 없이 사라졌고, 그래서 「없는 주제」와 「우리 사전이 못 보는
        #    주제」가 구분되지 않았다. 미분류는 `None` 으로 들고 나가고 main() 이 비율을 찍는다.
        out.append((topic_of(t), t, src))

    # 네이버 블로그·카페·지식iN — 제목 + 요약 스니펫
    # 파일명 규칙 `{날짜}-{type}-{키워드}.json` 이 원천을 알려준다(collect-naver.sh 와 한 쌍).
    for p in glob.glob(os.path.join(root, "data", "naver", "*.json")):
        is_kin = "-kin-" in os.path.basename(p)
        try:
            for row in json.load(open(p, encoding="utf-8")):
                add(row.get("title"), "지식iN" if is_kin else "naver", is_kin)
                add(row.get("description"), "지식iN" if is_kin else "naver", is_kin)
        except (OSError, ValueError):
            continue
    # 유튜브 댓글 본문 — 부모가 실제로 쓴 말. 기본 제외 (위 docstring 참고)
    if not include_comments:
        return out
    for p in glob.glob(os.path.join(root, "data", "comments", "*.json")):
        try:
            d = json.load(open(p, encoding="utf-8"))
            rows = d if isinstance(d, list) else d.get("comments", [])
            for row in rows:
                add(row.get("text") or row.get("textOriginal") or row, "youtube")
        except (OSError, ValueError):
            continue
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--top", type=int, default=20)
    ap.add_argument("--min", type=int, default=1, help="이 횟수 이상 나온 주제만")
    ap.add_argument("--out", help="마크다운으로 저장할 경로")
    ap.add_argument("--include-comments", action="store_true",
                    help="유튜브 댓글도 읽는다 (기본 꺼짐 — 수율 0.16%%에 노이즈가 순위를 뒤집는다)")
    a = ap.parse_args()

    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    rows = harvest(root, include_comments=a.include_comments)
    if not rows:
        sys.exit("❌ 읽을 자료가 없습니다. 먼저 수집하세요:\n"
                 "   bash scripts/collect-naver.sh --keywords \"아이 떼쓰기\" \"분리불안\"\n"
                 "   bash scripts/collect-comments.sh --from-json 'data/shorts/*.json'")

    # 🔴 미분류(사전 밖)를 갈라 센다 — 덮는 비율이 낮으면 순위 자체를 믿으면 안 된다.
    unknown = [t for tp, t, _ in rows if tp is None]
    known = [r for r in rows if r[0] is not None]
    cnt = Counter(t for t, _, _ in known)
    cover = len(known) * 100 // max(1, len(rows))
    # 원천을 추측해 적지 않는다 — 실제로 읽힌 것만 적는다(안 그러면 문서가 거짓말한다)
    src_cnt = Counter(s for _, _, s in rows)
    src_txt = " · ".join(f"{s} {n}" for s, n in src_cnt.most_common())
    lines = ["# 부모가 실제로 묻는 것 — 주제 빈도",
             "",
             f"> 표본 {len(rows)}개 질문 · 공식 API 산출물만 · 원천별 {src_txt}",
             f"> 주제 사전이 덮는 비율 **{cover}%** ({len(known)}/{len(rows)}) · 사전 밖 {len(unknown)}개",
             f"> 나이 {AGE_MIN}~{AGE_MAX}세 밖이 명시된 질문은 제외됨",
             "> 🔴 이건 **수요**다. 항목의 **사실 근거**는 따로 붙인다 (T1·T2·T3).",
             ""]
    print(f"▶ 질문 {len(rows)}개 · 주제 {len(cnt)}종 · 사전이 덮는 비율 {cover}%")
    for topic, n in cnt.most_common(a.top):
        if n < a.min:
            continue
        ex = [t for tp, t, _ in known if tp == topic][:3]
        print(f"  {n:3}회  {topic}")
        lines.append(f"## {topic} — {n}회")
        for e in ex:
            print(f"        · {e[:60]}")
            lines.append(f"- {e}")
        lines.append("")

    # 🔴 사전 밖을 **보여준다.** 여기가 다음 주제가 나오는 자리다 — 안 보여주면
    #    「순위에 없다」가 「수요가 없다」로 잘못 읽힌다 (2026-08-18 사고의 형태).
    if unknown:
        lines += [f"## 사전 밖 — {len(unknown)}개 (다음 주제 후보)", ""]
        lines += [f"- {t}" for t in unknown[:60]]
        lines.append("")
        print(f"\n  🔎 사전 밖 {len(unknown)}개 — 여기가 다음 주제가 나오는 자리다. 예시 5개:")
        for t in unknown[:5]:
            print(f"        · {t[:60]}")
        print("     → 반복되는 말이 보이면 TOPICS 에 주제를 추가하고 다시 돌린다")

    if a.out:
        os.makedirs(os.path.dirname(a.out), exist_ok=True)
        open(a.out, "w", encoding="utf-8").write("\n".join(lines))
        print(f"✅ {a.out}")
    print("   👤 상위 주제 하나를 편의 주제로 고른다 — 항목 채우기는 여기가 아니라 근거 쪽 일이다")


if __name__ == "__main__":
    main()
