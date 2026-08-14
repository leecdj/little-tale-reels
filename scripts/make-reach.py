#!/usr/bin/env python3
"""도달 패키지 생성 — reach.json.

인스타 추천은 해시태그 메타데이터가 아니라 **캡션 키워드·화면 텍스트**로 콘텐츠를 분류한다
(EXTERNAL-FACTS, 2026-08-15 확인). 그래서 키워드가 캡션 안에 실제로 들어 있어야 의미가 있다 —
reach.json 에만 적고 캡션엔 없으면 아무 일도 일어나지 않는다. 그걸 여기서 막는다.

해시태그는 도달 레버가 아니라 라벨이다(ADR-0014). 3~5개만 받는다.
"""
import argparse
import json
import os
import sys

MIN_TAGS, MAX_TAGS = 3, 5


def caption_body(folder):
    path = os.path.join(folder, "caption.txt")
    if not os.path.exists(path):
        sys.exit(f"❌ caption.txt 가 없습니다: {path}")
    return open(path, encoding="utf-8").read().split("\n—\n")[0].strip()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--keywords", nargs="+", required=True,
                    help="캡션 본문에 실제로 들어 있는 검색어")
    ap.add_argument("--alt", required=True, help="대체 텍스트 — 장면을 해요체로 묘사")
    ap.add_argument("--hashtags", nargs="+", required=True,
                    help=f"첫 댓글용 니치 해시태그 {MIN_TAGS}~{MAX_TAGS}개")
    a = ap.parse_args()

    if not (MIN_TAGS <= len(a.hashtags) <= MAX_TAGS):
        sys.exit(f"❌ 해시태그는 {MIN_TAGS}~{MAX_TAGS}개입니다 (받음 {len(a.hashtags)}개) — ADR-0014")

    bad = [t for t in a.hashtags if not t.startswith("#")]
    if bad:
        sys.exit(f"❌ '#' 로 시작하지 않는 태그: {bad}")

    body = caption_body(a.folder)
    missing = [k for k in a.keywords if k not in body]
    if missing:
        sys.exit(
            f"❌ 캡션에 없는 키워드: {missing}\n"
            f"   추천 분류는 캡션 본문을 읽습니다. 키워드를 질문 문장 안에 자연스럽게 넣으세요.\n"
            f"   캡션 본문: «{body}»"
        )

    data = {
        "keywords": a.keywords,
        "alt": a.alt,
        "hashtags": a.hashtags,
        "first_comment": " ".join(a.hashtags),
    }
    out = os.path.join(a.folder, "reach.json")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")
    print(f"✅ {out}")


if __name__ == "__main__":
    main()
