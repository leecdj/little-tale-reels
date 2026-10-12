#!/usr/bin/env python3
"""릴스 «적어야 사는 칸»의 정본을 읽는다 — `brand/reel-defaults.json` 한 곳.

    python3 scripts/_reel_defaults.py --print          # 정본 값을 본다
    python3 scripts/_reel_defaults.py --check <폴더>    # 그 편이 정본을 따르나

🔴 **왜 생겼나** (2026-10-01 · 사장님 지적 여섯).
   여섯 중 다섯의 뿌리가 하나였다 — **칸이 비면 «실패»가 아니라 «옛 기본값»이 된다.**
   침묵이 세 겹이었다:
     ① `make-storyboard.sh` 가 `series`·`ctaSpec`·`handle`·`coverImg`·`coverLeadSec` 를
        **한 글자도 안 쓴다**(전수 확인).
     ② `check-storyboard` 가 그 칸이 비어도 통과시킨다.
     ③ `reel-frame.html` 의 마지막 가지가 `: _softBlk` 라 **옛 엔드카드를 조용히 그린다.**
   그래서 **정식 길로 가도 옛 모양이 나왔다.** 손으로 지어서 난 사고가 아니었다.

   이 파일은 ①의 재료다. ②는 `check-storyboard` **S123**, ③은 템플릿의 폴백 제거가 맡는다.
   `brand/cast.json` 이 배우 외모에 한 일을 간판·엔드카드·커버에 한다 — 편을 하나도
   안 건드리고 수렴한다.

🔴 **편이 일부러 다르게 갈 수 있다.** `meta.defaultsWaive` 에 «왜»를 한 줄 적으면
   S123 이 통과시킨다. 빈 칸은 못 지나간다 — 빈 칸이 사고의 통로였기 때문이다.

계약(하네스): 쓰는 쪽 = `brand/reel-defaults.json`,
             읽는 쪽 = 이 파일 · `check-storyboard.py` S123 · `make-storyboard.sh`.
"""
from __future__ import annotations
import argparse
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(ROOT, "brand", "reel-defaults.json")

# 🔴 `coverImg` 는 **일부러 정본에 없다** — 편마다 «제일 후킹한 장면»이 달라서
#    상수로 둘 수 없다. 대신 «비워 두지 마라»를 S123 이 따로 본다.
MUST_CHOOSE = ("coverImg",)


