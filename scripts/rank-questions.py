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
  · 크롤링 — 공식 API 산출물(`data/naver` · `data/comments`)만 읽는다.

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
CTX = ("아이", "아기", "우리 애", "딸", "아들", "육아", "부모", "엄마", "아빠",
       "유치원", "어린이집", "네 살", "다섯 살", "여섯 살", "일곱 살", "훈육", "떼")

# 광고·후기 신호 — 네이버 블로그 검색에는 협찬 글이 많다
AD = ("협찬", "제공받아", "체험단", "쿠폰", "할인", "공구", "구매", "내돈내산",
      "추천드려요", "링크", "이벤트")

# 주제 묶음 — 질문 문장을 그대로 세면 전부 1회가 된다. **주제어로 묶어야** 빈도가 보인다.
# 🔴 이 목록이 곧 «우리가 볼 수 있는 주제의 한계»다. 새 주제가 보이면 여기 추가한다.
TOPICS = {
    "떼쓰기·감정폭발": ("떼", "울음", "짜증", "화내", "분노", "드러누", "소리 질러"),
    "말·언어발달":    ("말이 늦", "말 안 해", "발음", "어휘", "말문", "옹알"),
    "분리불안":        ("분리불안", "떨어지기 싫", "등원 거부", "안 떨어지려"),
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
}


def looks_like_question(t):
    """🔴 «물음표가 어딘가 있다»로는 안 된다 (2026-08-17 실측).
    유튜브 댓글에는 농담·수다 안에 물음표가 널려 있어서, 그 기준으로는 질문이 아닌
    긴 사연이 대부분 통과했다. **끝이 질문이어야** 질문이다."""
    s = t.strip().rstrip(" ㅎㅋ~!.,")
    tail = s[-12:]
    return s.endswith(Q_MARK) or any(tail.endswith(e) for e in Q_END)


def in_context(t):
    return any(w in t for w in CTX)


def is_ad(t):
    return any(w in t for w in AD)


def topic_of(t):
    """질문이 속한 주제. 없으면 None — 주제어 사전이 못 덮는 영역이다."""
    for name, words in TOPICS.items():
        if any(w in t for w in words):
            return name
    return None


def harvest(root):
    """(주제, 원문) 목록. 공식 API 산출물만 읽는다."""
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
        if not in_context(t) or is_ad(t):
            return
        key = re.sub(r"[^가-힣]", "", t)[:24]
        if not key or key in seen:
            return
        seen.add(key)
        tp = topic_of(t)
        if tp:
            out.append((tp, t, src))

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
    # 유튜브 댓글 본문 — 부모가 실제로 쓴 말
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
    a = ap.parse_args()

    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    rows = harvest(root)
    if not rows:
        sys.exit("❌ 읽을 자료가 없습니다. 먼저 수집하세요:\n"
                 "   bash scripts/collect-naver.sh --keywords \"아이 떼쓰기\" \"분리불안\"\n"
                 "   bash scripts/collect-comments.sh --from-json 'data/shorts/*.json'")

    cnt = Counter(t for t, _, _ in rows)
    lines = ["# 부모가 실제로 묻는 것 — 주제 빈도",
             "",
             f"> 표본 {len(rows)}개 질문 · 공식 API 산출물만 (네이버 검색 · 유튜브 댓글)",
             "> 🔴 이건 **수요**다. 항목의 **사실 근거**는 따로 붙인다 (T1·T2·T3).",
             ""]
    print(f"▶ 질문 {len(rows)}개 · 주제 {len(cnt)}종")
    for topic, n in cnt.most_common(a.top):
        if n < a.min:
            continue
        ex = [t for tp, t, _ in rows if tp == topic][:3]
        print(f"  {n:3}회  {topic}")
        lines.append(f"## {topic} — {n}회")
        for e in ex:
            print(f"        · {e[:60]}")
            lines.append(f"- {e}")
        lines.append("")

    if a.out:
        os.makedirs(os.path.dirname(a.out), exist_ok=True)
        open(a.out, "w", encoding="utf-8").write("\n".join(lines))
        print(f"✅ {a.out}")
    print("   👤 상위 주제 하나를 F3 편의 주제로 고른다 — 항목 채우기는 여기가 아니라 근거 쪽 일이다")


if __name__ == "__main__":
    main()
