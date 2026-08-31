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
  rank-questions.py --corpus-root <경로>   # 시험용 — 표본 코퍼스에 대 본다

종료 코드: 0 = 성공 · 2 = 읽을 자료가 없다
"""
import argparse
import glob
import json
import os
import re
import sys
from collections import Counter

# 🔴 필터·사전은 `_parent_questions.py` 로 옮겼다 (2026-08-31) — mine-questions.py 와 나눠 쓴다.
#    값을 고치려면 거기서 고친다. 두 벌이 되는 순간 한쪽만 고치는 사고가 난다.
# 🔴 `TOPICS` 를 «다음 태스크의 공개 계약»이라며 안 쓰고 들고 있었다 — 사실이 아니었다
#    (이월 #1). `mine-questions.py` 는 `_parent_questions` 에서 **직접** 가져온다.
#    안 쓰는 import 는 「여기가 정본」이라는 거짓 신호다.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _parent_questions import (          # noqa: E402
    AGE_MAX, AGE_MIN,
    age_out_of_range, in_context, is_ad, looks_like_question, topic_of,
)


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
    # 🔴 왜 손잡이가 필요한가 (2026-08-31 전체 리뷰 I5): 코퍼스 루트를 `__file__` 로
    #    고정해 놓으니 ① 골든이 **워크트리에서 돌지 않았다**(`data/naver` 는 gitignore 라
    #    없다 → 「⏭ 건너뜁니다」). CLAUDE.md §8 은 작업을 워크트리에서 하라고 하는데,
    #    리팩터링의 유일한 안전망이 **작업 장소에서 안 도는** 셈이었다.
    #    ② 골든이 **gitignore 된 가변 로컬 상태의 스냅숏**이라, `mine-questions.py` 의
    #    자동 수집이 그 상태를 늘리면 다음 골든이 「순위가 바뀌었습니다」로 **거짓 고발**한다.
    #    → 손잡이 이름·뜻을 `mine-questions.py` 와 같게 맞췄다.
    ap.add_argument("--corpus-root", help="시험용 — 레포 루트 대신 이 경로의 data/ 를 읽는다")
    a = ap.parse_args()

    root = a.corpus_root or os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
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
