#!/usr/bin/env python3
"""장면 그림 자동 반려 — 생성 직후 **기계가 먼저 거른다**.

왜 생겼나 (2026-08-18 비용 분석):
  F1 마스터에서 그림 28장을 태워 12장만 썼다 — **57%를 버렸다($X)**. 버린 사유를 세어 보니
  절반이 **눈으로도 1초에 보이는 것**이었다: 화면이 두 조각으로 갈림 · 하단에 흰 자막 박스가
  그려짐 · 브리프 문장이 글자로 박힘. 이런 건 사람이 볼 때까지 기다릴 이유가 없다.

🔴 이 검사는 «좋은 그림인가»를 판정하지 않는다. **명백한 결함만** 잡는다 —
   층 2(눈)를 대체하지 않고, 층 2 앞에서 쓰레기를 걸러 왕복을 줄인다 (삽질 방지 규칙 ①).

무엇을 보나 — **하나뿐이다.**
  ① 화면 분할 — 가로로 색이 **뚝 끊기는 경계**가 화면 중간에 있나 (다른 장면이 붙은 것)

🔴 처음엔 셋을 봤다(분할 · 덧그린 흰 박스 · 글자 박힘). 라벨된 두 집합(통과 12 · 반려 10)으로
   재보니 **둘은 분리가 안 됐다**:
     · 덧그린 박스: 오탐 0 문턱에서 검출 **0/10** (통과본에도 밝고 균일한 벽·바닥이 있다)
     · 글자 박힘:   오탐 0 문턱에서 검출 **0/10** (어두운 밤 장면의 잉크가 글자보다 진하다)
   첫 판에는 통과본 12장 중 **8장을 반려**하고 정작 글자 박힌 그림은 통과시켰다 —
   **대리치 게이트는 양방향으로 틀린다.** 지우고 되는 것만 남겼다.
     · 화면 분할: 오탐 0 문턱 **38.9** 에서 검출 **6/10** — 이건 쓴다

사용법:
  python3 scripts/check-scene.py <그림.png> [...]        # 여러 장
  python3 scripts/check-scene.py <폴더>                   # scenes/cut*.png 전부
종료 코드: 0 = 전부 통과 · 1 = 반려 있음
"""

# 🔴 오탐 주의 — **전경 층**(2026-08-20 신설)
#   `scene-prompt.py` 의 DEPTH_BLOCK 이 컷마다 «전경에 선반 모서리·카트 레일을 어둡게 깔아라»를
#   지시한다(영상미 이식). 그 강한 가로선을 이 검사가 **화면 분할**로 읽는다 —
#   마트편 cut4-a(85% 지점 41) · cut7(80% 지점 56)이 그렇게 반려됐고 **둘 다 오탐**이었다.
#   이 문턱(38.9)은 **전경 층이 없던 시절**에 «오탐 0»으로 잡은 값이다. 전제가 바뀌었다.
#
#   👉 반려가 화면 **하단 70% 아래**에서 나면 전경일 가능성이 높다. 눈으로 먼저 본다.
#   👉 제대로 고치려면 라벨 표본을 다시 모아 문턱을 재보정해야 한다 — 아직 안 했다.
#      (make-reel «게이트를 넘어도 되는 자리» 절차로 두 장을 통과시켰다)
import argparse
import glob
import os
import sys

import _needs_img  # noqa: F401  (PIL/numpy 없으면 가진 인터프리터로 재실행)
import numpy as np
from PIL import Image

# 🔴 실측 문턱 (2026-08-18 · 통과 12장 · 반려 10장). 통과본 최댓값 38.82 바로 위에 둔다 —
#    **오탐 0** 이 이 게이트의 전제다. 사람 눈 앞에서 쓰레기만 거르는 게 목적이므로
#    놓치는 것(4/10)은 허용하고 **잘못 반려하는 것은 허용하지 않는다.**
#
# 🔴 **알려진 오탐 한 종류 — «건축선»** (2026-08-19 · 현관 장면에서 처음 났다).
#    그 표본 22장은 전부 **침실**(깜깜한방)이었다. 현관·계단처럼 **바닥 높이가 실제로 바뀌는**
#    장면은 가로선이 장면의 일부다 — parent 1호 컷1 이 「현관 턱」으로 74% 지점 67~75 를 냈고,
#    눈으로는 정상 그림이었다(턱에 앉아 신발을 신는 컷이라 턱이 없으면 장면이 성립하지 않는다).
#    🔴 **마트도 같은 부류다** (2026-08-19 · 시트콤 1화): 선반 밑단·카트 레일·계산대의
#    가로선이 40~59 를 냈다 — 4장 반려 전부 눈으로는 정상이었다. 마트·주방·교실처럼
#    가로 구조물이 많은 무대는 반려가 나오면 «그 선이 가구인가»부터 본다.
#    🔴 **문턱을 낮추지 않는다.** 낮추면 진짜 분할을 놓치고, 그게 이 게이트의 존재 이유다.
#    대신 **사람이 판정한다**: 반려 지점이 «인물이 앉은 턱·계단»이면 통과로 본다.
#    (문턱을 장면 유형별로 가르려면 유형당 통과본 표본이 10장쯤 필요하다 — 지금은 없다.)
SEAM = 38.9


def load(p):
    im = Image.open(p).convert("L")
    return np.asarray(im.resize((256, int(256 * im.height / im.width))), dtype=float)


def seam_score(g):
    """행 평균의 1차 차분 최댓값 — 단, 위아래 10%는 제외(원래 어두운 바닥·천장)."""
    rows = g.mean(axis=1)
    d = np.abs(np.diff(rows))
    a, b = int(len(d) * 0.12), int(len(d) * 0.88)
    return float(d[a:b].max()), int(np.argmax(d[a:b]) + a) / len(d)


def check(path):
    g = load(path)
    s, at = seam_score(g)
    bad = []
    if s > SEAM:
        bad.append(f"화면 분할 의심 — 경계 세기 {s:.0f} (문턱 {SEAM}) · 화면 {at*100:.0f}% 지점")
    return bad, s


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("targets", nargs="+")
    ap.add_argument("--quiet", action="store_true")
    a = ap.parse_args()
    files = []
    for t in a.targets:
        files += sorted(glob.glob(os.path.join(t, "scenes", "cut*.png"))) if os.path.isdir(t) else [t]
    fail = 0
    for f in files:
        bad, s = check(f)
        if bad:
            fail += 1
            print(f"❌ {os.path.basename(f)}")
            for x in bad:
                print(f"     - {x}")
        elif not a.quiet:
            print(f"✓ {os.path.basename(f)}  (경계 {s:.0f}/{SEAM})")
    if fail:
        print(f"\n❌ {fail}/{len(files)} 반려 — 다시 생성하세요. "
              f"🔴 이건 **화면 분할 하나만** 봅니다(오탐 0 문턱). 통과해도 층 2(눈)는 그대로 봐야 합니다")
        return 1
    print(f"✅ {len(files)}장 통과 (기계가 보는 범위에서)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