def load() -> dict:
    """정본을 읽는다. 없으면 빈 사전 — 호출부가 «정본 없음»을 말하게 둔다."""
    try:
        with open(PATH, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return {}
    except Exception as e:                      # 깨진 JSON 은 조용히 넘기지 않는다
        sys.exit(f"❌ {PATH} 를 못 읽었다 — {e}")


def meta_defaults() -> dict:
    return dict((load().get("meta") or {}))


def cta_defaults() -> dict:
    return dict((load().get("cta") or {}))


# 🔴 **날짜 이력을 가진 칸은 «값»을 여기서 안 본다** (2026-10-12 신설).
#    `cta.soft` 는 `check-storyboard.SOFT_HISTORY` 가 **편 날짜마다** 답을 고르는 칸이고
#    그 강제는 `S16` 이 한다. 여기(`S123`)까지 **정본 하나**와 견주면 같은 칸을 둘이 다른
#    답으로 강제하게 되고, 정본을 옮기는 순간 **나간 편이 전부 빨개진다** —
#    2026-10-12 에 실제로 그랬다(나사랑해시트가 자기 날짜 문구를 쓰고도 떨어졌다).
#    이력 기제를 둔 이유가 그것이다.
# 🔴 **빈 값 검사는 그대로 남는다** — ADR-0575 가 막으려던 것은 «빈 칸이 옛 설계가 되는 것»이고
#    그건 날짜와 무관하다. 여기서 빼는 것은 «달라도 된다»가 아니라 «누가 보느냐»다.
CTA_DATED_KEYS = frozenset({"soft"})


def diff(meta: dict, cta: dict) -> list[str]:
    """정본과 어긋난 자리를 말한다. 빈 칸과 «다른 값»을 **갈라서** 돌려준다.

    🔴 빈 칸이 더 나쁘다 — 다른 값은 사람이 그렇게 쓴 것이고, 빈 칸은 **아무도 안 본 것**이다.
    """
    out = []
    waive = str((meta or {}).get("defaultsWaive") or "").strip()
    # 🔴 **B 펀치 엔딩(`meta.ending: "punch"`)은 엔드카드 칸을 안 본다** (2026-10-05 · ADR-0626).
    #    그 편에는 CTA 카드가 **아예 없다** — 커튼도 착지 카드도 엔드카드도 엔딩곡도 없이
    #    펀치 클로즈업에서 끝난다(사장님 결정 · A/B 엔딩 파일럿). 그러니 `cta.*` 와
    #    `meta.ctaSpec`·`meta.handle` 은 **없는 물건의 규격**이다.
    #    🔴 위 `_skip`(hookbox-v2 의 커버 칸)과 **같은 논리이고 같은 선례다** — 없는 물건의
    #    규격을 강제하면 정본이 **거짓말**을 하게 된다. 그게 ADR-0575 가 잡으려던 병의
    #    거울상이다: 저쪽은 «빈 칸이 옛 설계가 되는 것», 이쪽은 «안 쓰는 칸을 채우라는 것».
    #    실제로 채우면 더 나쁘다 — `cta.sec` 이 있으면 ship-check ①-4·CTA 문구 검사가
    #    「CTA 있는 편」으로 갈라져 **없는 카드의 화풍과 문구를 재려 든다.**
    #    🔺 `ending` 을 안 적은 편은 `full` 이다 — 재고 51편은 한 줄도 안 바뀐다.
    _punch = str((meta or {}).get("ending") or "full") == "punch"
    # 🔴 **앞 커버를 안 붙이는 판(`layout: "hookbox-v2"`)은 커버 칸을 안 본다**
    #    (2026-10-02 · ADR-0607). `coverLeadSec`·`coverScrim` 은 «영상 머리에 붙이는
    #    커버»의 규격인데 v2 는 그 커버를 **아예 안 붙인다**(0.0초부터 본편 + 훅 박스,
    #    그리드 썸네일은 `meta.thumbAt` 이 고른다). 없는 물건의 규격을 강제하면 정본이
    #    **거짓말**을 하게 된다 — 그게 ADR-0575 가 잡으려던 바로 그 병의 거울상이다.
    #    🔺 v2 가 아닌 편에서는 그대로 하드다(재고 51편 불변).
    _skip = {"coverLeadSec", "coverScrim"} if str(
        (meta or {}).get("layout") or "") == "hookbox-v2" else set()
    if _punch:
        _skip |= {"ctaSpec", "handle"}
    for k, want in meta_defaults().items():
        if k in _skip:
            continue
        got = (meta or {}).get(k)
        if got is None or got == "":
            out.append(f"meta.{k} 가 비었다 — 정본은 {json.dumps(want, ensure_ascii=False)}")
        elif got != want and not waive:
            out.append(f"meta.{k} 가 정본과 다르다 — {json.dumps(got, ensure_ascii=False)} "
                       f"≠ {json.dumps(want, ensure_ascii=False)}")
    # 🔴 펀치 엔딩은 `cta` 블록 자체가 없다 — 칸을 하나씩 조르지 않는다.
    #    «있는데 낡았다»와 «의도적으로 없다»는 다른 상태다. 없는 쪽은 S131 이 본다
    #    (거기서는 거꾸로 — `cta` 가 **있으면** 반려한다. 반쯤 켜진 편이 제일 나쁘다).
    # 🔴 **여기서 `return` 하지 않는다.** 첫 판이 `if _punch: return out` 이었는데, 그러면
    #    아래 `MUST_CHOOSE`(coverImg)까지 같이 꺼졌다 — **커버 그림은 엔딩과 아무 상관이
    #    없다**(그리드 썸네일을 고르는 칸이다). 꼬리 하나를 면제하려다 커버 칸의 바닥을
    #    열면 「비우면 무조건 첫 컷」이 펀치 편으로 되살아난다(ADR-0575 가 잡은 그 병).
    #    면제는 **면제할 것에만** 붙인다.
    if not _punch:
        for k, want in cta_defaults().items():
            got = (cta or {}).get(k)
            if got is None or got == "":
                out.append(f"cta.{k} 가 비었다 — 정본은 {json.dumps(want, ensure_ascii=False)}")
            elif got != want and not waive and k not in CTA_DATED_KEYS:
                out.append(f"cta.{k} 가 정본과 다르다 — {json.dumps(got, ensure_ascii=False)} "
                           f"≠ {json.dumps(want, ensure_ascii=False)}")
    for k in MUST_CHOOSE:
        got = (meta or {}).get(k)
        # 🔴 **`TODO` 를 «채워졌다»로 읽지 않는다.** 뼈대(`new-reel.sh`)가 TODO 를 심는데,
        #    그게 통과하면 뼈대가 **그대로 발행되는** 길이 생긴다 — 빈 칸을 막으려고 만든
        #    규칙이 빈 칸의 새 얼굴을 통과시키는 꼴이다.
        if not got or str(got).strip().upper().startswith("TODO"):
            out.append(f"meta.{k} 를 **편마다 골라라** — 비우면 무조건 첫 컷이 커버가 된다. "
                       f"표정이 센 편이면 그 클로즈업 컷 번호, 자리가 센 편이면 그 넓은 컷 번호")
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--print", dest="show", action="store_true")
    ap.add_argument("--check", metavar="폴더")
    a = ap.parse_args()

    if a.show:
        d = load()
        if not d:
            print(f"❌ 정본이 없다: {PATH}")
            return 2
        print(f"정본 — {PATH}")
        for sec in ("meta", "cta"):
            for k, v in (d.get(sec) or {}).items():
                print(f"  {sec}.{k:14s} = {json.dumps(v, ensure_ascii=False)}")
        return 0

    if a.check:
        p = os.path.join(a.check, "storyboard.json")
        try:
            with open(p, encoding="utf-8") as f:
                sb = json.load(f)
        except Exception as e:
            print(f"❌ {p} — {e}")
            return 2
        bad = diff(sb.get("meta") or {}, sb.get("cta") or {})
        if bad:
            print("❌ 정본과 어긋남:")
            for b in bad:
                print(f"   · {b}")
            return 1
        print("✓ 정본을 따른다")
        return 0

    ap.print_help()
    return 2


if __name__ == "__main__":
    sys.exit(main())
