#!/usr/bin/env python3
"""컷이 «연구 프레임(.rc)»으로 그려지나 — 렌더와 검사기가 **한 산식**을 보게 한다.

🔴 왜 있나 (2026-08-29). 템플릿은 `rpeek` 이든 `rcard` 든 **같은 `.rc` 프레임**을 그린다
   (`brand/templates/reel-frame.html` frames.push — 예고 컷은 거기에 `.peek` 만 더 얹어
   보드를 흐린다). 그런데 검사기 둘은 `rcard` 만 세고 있었다:

     · `check-fonts.py`  자막 종류(연기/선생님)를 가르는 자리
     · `check-render.py` `rcard_frames` (CAP_BOTTOM_RC · CAP_TOP_MIN_RC · 덩어리 셋)

   `rpeek` 만 있고 `rcard` 가 없는 컷은 **흰 글자** 자막(`.frame.rc`)으로 그려지는데
   검사기는 그걸 «연기»로 보고 **어두운 화소**를 잰다. 한 화소도 없으니 `txt.any()` 가
   거짓이 되고 그 프레임이 표본에서 **조용히 빠진다** — 반려가 아니라 헛도는 것이다.
   PR #103 이 고친 것과 **같은 병**이다 (CLAUDE.md §9 «안 터지고 조용히 틀리는» 자리).

   2026-08-29 실측: 재고 18편 181컷 중 `rpeek` 은 3개고 **셋 다 `rcard` 를 같이 달고
   있다.** 그래서 아직 안 터졌다 — 잠복이지 없는 게 아니다. 다음에 예고 컷을 `rpeek`
   하나로만 쓰는 순간 그 프레임은 검사에서 빠진 채 초록으로 나간다.

   → 파생을 **한 곳**에 둔다. 검사기가 각자 세면 또 갈린다 (§9 ③과 같은 병).

🔴 `rcard and not rpeek` 는 **다른 질문**이라 여기 없다 — 「선명한 연구 컷이 있나」다
   (선생님 라벨 자리 · 막대 차오름 프레임 `f-bars-*`). 템플릿 `_rc1` 과 짝이므로
   그 자리는 그대로 둔다. 두 산식을 한 helper 로 뭉치면 라벨이 예고 컷에 붙던
   2026-08-24 사고가 되돌아온다.

쓰는 법:
    from _reel_cuts import is_rc_cut, rc_cut_numbers
    if is_rc_cut(cut): ...                  # 이 컷이 `.frame.s.rc` 로 그려지나
    rc_cut_numbers(sb.get("cuts"))          # `.rc` 로 그려지는 컷 번호 집합
"""


def is_rc_cut(cut):
    """이 컷이 `.frame.s.rc` (연구 프레임)로 그려지나 — 예고 컷(`rpeek`)도 그렇다."""
    return bool(cut.get("rcard") or cut.get("rpeek"))


def rc_cut_numbers(cuts):
    """`.rc` 로 그려지는 컷 번호(`n`) 집합. `n` 이 없는 컷은 셀 수 없으니 뺀다."""
    return {c["n"] for c in (cuts or []) if is_rc_cut(c) and c.get("n") is not None}


def has_research(meta):
    """이 편이 연구 «판»을 갖나 — 템플릿의 `R = m.research || null` 과 같은 조건이다."""
    return bool((meta or {}).get("research"))


def is_bust_episode(sb):
    """🔴 이 편의 rcard 컷이 **판 없는 흉상 갈래**(`.frame.rc.bust`)로 그려지나 (2026-09-07 · ADR-0343 D5).

    조건은 하나다: `meta.research` 가 없다. 되감기 포맷은 연구 보드를 안 쓰므로 정리 컷이
    흉상 + 자막만으로 선다. 이 산식을 세 곳이 본다 — 템플릿(`BUST = !R`) · 합성
    (`rows[].bg` 로 마지막 장면 그림을 깐다) · 검사기(check-render `bust_frames`). 각자 세면
    또 갈린다(위 docstring 의 병 그대로). rcard 컷이 하나도 없으면 False 다.
    """
    cuts = (sb or {}).get("cuts") or []
    return (not has_research((sb or {}).get("meta"))) and any(c.get("rcard") for c in cuts)



def is_spoken_cut(cut):
    """이 컷이 «소리 내어 하는 말»인가 — `voWho` 가 찬 컷이다.

    같은 칸을 자막 색·크기(ADR-0495 D3)와 립싱크(compose-reel-v2)가 이미 본다.
    새 필드를 만들지 않는다 — 같은 질문에 칸이 둘이면 갈린다(CLAUDE.md §9).
    """
    return bool(cut.get("voWho"))


def first_inner_cut(sb):
    """🔴 **간판이 서기 시작하는 컷** — 첫 속마음 컷 (2026-09-25 사장님 확정 · ADR-0520).

    사장님 지시: 「좌상단 간판은 영상중에 항상 **속마음 대사가 나오는 클립부터** 나오는
    거야, 그때부터 나오기 시작하도록 하자」.

    🔴 이 규칙이 «2초»를 갈음한다. 진단 문서는 초로 적었는데(「2초에 간판 등장」) 자막은
    **컷 단위**로만 갈아낄 수 있고 실측 세 편의 첫 컷이 1.2~1.5초라 2.000초인 자리가
    아예 없었다. 구조로 적으면 그 문제가 사라진다 — 그리고 뜻도 이쪽이 맞는다:
    간판 이름이 «속마음 극장»이라 속마음이 시작할 때 서는 게 이름값이다.

    쓰는 쪽이 둘이라 여기 둔다 — 템플릿(간판을 안 그릴 컷)과 합성(간판이 실제로 뜬 시각을
    영수증에 적는다). 각자 세면 갈린다.

    속마음 컷이 하나도 없으면 `None` — 그 편은 옛 동작(0초부터 간판)이다.
    """
    for c in (sb or {}).get("cuts") or []:
        if not is_spoken_cut(c):
            return c.get("n")
    return None
