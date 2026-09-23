#!/usr/bin/env python3
"""렌더된 PNG 검수 — check-slides.py가 못 보는 것을 픽셀에서 본다.

왜 필요한가: `check-slides.py`는 slides.json 텍스트만 본다. 그래서 렌더가 통째로 실패해도
(2026-08-06: 로컬 서버가 죽어 Chrome 에러 페이지가 slide-7.png로 저장됨) 아무도 몰랐다.
사람이 PNG를 열어보는 게 유일한 검출기였다.

🔴 이 스크립트가 **못 하는 것** (실측으로 기각된 것들 — 사람 체크리스트에 남겨둔다):
  · **글자 잘림·저대비로 사라진 글자** — 정상 슬라이드도 "저대비 잉크"가 89~94%다.
    흰 카드(saidcard·listbox)가 크림 배경 위에 있기 때문이라 배지 사고와 구분이 안 된다.
    → 근본 대응은 픽셀이 아니라 소스다(`check-slides.py`의 badge 1~2자 규칙).
  · **안전 여백 침범(가장자리 띠가 균일할 때 한정)** — R6이 검사한다(2026-08-07). 기준은
    캔버스 전체 최빈색이 아니라 가장자리 34px 띠 **자체**의 최빈색·균일도다 — 캔버스 전체를
    기준으로 쓰면 일러스트 평면색이 20%를 넘는 순간 균일한 크림 테두리 전체가 잉크로 잡혀
    정상 편이 fail-closed된다(2026-08-07 실측). 띠 균일도가 60% 미만이면 판정을 믿을 수 없어
    실패 대신 경고만 낸다 — 글자·얼굴이 안전영역 밖인지는 여전히 사람이 봐야 한다.
  · **배우 외형 드리프트** — 머리 길이는 색 분포로 구분되지 않는다. 사람이 본다
    (`cardnews-design` 자가 검수).

사용법:
  check-render.py output/drafts/2026-08-06-슬러그          # 카드뉴스 (slides.json + slide-*.png)
  check-render.py --reel output/drafts/2026-08-02-슬러그   # 릴스 (storyboard.json + frames/f-*.png)

종료 코드: 0 = 통과 · 1 = 실패 · 2 = 입력 오류
"""
import argparse
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
# 🔴 «이 컷이 `.rc` 로 그려지나»는 **한 곳**에서만 센다 — 검사기마다 세면 갈린다
#    (2026-08-29 · `rpeek` 만 있는 컷을 여기가 통째로 놓치고 있었다).
from _reel_cuts import is_rc_cut, is_bust_episode   # noqa: E402
# 🔴 «자막 규격»은 언어마다 다르다 — 권위는 `storyboard.meta.lang` 하나다 (T8b · ADR-0159).
#    `_locale` 이 아니라 `_locale_loader` 인 이유는 그 파일 머리 주석에 있다(CPython 빌트인 충돌).
import _locale_loader as _locale                    # noqa: E402

try:
    import numpy as np
    from PIL import Image
