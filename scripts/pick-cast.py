#!/usr/bin/env python3
"""화풍(meta.cast) 결정 — 지정이 없으면 «재현 가능한 랜덤»으로 정한다 (ADR-0116).

사용: python3 scripts/pick-cast.py 2026-08-27-안가면안돼

슬러그의 md5 로 2d·3d·paint 중 하나를 고르고, **직전 편과 같으면 다음 것**으로 민다
(연속 두 편이 같은 화풍이면 «다양성» 의도가 죽는다). 같은 슬러그는 언제나 같은 답 —
난수가 아니라 해시라서 재실행·다른 세션에서도 안 갈린다. 사용자가 화풍을 «플랫/3D/
그림책» 으로 직접 시키면 이 스크립트를 부르지 않는다 (화풍 사전: DESIGN-STANDARD §6).
결과는 대본의 meta.cast 로 박는다 — S70 이 명시를 강제한다.
"""
import hashlib
import json
import sys
from pathlib import Path

# 🔴 옛 «2d»는 룰렛에 없다 — 재고 재생성 전용으로 은퇴했다 (ADR-0118).
# 🔴 «clay»도 룰렛에서 뺐다 — **폐기**다 (2026-09-03 사용자 「clay화풍은 아예 없애자
#    안할꺼야」 · ADR-0209). 2d 와 다르다: 2d 는 재고가 있어 프롬프트를 남겼지만
#    clay 는 **한 편도 안 나갔다.** 그래서 사전·앵커까지 같이 지웠다.
CASTS = ("flat", "3d", "paint")
ROOT = Path(__file__).resolve().parent.parent


def prev_cast():
    """가장 최근 편(폴더명 날짜순)의 화풍 — cast 를 명시한 편만 센다."""
    drafts = ROOT / "output" / "drafts"
    if not drafts.is_dir():
        return None
    for d in sorted(drafts.iterdir(), reverse=True):
        sb = d / "storyboard.json"
        if not sb.is_file():
            continue
        try:
            c = (json.loads(sb.read_text(encoding="utf-8")).get("meta") or {}).get("cast")
        except (json.JSONDecodeError, OSError):
            continue
        if c in CASTS:
            return c
    return None


def main():
    if len(sys.argv) < 2:
        sys.exit("사용: python3 scripts/pick-cast.py <슬러그>")
    slug = sys.argv[1]
    i = int(hashlib.md5(slug.encode("utf-8")).hexdigest(), 16) % len(CASTS)
    pick = CASTS[i]
    prev = prev_cast()
    if pick == prev:
        pick = CASTS[(i + 1) % len(CASTS)]
        print(f"{pick}   (해시는 {prev} 였지만 직전 편과 같아 한 칸 밀었다)")
    else:
        print(pick)


if __name__ == "__main__":
    main()
