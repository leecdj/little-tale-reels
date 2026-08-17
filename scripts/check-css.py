#!/usr/bin/env python3
"""CSS 주석 짝 검사 — **삼켜진 규칙**을 잡는다.

🔴 왜 생겼나 (2026-08-17 실제 사고):
`brand/reel-frame.css` 주석을 닫는 표시를 **두 번** 넣었다. 그 뒤 텍스트가 CSS 로
파싱되고, 브라우저 에러 복구가 다음에 오는 `}` 까지 건너뛰면서 **`.frame.s::before`
규칙(상단 스크림)을 통째로 삼켰다.**

이 사고가 무서운 이유는 **아무것도 실패하지 않았다**는 것이다:
  · Chrome 렌더는 성공했다 (CSS 오류는 조용히 무시된다)
  · 픽셀 게이트도 통과했다 — 사라진 요소가 게이트가 **안 보는** 것이었다
    (스크림 알파 148~168 < ALPHA_ON 200)
  · 그래서 「제목이 잘 안 보인다」의 원인을 찾는 데 값 조정을 두 번 헛돌았다

실측 증거: 프레임 맨 위 y0~60 의 알파 최대값이 **0** 이었다.

또 하나: 주석 안에 닫는 표시를 **리터럴로 쓰면** 같은 사고가 난다.
이 파일의 docstring 을 쓰다가 실제로 한 번 더 만들었고 이 검사가 잡았다.

사용법:
  check-css.py                    # brand/ 아래 모든 .css
  check-css.py brand/a.css …      # 지정한 파일만

종료 코드: 0 = 통과 · 1 = 짝이 안 맞는 곳이 있다
"""
import glob
import os
import sys

OPEN, CLOSE = "/" + "*", "*" + "/"      # 이 파일 자신이 걸리지 않게 쪼개서 만든다


def check(path):
    """(파일, 줄번호, 사유) 목록. 빈 목록이면 통과."""
    bad, depth = [], 0
    for n, line in enumerate(open(path, encoding="utf-8").read().splitlines(), 1):
        o, c = line.count(OPEN), line.count(CLOSE)
        if c and depth == 0 and o == 0:
            bad.append((path, n, "열린 주석이 없는데 닫는 표시가 있다 — "
                                 "앞 주석이 이미 닫혔거나, 주석 안에 리터럴로 썼다"))
        depth = max(0, depth + o - c)
    if depth:
        bad.append((path, len(open(path, encoding="utf-8").read().splitlines()),
                    "주석이 안 닫혔다 — 파일 끝까지 주석으로 먹힌다"))
    return bad


def main():
    args = sys.argv[1:]
    if not args:
        root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        args = sorted(glob.glob(os.path.join(root, "brand", "**", "*.css"), recursive=True))
    bad = [b for p in args for b in check(p)]
    if bad:
        print("❌ CSS 주석 짝이 안 맞습니다 — 뒤따르는 규칙이 조용히 삼켜집니다:")
        for p, n, why in bad:
            print(f"   {os.path.relpath(p)}:{n} — {why}")
        sys.exit(1)
    print(f"✅ CSS 주석 짝 통과 · {len(args)}개 파일")


if __name__ == "__main__":
    main()