except ImportError:
    # 🔴 **이 기계에는 파이썬이 여럿이고, PIL 은 그중 하나에만 있다** (2026-08-19).
    #    기본 python3 에는 없고 anaconda 에만 있어서, 픽셀 게이트가 「pip install 하세요」만
    #    남기고 죽었다. 게이트가 안 돌면 «통과»가 아니라 «안 본 것»인데, 로그만 보면
    #    구분이 안 간다 — 이 세션에서 두 번 같은 자리에 걸렸다.
    #    그래서 «사람에게 설치를 시키는» 대신 **가진 인터프리터를 찾아 자신을 다시 실행한다.**
    import glob
    import subprocess
    if os.environ.get("_LT_REEXEC") != "1":
        # 🔴 이 기계의 anaconda 는 `~/opt/anaconda3` 다 — `~/anaconda3` 만 보면 못 찾는다.
        cands = [q for pat in ("~/*conda*/bin/python3", "~/opt/*conda*/bin/python3",
                               "/opt/*conda*/bin/python3")
                 for q in sorted(glob.glob(os.path.expanduser(pat)))] + \
                ["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
        for py in cands:
            if not os.path.exists(py) or os.path.realpath(py) == os.path.realpath(sys.executable):
                continue
            if subprocess.run([py, "-c", "import numpy, PIL"], capture_output=True).returncode:
                continue
            env = dict(os.environ, _LT_REEXEC="1")
            print(f"· PIL 이 없어 {py} 로 다시 실행합니다")
            sys.exit(subprocess.run([py] + sys.argv, env=env).returncode)
    sys.exit("❌ Pillow/numpy 를 가진 파이썬을 못 찾았습니다: pip install pillow numpy")

def _is_asset(folder):
    """meta.json 이 `kind: "asset"` 이면 피드 캐러셀이 아니라 문서다 (ADR-0058)."""
    import json as _json
    try:
        with open(os.path.join(folder, "meta.json"), encoding="utf-8") as fh:
            m = _json.load(fh)
        return isinstance(m, dict) and m.get("kind") == "asset"
    except (OSError, ValueError):
        return False


def _is_brief(folder):
    """`brief.json` 이 있으면 브리프 트랙이다 (2026-09-03 · ADR-0255).

    🔴 R5(인접 배경 중복)를 여기서 면제한다. R5 가 실제로 보는 것은 «스와이프로 장이
       갈리는가»이고, 밀리 지면은 그 일을 **파스텔 배경 교대**가 한다. 브리프 지면은
       같은 일을 **러닝 헤더의 쪽 번호(02 / 09)와 활자 위계**가 하고, 종이 색이 장마다
       바뀌면 «한 편의 문서»로 안 읽힌다 — 근거를 파는 지면에서 그건 규격 위반이다.
       ADR-0058 이 문서(asset)에 낸 면제와 같은 자리다.
    """
    return os.path.exists(os.path.join(folder, "brief.json"))


CANVAS_W = 1080
CANVAS_H = 1350   # 4:5 — 인스타 피드·그리드 규격 (2026-08-07 전환)
# 프로필 그리드는 3:4로 자른다. 1350×3/4 = 1012.5 → 좌우 각 (1080-1012.5)/2 ≈ 34px 이 잘린다.
SAFE_X = 34
# 브랜드 팔레트 5종 실측값(2026-08-06): cream(250,248,245) note(253,251,243)
# peach(253,234,227) butter(249,239,200) sky(226,239,249). mint(226,243,236)은 2026-08-16 폐기.
# 어느 것도 순백이 아니다 — 그래서 "순백이 지배적"이면 렌더 실패로 단정할 수 있다.
WHITE_MIN = 252

# ══ 릴스 — 자막 1종 (T11 · docs/REEL-GRAMMAR.md §5) ═══════════════════════
# 🔴 여기 숫자는 `brand/reel-frame.css` 의 `.cap` 과 **계약 관계**다. 한쪽만 고치면 게이트가
#    거짓말을 한다. 전부 2026-08-16 실측 렌더값이지 계산값이 아니다:
#      max-width 84%      → 박스는 **글자를 감싸고 가로 중앙**에 온다. x 86~993 은 폭이 아니라
#                           **넘으면 안 되는 안전폭**이다 (짧은 자막은 훨씬 좁다)
#      bottom 23%         → 박스 아랫변 y = 1477
#      5cqw/1.34 + 2.8cqw → 한 줄 박스 높이 132px  (두 줄이면 205px — 사이가 넓어 안 헷갈린다)
#      background         → #17131F 불투명 단색 = (23, 19, 31)
#
# 🔴 실측이 알려준 것: `word-break:keep-all` 이라 **공백 없는 긴 문자열은 줄바꿈이 아니라
#    가로로 넘친다.** 그래서 길이 위반이 두 갈래로 나온다 —
#      · 공백 있는 24자  → 두 줄  (박스 높이 205)      → R11-3 이 잡는다
#      · 공백 없는 20자  → 가로 넘침 (x 끝 1011)       → R11-2 가 잡는다
#    한 줄 한계는 공백 없는 19자 · 공백 있는 21자였다. make-storyboard.sh 의 CAP_MAX=18 은
#    그 둘 중 좁은 쪽(19)보다 한 글자 아래다.
#
# 이 게이트가 잡는 것: 말풍선 부활(상단 알파) · 스크림 부활(하단 전체 알파) ·
#                      캐릭터 스티커(우하단 알파) · 두 줄/넘침 자막 · 색 변형.
REEL_W, REEL_H = 1080, 1920
CAP_BG = (0x17, 0x13, 0x1F)
CAP_X = (86, 993)
# 🔴 T11 v2 실측 (2026-08-19 · 배지 → 텍스트+외곽선 + 크기 5→5.8cqw).
#    박스가 사라져 «잉크»를 잰다: 1줄 잉크 57~61px · 아랫변 1458~1460 (14장 실측).
#    2줄이면 줄간(5.8cqw×1.34≈84px)이 더해져 ≈145px — 상한 110 이 그 사이를 가른다.
# 🔴 **연기 자막이 «형광펜»으로 바뀌었다** (2026-08-28 사용자 확정 B안 · ADR-0129).
#    `.frame.s:not(.rc) .cap` = 흰 상자 + 네이비 글자 + bottom 19%. 재는 대상이
#    «잉크»에서 **«상자»**로 바뀌었고 자리도 내려갔다 — 상수 넷이 같이 움직인다.
#    실측(안가면안돼 16장): 아랫변 **1547 고정** · 1줄 91px · 2줄 198~199px · x 113~966.
#    🔴 **선생님 자막(.rc)은 한 글자도 안 바뀌었다** (같은 지시: 「선생님 자막은 그대로」).
#    그래서 상수를 종류별로 가른다 — 옛 값은 전부 `_RC` 쪽에 그대로 남는다.
# 🔴 **1547 → 1541** (2026-09-23). 근거·실측은 `_locale_ko.py` 머리 주석이 권위다 —
#    여기 값은 그 표의 **사본**이고, 갈리면 R11 이 시작할 때 스스로 터진다(위 _KO_WANT).
CAP_BOTTOM = 1539   # 연기 자막 (형광펜 · 두 무리의 가운데 · 표=_locale_ko)
# 🔴 **연구 프레임의 자막은 더 아래다** — 병합 해결 (2026-08-25).
#    main 이 `.cap{bottom:23%→28%}` 로 이야기 자막을 올리면서 CAP_BOTTOM 을 1459→1363 으로
#    내렸는데, 브랜치에만 있던 이 상수를 같이 안 가져갔다.
#    🔴 값은 그대로 둔다 — CSS 실측 결과 `.frame.rc .cap{bottom:15%}` 는 **안 바뀌었다**
#    (brand/reel-frame.css:477). 28% ↔ 15% = 13%p = 250px 차이이고 1363 + 250 ≈ 1613 이라
#    브랜치 값 1611 과 맞는다. 연구 카드가 차지한 자리를 비켜주려고 그렇게 설계됐다(ADR-0043).
CAP_BOTTOM_RC = 1611
# 🔴 T11 v3 (2026-08-21 C안): 폰트 5.8→7.4cqw — 한 줄 높이 59→75, 1·2줄 경계 110→140.
# 🔴 **T11 v4 — 7.4 → 6.0cqw + 세로 여백 0.4 → 0.3cqw** (2026-09-20 사장님 「현재 자막
#    height 가 너무 큰 것 같아」). 실측으로 다시 쟀다(세 편 전 프레임):
#    **1줄 75px · 2줄 162px · 아랫변 1549 고정 · 2줄 윗변 1388.**
#    🔴 **연기 자막만 움직였다** — `.rc`(선생님)는 「그대로」가 사용자 확정이라 `_RC` 값은 안 건드린다.
CAP_H1 = 75          # 연기 자막 — 형광펜 상자 높이(실측 75 · T11 v4). v3 은 91 이었다
CAP_H1_RC = 75       # 선생님 자막 — 예전 그대로(잉크)
# 🔴 8 → 12 (2026-08-25 실측). 잉크 아랫변은 글리프 받침에 따라 흔들린다 —
#    같은 편 33프레임에서 1358~1372(14px 폭). ±8 은 「요」 받침류에서 1~9px 차로
#    멀쩡한 자막을 반려했다(f-8-0 · f-11-0). 박스는 고정이고 잉크만 흔들리는 것이라
#    문턱을 실측 폭 바로 위로 올린다. «자막 밑 딴 것» 검출은 12px 로도 충분하다 —
#    스티커·워터마크는 수십 px 아래에 앉는다.
CAP_TOL = 12          # 반올림·안티에일리어싱 여유
CAP_H_MAX = 120      # 연기: 1줄(75) 과 2줄(162) 사이 — 넘으면 세 줄이다 (T11 v4)
CAP_H_MAX_RC = 140   # 선생님: 1줄(75) 과 2줄(≈185) 사이 (T11 v3 · 그대로)
# 🔴 자막 강조 코랄 (ADR-0034 ④ · T11 부분 개방). `--accent` hsl(12 80% 62%) = #EC7051.
#    R11-11 이 «강조 픽셀이 자막 밴드 안에 있나»를 본다 — 기존 픽셀 게이트는
#    「알파가 밴드 밖으로 나가나」만 봐서 **색 변화는 안 걸린다**.
EMPH_RGB = (0xEC, 0x70, 0x51)
EMPH_TOL = 45
# 자막은 아랫변이 고정이고 **위로만** 자란다(3줄이어도 y1200). 이 선보다 위에 그려진 것은
# 자막이 길어진 게 아니라 **다른 요소**다 — 말풍선(상단 9%)·스크림·스티커가 여기서 갈린다.
# 🔴 아랫변이 184px 내려갔으므로 이 선도 같이 내려간다 (2026-08-28). 안 내리면 y1200
#    근처에 뜬 딴 요소가 «자막»으로 접혀 검출이 죽는다. 2줄 자막 윗변 실측 1350 이라
#    1288 은 62px 여유다. 3줄이면 이 선 위로 올라가지만, 3줄은 CAP_H_MAX 가 먼저 막는다.
# 🔴 T11 v4 로 2줄 윗변이 1350 → **1388** 로 내려왔다. 옛 값(1288)과 같은 62px 여유를 둔다 —
#    안 내리면 자막 위에 뜬 딴 요소가 «자막»으로 접혀 검출이 죽는다(2026-08-28 에 배운 그 자리다).
CAP_TOP_MIN = 1326      # 연기 자막 (T11 v4 · 2줄 윗변 1388 − 62)
CAP_TOP_MIN_RC = 1104   # 선생님 자막 — 예전 그대로
ALPHA_ON = 200       # 이 이상이면 "그려진 픽셀". 라운드 코너의 부분 알파는 뺀다

# 🔴 **자막 좌표 셋은 언어별 표가 진실이다** (2026-09-01 · T8b · ADR-0159).
#    `CAP_H1`·`CAP_BOTTOM`·`CAP_BOTTOM_RC` 는 **Gowun Dodum/Jua 자면에서 잰 픽셀**인데
#    이 파일엔 언어 구분이 한 줄도 없었다(`grep -c lang` = 0). 영문 프레임은 자면이
#    Quicksand 라 상자가 111px·아랫변 y1557/y1627 로 나왔고, 게이트는 «실패»가 아니라
#    **엉뚱한 자로 재고** 있었다 — 전 프레임 R11-3 경고 + 연구 프레임 반려 (CLAUDE.md §9 ③).
#    위 값은 한국어 사본으로 남기고(밖에서 읽어가는 쪽 호환), 실제 판정은 `check_reel()`
#    안에서 `meta.lang` 이 고른 표를 쓴다.
# 🔴 `CAP_H_MAX`(연기)는 **공유로 남는다** — 영문 연기 자막 2줄이 167px 라 145 를 계속 넘는다.
#    영문 자막 크기(5.6cqw)는 그 145 가 2줄을 계속 막도록 **역산해서** 골랐다(ADR-0159).
# 🔴 **연구 자막 둘(`CAP_H1_RC`·`CAP_H_MAX_RC`)은 2026-09-02 에 표로 내려갔다** (ADR-0160).
#    영문 연구 자막이 7.4 → 5.6cqw 로 내려가면서 «두 줄»의 높이가 통째로 달라졌다:
#    ko 2줄 ≈185px 인데 en 2줄은 **120~148px** 이라, 공유 N 은 영문 두 줄을 «넘었다
#    못 넘었다» 한다 — 내림글자 없는 두 줄(135)은 그냥 통과했다. «실패»가 아니라 **헛도는**
#    가드다 (CLAUDE.md §9 ③). 위 값은 한국어 사본으로 남기고 판정은 표에서 받는다.
_KO_TABLE = _locale.load("ko")
_KO_COPY = (CAP_H1, CAP_BOTTOM, CAP_BOTTOM_RC, CAP_H1_RC, CAP_H_MAX_RC)
_KO_WANT = (_KO_TABLE.CAP_H1, _KO_TABLE.CAP_BOTTOM, _KO_TABLE.CAP_BOTTOM_RC,
            _KO_TABLE.CAP_H1_RC, _KO_TABLE.CAP_H_MAX_RC)
if _KO_COPY != _KO_WANT:
    sys.exit(f"❌ 자막 좌표 사본이 한국어 표와 다르다: check-render {_KO_COPY} "
             f"≠ _locale_ko {_KO_WANT} — **표가 진실이다**")

# ══ 제목 띠 — 고정 제목 `.ttl` (2026-08-17) ═════════════════════════════
# 왜 생겼나: 1호는 제목 노출이 **0초**였고, 26초를 다 본 부모가 「무슨 말인지」를 답하지
# 못했다. 레퍼런스 릴스(TOP 6)는 같은 제목이 재생 구간 100% 에 붙어 있다.
#
# 🔴 **스크림 → 불투명 띠로 교체됐다.** 스크림(그라데이션)은 대비가 **그림에 좌우돼서**
#    밝은 장면에서 보장이 안 됐다. 게다가 스크림은 알파 148~168 로 ALPHA_ON(200) 아래라
#    게이트가 **볼 수 없었다** — 그래서 CSS 오류로 스크림 규칙이 통째로 삼켜졌는데도
#    게이트가 계속 통과를 냈다(실측: 프레임 맨 위 알파 최대값 0).
#    띠는 불투명이라 게이트가 **채움색까지** 본다. 규칙이 삼켜지면 여기서 터진다.
#
# 실측(1080×1920 · 제목 11자 · 5.2cqw · padding 6.6/3.4cqw): 띠 y0~180 · x0~1079 · #17131F.
TTL_Y = (0, 560)   # 🔴 180 → 330 (2026-08-18). 제목 «글자»를 인스타 상단 안전선(200px)
                   #    아래로 내리자 띠가 y318 까지 내려왔다. 렌더는 멀쩡한데 앱에서만
                   #    잘려 안 보이던 문제다 — 사용자 지적 "릴스로 올리니 상단이 잘린다".
                   # 🔴 330 → 560 (2026-08-24 · ADR-0049). 제목이 **두 줄 · 훅 크기**가 됐다.
                   #    실측 근거: 레퍼런스 제목 글자 높이 113~130px 인데 우리는 53px 한 줄이라
                   #    잉크가 4분의 1이었다. 6cqw 한 줄 → 앞줄 6.4cqw + 뒷줄 11cqw.
                   #    산수: 19.4(위 여백) + 6.4×1.24 + 11×1.16 + 4(아래) ≈ 44.2cqw = 477px.
                   #    상한 560 은 그 위 여유다. **CSS 와 계약 관계** — 한쪽만 고치면 깨진다.
# 🔴 **두 줄 제목 상한** — 병합 해결 (2026-08-25). 브랜치는 «한 줄 330 · 두 줄 490» 으로
#    갈랐고 main 은 ADR-0049 로 «제목은 늘 두 줄·훅 크기» 라며 TTL_Y 를 통째로 560 으로 올렸다.
#    🔴 main 값을 살린다 — `TTL_Y[1]` 은 상한이자 **띠 안 흰 글자 탐색 범위**라(아래 R11-11)
#    330 으로 되돌리면 둘째 줄을 못 본다. 브랜치의 «두 줄이냐» 분기(`_ttl2`)는 그대로 두되
#    같은 값을 가리키게 한다: 한 줄 편이 와도 느슨할 뿐 깨지지 않는다.
TTL_Y2_MAX = TTL_Y[1]
# 🔴 200 → 108 (2026-08-25 사용자 확정 「띠 16%」). 같은 원장 행이 108 을 **최소**로 적고
#    200 은 **권장**이다. 권장선을 지키면 띠가 물리적으로 21% 밑으로 못 내려간다 —
#    글자 두 줄 + 아래 여백이 200 위에 얹히기 때문이다. 레퍼런스(@benchmark_ag · 좋아요 N)도
#    제목 글자를 y~90 에 두고 있다. 최소선은 지킨다 — 108 아래는 여전히 반려다.
# 🔴 200 → 108 (2026-08-25 사용자 확정 「띠 16%」 · ab53d77). 병합에서 **값이 200 으로
#    되돌아갔었다** — «정의만 사라짐»의 사촌인 «값 회귀»다. 같은 원장 행이 108 을
#    최소로, 200 을 권장으로 적는다. 권장선을 지키면 띠가 물리적으로 21% 밑으로 못
#    내려간다. 레퍼런스(@benchmark_ag)도 제목을 y~90 에 둔다. 108 아래는 여전히 반려다.
# 🔴 108 → 240 (2026-08-25 저녁 재역전 · 사용자 확정 「영상은 그대로 두되 상단 제목 영역만
#    높이를 키워라」). 실측: «친구가안놀아준대» 프로필 그리드 타일에서 제목 앞줄이 잘렸다.
#    그리드는 9:16 의 가운데 3:4 만 보여준다 → 위 240px 이 크롭 밖이다. 240 은 플레이어
#    안전선(108 최소·200 권장)을 자동으로 덮는다 — 이제 이 상수의 근거는 UI 가 아니라
#    **그리드 크롭**이다. `reel-frame.css` .ttl padding-top 24cqw(259px) 와 계약 관계.
#    ⚠️ 같은 날 다른 세션이 이 240 을 위 문단의 «값 회귀»로 오인해 108 로 되돌렸었다 —
#    숫자만 보면 회귀와 결정이 안 갈린다. 근거 날짜가 더 최신인 쪽이 이긴다.
# 🔴 240 → **다시 108** (2026-08-25 심야 · 사용자 정정 「썸네일용으로만 따로 제작, 영상은
#    그대로」). 그리드 크롭(240) 자체는 참이지만 그 책임자가 띠가 아니라 **썸네일**이 됐다 —
#    f-cover(R11-8, 그리드 1:1 안 검사) + Buffer `thumbnailUrl`. 띠는 플레이어 안전선(108)만
#    지키면 된다. 하루에 108→240→108 세 번 뒤집힌 상수다 — 위 두 문단이 그 왕복의 이력이고,
#    이번 값의 근거가 제일 최신이다(23:27 사용자 확정).
TTL_SAFE_TOP = 108            # 인스타 릴스 상단 UI 안전선 (108 최소 · 200 권장 — 그리드는 썸네일 몫)
# 🔴 띠 «아랫변» — 불투명 띠가 장면을 여기까지 덮는다 (10cqw 복귀판 산수:
#    padding-top 10cqw(108) + lead 4.6×1.24(62) + main 9.5×1.16(119) + 1.2cqw(13) ≈ 302).
#    정수리(R11-13)가 이 위면 띠가 머리를 깎는다 — `scene-prompt.py` 정수리 창과 계약 관계.
# 🔴🔴 **해소 (2026-09-01 사용자 확정 ⓑ · [ADR-0153])** — 옛 값 **399** 를 **481** 로 올렸다.
#    빚이었던 것(2026-08-31 감사 · p1-gates §2-A #5): 실측으로 띠 아랫변이 **481px** 인데
#    (1080×1920 실렌더 · 폰트 로드 후 `getBoundingClientRect()`) 이 상수는 399 —
#    padding-top 16.1cqw 시절 값이었다. 근인은 커밋 02cb295 「커버 규격을 정본에 맞추고
#    **기본값으로** 올린다」가 CSS 기본값만 16.1 → 23.7cqw 로 올린 것이다.
#    영향은 **느슨한 쪽으로 틀린 것**이었다: `meta.ttlBand` 를 안 적은 편(12편 중 9편)에서
#    R11-13 이 띠를 82px 짧게 보고 **머리가 깎이는 그림을 통과**시켰다.
#
#    산식 대조 — 아래 `ttl_band_bottom()` 과 같은 식이다:
#      23.7cqw × 10.8 + 225 = 480.96 → **481**   (16.1cqw 는 398.88 → 399 · 옛 값의 출처)
#
#    ⓑ 는 상수만 고치지 않는다 — **정수리 창을 같이 옮긴다.** 481 위에서 옛 정수리
#    24%(y460)는 띠 **안쪽 21px** 이라 그대로 두면 R11-13 이 곧바로 걸린다. 여유 60px 를
#    되찾은 새 창이 **28.2%(y541)** 이고, 그 값은 `scene-prompt.py` 의 `HEAD_TOP_PCT` 한
#    자리에서 나온다. 안 고른 길: ⓐ상수만 481(그림이 게이트를 못 넘는다) ·
#    ⓒCSS 를 16.1cqw 로 환원(안 적은 편이 399 로 나가 그리드에서 앞줄이 반토막 난다 —
#    기본값을 올린 결정 자체를 되돌리는 셈이다). 근거·대안 전문은 ADR-0153.
#    (`check-constants.test.sh` 의 «제목 띠 여백» 핀이 이 계약의 파수꾼이다.)
TTL_BAND_BOTTOM = 481         # 실측 481px = CSS 기본 23.7cqw (ADR-0153 · 옛 값 399)
# 🔴 **편이 띠를 키우면 이 값도 같이 움직인다** (2026-08-27 · `meta.ttlBand`).
#    한쪽만 고치면 R11-13(정수리가 띠 밑인가)이 **헛돈다** — 띠는 내려왔는데 검사는
#    옛 아랫변을 본다. `brand/reel-frame.css` 의 `--ttl-pad` 와 계약 관계다.
#    산식: 띠높이 = padding_top(cqw × 10.8) + 225  ← 잉크 아래 고정분(lead+main+pad)
CQW = 1080 / 100.0


# 🔴 **코너 버그** — 제목 띠를 갈음한다 (2026-09-05 · ADR-0314 §A-2).
#    `meta.series` 가 있는 편은 띠 대신 좌상단 2행 표지를 쓴다. 값의 진실은
#    `brand/reel-frame.css` 의 `.bug` 이고, 아랫변 산식은 그 주석에 있다:
#      top 19cqw(205px) + 프로그램 55 + 간격 6.5 + 채널 34 ≈ **300px**
#    🔴 옛 띠(481px · 폭 전체)보다 **세로 181px + 오른쪽 전체**를 그림에 돌려준다.
#    그만큼 `scene-prompt.py HEAD_TOP_PCT` 를 28.2% → 19% 로 내렸다 — 한쪽만 고치면
#    R11-13 이 헛돈다(옛 띠에서 겪은 그 병이다).
# 🔴 표지 블록의 아랫변 한계 — `brand/reel-frame.css` `.bug` 와 **계약 관계**다.
#    2026-09-05 에 사용자가 글자를 키우면서(5.1→6.4cqw · 2.9→3.7cqw) 두 줄 사이 14px
#    갭이 닫혀 **한 덩어리**가 됐고 아랫변이 298 → 329 로 내려왔다. 이 상수를 같이 안
#    옮기면 300 아래 29px 이 안 가려져 «되살아난 말풍선»으로 반려된다.
#    실측 y208~329 위에 여유 16px. 🔴 CSS 를 바꾸면 여기도 바꾼다 — 지시로 두지 않고
#    `check-render.test.sh` 가 **CSS 에서 읽어 와 다시 계산해** 본다.
# 🔴 **345 → 468** (2026-09-11 · ADR-0362 «간판»). 커버와 본문이 **같은 간판**을 쓴다
#    (사용자 「동일하게 위치에서 실제 영상도 동일하게 보여야 하고」):
#    top 14.6%(y280) + (10.4 + 2.4 + 3.9)cqw × 10.8 = **460px** → 여유 8px 를 얹어 468.
#    🔴 이게 `BUG_HEAD_TOP_PCT` 를 27.5% 로 밀어 내린다 — 간판을 하나로 두는 값이다.
#    🔴 이 값이 **엿새 동안 틀려 있었다.** 9-05 에 글자를 키우며 345 로 옮겼는데,
#    `check-constants.test.sh` 의 산식은 블록 높이를 **상수 95** 로 박아 둬서 「CSS 는
#    300 인데 상수는 345」로 계속 빨간불이었다 — 계약을 지키라는 시험이 계약을 못 읽었다.
#    이제 그 시험이 CSS 의 글자 크기·간격을 **읽어서** 높이를 계산한다.
# 🔴 **468 → 536** (2026-09-14 · 사장님 지시로 둘째 줄이 «LITTLE TALE» 에서 **편 제목**이 됐다).
#    제목은 `//` 로 두 줄이 될 수 있어서 블록이 그만큼 자란다. 산식은 그대로고 «채널 몫»만
#    한 줄 3.9cqw 에서 **두 줄 4.6cqw × 1.1** 로 바뀐 것이다:
#      top 14.6%(y280) + (10.4 + 2.4 + 4.6×2×1.1)cqw × 10.8 = **528px** → 여유 8px 를 얹어 536.
#    🔴 줄 수는 CSS 의 `.bug{--chan-lines}` 가 계약으로 들고 있다 — `check-constants.test.sh`
#    가 거기서 읽어 이 값을 다시 잰다. 한쪽만 고치면 빨간불이 뜬다(그게 목적이다).
#    🔴 이게 정수리 창을 27.5% → **31.0%** 로 민다(`scene-prompt.py BUG_HEAD_TOP_PCT`).
#    간판이 커진 만큼 인물이 내려가야 한다 — 공짜가 아니고, 그게 이 표지의 값이다.
# 🔴 **536 → 672** (2026-09-23 실측). 새 간판은 넉 줄이다 — 판(속마음 극장) · EP.NN ·
#    대사 줄 · 뒤집는 줄. 그런데 이 값은 **두 줄 시절 산식**에 멈춰 있었고, `.bug .ep`(EP.NN)는
#    산식에 아예 없었다. 그래서 간판 아랫부분 30px 이 창 밖으로 흘러 **R11-5 가 그걸
#    «되살아난 말풍선»으로 세고 여덟 편을 전부 반려했다** — 규격이 바뀐 자리에 옛 자를 댄 것이다.
#    실측(8편 전 프레임 · 알파): 간판 블록 아랫변이 top 14.6% 에서 y565~567,
#    **18.8% 로 내린 지금 y646** 이다. 26px 여유를 얹어 672.
# 🔴 **672 → 600** (2026-09-23 저녁). 사장님 지시로 `.bug{top}` 을 다시 **14.6%** 로
#    되돌렸으므로 672(=18.8% 시절 값)는 «옛 자»다. 내 5편 전 프레임 재측정에서 간판 띠는
#    y280~553 이다(위 8편 실측 y565~567 과 47px 안에서 맞는다). 피어 세션이 같은 배치에서
#    이미 600 을 쓰고 있어 **한 값으로 모은다** — 두 브랜치가 다른 상수를 들면 합친 뒤
#    R11-5·R11-13·R11-17 이 편마다 다르게 판정한다.
#    🔺 `check-constants.test.sh` 의 산식은 아직 478px 을 내놓아 이 짝 시험이 빨갛다.
#       산식이 **넉 줄 간판(판·EP.NN·대사·뒤집는 줄)** 을 못 세는 것이고, CSSPINS(gap
#       1.3cqw · prog 7.6cqw · chan 4.2cqw · rcard top 35%)도 옛 값에 멈춰 있다.
#       그 산식과 핀은 간판을 새로 그린 **피어 세션 소관**이라 여기서 고치지 않는다(§커밋 위생 3).
#    🔴 이 값은 **재서** 정한다 — 산식은 판의 안쪽 여백·획 굵기를 못 세서 40px 가량 모자란다.
#    `check-constants.test.sh` 는 그래서 «산식 ≤ 상수 ≤ 산식+80» 으로 본다(아래 짝 시험).
BUG_BOTTOM = 600
# 🔴 **코너 버그는 «띠»가 아니라 좌상단 표지다 — 오른끝이 있다** (2026-09-08 신설).
#    실측(렌더된 프레임 f-0-0.png · 1080x1920 · 알파>16): 그려진 범위가 **x195~478** 이다.
#    그런데 `ttl_band_bottom()` 이 코너 버그 편에도 «아랫변 345»만 돌려주니, 그 값을 쓰는
#    쪽들이 **전폭 띠처럼** 다뤘다. 그래서 화면 오른쪽에 선 인물의 정수리 하나로
#    ⓐ`R11-13` 이 좋은 컷을 반려하고(K96) ⓑ`band-shift` 가 화면을 **205px 내려**
#    위에 검은 띠를 만들었다(2026-09-08 사용자 「상단에 바가 생겼다가 사라졌다가 한다」).
#    여유를 얹어 520 으로 둔다 — 표지가 조금 길어져도 안 틀리게.
BUG_RIGHT = 620    # 🔴 620 으로 넓혔다 (2026-09-11 · ADR-0362 간판 통일 — 실측 x59~618)
BUG_LEFT = 40      # 왼쪽 레일이 x59 다 — 여유 19px
# 🔴 표지 «사각형 안에» 머리가 이만큼 들어오면 깎인다고 본다. 실측 근거: 통과해야 할
#    컷들(그말이안나와 8컷을 클립 위에 합성해 눈으로 확인 · 전부 안 겹침)의 사각형 안
#    머리 화소가 0~수백이고, 실제로 겹치는 그림은 수천이다. 2000 은 그 사이다.
BUG_HIT_MIN = 2000
# 🔴 사본을 안 만든다 — 메시지에 쓸 «정수리 선»을 `BUG_BOTTOM` 에서 **계산**한다.
#    상수로 적어 두면 BUG_BOTTOM 을 옮긴 날 안내문만 옛 숫자를 든다(조용히 틀린다).
BUG_HEAD_PCT_HINT = f"{(BUG_BOTTOM + 60) / REEL_H * 100:.1f}%"


def has_bug(meta):
    """이 편이 코너 버그 갈래인가 — 템플릿의 `series` 갈래와 같은 조건이다."""
    return bool(str((meta or {}).get("series") or "").strip())


def ttl_band_bottom(meta):
    # 🔴 이름은 옛것을 쓴다 — `band-shift.py` 가 이 함수를 불러 쓰므로 여기서 갈래를
    #    타면 그쪽이 **자동으로 따라온다**(상수를 두 곳에 안 적는다).
    if has_bug(meta):
        return BUG_BOTTOM
    v = (meta or {}).get("ttlBand")
    if not v:
        return TTL_BAND_BOTTOM
    return int(round(float(v) * CQW + 225))
TTL_BG = (0x17, 0x13, 0x1F)   # `--reel-ttl-bg` 와 계약 관계. 자막과 같은 잉크색, 다른 형태다

# ══ 리스트 판 — F3 정보성 리스트 전용 (2026-08-17 · REEL-GRAMMAR §6 F3) ═════
# 실측(top 40% · 폭 78% · 5항목 · 4.2cqw): **y768~1244 · x86~928**.
# 🔴 높이 477px 가 레퍼런스 판(571px/2796 화면 → 환산 477px)과 **정확히 같다** — 크기를 맞췄다.
# 판을 58%→78% 로 키운 이유: 레퍼런스 실측이 폭 85.4% 가운데 정렬인데 우리는 58% 왼쪽이었다
# (「너무 작고 왼쪽에 치우쳐 있다」). 85% 로 못 가는 건 릴스 탭 버튼 열(오른쪽 ~14%) 때문이다.
# 판은 알파 .82(=209) 로 ALPHA_ON **위**다 — 제목 스크림과 달리 요소로 센다(판이니까 맞다).
# 🔴 F3 일 때만 3번째 덩어리를 허용한다. F1·F2 에서 판이 나오면 그건 폐기된 요소다.
# 🔴 아래 한계 1265 는 자막 2줄 윗변(y1272)보다 위다 — 판이 자막을 밀면 여기서 터진다.
#    5항목이 y1244 라 여유가 28px 뿐이다. **6항목은 안 된다**(LIST_MAX=5 의 픽셀 근거).
LST_Y = (740, 1265)
LST_X = (86, 940)    # 오른쪽 ~14%(x929~) 는 릴스 탭 버튼 열이 덮는다
# 🔴 연구 프레임(ADR-0043)의 가운데 덩어리 = 연구 카드 + 연구 선생님.
#    카드 윗변 19.5%(y374) · 선생님 발끝 bottom 29.5%(y1354). 여유 12px.
#    선생님은 오른쪽 끝 0.5% 까지 가므로 LST_X 의 x940 상한이 안 맞는다 —
#    릴스 버튼 열(x929~)과 겹치지만 그 자리는 **몸통**이고 글자가 아니다.
#
# 🔴 **아래쪽은 고정 좌표로 안 잰다** (2026-08-24). 이 상수의 옛값 1366 은 2026-08-22 에
#    잰 것인데, 하루 뒤 CSS 3차(사용자 스크린샷 실측)가 선생님·라벨을 아래로 옮기면서
#    (`tchr{bottom:25%}`=y1440 · `tlab{bottom:22.5%}`=y1488) 멀쩡한 프레임이 전부 반려됐다.
#    규격을 만든 전제가 바뀌면 그 규격도 같이 봐야 하는데(make-reel 삽질방지 ⑰) 좌표를
#    박아두면 그걸 놓친다. 이 검사가 **실제로 지키려는 것**은 좌표가 아니라
#    «제목 띠·자막과 겹치지 않는다»이므로 그걸 직접 잰다.
#    실측(거짓말 편 · 2026-08-24): 위 간격 45px · 아래 간격 48px(라벨 있는 첫 컷) ~ 97px.
RC_Y, RC_X_MAX = (362, 1560), 1080
RC_GAP_MIN = 24      # 연구 덩어리 ↔ 제목 띠·자막 최소 간격(px). 붙으면 한 덩어리로 읽힌다

# ══ F3 장면 구도 — 얼굴이 리스트 판 «위»에 있어야 한다 (2026-08-18 신설) ═══════
# 🔴 왜 생겼나: 판을 58%→78% 로 키우자 판이 밀리 얼굴을 정통으로 덮었다.
#    판이 작을 때는 안 겹쳐서 「통과」로 봤다 — **규격을 바꾸면 통과했던 것이 깨진다.**
#
# 🔴 내가 레퍼런스를 잘못 읽은 것도 같이 고친다: 판이 사람 몸통을 덮는 걸 보고
#    「판이 인물과 겹치면 안 된다」로 읽어 밀리를 오른쪽으로 밀고 왼쪽을 비우게 했다.
#    반대였다 — 레퍼런스는 **얼굴만 판 위에 두고 몸통은 일부러 덮는다.**
#    그래서 좌우 위치는 무관하고, 필요한 건 **「얼굴이 판 윗변보다 위」** 하나다.
#
# 판정법: 밀리 **머리(주황 곱슬)** 의 맨 위 덩어리 아랫변이 판 윗변보다 위인가.
# 머리색은 캐릭터 참조 시트 실측이다(평균 RGB 227,121,86). 살색은 못 쓴다 —
# 브랜드 팔레트가 전부 따뜻한 크림이라 벽까지 살색으로 잡힌다(2026-08-18 실측).
HAIR_R, HAIR_G, HAIR_B = 200, (80, 150), 100   # r> · g 범위 · b<
# 회색지대 폭 — 머리 아랫변이 판 윗변에서 이 안쪽이면 사람이 눈으로 본다 (R11-9 주석)
HAIR_MARGIN = 60
HAIR_GAP = 12        # 이보다 떨어지면 다른 덩어리 (머리 vs 빨간 장화를 가른다)

# 자막이 아니라 **이야기 밖 판**인 프레임들. 자막 규격(§5)의 적용 대상이 아니고
# 「불투명하게 찍혔나」만 본다 — 투명하면 클립 없이 검은 화면이 나간다.
#   f-cta.png   CTA 엔드카드 (ADR-0009)
#   f-land.png  착지 카드 — 아이 속마음 → 부모 행동 (2026-08-17)
# 🔴 `f-ctapulse.png` 는 CTA 카드의 **펄스 조각**이다 — 카드와 같은 지위라 제목 띠가 없다.
#    빠져 있어서 R11-6 이 «본문 컷인데 제목이 없다»로 잡았다 (2026-08-23 실측).
CARD_FRAMES = ("f-cta.png", "f-land.png", "f-cover.png")
# 🔴 **탭 물결 6장과 아트 박스 자리표는 CTA 카드와 «같은 장»이다** (2026-09-22 · ADR-0496).
#    f-ctatap-{1,2,3}{a,b} 는 칩 하나에 원을 더한 것 말고는 f-cta.png 와 픽셀이 같고,
#    f-ctabox 는 아트 박스만 마젠타로 칠한 같은 장이다. 안 넣으면 R11-6 이 «본문 컷인데
#    제목이 없다»로 잡는다 — `f-ctapulse.png` 가 2026-08-23 에 편 둘을 막은 그 자리다.
#    같은 병을 같은 이름으로 두 번 앓지 않으려고 여기서 같이 적는다.
def _is_cta_piece(name):
    return name.startswith("f-ctatap-") or name == "f-ctabox.png"
# 🔴 CTA 펄스 조각 — CTA 카드의 **투명 오버레이 조각**이라 제목 띠가 없다.
#    CARD_FRAMES 에 넣으면 R11-1(꽉 찬 판)이 대신 걸린다. 제목 검사에서만 뺀다.
TITLELESS_FRAMES = ("f-ctapulse.png",)

# 🔴 커버 **오버레이** — 첫 컷 클립 위에 1초 얹는 **투명** 프레임 (ADR-0032 ④ · 2026-08-18).
#    자막도 카드도 아니다: 제목 글자만 있고 배경이 없다. 자막 규격(밴드 위치·폭)도
#    카드 규격(불투명)도 적용 대상이 아니라 **따로 본다** — 아래 R11-12.
#    🔴 이걸 안 가르면 f-covov.png 가 제목 띠 규칙(R11-6)에 걸린다(실측으로 확인).
COVER_OVERLAY = "f-covov.png"

# ══ 커버 — 릴스 썸네일 (2026-08-17 · 가로 검사 신설 2026-08-26) ═══════════
# 🔴 프로필 그리드는 커버를 잘라서 보여준다. 제목이 그 밖에 있으면 잘려 나가고,
#    그리드가 계정의 얼굴이다.
#
# 🔴 **가로를 한 번도 안 봤다** (2026-08-26 · 사용자 릴스 탭 스크린샷에서 제목이 가로로
#    잘려 나왔다). 두 자리가 같이 눈을 감고 있었다:
#      · R11-8  `bright.any(1)` 로 **행(row)만** 쟀다 — 열은 검사한 적이 없다
#      · R11-12 «투명한가·스크림 있나·밝은 글자 있나» 셋만 보고 `continue` 했다
#    그런데 `.frame{overflow:hidden}` 이고 `.frame.ov .t` 는 `word-break:keep-all` 이라
#    **긴 제목은 줄바꿈이 아니라 가로로 넘쳐 잘린 채** 구워진다. 자막은 같은 병으로
#    R11-2 를 이미 갖고 있는데(위 §실측 「공백 없는 긴 문자열은 가로로 넘친다」)
#    커버만 그 검사를 안 받았다. 렌더는 «성공»이고 앱에서만 잘려 보인다.
#
# 🔴 **검사받는 파일과 나가는 파일이 달랐다.** `sync-buffer.sh` 가 `thumbnailOffset: 0`
#    을 넘기므로 그리드에 뜨는 건 영상 **첫 프레임** = `f-covov.png` 합성분이다.
#    R11-8 이 보던 `f-cover.png` 는 사람이 앱에서 손으로 고를 때만 쓰인다
#    (ADR-0058 §커버 «앱이 커버 업로드를 받는지는 미확인 — PNG 는 보험»).
#    → 이제 **두 장을 같은 함수로** 본다. 어느 쪽이 나가든 규격이 같아야 한다.
#
# 🔴 세로 상한은 **1:1 이 아니다.** 옛 이름 `GRID_1x1` 은 «가운데 1:1» 이라고 적혀 있었는데
#    원장은 «위아래 20%»(y384~1536)다 — EXTERNAL-FACTS.md:42 이고 `render-motion-card.sh`
#    도 그 값으로 조판한다. 같은 «프로필 그리드»를 두고 두 숫자가 36px 어긋나 있었다.
#    **좁은 쪽(420~1500)을 남긴다**: 통과하던 편이 안 깨지고, 넓은 쪽이 틀렸을 때만
#    손해가 없다. 이름만 사실대로 고친다(«1:1» 이라는 주장을 지운다).
#
# 🔴 **릴스 탭 타일의 크롭은 미측정이다** (절대룰 7). 여기 값은 «프로필 그리드» 것이고
#    릴스 탭은 원장에 항목조차 없다. 그래서 가로 검사는 «크롭선 안인가»가 아니라
#    **«프레임 밖으로 넘쳤나»** 만 본다 — 그건 크롭 비율을 몰라도 판정된다.
#    릴스 탭 실측(눈금 커버 1장 게시)이 끝나면 여기에 그 값이 추가된다.
COVER_SAFE_Y = (420, 1500)
COVER_EDGE = 24   # 잉크가 좌우 이 안쪽에 닿으면 이미 프레임 밖으로 넘쳐 잘린 것이다
# 🔴 제목 «잉크»는 밝기가 아니라 **브랜드 색**으로 찾는다 (2026-08-27 · 아래 cover_ink).
TTL_LEAD_RGB = (0xF5, 0xC5, 0x42)   # brand/reel-frame.css --reel-ttl-lead (앞줄 금색)
TTL_EM_RGB = (0xEC, 0x70, 0x51)     # brand/tokens.css --accent 코랄 (==강조==)
TTL_INK_TOL = 12                    # 좁게 — 넓히면 살색·나무색이 걸린다(±26 실측)
TTL_INK_ROW = 30                    # 한 줄에 이만큼 모여야 «획»이다

# ══ 커버 제목 «첫 줄 윗변» 앵커 (R11-16 · 2026-09-01 · ADR-0163) ═══════════
# 사용자 지시: 「썸네일 제목 시작하는 위치도 2줄이던 3줄이던 **항상 동일한 위치에서 시작**해야해」.
#
# 🔴 왜 생겼나: `.frame.covfree .ttl` 이 `transform:translateY(-50%)` 로 제목 «블록»을
#    `top` 선에 **세로 중앙 정렬**했다. 그래서 줄이 늘면 첫 줄이 그만큼 **위로** 올라갔다 —
#    같은 기본값으로 구운 실측(top 63% · 위험한물건 제목):
#      1줄 y1124 · 2줄 y1075 · 3줄 y1024  (한 줄 늘 때마다 약 50px 위로)
#    편마다 `coverTitleTop` 을 39·63·66.7·68 로 손맞춤한 게 그 증상이었다.
#    이제 `top` 은 **첫 줄 윗변**을 뜻한다 — 같은 실측이 2줄 y1075 · 3줄 y1075 다.
#
# 🔴 이 규칙은 «잉크가 정확히 y=N» 이 아니라 **«`top` 선 바로 아래»** 를 본다.
#    첫 줄 잉크는 줄상자 윗변보다 반행간+글자 윗여백만큼 내려오고, 그 값은 글자 크기와
#    **글자 자체**의 함수다. 같은 앵커·같은 배율로 실측한 폭이 이렇다(1080×1920):
#      앞줄 한글 2줄 11.3px · 앞줄 한글 3줄 11.3px  ← 줄 수는 이제 영향이 없다
#      앞줄에 «따옴표»(.qg = 다른 서체) 11.3 → 15.3px
#      coverTitleScale 1.2  11.3 → 14.3px  ·  뒷줄 한 줄만(main:only-child) 14.3px
#      제목이 길어 fitTitle(ADR-0129)이 줄이면 **더 작아진다**(미워 편 실측 7.4px)
#    → 허용 대역 0~30px. 아래 0 은 물리적 하한이고(윗변 앵커에선 잉크가 줄상자 위로 못
#      올라간다) 위 30 은 실측 최대 15.3 에 배율·서체 여유를 더한 값이다.
#    옛 «세로 중앙» 앵커가 되살아나면 이 값이 **음수**가 된다(2줄 −135 · 3줄 −186) —
#    그게 이 게이트가 잡으려는 단 하나의 사고다.
COVER_TTL_TOP_DEFAULT = 63.0        # brand/reel-frame.css `.frame.covfree .ttl` 폴백과 같은 값.
#    🔴 55.4 → 63.0 (2026-09-03 · ADR-0210 — 제목을 146px ≈ 8.8mm 내렸다). CSS 와 짝이다.
#    🔴 **두 곳에 적힌 «기본»이 아니다.** 템플릿은 이제 `coverTitleTop` 이 없으면 변수를
#       아예 안 넘긴다(ADR-0163) — 기본은 CSS 한 곳에 살고 여기는 그 사본이다.
#       CSS 를 고치면 여기도 고쳐야 하고, 안 고치면 이 규칙이 통째로 틀린 선을 잰다.
COVER_TTL_INK_OFF = (0, 30)         # `top` 선 → 첫 줄 잉크 윗변 (px · 위 실측)
COVER_TTL_LINE_MIN = 24             # 이만큼 이어져야 «제목 한 줄»이다 (실측 줄 높이 54~78px)


def bg_of(path):
    """(배경색, 점유율)을 낸다. 배경 = 최빈색."""
    a = np.array(Image.open(path).convert("RGB"))
    flat = a.reshape(-1, 3)
    cols, cnt = np.unique(flat, axis=0, return_counts=True)
    i = cnt.argmax()
    return tuple(int(x) for x in cols[i]), cnt[i] / len(flat), a.shape


def cover_ink(a):
    """커버에 «그려진 것»(제목 글자·밑줄)의 마스크.

    투명 오버레이와 불투명 카드는 배경이 달라서 잉크를 다르게 찾는다:
      · `f-covov` 투명판 → **알파**. 스크림(`.frame.ov::after` α=.30 ≈ 77)과 글자
        그림자(α≤140)는 ALPHA_ON(200) 아래라 저절로 빠지고 글자·밑줄만 남는다
      · `f-cover` 불투명 네이비판 → **밝기**. 흰 제목(255)과 코랄 밑줄(#EC7051 → 236)이
        잡힌다. 장면 그림은 `::after` 스크림(.58)이 덮어 최대 ≈120 이라 안 잡히고,
        배경 네이비(#221C2E)도 안 잡힌다

    🔴 **밝은 배경 커버에는 쓸 수 없다.** 모션판 커버(크림 배경 + 어두운 글자)는 배경이
       통째로 «밝은 픽셀»이라 이 마스크가 화면 전체를 잉크로 읽는다. 그래서 모션판은
       이 게이트에 **안 걸었다** — 안전한 척만 하는 가드는 없는 가드보다 나쁘다
       (CLAUDE.md §8). 모션판은 글자 자리를 템플릿이 알고 있으므로 픽셀이 아니라
       거기서 파생해야 한다(미구현 · 릴스 탭 실측과 같이 간다).
    """
    if a.shape[2] == 4 and int(a[:, :, 3].min()) < 250:
        return a[:, :, 3] >= ALPHA_ON
    # 🔴 **밝기 대신 브랜드 색** (2026-08-27 · 위 문단이 «쓸 수 없다»고 적어 둔 자리를 고친다).
    #    사용자가 커버를 «띠 없이 장면 위에 제목»(`coverStyle:"free"` · `coverScrim:0` —
    #    「커버 사진 흐리게 하지마」)으로 바꾸자 이 마스크가 **사진의 밝은 벽·창을 글자로
    #    읽어** bbox 가 y0~1919 로 나왔고, **그리드 안에 있는 제목을 밖이라고 반려했다**
    #    (실측: 실제 제목 잉크 y1285~1491). 위 docstring 이 예고한 그 병이 실제로 났다.
    # 👉 제목 색으로 찾는다 — 앞줄 금색 `--reel-ttl-lead` · 강조 코랄 `--accent`.
    #    허용 ±12 로 좁게 잡는다(±26 에서 살색·나무색이 걸렸다). 한 행에 30화소 이상
    #    모여야 «획»으로 세어 사진 잡음 한두 점을 버린다.
    #    색이 하나도 없는 제목(앞줄·강조 없는 흰 한 줄)만 옛 밝기 자로 되돌아간다 —
    #    그 경우는 배경이 불투명 네이비 띠라 밝기로도 안 헷갈린다.
    rgb = a[:, :, :3]

    def _near(c):
        return ((np.abs(rgb[:, :, 0] - c[0]) <= TTL_INK_TOL)
                & (np.abs(rgb[:, :, 1] - c[1]) <= TTL_INK_TOL)
                & (np.abs(rgb[:, :, 2] - c[2]) <= TTL_INK_TOL))

    ink = _near(TTL_LEAD_RGB) | _near(TTL_EM_RGB)
    if ink.sum() < TTL_INK_ROW:
        return rgb.max(axis=2) >= 200
    # 획 문턱 — 행·열 양쪽에 걸어야 가로 검사(COVER_EDGE)도 잡음에 안 흔들린다
    keep_r = ink.sum(axis=1) >= TTL_INK_ROW
    keep_c = ink.sum(axis=0) >= TTL_INK_ROW
    return ink & keep_r[:, None] & keep_c[None, :]


def cover_faults(a, name):
    """커버 한 장의 안전대 위반 목록. R11-8(카드)·R11-12(오버레이)가 **같이** 쓴다.

    한 함수인 이유: 둘 중 어느 쪽이 그리드에 나갈지는 게시 경로가 정한다
    (Buffer=첫 프레임 · 손으로 올리면 PNG). 규격이 갈리면 경로에 따라 결과가 달라진다.
    """
    ink = cover_ink(a)
    if not ink.any():
        return [f"커버에 밝은 글자가 없다: {name} — 제목이 안 그려졌다"]
    out = []
    rs = np.where(ink.any(1))[0]
    cs = np.where(ink.any(0))[0]
    ty0, ty1 = int(rs.min()), int(rs.max())
    tx0, tx1 = int(cs.min()), int(cs.max())
    if ty0 < COVER_SAFE_Y[0] or ty1 > COVER_SAFE_Y[1]:
        out.append(f"커버 제목이 그리드 밖: {name} 글자가 y{ty0}~{ty1} — 프로필 그리드는 "
                   f"위아래를 잘라 y{COVER_SAFE_Y[0]}~{COVER_SAFE_Y[1]} 만 남긴다. "
                   f"밖으로 나가면 그리드에서 잘리고, 그리드가 계정의 얼굴이다")
    if tx0 < COVER_EDGE or tx1 > REEL_W - 1 - COVER_EDGE:
        out.append(f"커버 제목이 가로로 넘쳤다: {name} 글자가 x{tx0}~{tx1} — 프레임 좌우 "
                   f"{COVER_EDGE}px 안쪽에 닿았다. `.frame{{overflow:hidden}}` 이라 넘친 "
                   f"글자는 **잘린 채로 구워진다**(`.frame.ov .t` 는 word-break:keep-all "
                   f"이라 긴 낱말이 줄바꿈 대신 옆으로 넘친다). 제목을 줄이거나 `//` 로 "
                   f"줄을 가르세요 — 이게 그리드 썸네일이라 깨지면 제일 크게 보인다")
    return out


def cover_lead_band(a):
    """커버에서 **금색 앞줄 첫 줄**의 (윗변, 아랫변). 못 찾으면 None.

    앞줄만 본다 — 뒷줄(흰색·코랄)까지 섞으면 앞줄 색을 바꾼 편에서 «첫 줄»이 뒷줄로
    잡혀 규칙이 엉뚱한 선을 잰다. 부르는 쪽이 «금색 앞줄이 있는 편»인지 먼저 가른다.
    """
    rgb = a[:, :, :3]
    ink = ((np.abs(rgb[:, :, 0].astype(int) - TTL_LEAD_RGB[0]) <= TTL_INK_TOL)
           & (np.abs(rgb[:, :, 1].astype(int) - TTL_LEAD_RGB[1]) <= TTL_INK_TOL)
           & (np.abs(rgb[:, :, 2].astype(int) - TTL_LEAD_RGB[2]) <= TTL_INK_TOL))
    rows = np.where(ink.sum(axis=1) >= TTL_INK_ROW)[0]
    if not len(rows):
        return None
    # 이어진 행 구간으로 자른다 — 사진 속 금빛(등·햇살) 한두 줄은 아래 높이 문턱이 버린다
    start = int(rows[0])
    for i in range(1, len(rows)):
        if rows[i] != rows[i - 1] + 1:
            if int(rows[i - 1]) - start + 1 >= COVER_TTL_LINE_MIN:
                return (start, int(rows[i - 1]))
            start = int(rows[i])
    if int(rows[-1]) - start + 1 >= COVER_TTL_LINE_MIN:
        return (start, int(rows[-1]))
    return None


def cover_title_anchor_faults(a, name, meta):
    """R11-16 — 커버 제목 **첫 줄 윗변**이 `coverTitleTop` 선에 앉았는가.

    규칙의 뜻 한 줄: **줄 수와 무관하게 제목 첫 줄은 같은 y 에서 시작한다.**
    근거·실측·허용 오차는 위 `COVER_TTL_INK_OFF` 문단에 있다 (ADR-0163).

    🔴 **적용 대상을 좁힌다.** 첫 줄을 픽셀에서 찾을 수 있는 커버만 본다:
      · `coverStyle` 이 free(기본)여야 한다 — band·center 는 다른 조판이다
      · 제목에 `//` 가 있어야 한다 — 앞줄이 곧 첫 줄이다
      · `coverLeadInk` 를 안 바꿨어야 한다 — 앞줄이 브랜드 금색이라야 색으로 찾는다
    나머지는 **건너뛰되 조용히 넘기지 않는다** — 부르는 쪽이 «미검사»로 세어 보고한다.
    (밝기로 첫 줄을 찾으려던 옛 수법은 사진의 밝은 벽을 글자로 읽었다 — `cover_ink` 주석.)
    """
    band = cover_lead_band(a)
    if band is None:
        return [f"커버 제목 앞줄을 못 찾았다: {name} — 금색(`--reel-ttl-lead`) 앞줄이 "
                f"{COVER_TTL_LINE_MIN}행 이상 이어진 자리가 없다. 제목이 안 그려졌거나 "
                f"앞줄 색이 규격 밖이다"]
    top_pct = meta.get("coverTitleTop")
    top_pct = COVER_TTL_TOP_DEFAULT if top_pct is None else float(top_pct)
    line = top_pct / 100.0 * REEL_H
    off = band[0] - line
    lo, hi = COVER_TTL_INK_OFF
    if lo <= off <= hi:
        return []
    return [f"커버 제목 첫 줄이 앵커에서 벗어났다: {name} 첫 줄 윗변 y{band[0]} — "
            f"`coverTitleTop:{top_pct}%` 는 y{line:.0f} 선이고 잉크는 그 아래 "
            f"{lo}~{hi}px 안에서 시작해야 한다(실측 {off:+.0f}px). "
            f"음수면 제목 블록이 **세로 중앙 정렬**로 되돌아간 것이다 — 그러면 줄 수가 "
            f"달라질 때마다 첫 줄이 움직인다(2줄 −135 · 3줄 −186px). "
            f"`brand/reel-frame.css .frame.covfree .ttl` 에서 transform 을 확인하세요 "
            f"(ADR-0163)"]


def cover_title_anchor_applies(meta):
    """R11-16 을 이 편에 걸 수 있나 — 위 docstring 의 세 조건."""
    if not meta:
        return False
    if meta.get("coverStyle") not in (None, "free"):
        return False
    if meta.get("coverLeadInk") is not None:
        return False
    return "//" in str(meta.get("coverTitle") or meta.get("title") or "")


# ── R11-21. 커버 인용 제목은 두 줄이다 ── (2026-09-11 · ADR-0362)
# ══ `meta.coverQuote` — 예약 refs/rule-claims/R11/0021 ════════════════════════
# 사용자 확정 셋을 기계로 옮긴 것이다:
#   ⓐ 「썸네일 제목은 quote 처음 말하는 걸로」  ⓑ 「무조건 2줄」  ⓒ 「길이는 그대로」
# 🔴 **재는 자가 다르다.** 옛 커버는 «금색 앞줄»이 첫 줄이라 `cover_ink` 가 색으로 찾았다.
#    인용 커버는 금색이 **따옴표 두 점과 간판 레일**뿐이라, 그 자를 그대로 쓰면 bbox 가
#    간판(y280)부터 잡혀 **제목이 아니라 간판을 재게 된다.** 그래서 여기서는 «화면 아래
#    절반의 **흰** 획»만 본다 — 커버에는 자막이 없으므로 거기 흰 글자는 인용뿐이다.
# 🔴 안전대는 **원장의 실측값**을 쓴다: 프로필 그리드 = 위아래 각 240px(12.5%)
#    (`docs/EXTERNAL-FACTS.md` 2026-08-25 실측이 옛 «20%» 를 갈음했다). `COVER_SAFE_Y`
#    (420~1500)는 그 갈음 **전**의 20% 에 여유를 더한 값이라 인용 자리를 못 담는다 —
#    두 값이 갈린 채로 두지 않고, 여기서는 실측 크롭에 60px 여유를 얹어 쓴다.
COVER_Q_SAFE_Y = (280, 1650)   # 실측 크롭 240~1680 안쪽 30~40px
#    🔴 처음 (300, 1620) 로 잡았다가 **재고 첫 편에서 여유가 3px** 이었다
#    (그말이안나와 실측 인용 y1239~1617). 손글씨는 편마다 받침·물음표로 아랫변이
#    수십 px 움직이므로 3px 은 «통과»가 아니라 «아직 안 걸린 것»이다.
COVER_Q_MIN_ROW = 24           # 한 행에 이만큼 모여야 «획»이다 (흰 글자는 획이 굵다)
COVER_Q_LINE_MIN = 30          # 이만큼 이어져야 «한 줄»이다 (17.6cqw ≈ 190px 글자)
COVER_Q_GAP = 12               # 행 사이가 이보다 벌어지면 다른 줄이다


def cover_quote_bands(a):
    """커버 아래 절반에서 **흰 획**의 줄 구간 목록 [(윗변, 아랫변), …]."""
    # 🔴 **투명 오버레이(`f-covov`)와 불투명 커버(`f-cover`)는 잉크를 다르게 찾는다** —
    #    `cover_ink` 가 이미 배운 것이다. 처음에 «밝기»만 쓰자 오버레이에서 투명 화소의
    #    RGB 가 흰색으로 읽혀 **줄이 1개**로 나왔다(실측 잰 자리 [(960,1038)] — 창 윗변
    #    그 자체다). 오버레이는 알파가 유일하게 옳은 자다.
    half = REEL_H // 2
    if a.shape[2] == 4 and int(a[:, :, 3].min()) < 250:
        white = a[:, :, 3] >= ALPHA_ON            # 그림자(α≤140)는 저절로 빠진다
    else:
        rgb = a[:, :, :3].astype(int)
        lo, hi = rgb.min(axis=2), rgb.max(axis=2)
        # 🔴 **«색이 없는 것»만 세면 금색 줄을 통째로 놓친다** (2026-09-23 · 피어 세션 실측).
        #    커버 뒷줄(「~가 아니에요」)은 크림·금색이라 `hi-lo` 가 26 을 넘는다 — 실물은 두 줄인데
        #    「인용 줄이 1개다」로 반려했다. 같은 날 나도 루미넌스로 재서 같은 줄을 놓쳤다
        #    (자가 두 군데서 같은 실수를 하고 있었다). 밝은 획이면 글자다.
        white = (hi >= 205)
    white = white.copy()
    white[:half] = False                          # 위 절반(간판·얼굴)은 안 본다
    rows = np.where(white.sum(axis=1) >= COVER_Q_MIN_ROW)[0]
    bands, start, prev = [], None, None
    for r in rows:
        r = int(r)
        if start is None:
            start = prev = r
            continue
        if r - prev > COVER_Q_GAP:
            if prev - start + 1 >= COVER_Q_LINE_MIN:
                bands.append((start, prev))
            start = r
        prev = r
    if start is not None and prev - start + 1 >= COVER_Q_LINE_MIN:
        bands.append((start, prev))
    # 🔴 **흰 획이 인용뿐이라는 전제는 그림이 깨뜨린다** (2026-09-17 · 안아파 편 실측).
    #    위 주석은 「커버에 자막이 없으므로 아래 절반의 흰 글자는 인용뿐」이라고 적어
    #    뒀는데, **사진 자체가 흰 것을 들고 있으면** 그게 아니다 — 병원 채혈실 커버의
    #    스테인리스 트레이 위 **흰 솜뭉치·접은 거즈**가 46행짜리 띠로 잡혀 「인용이
    #    세 줄」로 반려됐다. 커버는 눈으로 보면 멀쩡한 두 줄이었다.
    #    🔴 자는 «높이»다 — 이 크기의 손글씨 한 줄은 120행이 넘는다(실측 127·135).
    #    소품 띠는 그 절반도 안 된다. 제일 높은 띠의 60% 에 못 미치면 글자가 아니다.
    #    진짜 사고(인용이 세 줄로 꺾임)는 세 띠의 높이가 서로 비슷하므로 그대로 걸린다.
    if len(bands) > 1:
        _tall = max(b - a + 1 for a, b in bands)
        bands = [(a, b) for a, b in bands if (b - a + 1) >= _tall * 0.60]
    return bands, white


def cover_quote_faults(a, name, meta):
    """R11-21 — 인용 제목이 **두 줄**이고 그리드 안에 앉았는가."""
    q = str((meta or {}).get("coverQuote") or "")
    want = len([x for x in q.split("//") if x.strip()])
    bands, white = cover_quote_bands(a)
    out = []
    if want != 2:
        out.append(f"인용이 두 줄이 아니다: 대본 `meta.coverQuote` 가 «{q}» — `//` 로 "
                   f"정확히 두 줄로 가르세요. 자동 줄바꿈에 맡기면 폭에 따라 "
                   f"「늦는 건/가?」처럼 **말이 끊긴다** (사용자 확정 2026-09-11)")
    if len(bands) != 2:
        out.append(f"커버 인용 줄이 {len(bands)}개다: {name} — 두 줄이어야 한다"
                   + (f" (잰 자리 {bands})" if bands else
                      " (아래 절반에 흰 획이 없다 — 제목이 안 그려졌나)"))
        return out
    y0, y1 = bands[0][0], bands[-1][1]
    if y0 < COVER_Q_SAFE_Y[0] or y1 > COVER_Q_SAFE_Y[1]:
        out.append(f"커버 인용이 그리드 밖: {name} 글자가 y{y0}~{y1} — 프로필 그리드는 "
                   f"위아래 240px 를 잘라내므로 y{COVER_Q_SAFE_Y[0]}~{COVER_Q_SAFE_Y[1]} "
                   f"안에 있어야 한다 (`.frame.covfree.covq .ttl{{bottom}}`)")
    # 🔴 **따옴표가 남의 줄을 덮지 않는가** (2026-09-12 · ADR-0362 · 사용자 실물 지적).
    #    닫는 따옴표가 `line-height:0` 이라 줄상자에 높이를 안 보태고, 줄 간격이 좁으면
    #    1.34em 글리프가 **윗줄 글자 위로 올라앉는다.** 렌더는 성공하고 게이트도 통과했다 —
    #    사용자가 완성본을 보고서야 잡혔다. 이제 기계가 본다.
    #    자: 따옴표는 금색이다. 금색 덩어리 하나가 **흰 줄 두 개에 걸치면** 겹친 것이다
    #    (제 줄 안에 있으면 한 줄에만 걸린다). 간판도 금색이라 아래 절반만 본다.
    rgbq = a[:, :, :3].astype(int)
    gold = ((np.abs(rgbq[:, :, 0] - TTL_LEAD_RGB[0]) <= 18)
            & (np.abs(rgbq[:, :, 1] - TTL_LEAD_RGB[1]) <= 18)
            & (np.abs(rgbq[:, :, 2] - TTL_LEAD_RGB[2]) <= 18))
    gold[:REEL_H // 2] = False
    grows = np.where(gold.sum(axis=1) >= 6)[0]
    gb, gs, gp = [], None, None
    for r in grows:
        r = int(r)
        if gs is None:
            gs = gp = r; continue
        if r - gp > COVER_Q_GAP:
            gb.append((gs, gp)); gs = r
        gp = r
    if gs is not None:
        gb.append((gs, gp))
    for q0, q1 in gb:
        hit = [i for i, (b0, b1) in enumerate(bands) if not (q1 < b0 or q0 > b1)]
        if len(hit) > 1:
            out.append(f"따옴표가 두 줄에 걸쳤다: {name} 금색 잉크 y{q0}~{q1} 가 "
                       f"{len(hit)}개 줄({', '.join(str(h + 1) for h in hit)})을 덮는다 — "
                       f"닫는 따옴표가 윗줄 글자 위에 올라앉은 것이다. "
                       f"`.frame.covfree.covq .ttl .ql` 의 `line-height` 를 넓혀라 "
                       f"(따옴표는 1.34em 인데 줄상자에 높이를 안 보탠다)")
    cols = np.where(white[y0:y1 + 1].sum(axis=0) >= 1)[0]
    if len(cols):
        x0, x1 = int(cols.min()), int(cols.max())
        if x0 < COVER_EDGE or x1 > REEL_W - 1 - COVER_EDGE:
            out.append(f"커버 인용이 가로로 넘쳤다: {name} 글자가 x{x0}~{x1} — "
                       f"`fitTitle` 이 줄였는데도 안 들어갔다면 인용이 너무 길다")
    return out


# ── R8. 브리프 지면의 부차 정보는 30px 아래로 안 내려간다 ── (2026-09-05 · ADR-0298)
# 🔴 `docs/BRIEF.md` §9-2 가 「부차 정보 **30px 하한** — 폰에서 12px. 그 아래는 여백이
#    아니라 노이즈다」를 규격으로 적어 뒀는데 **재는 기계가 한 줄도 없었다.** 실측
#    2026-09-05: 브리프 셀렉터 열아홉 자리가 하한 아래였고, 그중 표지 byline(`.pfoot`
#    25px = 폰에서 10px)은 **열흘 넘게 나간 편에 그대로 실려 있었다.**
# 🔴 사람이 눈으로 못 잡는 종류다 — 지면 심판도 «글자 폭 비율»로 겨우 냄새를 맡았고,
#    그걸 고치러 간 사람(나)은 **이름이 비슷한 안 쓰이는 셀렉터**(`.byline`)를 고쳤다.
#    렌더되는 건 `.brief-cover.photo .pfoot` 였다. 규격은 «재는 자»가 있어야 지켜진다.
# 🔴 면제는 인라인 주석 `R8-면제: <이유>` 로만 준다 — 번호 원판·워드마크처럼 «읽는 글»이
#    아닌 표식이 그것이다. 이유를 안 적으면 다음 사람이 왜 빠졌는지 못 찾는다.
BRIEF_SEL = re.compile(r"\.slide\.(brief-cover|brief-cta|paper|alarm|bridge|today|tool|beats|editor)\b")
FONT_PX = re.compile(r"font-size:\s*(\d+(?:\.\d+)?)px")
CSS_RULE = re.compile(r"([^{}]*)\{([^{}]*)\}")
BRIEF_FLOOR_PX = 30


def brief_font_floor(root):
    """R8 — 템플릿의 브리프 셀렉터에서 하한 미만 `font-size` 를 찾는다.

    반환: [(줄번호, px, 선택자), …]. 템플릿이 없으면 빈 목록(다른 게이트가 잡는다).
    """
    path = os.path.join(root, "brand/templates/cardnews.html")
    if not os.path.exists(path):
        return []
    src = open(path, encoding="utf-8").read()
    a, b = src.find("<style>"), src.find("</style>")
    if a < 0 or b < 0:
        return []
    css, base = src[a:b], src.count("\n", 0, a) + 1
    hits = []
    for m in CSS_RULE.finditer(css):
        sel, body = m.group(1), m.group(2)
        if not BRIEF_SEL.search(sel) or "R8-면제" in sel:
            continue
        for f in FONT_PX.finditer(body):
            px = float(f.group(1))
            if px < BRIEF_FLOOR_PX:
                hits.append((base + css.count("\n", 0, m.start()),
                             px, " ".join(sel.split())[-70:]))
    return hits


def check(folder):
    fails, warns = [], []
    sj = os.path.join(folder, "slides.json")
    if not os.path.exists(sj):
        sys.exit(f"❌ slides.json 이 없습니다: {sj}")
    slides = json.load(open(sj, encoding="utf-8"))

    # R4. slides.json이 가리키는 이미지가 실제로 있는가 (렌더 시 404 → 빈 자리)
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    for i, s in enumerate(slides):
        for key in ("img", "art"):
            ref = s.get(key)
            if not ref:
                continue
            local = os.path.join(root, "brand", ref.lstrip("/"))
            if not os.path.exists(local):
                fails.append(f"R4 이미지 없음: {i+1}장 {key} — {ref} (→ {local})")

    # R8. 브리프 활자 하한 — 편이 아니라 **템플릿**을 본다. 그래서 어느 편을 굽든 걸린다.
    #   🔴 «이 편이 브리프인가»로 가르지 않는다. 조건을 편 데이터에 걸면 빠뜨린 편에서
    #      조용히 안 돈다 — 규격을 깬 건 템플릿이고, 템플릿은 굽는 모두가 공유한다.
    for line, px, sel in brief_font_floor(root):
        fails.append(
            f"R8 활자 하한: cardnews.html:{line} `{sel}` 가 {px:g}px "
            f"— 브리프 부차 정보는 {BRIEF_FLOOR_PX}px 이 하한이다(BRIEF §9-2, 폰에서 12px). "
            f"읽는 글이 아니라 표식이면 바로 위에 `R8-면제: <이유>` 주석을 단다")

    # R3. 장수 일치
    pngs = sorted(
        (p for p in os.listdir(folder) if p.startswith("slide-") and p.endswith(".png")),
        key=lambda x: int(x[6:-4]),
    )
    if len(pngs) != len(slides):
        fails.append(f"R3 장수: PNG {len(pngs)}장 ≠ slides.json {len(slides)}장")

    bgs = []
    for p in pngs:
        n = int(p[6:-4]) + 1
        bg, share, shape = bg_of(os.path.join(folder, p))
        bgs.append((n, bg, share))

        # R1. 치수
        if shape[1] != CANVAS_W or shape[0] != CANVAS_H:
            fails.append(f"R1 치수: {n}장 {shape[1]}x{shape[0]} (규격 {CANVAS_W}x{CANVAS_H})")

        # R1-2. 위 흰 띠 (2026-08-25 실측): 본문 삽화용 `.scene` 클래스와 슬라이드 타입
        #   클래스가 겹쳐 margin 이 새자, 슬라이드가 14px 내려앉아 캔버스 위에 «순백» 띠가
        #   생겼는데 어떤 게이트도 못 잡았다. 크림(≈248)과 순백(≥253)은 다르다 — 전면 장
        #   맨 윗줄이 거의 다 순백이면 그 병이다. 순백 배경을 일부러 쓰는 편이 나오면
        #   경고로 낮춘다 (지금 배경 팔레트에 순백은 없다).
        try:
            _top = np.array(Image.open(os.path.join(folder, p)).convert("RGB"), dtype=np.uint8)[1, :, :]
            if (_top.min(axis=1) >= 253).mean() > 0.97:
                fails.append(f"R1-2 위 흰 띠: {n}장 맨 윗줄이 순백 — 슬라이드가 내려앉았다(.scene margin 충돌 계열)")
        except Exception:
            pass

        # R6 — 프로필 그리드(3:4) 크롭 밖으로 잉크가 나가면 잘린다.
        #      기준색을 캔버스 전체 최빈색으로 잡으면 풀블리드에서 뒤집힌다(2026-08-07 실측:
        #      일러스트 평면색이 20%를 넘는 순간 크림 테두리 전체가 잉크로 잡혀 정상 편이 fail-closed).
        #      띠 자체의 최빈색을 기준으로 쓰면 타입을 몰라도 된다 — 띠가 균일하면 그게 여백이고,
        #      균일하지 않으면 애초에 판정할 배경이 없다는 뜻이라 경고로 낮춘다.
        if shape[1] == CANVAS_W:
            a = np.array(Image.open(os.path.join(folder, p)).convert("RGB"), dtype=np.int16)
            edges = np.concatenate([a[:, :SAFE_X], a[:, -SAFE_X:]], axis=1)
            flat = edges.reshape(-1, 3)
            cols, cnt = np.unique(flat, axis=0, return_counts=True)
            i = cnt.argmax()
            edge_bg, edge_share = cols[i], cnt[i] / len(flat)
            dist = np.abs(edges - edge_bg.astype(np.int16)).sum(axis=2)
            # dist 는 RGB 3채널 절대차의 합(0~765). 90이면 채널당 평균 30 — 안티에일리어싱·
            # 종이 질감은 넘기고 글자·테두리는 잡는 선 (2026-08-07 실측으로 정함).
            ink = int((dist > 90).sum())
            if ink > 400:                      # 안티에일리어싱 여유 400px
                msg = f"{n}장 좌우 {SAFE_X}px 안에 잉크 {ink}px — 프로필 그리드에서 잘린다"
                if edge_share < 0.60:
                    warns.append(f"R6 안전영역(경고): {msg}. 가장자리 균일도 {edge_share:.1%}로 낮아 "
                                 f"판정을 믿을 수 없다 — 풀블리드 장이면 정상이다. "
                                 f"글자·얼굴이 안전영역 밖인지 사람이 확인할 것")
                else:
                    fails.append(f"R6 안전영역: {msg}")

        # R2. 렌더 실패 — 순백이 지배적이면 Chrome 에러 페이지이거나 빈 화면이다
        if all(c >= WHITE_MIN for c in bg) and share > 0.35:
            fails.append(
                f"R2 렌더 실패 의심: {n}장 배경이 순백 {bg} {share:.0%} "
                f"— 브랜드 팔레트엔 순백이 없다(서버 죽음/로드 실패 확인)")

        # R2-2 — 렌더가 통째로 비었는데 배경이 순백이 아니면 위 R2가 못 잡는다.
        #        2026-08-07 실측: 재렌더 중 로컬 서버 요청이 씹혀 body 배경(#d9d5cf, 크래프트
        #        회색)만 찍힌 PNG 5장이 나왔다 — 순백이 아니라서 R2를 그냥 통과했다. 우연히
        #        R5(인접 배경 중복)에 걸려서 드러났을 뿐, R5가 없었으면 빈 슬라이드가 게이트를
        #        통과했다. 정상 슬라이드는 고유색이 최소 수만(실측 42,133/88,804/145,377),
        #        빈 화면은 1이다 — 색 값이 아니라 다양성으로 판정하면 팔레트가 바뀌어도 안전하다.
        uniq = len(np.unique(
            np.array(Image.open(os.path.join(folder, p)).convert("RGB")).reshape(-1, 3), axis=0))
        if uniq < 5:
            fails.append(f"R2 빈 렌더: {n}장 고유색 {uniq}개 — 슬라이드가 안 그려졌다 "
                         f"(로컬 서버·템플릿 오류 의심)")

    # R5. 인접 두 장의 배경색이 같으면 안 된다 (DESIGN-STANDARD §1-2).
    #     체크리스트엔 있었지만 아무도 기계로 재지 않았다.
    #     사진형(hook)은 최빈색이 배경이 아니므로(점유율 5% 미만) 비교에서 뺀다.
    solid = [(n, bg) for n, bg, share in bgs if share >= 0.20]
    for (n1, b1), (n2, b2) in zip(solid, solid[1:]):
        if n2 == n1 + 1 and b1 == b2:
            # 🔴 자산(문서)은 제외한다 (2026-08-24 · ADR-0058). R5 는 «스와이프로 장이 갈리는가»를
            #   보는 규칙인데, DM·인쇄로 나가는 한 편짜리 문서는 배경이 이어지는 게 정상이다.
            if not _is_asset(folder) and not _is_brief(folder):
                fails.append(f"R5 배경 중복: {n1}장과 {n2}장이 같은 배경색 {b1}")

    # 🔴 규칙 R7(훅 레이아웃 일치)은 2026-08-19 삭제됐다 — ADR-0038.
    #   하루도 못 갔다. mtime 휴리스틱이라 «내용이 바뀌었나»가 아니라 «파일이 새로운가»만 본다.
    #   그래서 7장 문구만 고쳐도 «1장을 재렌더 안 했다»고 잡았다 — 그날 4번 넘게 떴고
    #   **전부 거짓 양성**이었다. 지우려고 1장 11개를 쓸데없이 다시 구웠다(6분).
    #   정작 잡으라던 것(안 바꾸고 재렌더 안 함)은 한 번도 안 잡았다.
    #   🔴 다시 심으려거든 «파일 시각»이 아니라 «내용»을 보는 방법부터 찾아라.

    return fails, warns, bgs


def check_scene_layout(folder, band_only=False):
    """R11-9(F3 판) · R11-13(제목 띠) — `scenes/cut*.png` 를 본다.

    프레임(오버레이)이 아니라 **장면 그림**을 본다 — 여기서 잡으면 클립을 태우기 전에
    멈춘다. 클립은 컷당 7.5크레딧이고 그림은 $X 이다.

    🔴 **`band_only` 는 «F3 가 아닌 편»이 부르는 문이다** (2026-09-05 · ADR-0305).
       R11-13 은 자기 주석에도, ADR-0153 에도 「판(R11-9)과 **별개 축**이다 — 판 없는
       편에도 띠는 있다」고 적혀 있었다. 그런데 **호출부가 `if fmt == "F3"` 이었다.**
       그래서 F1·F2 편에서는 규칙이 실패한 게 아니라 **아예 안 돌았다** — 실측 재고
       15편 중 11편 위반, 그중 F1·F2 8편은 수용 파일이 0개였다(본 적이 없으니 당연하다).
       사용자가 「얼굴이 잘리는 경우가 많아」로 잡을 때까지 게이트는 내내 초록이었다.
       🔴 이 함수 **안쪽**에서 2026-08-27 에 똑같은 병을 한 번 고쳤다(이른 `return` 이
       R11-13 을 같이 죽였다). 같은 병이 한 칸 바깥에 하나 더 있었던 것이다 —
       고칠 때 **부른 자리까지** 따라가지 않으면 반쪽이 남는다.
    """
    fails = []
    # 🔴 판을 안 그리는 편(`meta.listPanel: "off"`)은 이 검사 자체가 성립하지 않는다 —
    #    얼굴이 «판 위»여야 한다는 요구인데 판이 없다 (2026-08-25 사용자 확정 「판 빼고」).
    # 🔴 **2026-08-27 정정 — 통째로 반환하면 R11-13 이 조용히 안 돈다.**
    #    위 문단은 맞다: 판이 없으면 «얼굴이 판 위여야 한다»(R11-9)가 성립하지 않는다.
    #    그런데 여기서 `return` 하면 **띠 검사(R11-13)까지 같이 죽는다** — R11-13 은 자기
    #    주석에 「판(R11-9)과 **별개 축**이다 — 판 없는 편·onCall 밖 컷에도 띠는 있다」고
    #    적혀 있다. 규칙의 말과 코드가 갈려 있었던 것이다(CLAUDE.md §9 — 실패가 아니라 헛돌기).
    #    🔴 실측으로 잡혔다: `2026-08-26-위험한물건`(listPanel off · 띠를 481px 로 키운 편)에서
    #    엄마 머리 1,838픽셀이 y381 로 띠 아랫변 위에 있는데 검사가 **통과**라고 했다.
    #    띠를 키우는 편이 생기면서 위험이 커진 자리라 더 위험하다.
    #    → 반환하지 않고 **판 검사만** 끈다. 빈 집합이면 `_n9 in set()` 이 항상 False 라
    #      `_check_panel` 이 꺼지고, `_check_milli` 로 도는 R11-9(배우)·R11-13(띠)은 산다.
    _panel_off = False
    _sj = os.path.join(folder, "storyboard.json")
    if os.path.exists(_sj):
        try:
            if str(((json.load(open(_sj, encoding="utf-8")).get("meta") or {})
                    .get("listPanel") or "")) == "off":
                _panel_off = True
        except (OSError, ValueError):
            pass
    sdir = os.path.join(folder, "scenes")
    if not os.path.isdir(sdir):
        return fails
    # 🔴 **대본이 실제로 쓰는 그림만 본다** (2026-08-24). 폴더를 훑으면 옛 번호의 고아
    #    파일까지 판정한다 — 거짓말 편의 `cut8.png` 가 그랬다. 컷을 다시 매기고 남은
    #    파일이었는데 게이트가 «판이 얼굴을 덮는다»로 하드 실패를 냈고, 정작 cut8 이
    #    쓰는 그림(`cut6.png`)은 멀쩡했다. 안 나가는 그림 때문에 편이 막힌 것이다.
    #    🔴 연구 컷의 그림도 뺀다 — 그 컷은 리스트 판을 안 그리므로 «판이 얼굴을 덮나»가
    #    성립하지 않는다 (ADR-0043 §2).
    _used = set()
    try:
        _d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
        _used = {c["img"] for c in (_d.get("cuts") or [])
                 if c.get("img") and not is_rc_cut(c)}
    except (OSError, ValueError, KeyError):
        pass          # 대본을 못 읽으면 옛 동작(폴더 전수)으로 떨어진다
    # 🔴 onCall(판을 호명 컷에만) 편은 «판이 얼굴을 덮나»도 그 컷들에서만 성립한다
    #    (2026-08-25 · 울컥하는순간 실측: 판이 안 뜨는 컷 5장이 이 검사로 반려됐다).
    #    밀리 머리(주황) 검사는 별개 축(고정 캐스팅)이라 판과 무관하게 보되,
    #    **대본이 그 컷에 밀리를 부를 때만** 본다 — 아빠 단독 클로즈업(울컥 cut13)처럼
    #    밀리가 «설계상 없는» 장면을 «배우가 바뀌었다»로 오진하지 않는다.
    _panel_cuts9, _milli_cuts9, _insert_cuts9 = None, set(), set()
    _d9 = {}          # 🔴 try 안에서만 두면 로드 실패 시 아래 R11-13 이 NameError 로 죽는다
    try:
        _d9 = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
        for _c in _d9.get("cuts") or []:
            if is_rc_cut(_c):
                continue
            _txt = str(_c.get("scene", "")) + json.dumps(_c.get("face") or {}, ensure_ascii=False)
            if "밀리" in _txt:
                _milli_cuts9.add(int(_c["n"]))
            # 🔴 `shot: "insert"` 는 **머리가 없는 컷**이다 (ADR-0080 — 인서트에는 머리
            #    크기 규칙도 FACE_LOCK 도 안 건다). 그런데 R11-9·R11-13 은 «머리색»을
            #    픽셀로 찾는데, 밀리 머리(주황)와 **마룻바닥·황마 러그·책 표지·살색**이
            #    같은 대역이다. 2026-08-27 실측: 인서트 넷이 전부 「띠가 머리를 깎는다」로
            #    반려됐고 그 픽셀 평균색이 (205,140,85) — 러그와 마루였다. 머리가 아니라
            #    바닥을 보고 머리라 한 것이다. 있지도 않은 머리를 지키느라 멀쩡한 컷을
            #    막으면, 다음 사람은 이 규칙 전체를 안 믿게 된다.
            if str(_c.get("shot") or "") == "insert":
                _insert_cuts9.add(int(_c["n"]))
        # 🔴 `meta.hookPanel: false` 면 rank 없는 컷(훅·약속)에는 판이 **안 그려진다**
        #    (2026-08-27 · 템플릿 `_rankless` 와 같은 산식이어야 한다 — 갈리면 게이트가
        #    «판이 얼굴을 덮는다»를 판 없는 컷에서 보고한다).
        _hook_panel9 = (_d9.get("meta") or {}).get("hookPanel") is not False
        if str((_d9.get("meta") or {}).get("listPanel") or "") == "onCall":
            _panel_cuts9, _sr9 = set(), set()
            for _c in _d9.get("cuts") or []:
                if is_rc_cut(_c):
                    continue
                _r = _c.get("rank")
                if not _r:
                    if _hook_panel9:
                        _panel_cuts9.add(int(_c["n"]))
                elif _r not in _sr9:
                    _sr9.add(_r); _panel_cuts9.add(int(_c["n"]))
        elif not _hook_panel9:
            # 판을 늘 그리는 편이라도 훅만 뺀 경우 — 훅을 검사에서 제외한다
            _panel_cuts9 = {int(_c["n"]) for _c in (_d9.get("cuts") or [])
                            if not is_rc_cut(_c) and _c.get("rank")}
    except (OSError, ValueError, KeyError):
        _panel_cuts9, _milli_cuts9, _insert_cuts9 = None, set(), set()
    if _panel_off or band_only:
        # 🔴 빈 집합이면 `_n9 in set()` 이 늘 False 라 **판 검사만** 꺼지고 띠(R11-13)는
        #    산다 — 2026-08-27 의 그 구조를 그대로 쓴다(`band_only` 도 같은 문이다).
        _panel_cuts9 = set()
    for name in sorted(os.listdir(sdir)):
        if not (name.startswith("cut") and name.endswith(".png")) or "-a." in name:
            continue
        if _used and name not in _used:
            continue
        try:
            _n9 = int(name[3:name.index(".")])
        except ValueError:
            _n9 = None
        # 머리를 보는 두 규칙(R11-9 판 · R11-13 띠)은 인서트 컷에 안 건다 — 위 주석 참조
        if _n9 is not None and _n9 in _insert_cuts9:
            continue
        _check_panel = _panel_cuts9 is None or (_n9 is not None and _n9 in _panel_cuts9)
        _check_milli = not _milli_cuts9 or (_n9 is not None and _n9 in _milli_cuts9)
        if not _check_panel and not _check_milli:
            continue
        a = np.array(Image.open(os.path.join(sdir, name)).convert("RGB")
                     .resize((REEL_W, REEL_H))).astype(int)
        r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
        hair = (r > HAIR_R) & (g > HAIR_G[0]) & (g < HAIR_G[1]) & (b < HAIR_B)
        rows = np.where(hair.any(1))[0]
        if not len(rows):
            # 🔴 **어두운 장면에서 머리가 안 잡힌다** (2026-08-18 실측: 밤 복도 컷3).
            # 색은 그대로 주황인데 밝기가 내려가 `r > 200` 을 못 넘는다. 「배우가 바뀌었다」는
            # 오진이었다. 그래서 못 찾으면 **밝기를 정규화해서 한 번 더** 본다 —
            # 색 판정은 그대로 두고(느슨하게 풀면 나무·피부까지 걸린다) 노출만 올린다.
            mx = max(1, int(a.max()))
            if mx < 250:
                n = np.clip(a * (255.0 / mx), 0, 255).astype(int)
                nr, ng, nb = n[:, :, 0], n[:, :, 1], n[:, :, 2]
                hair = (nr > HAIR_R) & (ng > HAIR_G[0]) & (ng < HAIR_G[1]) & (nb < HAIR_B)
                rows = np.where(hair.any(1))[0]
        if not len(rows):
            # 🔴 `band_only` 에서는 이 가지를 안 탄다 (2026-09-05 · ADR-0305). 이건
            #    **R11-9(고정 캐스팅)** 이지 띠 규칙이 아니다 — 띠만 보러 들어온 F1·F2
            #    편에 「배우가 바뀌었는지 확인하라」를 새로 켜면, 이번 결정이 안 시킨
            #    반려가 재고 전체에 쏟아진다(그리고 그건 다른 축의 결정이다).
            if _check_milli and not band_only:
                # 🔴 **이 가지에도 수용 파일을 연다** (2026-09-02). 형제 둘(아래 R11-13·R11-9
                #    겹침)은 `scenes/cutN.r11-*.accept` 를 읽는데 여기만 없었다 — 그런데
                #    메시지가 「배우가 바뀌었는지 **확인하라**」로 사람에게 판정을 넘긴다.
                #    판정을 시키면서 답을 적을 자리를 안 주면, 남는 길은 «멀쩡한 그림을
                #    다시 굽는 것»뿐이다(그림 $X · 오탐일수록 더 태운다).
                #    실측 계기: 어둡게 그레이드된 컷의 주황 화소가 통과 컷과 0.8% 차이인데도
                #    좁은 문턱에서만 떨어졌다(2026-09-02-말안듣는3가지이유 컷4 —
                #    통과 컷 24,136 vs 이 컷 23,953).
                #    🔴 오프 스위치가 아니다 — 빈 파일은 무효고, 수용은 매번 소리 내어 알린다
                #    (형제 가지와 같은 철학).
                _accm = os.path.join(sdir, name.replace(".png", ".r11-9.accept"))
                try:
                    _accm_why = open(_accm, encoding="utf-8").read().strip()
                except OSError:
                    _accm_why = ""
                if len(_accm_why) >= 10:
                    print(f"   🔺 R11-9 {name}: 밀리 머리(주황)를 못 찾았지만 **수용 파일**이 "
                          f"있다 — {_accm_why[:80]}")
                else:
                    fails.append(f"R11-9 {name}: 밀리 머리(주황)를 못 찾았다 — 배우가 바뀌었는지 확인하라 "
                                 f"(고정 캐스팅 ADR-0007). 시트와 나란히 보고(cast-check.png) 같은 "
                                 f"배우임을 확인했다면 scenes/{name.replace('.png', '.r11-9.accept')} "
                                 f"에 근거를 적어라")
            continue
        # 맨 위 덩어리 = 머리. 빨간 장화도 같은 색 범위라 **덩어리로 갈라야** 한다.
        end = int(rows[0])
        for i in range(1, len(rows)):
            if rows[i] - rows[i - 1] > HAIR_GAP:
                break
            end = int(rows[i])
        # 🔴 R11-13 — 정수리가 **제목 띠 밑**인가 (2026-08-25 사용자 「띠가 내려온 만큼
        #    얼굴이 잘릴 수 있으니 밑으로 내리자」). 띠는 모든 컷에 얹히는 불투명 판이라
        #    (y0~TTL_BAND_BOTTOM), 정수리가 그 위면 머리가 띠에 깎여 나간다.
        #    판(R11-9)과 별개 축이다 — 판 없는 편·onCall 밖 컷에도 띠는 있다.
        #    수용 파일: scenes/cutN.r11-13.accept (R11-9 와 같은 철학 — 빈 파일 무효).
        _top = int(rows[0])
        # 🔴 편이 `meta.ttlBand` 로 띠를 키웠으면 아랫변도 같이 내려간다 (2026-08-27)
        _meta13 = (_d9 or {}).get("meta") or {}
        _band = ttl_band_bottom(_meta13)
        # 🔴 **코너 버그 편은 «선»이 아니라 «사각형»으로 잰다** (2026-09-11 · ADR-0362).
        #    이 규칙은 **폭 전체를 덮는 불투명 띠**를 전제하고 쓰였다 — 「정수리가 띠
        #    아랫변 위면 머리가 깎인다」. 표지는 띠가 아니라 **좌상단 사각형**이라
        #    (x59~618 · y280~460) 화면 오른쪽에 선 머리는 아랫변 위에 있어도 **한 픽셀도
        #    안 깎인다.** 2026-09-08 에 이미 한 번 데었다(K96 — 멀쩡한 컷을 반려했고,
        #    같은 오측정을 `band-shift` 는 «경고»가 아니라 **실행**으로 받아 화면을 205px
        #    내렸다). 그때는 `band-shift` 만 고쳤고 **여기는 안 고쳤다.**
        #    🔴 간판을 커버 크기로 통일하면서 아랫변이 y320 → y468 로 내려가자 그 빚이
        #    바로 왔다: 그말이안나와 컷1·컷7 이 반려됐는데, 여덟 컷을 전부 클립 위에
        #    합성해 보니 **간판이 어느 머리도 안 건드린다**(대조 시트 실측).
        #    👉 판정을 사각형 겹침으로 바꾼다. 띠 갈래는 옛 «선» 그대로다.
        if has_bug(_meta13):
            _hit = int(hair[:BUG_BOTTOM, BUG_LEFT:BUG_RIGHT].sum())
            if _hit >= BUG_HIT_MIN:
                _acc13 = os.path.join(sdir, name.replace(".png", ".r11-13.accept"))
                try:
                    _acc13_why = open(_acc13, encoding="utf-8").read().strip()
                except OSError:
                    _acc13_why = ""
                if len(_acc13_why) >= 10:
                    print(f"   🔺 R11-13 {name}: 표지 사각형 안 머리 {_hit}화소이지만 "
                          f"**수용 파일**이 있다 — {_acc13_why[:80]}")
                else:
                    fails.append(
                        f"R11-13 {name}: 좌상단 표지 사각형(x{BUG_LEFT}~{BUG_RIGHT} · "
                        f"y0~{BUG_BOTTOM}) 안에 머리가 {_hit}화소 들어온다 — **간판이 머리를 "
                        f"덮는다.** 인물을 오른쪽으로 옮기거나 정수리를 "
                        f"{BUG_HEAD_PCT_HINT} 아래로 내려 다시 뽑아라 "
                        f"(scene-prompt.py BUG_HEAD_TOP_PCT · ADR-0362). 합성한 화면에서 "
                        f"머리가 온전함을 확인했다면 "
                        f"scenes/{name.replace('.png', '.r11-13.accept')} 에 근거를 적어라")
        elif _top < _band:
            _acc13 = os.path.join(sdir, name.replace(".png", ".r11-13.accept"))
            try:
                _acc13_why = open(_acc13, encoding="utf-8").read().strip()
            except OSError:
                _acc13_why = ""
            if len(_acc13_why) >= 10:
                print(f"   🔺 R11-13 {name}: 정수리 y{_top} < 띠 아랫변 y{_band} 이지만 "
                      f"**수용 파일**이 있다 — {_acc13_why[:80]}")
            else:
                fails.append(f"R11-13 {name}: 정수리가 y{_top} — 제목 띠 아랫변 y{_band} 보다 "
                             f"위다. **띠가 머리를 깎는다.** 장면을 정수리 28.2%(y541) 선으로 "
                             f"다시 뽑아라 (scene-prompt.py HEAD_TOP_PCT · ADR-0153). "
                             f"띠를 얹어 머리가 온전함을 확인했다면 "
                             f"scenes/{name.replace('.png', '.r11-13.accept')} 에 근거를 적어라")
        # 🔴 **턱을 추정하려다 되돌렸다** (2026-08-18). 「턱 ≈ 머리 아랫변 + 머리높이×0.35」로
        # 재보니 통과해야 할 컷1·컷2 까지 반려했다 — 실측 3장에 과적합한 계수였다.
        # 살색으로 턱을 «찾는» 것도 기각: 손·다리가 머리 x범위 바로 아래에 들어와
        # 여섯 컷 전부 46% 근처로 나왔다(브랜드 팔레트가 전부 따뜻해서 벽·피부가 안 갈린다).
        #
        # 되돌려도 되는 이유: 문제였던 어두운 컷3 은 머리 아랫변이 **y743** 이라
        # **원래 규칙(≥y740)으로도 잡힌다.** 그때 못 잡은 원인은 위치 판정이 아니라
        # 위의 「머리를 못 찾았다」였고, 그건 밝기 정규화로 고쳤다.
        if not _check_panel:
            continue        # 이 컷은 판을 안 그린다(onCall) — 겹침이 성립하지 않는다
        if end >= LST_Y[0]:
            # 🔴 근거 있는 수용 파일 — `scenes/cutN.r11-9.accept` (2026-08-21 · 거짓말 cut8).
            #    머리(곱슬) 아랫변은 근사라, 옆머리가 볼 아래까지 오는 밀리에게 구조적으로
            #    과격하다 — 6롤을 태우고도 y899 였는데 **판을 얹어 보니 눈이 온전**했다.
            #    파일 안에 «판을 얹어 무엇을 봤는지» 근거가 있어야 하고(빈 파일은 무효),
            #    수용은 조용히 넘어가지 않는다 — 매번 소리 내어 알린다. 오프 스위치가 아니라
            #    «사람이 육안 판정을 마쳤다»는 기록이다 (check-layer2 와 같은 철학).
            acc = os.path.join(sdir, name.replace(".png", ".r11-9.accept"))
            try:
                acc_why = open(acc, encoding="utf-8").read().strip()
            except OSError:
                acc_why = ""
            if len(acc_why) >= 10:
                print(f"   🔺 R11-9 {name}: 머리 아랫변 y{end} < 판 윗변 y{LST_Y[0]} 이지만 "
                      f"**수용 파일**이 있다 — {acc_why[:80]}")
                continue
            fails.append(f"R11-9 {name}: 머리 아랫변이 y{end} — 리스트 판 윗변 y{LST_Y[0]} 보다 "
                         f"아래다. **판이 얼굴을 덮는다.** 얼굴을 화면 상단 35% 위로 올려라 "
                         f"(gen-scene.sh LAYOUT=list). 판을 얹어 눈이 온전함을 확인했다면 "
                         f"scenes/{name.replace('.png', '.r11-9.accept')} 에 근거를 적어라")
        elif end >= LST_Y[0] - HAIR_MARGIN:
            # 회색지대 — 기계가 턱을 못 재므로 **사람에게 넘긴다.** 머리 아랫변이 판에 가까우면
            # 턱·입이 판 아래일 수 있다. 판을 얹어 보는 게 유일하게 확실한 방법이다.
            print(f"   🔺 R11-9 {name}: 머리 아랫변 y{end} 이 판 윗변 y{LST_Y[0]} 에 가깝다 "
                  f"— 입이 판에 덮이는지 **판을 얹어 눈으로 확인하라** (여유 {LST_Y[0]-end}px)")
    return fails


def check_reel(folder):
    """릴스 프레임 검수 — 자막이 정말 1종인지 픽셀에서 본다 (T11 층 1 배선).

    소스(storyboard.json)만 보면 "자막을 한 줄 썼다"까지밖에 모른다. 스타일이 하나인지는
    렌더된 오버레이에만 있다 — 템플릿에 말풍선 한 줄만 되살려도 소스는 그대로 통과한다.
    """
    fails, warns = [], []
    frames_dir = os.path.join(folder, "frames")
    if not os.path.isdir(frames_dir):
        sys.exit(f"❌ frames/ 가 없습니다: {frames_dir} (render-reel-frames.sh 를 먼저 돌리세요)")

    pngs = sorted(p for p in os.listdir(frames_dir) if p.startswith("f-") and p.endswith(".png"))
    if not pngs:
        sys.exit(f"❌ frames/ 에 f-*.png 가 없습니다: {frames_dir}")

    # 🔴 **자막 좌표를 언어가 고른다** (T8b · ADR-0159). 대본이 없으면(프레임만 있는
    #    픽스처) 한국어다 — `_locale.DEFAULT` 와 같은 규칙이라 재고 판정이 안 바뀐다.
    _LC = _KO_TABLE
    # 🔴 **코너 버그 갈래** (2026-09-05 · ADR-0314 §A-2). `meta.series` 가 있으면 제목 띠가
    #    없다 — 좌상단 2행 표지는 **불투명 띠가 아니라 흰 글자**라 띠 검출기에 안 잡힌다.
    #    그래서 띠를 기대하는 검사들(R11-6·R11-15)이 그대로 돌면 **멀쩡한 프레임이 반려된다.**
    #    다른 세션이 이 자리를 미리 짚어 줬다 — 규격 변경과 같은 커밋에서 같이 안 고치면
    #    재고 전편이 빨간불이 된다.
    _bug = False
    try:
        _bug = has_bug((json.load(open(os.path.join(folder, "storyboard.json"),
                                      encoding="utf-8")).get("meta") or {}))
    except (OSError, ValueError):
        pass
    _sj0 = os.path.join(folder, "storyboard.json")
    if os.path.exists(_sj0):
        try:
            _LC = _locale.for_storyboard(json.load(open(_sj0, encoding="utf-8")))[1]
        except (OSError, ValueError):
            pass
    _CAP_H1, _CAP_BOTTOM, _CAP_BOTTOM_RC = _LC.CAP_H1, _LC.CAP_BOTTOM, _LC.CAP_BOTTOM_RC
    # 🔴 연구 자막 규격도 언어가 든다 (ADR-0160) — 자면이 갈리면 «두 줄»의 높이가 갈린다
    _CAP_H1_RC, _CAP_H_MAX_RC = _LC.CAP_H1_RC, _LC.CAP_H_MAX_RC

    # 🔴 **다 찬 리스트 판을 파일로 꺼낸다** (2026-08-18 사고로 생겼다).
    # 판 글귀를 바꿔 「1. 라고 배려해요 / 2. 라고 자랑해요 …」로 내보냈다. 글자만 보면 각 줄이
    # 말이 되는데 **다섯 줄이 쌓인 판**은 목록으로 안 읽힌다 — 그건 판을 봐야만 보인다.
    # 「판을 확인하라」를 지시로 적어두면 또 안 본다. 그래서 게이트가 **파일을 만들어 손에 쥐여준다.**
    # 1위 컷의 프레임에 항목이 전부 떠 있다(채우는 순서가 N→1 이므로).
    try:
        sb = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
        if (sb.get("meta") or {}).get("format") == "F3":
            top = next((c for c in sb.get("cuts", []) if c.get("rank") == 1), None)
            src = os.path.join(frames_dir, f"f-{top['n']}-0.png") if top else None
            if src and os.path.exists(src):
                im = Image.open(src).convert("RGBA").crop(
                    (LST_X[0] - 20, LST_Y[0] - 20, LST_X[1] + 20, LST_Y[1] + 20))
                bg = Image.new("RGBA", im.size, (250, 248, 245, 255))
                out = os.path.join(folder, "board.png")
                Image.alpha_composite(bg, im).convert("RGB").save(out)
                print(f"   🖼  {out} — **다 찬 판이다. 눈으로 읽어라** "
                      f"(각 줄이 앞말 없이 혼자 읽히나 · 다섯 줄이 한 목록으로 보이나)")
    except Exception as e:
        warns.append(f"판 미리보기를 못 만들었다: {e}")

    # 형식에 따라 허용 덩어리 수가 다르다 — F3 는 리스트 판이 하나 더 있다.
    # storyboard.json 이 없으면(프레임만 있는 테스트 픽스처) 드라마로 본다.
    fmt = None
    sj = os.path.join(folder, "storyboard.json")
    # 🔴 `meta` 를 한 번만 읽는다 — 아래 규칙들이 저마다 파일을 다시 여는 오랜 버릇이 있는데
    #    새로 붙이는 R11-16 은 그 사본을 늘리지 않는다(대본이 하나면 meta 도 하나다).
    _meta = {}
    if os.path.exists(sj):
        try:
            _meta = json.load(open(sj, encoding="utf-8")).get("meta") or {}
        except (OSError, ValueError):
            _meta = {}
    fmt = _meta.get("format")
    # 제목이 두 줄인가 — 띠 높이 상한이 갈린다 (R11-6)
    _ttl2 = False
    if os.path.exists(sj):
        try:
            _ttl2 = "//" in str(((json.load(open(sj, encoding="utf-8")).get("meta") or {})
                                 .get("title") or ""))
        except (OSError, ValueError):
            pass
    _ttl_max = TTL_Y2_MAX if _ttl2 else TTL_Y[1]
    # 제목에 `==강조==` 가 있으면 띠 안의 코랄은 정상이다 (R11-11)
    _ttl_emph = False
    if os.path.exists(sj):
        try:
            _ttl_emph = "==" in str(((json.load(open(sj, encoding="utf-8")).get("meta") or {})
                                     .get("title") or ""))
        except (OSError, ValueError):
            pass
    want = 3 if fmt == "F3" else 2
    # 🔴 **코너 버그 편은 덩어리가 하나 적다** (2026-09-05 · ADR-0314 §A-2). 제목 띠가
    #    사라지고 그 자리에 흰 글자 표지가 서는데, 띠 검출기는 «어두운 잉크 덩어리»를
    #    세므로 표지를 안 센다. 이 한 줄을 안 고치면 **멀쩡한 프레임이 전부 반려된다** —
    #    다른 세션이 규격 변경 전에 짚어 준 자리다(R11-5 는 개수를 센다).
    if _bug:
        want -= 1
    # 🔴 `meta.listPanel: "off"` — 판을 안 그리는 편은 F3 여도 덩어리가 둘이다
    #    (2026-08-25 사용자 확정 「판 빼고」). 연구 프레임은 그대로 셋(rcard_frames 가 잡는다).
    _panel_off = False
    if os.path.exists(sj):
        try:
            _panel_off = str(((json.load(open(sj, encoding="utf-8")).get("meta") or {})
                              .get("listPanel") or "")) == "off"
        except (OSError, ValueError):
            pass
    if _panel_off:
        want = 2
    # 🔴 `meta.listPanel: "onCall"` — 판을 **호명 컷에만** 그리는 편 (2026-08-25 사용자
    #    확정 A안 · 템플릿 reel-frame.html `_panelOnCall`). «off»가 편 전체 스위치라면
    #    이건 컷별 스위치다: 판이 있는 프레임(훅의 빈 판 · 항목 첫 컷)만 셋이고
    #    나머지 이야기 프레임은 둘이다. 규칙이 이 모드를 모르면 멀쩡한 프레임 13장을
    #    «말풍선이 되살아났다»로 반려한다 — 2026-08-25 울컥하는순간 편에서 실측.
    _panel_cuts = None            # None = 모든 컷에 판 (기존 동작)
    if os.path.exists(sj):
        try:
            _sb = json.load(open(sj, encoding="utf-8"))
            # 🔴 `meta.hookPanel: false` — 훅·약속 컷에는 판이 **안 뜬다** (2026-08-27).
            #    이 산식은 템플릿 `_rankless`/`_callCuts` 와 **같아야 한다.** 지금 같은
            #    파생이 세 곳에 있다(템플릿 · 여기 R11-5 · 아래 R11-9 `_panel_cuts9`) —
            #    hookPanel 을 넣으며 셋을 다 고쳤고, 하나만 고쳤을 때 실제로 게이트가
            #    멀쩡한 훅 프레임을 «말풍선이 되살아났다»로 반려했다.
            _hook_panel = (_sb.get("meta") or {}).get("hookPanel") is not False
            if str((_sb.get("meta") or {}).get("listPanel") or "") == "onCall" or not _hook_panel:
                _panel_cuts, _seen_rank = set(), set()
                _on_call = str((_sb.get("meta") or {}).get("listPanel") or "") == "onCall"
                for _c in _sb.get("cuts") or []:
                    if is_rc_cut(_c):
                        continue
                    _r = _c.get("rank")
                    if not _r:
                        if _hook_panel:
                            _panel_cuts.add(int(_c["n"]))  # 훅·약속 — 빈 판이 뜬다
                    elif not _on_call:
                        _panel_cuts.add(int(_c["n"]))      # onCall 이 아니면 항목 컷은 전부
                    elif _r not in _seen_rank:
                        _seen_rank.add(_r); _panel_cuts.add(int(_c["n"]))
        except (OSError, ValueError, KeyError):
            pass

    def _frame_cut(name):
        """f-{컷}-{줄}.png → 컷 번호. 규격 밖 이름은 None."""
        try:
            return int(name.split("-")[1])
        except (IndexError, ValueError):
            return None

    def _frame_want(name):
        """이 프레임의 «가운데 판» 유무를 컷별로 가른다 (onCall 전용)."""
        if _panel_cuts is None or want != 3:
            return want
        _n = _frame_cut(name)
        return want if (_n is None or _n in _panel_cuts) else 2
    # 🔴 **연구 프레임은 형식과 무관하게 덩어리가 셋이다** (2026-08-24 · ADR-0055).
    #    F3 만 «제목 + 리스트 판 + 자막» 셋이라고 보던 규칙인데, 연구 구간이 전 형식
    #    의무가 되면서 드라마·SC 의 연구 프레임도 가운데 덩어리(연구 카드 + 선생님)를
    #    갖는다. 실측: 마트드러눕기(SC) 연구 6프레임이 전부 «리스트 판은 F3 전용이다»로
    #    반려됐고 합성까지 못 갔다. 아래 `_want` 계산에서 프레임별로 가른다.
    # 🔴 연구 배지(T3 · 2026-08-21 A안): density.badge 가 있으면 claim 이 실린 프레임에
    #    배지 pill 이 하나 더 뜬다 — 그 프레임만 덩어리 want+1 을 허용한다.
    #    어느 프레임인지는 템플릿과 같은 파생(claim ⊆ 컷 자막)으로 센다.
    badge_frames = set()
    # 🔴 **연구 프레임은 리스트 판이 아니다** (2026-08-22 · ADR-0043).
    # 연구 구간(`cuts[].rcard`)의 가운데 덩어리는 진행 판이 아니라 **연구 카드 + 이야기
    # 선생님**이고, 둘이 세로로 겹쳐 한 덩어리로 읽힌다. 판 규격(y740~1265 · x86~940)에
    # 대면 당연히 실패한다 — 실측 y374~1353 · 카드가 위로 더 올라가고 선생님이 아래로
    # 더 내려온다. 그래서 이 프레임들만 **연구 밴드**로 잰다. 덩어리 수(제목+카드+자막)는
    # 그대로 셋이라 R11-5 는 손대지 않는다.
    rcard_frames = set()
    # 🔴 **판 없는 흉상 프레임** (2026-09-07 · ADR-0343 D5). `meta.research` 가 없는 편의 연구
    #    프레임은 카드 없이 **흉상 + 라벨(한 덩어리) + 자막**이다. rcard_frames 의 부분집합이라
    #    자막 규격(CAP_*_RC)은 같이 받고, 가운데 덩어리 검사만 «카드»가 아니라 «흉상»으로 잰다.
    #    산식은 `_reel_cuts.is_bust_episode` 하나다 — 템플릿(`BUST = !R`)·합성(`rows[].bg`)과 같다.
    bust_frames = set()
    silent_frames = set()
    # 🔴 연구 «티저» 프레임 (2026-08-24 · ADR-0048 §3). 첫 연구 컷 **앞의 모든 컷**에
    #    「질문 + 빈 칸」 판이 하나 더 얹힌다 — 제목·자막에 이은 **세 번째 덩어리**다.
    #    템플릿과 **같은 파생**으로 센다(`meta.research` 있음 + 첫 rcard 앞 · 배열 인덱스
    #    기준). 파생식이 어긋나면 멀쩡한 프레임이 「되살아난 말풍선」으로 막힌다 —
    #    R11-5 가 ADR-0046 때 정확히 그렇게 터졌다(위 주석).
    tease_frames = set()
    if os.path.exists(sj):
        try:
            _d = json.load(open(sj, encoding="utf-8"))
            _cuts = _d.get("cuts", [])
            # 🔴 예고 컷(`rpeek`)도 `.frame.s.rc` 로 그려진다 — 템플릿이 `.peek` 를 하나
            #    더 얹어 보드만 흐릴 뿐 자막 자리(`.frame.rc .cap{bottom:15%}`)도 덩어리
            #    수도 연구 컷과 같다. `rcard` 만 보면 그 프레임을 일반 규격(CAP_BOTTOM ·
            #    CAP_TOP_MIN)으로 재서 멀쩡한 프레임을 반려한다 (2026-08-29).
            # 🔴 **무대사 컷의 프레임은 «자막 없음»이 규격이다** (2026-09-05 · ADR-0323).
            #    ADR-0314 §A-4 가 「훅은 대사 없이 표정만으로 연다」를 세우면서 자막이
            #    한 줄도 없는 장면 컷이 생겼는데, R11-2 는 «자막 박스가 없다»를 실패로
            #    본다 — 규격대로 만든 프레임이 반려된다(실측: f-0-0 한 장).
            #    🔴 «자막이 없어도 되는 프레임»과 «자막이 사라진 프레임»은 겉이 같으므로
            #    **대본이 그렇게 적힌 컷만** 면제한다. 대본에 vo 가 있는데 화면에 없으면
            #    그건 그대로 실패다.
            for _c in _cuts:
                if _c.get("kind") == "scene" and not is_rc_cut(_c) \
                        and not (_c.get("vo") or []):
                    silent_frames.add(f"f-{_c.get('n')}-0.png")
            for _c in _cuts:
                if not is_rc_cut(_c):
                    continue
                _ls = _c.get("vo") or []
                _ls = _ls if isinstance(_ls, list) else [_ls]
                for _j in range(max(len(_ls), 1)):
                    rcard_frames.add(f"f-{_c.get('n')}-{_j}.png")
            if is_bust_episode(_d):
                bust_frames = set(rcard_frames)
            # 🔴 **막대 차오름 프레임도 연구 프레임이다** (2026-08-25 · ADR-0065).
            #    `f-bars-1|2|3.png` 는 첫 선명한 연구 컷 첫 줄을 **채움만 바꿔** 구운
            #    같은 화면이다. 여기 안 넣으면 대본에 없는 이름이라 일반 규칙으로 떨어져
            #    「덩어리가 3개」로 반려된다(실측 2026-08-25 — 게이트가 제대로 잡았다).
            #    🔴 건너뛰지 않고 **연구 프레임과 같은 규격으로** 본다 — 본편에 실제로
            #    얹히는 그림이라 검사를 면제할 이유가 없다.
            #    🔴 여기만 `is_rc_cut` 이 **아니다** — 묻는 게 다르다. 위는 「이 컷이 `.rc`
            #    로 그려지나」고, 여기는 「**선명한** 연구 컷이 있나」다(템플릿 `_rc1` 과
            #    같은 산식 `rcard && !rpeek`). 흐린 예고 컷만 있는 편엔 막대 프레임이
            #    안 구워진다. 뭉치면 라벨이 예고 컷에 붙던 2026-08-24 사고가 돌아온다.
            if any(_c.get("rcard") and not _c.get("rpeek") for _c in _cuts):
                rcard_frames.update({"f-bars-1.png", "f-bars-2.png", "f-bars-3.png"})
            # 🔴 **연구 티저 폐기** (2026-08-25 · ADR-0052). 템플릿이 티저를 안 그리므로
            #    게이트도 기대하면 안 된다 — 안 고치면 «덩어리가 2개인데 3개를 기대»해서
            #    멀쩡한 프레임 14장이 막힌다(실측). 규칙을 폐기할 땐 **그 규칙이 만든
            #    예외까지** 같이 걷는다.
            #    분기는 남긴다 — 되살릴 때 다시 짜지 않도록. `_TEASER_ON` 만 켜면 된다.
            _TEASER_ON = False
            _rc1 = next((_i for _i, _c in enumerate(_cuts) if _c.get("rcard")), -1)
            _res = (_d.get("meta") or {}).get("research")
            if _TEASER_ON and isinstance(_res, dict) and _rc1 > 0 and (_res.get("q") or _res.get("bars")):
                for _i, _c in enumerate(_cuts[:_rc1]):
                    _ls = _c.get("vo") or []
                    _ls = _ls if isinstance(_ls, list) else [_ls]
                    for _j in range(max(len(_ls), 1)):
                        tease_frames.add(f"f-{_c.get('n')}-{_j}.png")
        except (OSError, ValueError):
            pass
    if os.path.exists(sj):
        try:
            _d = json.load(open(sj, encoding="utf-8"))
            _dens = (_d.get("meta") or {}).get("density") or {}
            if str(_dens.get("badge", "")).strip():
                _cf = re.sub(r"\s+", "", str(_dens.get("claim", "")))
                _fi = 0
                for _c in _d.get("cuts", []):
                    _ls = _c.get("vo") or []
                    _ls = _ls if isinstance(_ls, list) else [_ls]
                    _hit = _cf and _cf in re.sub(r"\s+", "", "".join(
                        v if isinstance(v, str) else (v or {}).get("text", "") for v in _ls))
                    # 🔴 연구 컷에는 배지가 **안 그려진다** — 카드가 출처를 들고 있어서
                    #    템플릿이 배지를 빼기 때문이다. 여기서 기대하면 덩어리 수가
                    #    하나 모자라 R11-5 가 멀쩡한 프레임을 잡는다(실측 3건).
                    if is_rc_cut(_c):
                        _hit = False
                    for _j in range(max(len(_ls), 1)):
                        if _hit:
                            badge_frames.add(f"f-{_c.get('n')}-{_j}.png")
                        _fi += 1
        except (OSError, ValueError):
            pass
    # 🔴 F3 는 장면 구도까지 본다 — 판이 얼굴을 덮으면 클립을 태우기 전에 멈춘다.
    # 🔴 **F3 가 아니어도 제목 띠는 있다** (2026-09-05 · ADR-0305). 옛 줄은
    #    `if fmt == "F3" else []` 였다 — 판 규칙(R11-9)과 띠 규칙(R11-13)이 한 함수에
    #    살다 보니, F3 조건이 **띠까지 같이 껐다.** 띠는 모든 포맷의 모든 컷에 얹히는
    #    불투명 판이라 이건 규칙이 틀린 게 아니라 **안 돈** 것이다(CLAUDE.md §9).
    layout_fails = check_scene_layout(folder, band_only=(fmt != "F3"))

    caps = 0
    for p in pngs:
        im = Image.open(os.path.join(frames_dir, p)).convert("RGBA")
        a = np.array(im)

        # R11-1. 치수 — 9:16 을 벗어나면 합성에서 늘어나거나 잘린다
        if a.shape[1] != REEL_W or a.shape[0] != REEL_H:
            fails.append(f"R11-1 치수: {p} {a.shape[1]}x{a.shape[0]} (규격 {REEL_W}x{REEL_H})")
            continue

        # 커버 오버레이 — 투명해야 하고(클립이 비쳐야 한다) 제목 글자가 있어야 한다.
        if p == COVER_OVERLAY:
            opaque = (a[:, :, 3] >= ALPHA_ON).mean()
            # 스크림 — 반투명(밑의 클립이 비치는) 어두운 판. 2026-08-19 사용자 지적:
            # ADR-0032 ④ 때 스크림·밑줄·워드마크가 통째로 빠졌는데 아무 게이트도 안 잡았다.
            # 대역은 CSS 규격에서 파생: .frame.ov::after α=.30 → 255×.30 ≈ 77.
            #    (.58 시절 90~190 이었다가 「그림이 안 보인다」로 .30 이 되며 같이 내렸다 —
            #    여기 안 내리면 게이트가 옛 농도를 강제한다. CSS 를 바꾸면 이 대역도 본다)
            scrim = ((a[:, :, 3] >= 55) & (a[:, :, 3] <= 190)).mean()
            if opaque > 0.5:
                fails.append(f"R11-12 커버 오버레이가 불투명하다: {p} 불투명 {opaque:.0%} — "
                             f"첫 컷 위에 얹히므로 투명해야 한다. 불투명하면 그 1초가 "
                             f"그대로 정지 화면이 된다 (실측: 정지 5.00 → 6.04초)")
            elif scrim < 0.5:
                fails.append(f"R11-12 커버 스크림이 없다: {p} 반투명 픽셀 {scrim:.0%} — "
                             f"커버는 «배경을 어둡게 깔고 제목» 구조다(.frame.ov::after). "
                             f"스크림이 빠지면 밝은 클립 위에서 커버로 안 읽힌다 (2026-08-19)")
            elif not (a[:, :, :3].max(axis=2) >= 200).any():
                fails.append(f"R11-12 커버 오버레이에 밝은 글자가 없다: {p} — 제목이 안 그려졌다")
            else:
                # 🔴 **여기가 그리드에 나가는 프레임이다** (2026-08-26). `thumbnailOffset: 0`
                #    이라 썸네일 = 영상 첫 프레임 = 이 오버레이 합성분이다. 그런데 위 셋만
                #    보고 `continue` 하고 있어서 «제목이 프레임 밖으로 넘쳤나»를 아무도 안 봤다.
                # 🔴 **인용 커버에서는 이 판을 안 본다** (2026-09-11 · ADR-0362).
                #    `f-covov` 는 **폐기된 판**이다 — `check-deleted.py RETIRED_OVERLAYS`
                #    가 「마스터 어디에도 있으면 안 된다」로 막고 있고(ADR-0097), 굽는
                #    이유는 옛 편을 다시 열 때뿐이다. 안 나가는 판에 새 규격을 강제하면
                #    **죽은 갈래를 같이 재설계해야** 한다 — 값이 0인 일이다.
                #    나가는 판은 `f-cover`(prepend-cover 가 머리 0.4초로 붙인다) 하나다.
                if not _meta.get("coverQuote"):
                    fails += [f"R11-14 {m}" for m in cover_faults(a, p)]
            continue

        # 🔴 **입 모션 프레임**은 자막도 카드도 아니다 (2026-08-22 · ADR-0043).
        # `f-mouth-m1|m2.png` 는 선생님 입만 오려 담은 투명 조각이라 «제목+자막» 규격의
        # 적용 대상이 아니다. 대신 이것만 본다 — ⓐ 투명한가(불투명이면 얹을 때 화면을
        # 덮는다) ⓑ 그려진 게 입 하나뿐인가(clip-path 가 풀리면 선생님이 통째로 얹혀
        # 테두리가 진동한다. 실측으로 한 번 겪었다).
        # 🔴 `f-ttlband.png` 는 **띠만 든 투명 조각**이다 (2026-08-26 · 썸네일 띠).
        #    합성이 첫 컷 머리 0.4초에 얹는 오버레이라 자막이 없는 게 정상이다 —
        #    규격을 대면 R11-2(자막 없음)로 **멀쩡한 조각을 반려한다**(2026-08-27 실측).
        #    입 모션 조각(f-mouth-*)·CTA 펄스와 같은 지위다.
        #    검사할 게 없지 않다: 띠 높이가 `meta.thumbBand` 와 맞는지는 아래에서 본다.
        if p == "f-ttlband.png":
            _dark = ((a[:, :, 3] >= ALPHA_ON) &
                     (a[:, :, :3].max(axis=2) < 80)).sum(axis=1)
            _rows = np.where(_dark > REEL_W * 0.85)[0]
            if not len(_rows) or _rows.min() != 0:
                fails.append(f"R11-15 썸네일 띠가 화면 맨 위에 안 붙었다: {p} — "
                             f"띠는 y0 에서 시작해야 영상 띠({TTL_BAND_BOTTOM}px)를 덮는다")
            elif _rows.max() + 1 <= TTL_BAND_BOTTOM:
                fails.append(f"R11-15 썸네일 띠가 {_rows.max()+1}px — 영상 띠"
                             f"({TTL_BAND_BOTTOM}px)보다 크지 않다. 얹어도 아래 띠가 "
                             f"비어져 나온다 (meta.thumbBand 를 올려라)")
            continue

        # ── R1122. 「이럴 땐, 이 한마디」 판 ── (2026-09-22 신설 · ADR-0474)
        #
        # 🔴 `f-say.png` 는 **닫힌 커튼 위에 얹는 투명판**이다 — 자막도 카드도 아니다.
        #    합성이 닫는 커튼 조각을 늘려 그 위에 그대로 얹으므로(compose-reel-v2.sh),
        #    불투명하면 커튼을 덮어 «커튼이 사라진 카드»가 된다. 커버 오버레이·입 모션
        #    조각·띠 조각과 같은 지위다 — 자막 규격(밴드 위치·폭)을 대면 멀쩡한 판을 반려한다.
        # 🔴 셋을 본다: ⓐ투명한가 ⓑ글자가 있는가 ⓒ인스타 UI 아래에 안 걸리는가.
        #    ⓒ가 이 판 고유의 위험이다 — 이 판은 자막처럼 «정해진 밴드»가 없어서
        #    글자가 어디로든 갈 수 있고, 하단 18%는 릴스 UI(좋아요·댓글·캡션)가 덮는다.
        if p == "f-say.png":
            _on = a[:, :, 3] >= ALPHA_ON
            if _on.mean() > 0.5:
                fails.append(f"R1122 한마디 판이 불투명하다: {p} 그려진 픽셀 {_on.mean():.0%} — "
                             f"닫힌 커튼 **위에** 얹히는 투명판이다(ADR-0474 D2). 배경을 그리면 "
                             f"커튼을 덮어 이음매가 보인다 (brand/reel-frame.css `.frame.y` "
                             f"의 `background:none` 을 되살리지 마라)")
            elif not _on.any():
                fails.append(f"R1122 한마디 판이 비었다: {p} — 글자가 안 그려졌다 "
                             f"(meta.parentLine 이 템플릿까지 안 갔다)")
            else:
                _rows = np.where(_on.any(axis=1))[0]
                _ui = int(REEL_H * 0.82)          # 릴스 UI 가 덮는 하단 18%
                if _rows.max() >= _ui:
                    fails.append(f"R1122 한마디가 인스타 UI 밑으로 내려갔다: {p} 글자 끝 "
                                 f"y{_rows.max()} (안전선 y{_ui}) — 부모가 **따라 말할 줄**인데 "
                                 f"좋아요·캡션 버튼이 덮으면 못 읽는다")
            continue

        if p.startswith("f-mouth-"):
            _on = a[:, :, 3] >= ALPHA_ON
            if _on.mean() > 0.02:
                fails.append(f"R11-13 입 모션 조각이 너무 크다: {p} — 그려진 픽셀이 "
                             f"{_on.mean():.1%}. clip-path 가 풀려 선생님이 통째로 담겼다면 "
                             f"합성에서 테두리가 3Hz 로 진동한다 (brand/reel-frame.css .mouthonly)")
            elif not _on.any():
                fails.append(f"R11-13 입 모션 조각이 비었다: {p} — 입이 안 그려졌다")
            continue

        # 카드 프레임(CTA·착지)은 자막이 아니라 이야기 밖 판이다 — "불투명하게 찍혔나"만 본다.
        if p in CARD_FRAMES or _is_cta_piece(p):
            # 🔴 **손 흔드는 엔드카드는 일부러 뚫려 있다** (2026-09-20 · ADR-0442 D2 를 영상으로).
            #    `wave-endcard.py` 가 아트 박스 자리를 둥근 모서리째 투명하게 파고, compose 가
            #    그 자리에 `_cta-wave-bg.mp4` 를 깐다. 그러니 이 편에서 f-cta 가 꽉 차 있으면
            #    오히려 **배선이 끊긴 것**이다 — 그래서 «뚫렸나»를 반대로 본다.
            #    판정 근거는 그 편의 배경 영상 파일 하나다(있으면 뚫린 게 규격).
            _waved = (p == "f-cta.png"
                      and os.path.exists(os.path.join(folder, "frames", "_cta-wave-bg.mp4")))
            if _waved:
                _on = (a[:, :, 3] >= ALPHA_ON).mean()
                if _on >= 0.99:
                    fails.append(f"R11-1 손 흔드는 엔드카드인데 판이 안 뚫렸다: {p} — "
                                 f"`_cta-wave-bg.mp4` 가 있는데 아트 박스가 막혀 있으면 "
                                 f"영상이 안 보인다 (wave-endcard.py 를 다시 돌려라)")
                elif _on < 0.40:
                    # 🔴 실측 0.50 — 아트 박스(908x1134)가 프레임의 **49.7%** 다. 첫 판에
                    #    0.55 를 적었다가 멀쩡한 판을 반려했다. 바닥은 «판이 통째로 사라진 것»을
                    #    잡을 만큼만 낮춘다(0.40).
                    fails.append(f"R11-1 손 흔드는 엔드카드가 너무 많이 뚫렸다: {p} — "
                                 f"그려진 픽셀 {_on:.0%}. 아트 박스만 뚫려야 한다")
            elif (a[:, :, 3] >= ALPHA_ON).mean() < 0.99:
                fails.append(f"R11-1 카드 프레임이 불투명하지 않다: {p} — 꽉 찬 판이어야 한다")
            elif p == "f-cover.png":
                # R11-8. 커버 제목이 **그리드 크롭 안**에 있는가 (세로 + 가로).
                # 🔴 가로가 2026-08-26 에 붙었다 — 그전엔 `bright.any(1)` 로 행만 재서
                #    제목이 옆으로 넘쳐 잘려도 통과했다. 판정은 `cover_faults()` 가 하고
                #    커버 오버레이(R11-14)와 **같은 함수**를 쓴다.
                # 🔴 **인용 커버는 다른 자로 잰다** (2026-09-11 · ADR-0362). R11-8·R11-16 은
                #    둘 다 «금색 앞줄이 첫 줄»을 전제하는데, 인용 커버에서 금색은 따옴표와
                #    간판 레일뿐이라 그 자를 대면 **간판을 제목으로 재고** 반려한다.
                if _meta.get("coverQuote"):
                    fails += [f"R11-21 {m}" for m in cover_quote_faults(a, p, _meta)]
                    continue
                fails += [f"R11-8 {m}" for m in cover_faults(a, p)]
                # R11-16. 제목 첫 줄이 **줄 수와 무관하게** 같은 선에서 시작하는가
                #   (2026-09-01 · ADR-0163 · 사용자 「2줄이던 3줄이던 항상 동일한 위치」).
                if cover_title_anchor_applies(_meta):
                    fails += [f"R11-16 {m}"
                              for m in cover_title_anchor_faults(a, p, _meta)]
                elif _meta.get("title"):
                    # 🔴 «안 걸었다»를 조용히 넘기지 않는다 — 통과처럼 보이면 안 된다.
                    warns.append(
                        f"R11-16 미검사: {p} — 첫 줄을 픽셀로 못 찾는 커버다 "
                        f"(coverStyle={_meta.get('coverStyle')!r} · "
                        f"coverLeadInk={_meta.get('coverLeadInk')!r} · "
                        f"앞줄 유무={'//' in str(_meta.get('coverTitle') or _meta.get('title') or '')}). "
                        f"앵커는 CSS 가 지키지만 이 편은 기계가 안 본다 (ADR-0163)")
            continue

        on = a[:, :, 3] >= ALPHA_ON
        _on_raw = on                      # 🔴 R11-17 이 가리기 «전» — R11-10 이 이걸 본다
        if not on.any():
            fails.append(f"R11-2 빈 프레임: {p} — 그려진 픽셀이 0. 제목과 자막이 통째로 빠졌다")
            continue

        # ── R11-17. 코너 버그는 «띠»가 아니라 «따로 세는 요소»다 ── (2026-09-05 · ADR-0323)
        #
        # 🔴 첫 렌더를 보고서야 알았다. ADR-0314 §A-2 를 심을 때 「좌상단 표지는 흰 글자라
        #    띠 검출기가 안 센다」고 적고 `want -= 1` 한 줄을 넣었는데, **프레임을 한 장도
        #    안 굽고** 추론으로 정한 상수였다. 실측은 정반대였다 — 검출기가 세는 것은
        #    «어두운 잉크»가 아니라 «오버레이 레이어에 그려진 것»이고 표지는 거기 있다:
        #        y211~262  「속마음 극장」   ← 덩어리 ①
        #        y276~298  「Little Tale」  ← 덩어리 ②  (14px 떠 있어 안 합쳐진다)
        #        y1457~1547 자막            ← 덩어리 ③
        #    18프레임 전부 같은 자리였고, **멀쩡한 프레임 18장이 통째로 반려**됐다.
        #    반려 메시지는 「말풍선·스티커가 되살아났는지 확인하라」 — 없는 병을 가리켰다.
        #
        # 🔴 왜 «세는 수»를 늘리지 않고 «빼는»가. `want` 는 개수가 아니라 **역할 배정**이다:
        #    3 이면 아래 `_base == 3` 갈래가 가운데 덩어리를 «리스트 판»으로 읽는다.
        #    실제로 want 를 3 으로 올려 봤더니 R11-5 는 조용해지고 대신 **R11-7 이 표지를
        #    「리스트 판이 규격 밖에 있다」로** 잡았다 — 오진이 한 칸 옮겨갔을 뿐이다.
        #    표지는 제목 띠도 리스트 판도 아니므로 **분석에서 덜어내고 따로 잰다.**
        #
        # 🔴 덜어내기만 하면 «표지가 사라져도 조용한» 게이트가 된다(가리는 것과 없는 것이
        #    겉으로 같다 — 이 파일이 여러 번 배운 것). 그래서 덜기 전에 **있는지 먼저 본다.**
        if _bug and p not in TITLELESS_FRAMES and not _is_cta_piece(p):
            _bz = on[:BUG_BOTTOM + 1]
            _brows = np.where(_bz.any(1))[0]
            if not len(_brows):
                fails.append(f"R11-17 코너 버그 없음: {p} — 좌상단 y0~{BUG_BOTTOM} 에 그려진 게 "
                             f"하나도 없다. `meta.series` 가 있으면 프로그램명 + 채널명이 "
                             f"거기 서야 한다 (ADR-0314 §A-2 · brand/templates/reel-frame.html)")
                continue
            _bx = np.where(_bz.any(0))[0]
            if int(_bx.min()) > CANVAS_W // 2:
                fails.append(f"R11-17 코너 버그가 왼쪽에 안 붙었다: {p} 왼끝 x{int(_bx.min())} — "
                             f"«좌»상단이다. TV 예능의 코너 버그 자리를 옮기면 제목으로 안 읽힌다")
                continue
            # 🔴 «규격보다 아래로 흘렀나»는 **여기서 안 본다** (2026-09-05). 한 번 썼다가
            #    지웠다: 재는 창이 이미 `on[:BUG_BOTTOM+1]` 이라 그 검사는 **절대 안 걸린다.**
            #    시험이 그걸 잡았다(표지 둘째 줄을 y420 으로 내렸는데 R11-17 이 조용했다).
            #    흘러넘친 표지는 **덩어리가 하나 늘어나므로 R11-5 가 잡는다** — 실제로 그
            #    시험에서 R11-5 가 「y420~442 덩어리」로 정확히 짚었다. 여기서 원인을 한 번
            #    더 추측하면 진짜 말풍선을 «흘러넘친 표지»로 오진할 수 있다.
            # 🔴 지우는 게 아니라 **이 프레임의 사본에서만** 뺀다 — 아래 R11-10(상단 안전선)은
            #    표지 글자를 봐야 하므로 원본이 필요하다.
            on = on.copy()
            on[:int(_brows.max()) + 1] = False
            if not on.any():
                if p in silent_frames:
                    continue              # 무대사 컷 — 표지만 있는 게 규격이다
                fails.append(f"R11-2 자막 없음: {p} — 코너 버그 말고 그려진 게 없다. "
                             f"대본에 vo 가 있는 컷인데 자막이 화면에 없다")
                continue

        # ── R11-5. 오버레이에 그려진 덩어리는 **정확히 둘**이다 — 제목과 자막 (2026-08-17)
        #
        # 2026-08-16 판은 「자막 밴드 밖은 전부 실패」였다. 제목이 생기면서 그 규칙을 못 쓰게
        # 됐는데, 대신 **연속 행 구간(덩어리)을 세는** 쪽이 진단이 더 정확하다:
        #   · 말풍선·스티커·해설 프레임이 되살아나면 덩어리가 3개가 된다 → 어디인지 y로 나온다
        #   · 제목이 두 줄이 돼도 덩어리는 2개다(잉크가 이어져 있으므로) → 아래 R11-6 이 잡는다
        # 🔴 **덩어리를 병합하지 않는다.** 사이가 3px 만 떠도 다른 덩어리로 센다 — 병합하면
        #    상단 9% 말풍선이 제목에 흡수돼 「제목이 두 줄」로 오진된다(실측 좌표로 확인).
        rows = np.where(on.any(1))[0]
        bands, s = [], int(rows[0])
        for i in range(1, len(rows)):
            if rows[i] != rows[i - 1] + 1:
                bands.append((s, int(rows[i - 1]))); s = int(rows[i])
        bands.append((s, int(rows[-1])))

        # 🔴 **자막은 몇 줄로 앉든 한 덩어리다** (2026-08-25 · ADR-0061 §3).
        #    R11-5 는 «자막 한 줄 = 덩어리 하나»를 전제로 셋을 셌다. 자막 폭 상한이
        #    13.5 → 27 로 열리면서 그 전제가 깨졌다 — 폭 26 인 줄은 **세 줄**로 앉고,
        #    잉크가 줄마다 끊겨 연속 행 구간도 셋이 된다(실측 f-10-0: y1167·y1271·y1382).
        #    🔴 **픽셀 문턱으로 합치지 않는다** — 「가까우면 병합」은 위쪽 말풍선을 제목에
        #    흡수시키는 사고를 낸다(이 규칙 주석이 경고하는 바로 그것). 대신 **자리로** 접는다:
        #    자막은 언제나 마지막 덩어리들이므로, 제목·가운데판·배지 뒤의 것을 하나로 본다.
        # 🔴 코너 버그 편은 «머리 덩어리»(제목 띠)가 0 이다 (ADR-0314 §A-2)
        # 🔴 코너 버그 편의 연구 프레임은 머리가 **하나**다 — 표지는 R11-17 이 `on` 에서 덜어
        #    냈으므로 남는 건 [가운데(카드/흉상), 자막] 이다 (2026-09-07 · ADR-0343 D5 첫 실물).
        #    2 로 두면 자막 첫 줄까지 «머리»로 먹어 두 줄 자막의 접기가 안 돌았다.
        _head = ((1 if _bug else 2) if ((p in rcard_frames) or _frame_want(p) == 3)
                 else (0 if _bug else 1)) + (1 if p in badge_frames else 0)
        _rest = bands[_head:]
        # 🔴 자막 종류마다 선이 다르다 (ADR-0129) — 연기 자막은 형광펜으로 184px 내려갔다
        _top_min = CAP_TOP_MIN_RC if p in rcard_frames else CAP_TOP_MIN
        _cap = [b for b in _rest if b[0] >= _top_min]
        if len(_cap) > 1:
            bands = bands[:_head] + [b for b in _rest if b[0] < _top_min] \
                    + [(_cap[0][0], _cap[-1][1])]

        if len(bands) == 1:
            b0, b1 = bands[0]
            if p in TITLELESS_FRAMES or _is_cta_piece(p):
                continue                      # CTA 조각 — 제목 띠가 없는 게 규격이다
            if b0 >= (CAP_TOP_MIN_RC if p in rcard_frames else CAP_TOP_MIN):
                # 🔴 코너 버그 편은 제목 «띠»가 없는 것이 규격이다 (ADR-0314 §A-2).
                #    표지는 위에서 R11-17 이 이미 봤고 `on` 에서 덜어 냈으므로 남은 덩어리는
                #    자막 하나다.
                #    🔴 **`continue` 하지 않는다** (2026-09-05 정정 · ADR-0323). 옛 판은
                #    여기서 빠져나가 **자막 검사를 통째로 건너뛰었다** — R11-2(위치·넘침·
                #    중앙)·R11-3(두 줄)·R11-4(색)이 전부 안 돌았고, 실측으로 18프레임이
                #    「통과」인데 **잰 자막이 0장**이었다. 통과와 «안 본 것»이 겉으로 같다.
                #    아래 `_bug` 갈래가 띠 검사만 건너뛰고 자막 검사로 내려간다.
                if _bug:
                    pass
                else:
                    fails.append(f"R11-6 고정 제목 없음: {p} — 자막(y{b0}~{b1})만 있다. 본문 컷 "
                                 f"**전부**에 meta.title 이 상단에 붙어야 한다. 중간에 "
                                 f"들어온 시청자에게 이게 유일한 「지금 뭘 보나」다 (2026-08-17)")
                    continue
            else:
                if p in silent_frames:
                    continue              # 무대사 컷 — 제목만 있는 게 규격이다 (ADR-0323)
                fails.append(f"R11-2 자막 없음: {p} — 상단(y{b0}~{b1})만 있고 자막 박스가 없다")
                continue
            # 🔴 코너 버그 편만 여기로 내려온다 — 덩어리 하나가 **자막**이라 아직 볼 게
            #    남았다 (2026-09-05 · ADR-0323). 옛 판은 이 `continue` 가 무조건이라
            #    자막 검사가 통째로 안 돌았고, 게이트가 «통과 · 잰 자막 0장»을 냈다.
            if not _bug:
                continue
        # 🔴 **연구 프레임은 형식과 무관하게 셋이다** (2026-08-23 · ADR-0046).
        #    옛 주석은 «덩어리 수는 그대로 셋이라 R11-5 는 손대지 않는다»였는데,
        #    그건 연구 카드가 F3 전용이라 want 가 이미 3 이던 때 이야기다. 드라마는
        #    want=2 라, 카드가 낀 프레임이 «되살아난 말풍선»으로 오인돼 막혔다.
        # 🔴 티저 프레임도 셋이다 (2026-08-24 · ADR-0048 §3) — 제목 + **빈 칸 판** + 자막.
        #    F3(want=3)에 티저가 겹치면 넷이 된다: 제목 + 티저 + 리스트 판 + 자막.
        # 🔴 코너 버그 편은 제목 띠가 없어 연구 프레임도 **둘**이다 — [카드/흉상, 자막]
        #    (2026-09-07 · ADR-0343 D5). 코너 버그(ADR-0314)와 연구 프레임이 한 편에서 만난 건
        #    「그말이안나와」가 처음이라, 그 전엔 이 조합을 아무도 안 잰 상태였다.
        _rc_bug = _bug and p in rcard_frames
        _base = (2 if _rc_bug else 3) if p in rcard_frames \
            else _frame_want(p) + (1 if p in tease_frames else 0)
        _want = _base + 1 if p in badge_frames else _base
        if len(bands) != _want:
            allowed = ("제목(위) + 연구 티저(빈 칸) + 리스트 판 + 자막 넷" if _base == 4
                       else "제목(위) + 연구 티저(빈 칸) + 자막(아래) 셋" if p in tease_frames
                       else "제목(위) + 리스트 판(가운데) + 자막(아래) 셋" if _base == 3
                       else ("흉상(라벨 포함 한 덩어리) + 자막(아래) 둘" if p in bust_frames
                             else "연구 카드(가운데) + 자막(아래) 둘") if _rc_bug
                       else "제목(위) + 자막(아래) 둘뿐")
            extra = ("" if _base >= 3 else
                     " 리스트 판은 F3 전용이다 — meta.format 을 확인하라.")
            fails.append(f"R11-5 오버레이 덩어리가 {len(bands)}개: {p} "
                         f"{' · '.join(f'y{b}~{e}' for b, e in bands)} — 허용된 건 "
                         f"**{allowed}**이다.{extra} 말풍선·캐릭터 스티커·해설 프레임이 "
                         f"되살아났는지 확인 (REEL-GRAMMAR §5)")
            continue

        # ── R11-6. 고정 제목 띠 ─────────────────────────────────────────────
        _tease_band = None                     # 🔴 프레임마다 리셋 — 안 하면 앞 프레임 값이 샌다
        if p in badge_frames and len(bands) == _base + 1:
            bands = bands[:-2] + [bands[-1]]   # 배지 덩어리(끝에서 둘째)는 아래 검사에서 뺀다

        # ── 연구 티저 (2026-08-24 · ADR-0048 §3) ────────────────────────────
        # 🔴 **상수 밴드를 새로 만들지 않는다.** 이 파일이 ADR-0046 때 배운 것이 그거다
        #    (위 R11-7 주석): 규칙의 뜻은 «겹치지 않는다»이지 «y1366 이하»가 아니었고,
        #    CSS 를 옮기자 멀쩡한 프레임이 막혔다. 티저도 뜻대로 잰다 —
        #    **제목 띠 아래**에서 시작하고 **자막 윗변**을 안 넘으면 된다.
        #    CSS(`.tease{top:18.6%}`)를 옮겨도 이 검사는 안 깨진다.
        if p in tease_frames and len(bands) >= 3:
            (_ty0, _ty1), (_qy0, _qy1) = bands[0], bands[1]
            _capy0 = bands[-1][0]
            if _qy0 <= _ty1 or _qy1 >= _capy0:
                fails.append(f"R11-7 연구 티저 위치: {p} y{_qy0}~{_qy1} — 제목 띠 아랫변"
                             f"(y{_ty1})과 자막 윗변(y{_capy0}) 사이에 앉아야 한다. "
                             f"티저는 «답이 들어갈 빈 칸»이라 화면을 뺏으면 안 된다 (ADR-0048 §3)")
                continue
            _tease_band = (_qy0, _qy1)       # R11-11 에서 이 줄만 뺀다 (아래)
            bands = [bands[0]] + bands[2:]   # 아래 검사는 티저를 뺀 나머지로 본다
            _base -= 1
        _mid = None
        if _base == 3:
            (ty0, ty1), (ly0, ly1), (cy0, cy1) = bands
            _mid = (ly0, ly1)
        elif _rc_bug:
            # 코너 버그 + 연구/흉상 — 표지는 이미 덜어 냈고 [가운데, 자막] 만 남았다
            (ly0, ly1), (cy0, cy1) = bands
            ty0 = ty1 = None
            _mid = (ly0, ly1)
        if _mid:
            lxs = np.where(on[ly0:ly1 + 1].any(0))[0]
            lx0, lx1 = int(lxs.min()), int(lxs.max())
            if p in bust_frames:
                # 🔴 **흉상 프레임** (ADR-0343 D5) — 가운데 덩어리는 카드가 아니라 선생님 흉상
                #    (+ 어깨 옆 라벨)이다. 위로는 제목 띠·표지 아래, 아래로는 자막 윗변에서
                #    RC_GAP_MIN 만큼 떨어져야 한다. 연구 자막은 상자 없는 잉크라 두 줄이면
                #    윗변이 흉상 쪽으로 올라오는데, 붙으면 한 덩어리로 읽혀 «자막이 세 줄»로
                #    오진된다(그래서 CSS 가 흉상을 25%→29% 로 올렸다 — `.frame.rc.bust .tchr`).
                #    오른쪽 한계는 연구 카드와 같다(릴스 버튼 열).
                if ly0 < RC_Y[0] or ly1 + RC_GAP_MIN > cy0:
                    fails.append(f"R11-7 흉상 위치: {p} y{ly0}~{ly1} — 위로는 y{RC_Y[0]} 아래, "
                                 f"아래로는 자막 윗변(y{cy0})에서 {RC_GAP_MIN}px 이상 떨어져야 한다 "
                                 f"(판 없는 흉상 갈래 · ADR-0343 D5 · brand/reel-frame.css .frame.rc.bust)")
                elif lx1 > RC_X_MAX:
                    fails.append(f"R11-7 흉상 폭: {p} x{lx0}~{lx1} — 오른쪽 한계는 x{RC_X_MAX} 다")
                elif lx1 < REEL_W * 0.7:
                    fails.append(f"R11-7 흉상이 오른쪽에 없다: {p} 덩어리 x{lx0}~{lx1} — 흉상은 "
                                 f"오른쪽 열(x{int(REEL_W * 0.7)} 너머)에 선다. 라벨만 남고 선생님이 "
                                 f"빠졌거나 자리가 옮겨졌다 (brand/reel-frame.css .frame.rc.bust .tchr)")
            elif p in rcard_frames:
                # 연구 카드(위)와 선생님(아래·오른쪽)이 한 덩어리다. 위로는 제목 띠를
                # 침범하지 않고, 아래로는 자막 윗변을 넘지 않는 것만 본다.
                # 🔴 아래 한계는 **상수가 아니라 그 프레임의 자막 윗변**이다 (2026-08-23).
                #    RC_Y[1]=1366 은 선생님·칠판을 가운데로 올리기 전 값이라, CSS 재조정
                #    (2026-08-23 「선생님 중앙으로, 자막은 더 밑에」)을 안 따라가 있었다.
                #    실측: 카드 덩어리 y374~1487 · 자막 y1536 — 겹치지 않는데도 막혔다.
                #    규칙의 뜻은 «겹치지 않는다»이지 «1366 이하»가 아니므로 뜻대로 잰다.
                if ly0 < RC_Y[0] or ly1 >= cy0:
                    fails.append(f"R11-7 연구 카드 위치: {p} y{ly0}~{ly1} — 위로는 "
                                 f"y{RC_Y[0]} 아래, 아래로는 자막 윗변(y{cy0})을 안 넘어야 한다 "
                                 f"(카드 + 연구 선생님 · ADR-0043)")
                elif lx1 > RC_X_MAX:
                    fails.append(f"R11-7 연구 카드 폭: {p} x{lx0}~{lx1} — 오른쪽 한계는 "
                                 f"x{RC_X_MAX} 다. 선생님이 릴스 버튼 열로 밀려났다")
                # 🔴 **여기서 `continue` 하지 않는다** (2026-08-24). 옛 코드는 연구 프레임의
                #    가운데 덩어리만 보고 빠져나가 **자막 검사를 통째로 건너뛰었다** —
                #    R11-2(자막 없음)·R11-3(두 줄)·R11-4(색)·R11-11(강조) 전부.
                #    실측: 마트편 연구 자막 다섯 줄이 두 줄로 꺾였는데 게이트가 «통과»를 냈다.
                #    연구 구간은 설명이라 자막이 제일 긴 자리인데 하필 거기만 안 보고 있었다.
            # 🔴 연구 프레임은 리스트 판 검사를 안 받는다 — 가운데 덩어리가 판이 아니라
            #    연구 카드다. 하지만 아래 **제목·자막 검사는 받는다** (위 주석).
            elif ly0 < LST_Y[0] or ly1 > LST_Y[1]:
                fails.append(f"R11-7 리스트 판 위치: {p} y{ly0}~{ly1} — 규격은 y{LST_Y[0]}~{LST_Y[1]}. "
                             f"제목·자막과 겹치지 않는 창이다. 항목이 5개를 넘었는지 확인하라 "
                             f"(check-storyboard.py LIST_MAX)")
                continue
            elif lx0 < LST_X[0] - CAP_TOL or lx1 > LST_X[1] + CAP_TOL:
                fails.append(f"R11-7 리스트 판 폭: {p} x{lx0}~{lx1} — 규격은 x{LST_X[0]}~{LST_X[1]}. "
                             f"오른쪽 ~14%는 인스타 버튼 열이 덮는다")
                continue
        elif _bug and not _rc_bug:
            # 🔴 코너 버그 편 — 표지는 R11-17 이 이미 봤고 `on` 에서 빠졌다. 남은 덩어리는
            #    자막 하나이므로 **띠 검사(R11-6·R11-10)를 건너뛰고 자막 검사로 내려간다.**
            (cy0, cy1) = bands[-1]
            ty0 = ty1 = None
        else:
            (ty0, ty1), (cy0, cy1) = bands

        if ty0 is None:
            txs = None
        else:
            txs = np.where(on[ty0:ty1 + 1].any(0))[0]
        if txs is None:
            tx0 = tx1 = None
        else:
            tx0, tx1 = int(txs.min()), int(txs.max())
        if ty0 is not None and ty0 > CAP_TOL:
            fails.append(f"R11-6 제목 띠가 맨 위에 안 붙었다: {p} 윗변 y{ty0} — 띠는 y0 에서 시작한다")
            continue
        # 🔴 R11-10 — 제목 «글자»가 인스타 상단 안전선(200px) 아래인가 (2026-08-18 신설).
        #    띠 두께(R11-6)만 재면 글자가 어디 있는지 못 본다. 실제로 y80 에 있던 글자가
        #    안전선 위였고, 렌더 게이트는 전부 통과했는데 **앱에서만** 가려졌다.
        # 🔴 **가리기 전**(`_on_raw`)을 본다 (2026-09-05 · ADR-0323). R11-17 이 표지를
        #    `on` 에서 덜어 내므로, 여기서 `on` 을 보면 **표지 글자가 안전선 위로 올라가도
        #    안 보인다** — 이 규칙이 막으려던 바로 그 사고(앱에서만 가려짐)가 표지에서
        #    되살아난다. 표지도 화면 위쪽에 사는 글자라 같은 규칙의 대상이다.
        white = _on_raw[:TTL_Y[1] + 1] & (a[:TTL_Y[1] + 1, :, 0] > 200) & \
                (a[:TTL_Y[1] + 1, :, 1] > 200) & (a[:TTL_Y[1] + 1, :, 2] > 200)
        wrows = np.where(white.sum(axis=1) > 3)[0]
        if len(wrows) and int(wrows.min()) < TTL_SAFE_TOP:
            fails.append(f"R11-10 제목 글자가 상단 안전선 위다: {p} 글자 윗변 y{int(wrows.min())} — "
                         f"인스타 릴스는 위 {TTL_SAFE_TOP}px 를 UI 가 덮는다. "
                         f"brand/reel-frame.css `.ttl` 의 padding-top 을 키워라")
        # 🔴 R11-11 — 자막 강조가 «자막 밴드 안»에 있는가 (2026-08-18 · ADR-0034 ④).
        #    강조는 색만 바뀌므로 알파 검사(R11-1~5)에 안 걸린다. 밴드 밖에 코랄이 찍혔다면
        #    자막이 두 줄이 됐거나 넘친 것이고, 그건 T11 이 지키는 값이 깨진 것이다.
        #    🔴 코랄은 브랜드 주색이라 **장면 그림에도 있다** — 그래서 «불투명 오버레이
        #    픽셀»(on)로 한정한다. 장면은 오버레이가 아니라 배경이므로 걸리지 않는다.
        emph = on & (np.abs(a[:, :, 0].astype(int) - EMPH_RGB[0]) < EMPH_TOL) \
                  & (np.abs(a[:, :, 1].astype(int) - EMPH_RGB[1]) < EMPH_TOL) \
                  & (np.abs(a[:, :, 2].astype(int) - EMPH_RGB[2]) < EMPH_TOL)
        # 🔴 리스트 판(.lst)의 «지금 항목»(.now)도 코랄이다 — 판 영역을 빼지 않으면
        #    F3 프레임 전부가 오탐된다 (2026-08-21 실측: 이 검사와 F3 판이 만난 첫 실전.
        #    2026-08-18 도입 당시 SC·드라마에서만 굴러 충돌이 안 드러났다).
        emph[LST_Y[0]:LST_Y[1] + 1, :] = False
        # 🔴 연구 배지의 숫자도 코랄(<b>)이다 — 배지 프레임에서는 배지 존(자막 밴드 바로
        #    위 ~ CAP_TOP_MIN)을 뺀다 (2026-08-21 실측: «268» y1311~1333 이 8px 걸렸다).
        if p in badge_frames:
            emph[CAP_TOP_MIN:_CAP_BOTTOM - CAP_H_MAX + 1, :] = False   # 연기 자막 밴드 위
        # 🔴 연구 티저의 «?» 도 코랄이다 (2026-08-24 · ADR-0048 §3) — 세 번째로 같은 자리다
        #    (리스트 판 `.now` · 연구 배지 숫자 · 이제 티저). 상수 밴드가 아니라 **이 프레임에서
        #    실제로 잰 티저 줄**을 뺀다 — CSS 를 옮겨도 안 깨진다.
        #    «?» 를 다른 색으로 칠해 피하는 길도 있었지만, 코랄이라서 «여기 답이 들어온다»로
        #    읽힌다. 나중에 카드가 같은 코랄로 숫자를 채우는 게 이 장치의 전부다.
        if _tease_band:
            emph[_tease_band[0]:_tease_band[1] + 1, :] = False
        # 🔴 **제목 띠도 뺀다** (2026-08-24 · ADR-0049). 제목 앞줄이 금색(`#F5C542`)이 되면서
        #    그 글자의 **안티에일리어싱 가장자리**가 코랄 판정 범위에 들어간다 —
        #    실측 (192,154,57): R191~255 · G67~157 · B36~126 안이다. 16개 프레임이 그걸로 막혔다.
        #    리스트 판 `.now` · 연구 배지 · 연구 티저에 이은 **네 번째** 자리다.
        #    상수가 아니라 **이 프레임에서 실제로 잰 제목 띠**를 뺀다(bands[0]) — CSS 를 옮겨도 안 깨진다.
        if bands:
            emph[bands[0][0]:bands[0][1] + 1, :] = False
        # 🔴 **연구 카드에도 코랄이 있다** — 저널 점(`.jr b`)·수치(`.bar .vl` #D65A34)·
        #    강조 행(`.rw.hi .n`). 카드는 자막 «위»에 통째로 있으므로 자막 밴드 위를
        #    전부 뺀다 (2026-08-24 실측: y574~584 의 저널 점이 여섯 프레임을 반려시켰다).
        #    🔴 병합에서 이 블록만 사라졌었다 (2026-08-25 실측 — brTitle·TTL_Y2_MAX 에 이어
        #    «쓰는 쪽과 정의가 갈라지는» 세 번째 자리. 연구 프레임 11장이 y594 저널 점으로 막혔다).
        #    🔴 원본은 `04` 세션의 `feat/reel-continue` (ab53d77) 다 — 여기로 옮겨 심었고,
        #    #16 머지로 main 에 자리잡았다. 막대 차오름 프레임(ADR-0065)도 `rcard_frames`
        #    에 있어 같이 면제된다: 막대 자체가 코랄이라 없으면 세 장이 통째로 반려된다(실측).
        if p in rcard_frames:
            emph[0:_CAP_BOTTOM_RC - _CAP_H_MAX_RC, :] = False
        erows = np.where(emph.sum(axis=1) > 2)[0]
        if len(erows):
            elo, ehi = int(erows.min()), int(erows.max())
            band_top = _CAP_BOTTOM - CAP_H_MAX
            if elo < band_top or ehi > _CAP_BOTTOM + CAP_TOL:
                fails.append(f"R11-11 강조 픽셀이 자막 밴드 밖이다: {p} y{elo}~{ehi} "
                             f"(밴드 y{band_top}~{_CAP_BOTTOM}) — 자막이 두 줄이 됐거나 "
                             f"넘쳤다. 폭 상한(check-storyboard CAP_WIDTH_VOICED)을 보라")

        if ty1 is not None and ty1 > _ttl_max:
            fails.append(f"R11-6 제목 띠가 규격보다 두껍다: {p} y{ty0}~{ty1} — 이 편은 제목이 "
                         f"{'두' if _ttl2 else '한'} 줄이라 상한이 {_ttl_max} 다. 원인은 둘 중 "
                         f"하나다: ① 제목 줄이 하나 더 꺾였다 (check-storyboard.py "
                         f"TITLE_MAX{'_2' if _ttl2 else ''} 로 글자수를 줄여라) ② 띠에 **닿는** "
                         f"다른 요소가 생겼다 — 떨어져 있으면 R11-5 가 잡지만 닿으면 여기로 온다")
            continue
        # 🔴 폭 100% 검사가 「규칙이 조용히 삼켜졌나」를 잡는 자리다. 2026-08-17 에 CSS 주석
        #    오류로 스크림 규칙이 통째로 사라졌는데 게이트가 통과를 냈다 — 그때는 게이트가
        #    상단에서 **잉크(글자)만** 봤기 때문이다. 띠는 배경까지 보므로 그 사고가 재발하지 않는다.
        if tx0 is not None and (tx0 > CAP_TOL or tx1 < REEL_W - 1 - CAP_TOL):
            fails.append(f"R11-6 제목 띠가 폭을 안 채웠다: {p} x{tx0}~{tx1} — 띠는 x0~{REEL_W - 1} 이다. "
                         f"`.ttl` 규칙이 CSS 오류로 삼켜졌는지 확인하라 (reel-frame.css)")
            continue
        tin = (np.empty((0, 0, 3), dtype=a.dtype) if ty0 is None
               else a[ty0 + 12:ty1 - 12, 40:REEL_W - 40, :3])
        if tin.size:
            tc, tn = np.unique(tin.reshape(-1, 3), axis=0, return_counts=True)
            tfill = tuple(int(v) for v in tc[tn.argmax()])
            if tfill != TTL_BG:
                fails.append(f"R11-6 제목 띠 색: {p} 채움색 {tfill} ≠ 규격 {TTL_BG} "
                             f"— 자막과 같은 잉크색이어야 한다 (reel-frame.css --reel-ttl-bg)")
                continue

        # ── 이하 자막 — 아래 덩어리만 본다
        # 🔴 연구 배지(evbadge · T3 2026-08-21)는 자막 위 pill 인데 갭이 좁아 자막과
        #    한 덩어리로 병합돼 잡힌다 (첫 실물 렌더 실측: f-9 h=133 오탐 — 배지 상단부터
        #    쟀다). 덩어리 안을 행 갭(≥4px)으로 나눠 **맨 아래 블록만** 자막으로 잰다.
        #    배지 자체의 픽셀 규격은 표본이 없어 아직 안 잰다 — 게시 실측 후 정한다.
        # 🔴 **연구 프레임에서는 이 잘라내기를 안 한다** (2026-09-02 · ADR-0160).
        #    연구 자막은 형광펜 상자가 없는 **잉크**라 줄 사이가 뜬다. 그래서 위 규칙이
        #    «배지»가 아니라 **자기 윗줄**을 잘라내고, 두 줄·세 줄 자막이 언제나 «한 줄»로
        #    잡혔다 — `CAP_H_MAX_RC` 가 **한 번도 걸릴 수 없는 가드**였다(실측: 세 줄 자막의
        #    게이트 측정 높이가 51px, 한 줄 규격 안). 안 걸리는 가드는 없는 가드보다 나쁘다.
        #    🔴 연기 자막(`:not(.rc)`)에서는 **그대로 둔다.** 거기는 형광펜 상자가 줄마다
        #    붙어 나오는 자리라 갭이 곧 «배지»고, 한국어 편 전부가 그 판정 위에 서 있다 —
        #    이 태스크의 회귀 0 은 거기까지다. 배지가 얹힌 연구 프레임도 그대로 둔다
        #    (거기선 진짜 배지를 잘라내야 한다).
        #    🔴 한국어 연구 자막은 이 변경에 **닿지 않는다** — 레포의 한국어 연구 자막
        #    34줄이 전부 한 줄이라(최대 가중폭 13.10) 잘라낼 갭 자체가 없다.
        _strip_badge = (p in badge_frames) or (p not in rcard_frames)
        if _strip_badge:
            _rows = on[cy0:cy1 + 1].any(axis=1)
            _i = len(_rows) - 1
            while _i >= 0 and _rows[_i]:
                _i -= 1                  # 아래(자막) 블록을 지나
            _j = _i
            while _j >= 0 and not _rows[_j]:
                _j -= 1                  # 갭을 지나
            if _j >= 0 and (_i - _j) >= 4:   # 갭 위에 다른 블록(배지)이 실제로 있으면
                cy0 = cy0 + _i + 1
        cxs = np.where(on[cy0:cy1 + 1].any(0))[0]
        y0, y1, x0, x1 = cy0, cy1, int(cxs.min()), int(cxs.max())

        # R11-2. 그려진 것이 자막 박스 **하나뿐**인가.
        #        말풍선(상단 9%)·스크림(하단 46%)·캐릭터 스티커(우하단)가 있으면 여기서 터진다.
        #
        # 🔴 박스가 글자를 감싸게 되면서(2026-08-16) **폭이 가변**이 됐다. 그래서 x 범위만 보면
        #    게이트가 헐거워진다 — 자막이 왼쪽으로 치우쳐도 「범위 안」이라 통과한다.
        #    **중앙 정렬**을 같이 봐야 위치가 고정된다.
        cx, h = (x0 + x1) / 2, y1 - y0 + 1
        centered = abs(cx - REEL_W / 2) <= CAP_TOL
        in_safe = x0 >= CAP_X[0] - CAP_TOL and x1 <= CAP_X[1] + CAP_TOL

        # 🔴 판정 **순서**가 곧 진단의 정확도다 (셋 다 실측으로 순서가 정해졌다):
        #   ① 세로 경계 — 자막은 아무리 길어져도 아랫변이 고정이고 위로만 자란다.
        #      상단 말풍선은 좌우 대칭이라 중앙 판정을 통과해버리므로 **여기서** 걸러야 한다.
        #   ② 안전폭 — 공백 없이 넘친 자막은 **오른쪽으로만** 삐져나가 중심이 밀린다.
        #      중앙을 먼저 보면 「넘침」이 「밖 요소」로 오진된다.
        #   ③ 중앙 — 폭도 세로도 맞는데 치우쳤다면 그건 위치가 틀린 것이다.
        # 🔴 「윗변이 CAP_TOP_MIN 아래인가」는 이제 R11-5(중간 지대)가 본다 — 여기 남겨두면
        #    같은 위반을 두 곳에서 판정하게 되고, 진단 메시지가 갈린다.
        _cap_bottom = _CAP_BOTTOM_RC if p in rcard_frames else _CAP_BOTTOM
        if abs(y1 - _cap_bottom) > CAP_TOL:
            fails.append(
                f"R11-2 자막 위치: {p} 아래 덩어리가 y{y0}~{y1} — 자막 박스 아랫변은 y{_cap_bottom} "
                f"고정이다 (±{CAP_TOL}). 더 내려갔으면 **자막 밑에 다른 게 그려진 것**이다 "
                f"(캐릭터 스티커·워터마크). 인스타 UI 가 하단 18%를 덮으므로 못 옮긴다 (REEL-GRAMMAR §5)")
            continue
        if not in_safe:
            fails.append(f"R11-2 자막 넘침: {p} 박스가 x{x0}~{x1} — 안전폭은 "
                         f"x{CAP_X[0]}~{CAP_X[1]} 이다. 공백 없이 긴 자막은 줄바꿈이 아니라 "
                         f"오른쪽으로 삐져나간다. 글자수를 줄여라 (check-storyboard.py CAP_MAX)")
            continue
        if not centered:
            fails.append(
                f"R11-2 자막 밖 요소: {p} 박스 중심이 x{cx:.0f} — 가로 중앙(x{REEL_W // 2})이어야 "
                f"한다 (±{CAP_TOL}). 자막은 길이에 따라 폭이 변하지만 **중심은 안 변한다**")
            continue

        # R11-3. 위치·폭은 맞다 — 이제 두 줄로 자랐는지 본다 (공백이 있으면 이쪽으로 터진다)
        _h1 = _CAP_H1_RC if p in rcard_frames else _CAP_H1
        _hmax = _CAP_H_MAX_RC if p in rcard_frames else CAP_H_MAX
        if h > _hmax:
            fails.append(f"R11-3 자막 줄바꿈: {p} 박스 높이 {h}px — 한 줄은 {_h1}px 다 "
                         f"(글자수를 줄여라 · check-storyboard.py CAP_MAX)")
        elif abs(h - _h1) > CAP_TOL:
            warns.append(f"R11-3 박스 높이 {h}px ({p}) — 규격 {_h1}px 와 다르다. "
                         f"reel-frame.css 의 .cap 을 고쳤다면 이 스크립트 상수도 같이 고칠 것")

        # R11-4. T11 v2 — 잉크가 «흰 채움 + 잉크색 외곽선» 두 색인가 (2026-08-19).
        #    박스 시절엔 채움색 1종을 봤다. 텍스트+외곽선에서는 자막 잉크의 두 축을 본다:
        #    밝은 채움(흰 글자)과 어두운 스트로크(#17131F)가 **둘 다 충분히** 있어야 한다.
        #    한쪽이 없으면 스트로크가 CSS 오류로 삼켜졌거나(흰 글자만 → 밝은 장면에서 안 읽힘)
        #    채움이 사라진 것이다.
        seg = a[y0:y1 + 1]
        seg_on = on[y0:y1 + 1]
        ink = seg[seg_on][:, :3].astype(int)
        if len(ink):
            # 🔴 **«세 채널이 다 밝은 것»만 세면 금색 자막을 0% 로 읽는다** (2026-09-23 ·
            #    같은 날 세 번째로 나온 같은 병 — R11-21 과 내 실측이 앞의 둘이다).
            #    `meta.capStyle: "gold"` 인 편(속마음 극장 계열)은 채움이 크림·금색이라
            #    파랑 채널이 200 을 못 넘는다. 실물은 글자가 선명한데 「채움이 없다」로 반려됐다.
            #    👉 보는 것은 «흰가»가 아니라 **«밝은 획인가»** 다 — 제일 밝은 채널로 센다.
            white_r = ((ink.max(axis=1) > 200)).mean()
            dark_r = ((np.abs(ink - np.array(CAP_BG)) < 40).all(axis=1)).mean()
            if white_r < 0.10:
                fails.append(f"R11-4 자막 채움(흰 글자)이 없다: {p} 밝은 픽셀 {white_r:.0%} — "
                             f"reel-frame.css .cap 의 color 가 삼켜졌는지 확인")
            elif dark_r < 0.10:
                fails.append(f"R11-4 자막 외곽선이 없다: {p} 잉크색 픽셀 {dark_r:.0%} — "
                             f"-webkit-text-stroke 가 삼켜지면 밝은 장면에서 자막이 안 읽힌다 (T11 v2)")
        caps += 1

    return layout_fails + fails, warns, caps


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--reel", action="store_true",
                    help="릴스 프레임(frames/f-*.png)을 자막 1종 규격으로 검수한다 (T11)")
    ap.add_argument("--quiet", action="store_true")
    # 🔴 피드에 안 들어가는 판은 규격이 다르다 (2026-08-24 · ADR-0058 · DM 자산 A4).
    #    상수를 느슨하게 푸는 대신 **부르는 쪽이 기대치를 말하게** 한다 — 기본값은 그대로라
    #    카드뉴스는 지금까지와 똑같이 1080×1350 으로 판정된다.
    ap.add_argument("--canvas", metavar="WxH",
                    help="기대 캔버스 (기본 1080x1350). 예: --canvas 1080x1527")
    a = ap.parse_args()
    if not os.path.isdir(a.folder):
        sys.exit(2)
    if a.canvas:
        global CANVAS_W, CANVAS_H
        try:
            w, h = (int(x) for x in a.canvas.lower().split("x"))
        except ValueError:
            sys.exit(f"❌ --canvas 형식은 WxH 다: {a.canvas!r}")
        CANVAS_W, CANVAS_H = w, h

    name = os.path.basename(a.folder.rstrip("/"))

    if a.reel:
        fails, warns, caps = check_reel(a.folder)
        if fails:
            print(f"❌ 릴스 프레임 검수 실패 — {name} ({len(fails)}건)")
            for f in fails:
                print(f"   {f}")
        elif not a.quiet:
            print(f"✅ 릴스 프레임 검수 통과 — {name} (자막 {caps}장 · 전부 1종)")
        if not a.quiet:
            for w in warns:
                print(f"   ⚠️  {w}")
            print("   👤 픽셀로 못 보는 것 — 클립 안에 구워진 자막(Kling 산출물 결함)은 "
                  "scripts/analyze-reel.sh 로 완성본에서 확인")
        return 1 if fails else 0

    fails, warns, bgs = check(a.folder)

    if fails:
        print(f"❌ 렌더 검수 실패 — {name} ({len(fails)}건)")
        for f in fails:
            print(f"   {f}")
    elif not a.quiet:
        print(f"✅ 렌더 검수 통과 — {name} ({len(bgs)}장)")

    if not a.quiet:
        for w in warns:
            print(f"   ⚠️  {w}")
        print("   👤 픽셀로 못 보는 것 — 글자 잘림 · 배우 외형(머리·복장)은 눈으로 확인")

    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
