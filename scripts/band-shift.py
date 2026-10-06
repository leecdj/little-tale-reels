#!/usr/bin/env python3
"""제목 띠가 머리를 깎는 컷을 **얼마나 내려야 하나** — 클립의 쓰는 창에서 잰다 (ADR-0305).

🔴 왜 생겼나 (2026-09-05 사용자 「제목 규격을 유지해야 하는데 그러다 보니 우리가 뽑은
   사진이나 영상이 상단에서 얼굴이 잘리는 경우가 많아」).

   막을 규칙은 **이미 있었다** — `R11-13`([ADR-0153](../docs/decisions/_archive/0153-title-band-481-and-crown-window.md)):
   「정수리가 띠 아랫변(y481) 위면 반려」. 내릴 손잡이도 있었다 — `cuts[].shiftY`
   (`compose-reel-v2.sh` · 클립을 다시 안 굽고 합성에서만 민다 · 0원).

   그런데 **둘 다 안 돌았다.**
     · 게이트는 `check-render.py` 가 `if fmt == "F3"` 안에서만 불러서 F1·F2 편은
       한 번도 안 봤다 — 실측 재고 15편 중 11편이 위반, 그중 F1·F2 8편은 수용 파일 0개.
     · 손잡이는 **사람이 손으로 적는 숫자**라 2026-08-24 이후 한 편도 안 적혔다.
       CLAUDE.md 가 여러 번 적은 그 병이다 — 「적게 만들면 안 적는다」.

   👉 그래서 **재는 일을 기계가 한다.** 사람이 안 적어도 합성이 스스로 내린다
      (2026-09-05 사용자 확정 「자동으로 내리고 기록한다」).

🔴 **장면이 아니라 클립의 «쓰는 창»을 잰다.** `R11-13` 은 그림 단계에서 `scenes/cut{n}.png`
   를 보고 멈춘다(클립을 태우기 전에 잡는 게 싸다). 이 스크립트는 그 뒤 단계다 —
   Kling 이 카메라를 움직이면 **화면에 나가는 정수리가 그림과 다르다.** 실측
   (2026-09-02-내가하려고했는데):

       컷2  그림 y532  →  쓰는 창 y586   (그림만 보면 «걸림», 실물은 멀쩡)
       컷4  그림 y129  →  쓰는 창 y129   (둘 다 걸림)

   창은 언제나 클립의 **꼬리**다 — `compose-reel-v2.sh` 가 `SS = 클립길이 − 컷길이`
   로 붙인다([ADR-0253](../docs/decisions/_archive/0253-the-still-gate-was-measuring-a-window-that-never-ships.md)
   가 `clipFrom` 을 걷어낸 그 자리다). `--all` 도 같은 산식을 쓴다.

🔴 **못 잡는 것을 적어 둔다** — 검출기는 «밀리의 주황 머리»만 본다. 부모의 갈색 머리는
   마룻바닥·나무 식탁·황마 러그와 같은 대역이라(ADR-0153 이 인서트 오탐으로 적어 둔 그
   문제) 넓히면 게이트가 안 믿기게 된다. 그래서 **부모 머리가 깎이는 컷은 이 기계가
   못 잡는다** — 사람이 본다. 실측 사례: 2026-09-02-내가하려고했는데 컷1(3초 지점).

사용법:
    # 합성기가 부르는 자리 — 창을 합성기가 정해 넘긴다(산식이 갈릴 자리를 안 만든다)
    python3 scripts/band-shift.py <편폴더> --cut 0 --ss 3.65 --sec 1.38

    # 사람이 편 전체를 훑는 자리 — 창은 꼬리 산식으로 스스로 잡는다
    python3 scripts/band-shift.py <편폴더> --all

종료 코드: 0 = 쟀다(값은 stdout) · 2 = 볼 것이 없다(클립·numpy 없음)
"""
import argparse
import glob
import importlib.util
import json
import os
import subprocess
import sys
import tempfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _clip_path import clip_path                    # noqa: E402  (클립 이름은 한 곳 — ADR-0135)
from _reel_cuts import is_rc_cut                    # noqa: E402  (rc 컷 판정도 한 곳 — 2026-08-29)


def _reexec_if_needed():
    """🔴 **이 기계에는 파이썬이 여럿이고 PIL 은 그중 하나에만 있다** (check-render.py 와 같은 이유).

    합성기가 이 스크립트를 부르는데 여기서 조용히 죽으면 **띠가 머리를 깎은 채로 합성이
    끝난다** — 실패가 아니라 헛도는 그 자리다(CLAUDE.md §9). 그래서 가진 인터프리터를
    찾아 자신을 다시 실행한다.
    """
    try:
        import numpy  # noqa: F401
        from PIL import Image  # noqa: F401
        return
    except ImportError:
        pass
    if os.environ.get("_LT_REEXEC") == "1":
        return
    cands = [q for pat in ("~/*conda*/bin/python3", "~/opt/*conda*/bin/python3",
                           "/opt/*conda*/bin/python3")
             for q in sorted(glob.glob(os.path.expanduser(pat)))] + \
            ["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
    for py in cands:
        if not os.path.exists(py) or os.path.realpath(py) == os.path.realpath(sys.executable):
            continue
        if subprocess.run([py, "-c", "import numpy, PIL"], capture_output=True).returncode:
            continue
        sys.exit(subprocess.run([py] + sys.argv,
                                env=dict(os.environ, _LT_REEXEC="1")).returncode)


_reexec_if_needed()

# 🔴 **여유 30px 은 «닿지 않는다»의 값이다.** ADR-0153 의 정수리 창 28.2%(y541)는
#    그림 프롬프트에 주는 값이라 여유가 60px 다 — 그림은 지시대로 안 나오니 넉넉해야 한다.
#    여기는 실물을 재서 미는 자리라 여유가 클수록 **아래쪽이 그만큼 더 잘린다.**
#    30px 이면 1080폭 화면에서 머리와 띠 사이에 눈에 보이는 틈이 생긴다(실측 확인).
MARGIN = 30
# 🔴 **«맨 위 주황 화소»는 정수리가 아니다** (2026-09-05 정정 · 재고 실측에서 잡혔다).
#    처음 판은 `check-render.py` R11-13 과 같이 `rows[0]`(맨 위 화소 한 줄)을 썼다.
#    그런데 2026-09-02-옆에서지켜볼때는 **냉장고에 주황 한글 자석 글자**가 붙어 있다 —
#    그 글자의 테두리 화소 **네 개**가 y270 에 있었고, 검출기는 그걸 정수리로 읽어
#    깎이지도 않은 컷을 **241px** 이나 밀었다(컷8 은 벽 모서리 잡티 2화소로 314px).
#    나간 판에 깎임이 0건인 편을 «고치다가» 아래쪽을 그만큼 잘라낸 것이다.
#    실측 대비 — 진짜 머리는 자릿수가 다르다:
#        내가하려고했는데 컷0  덩어리 136,192화소 · 폭 575
#        내가하려고했는데 컷4  덩어리 167,007화소 · 폭 616
#        옆에서지켜볼때  컷1  덩어리      4화소 (자석 테두리)
#        옆에서지켜볼때  컷8  덩어리      2화소 (벽 잡티)
#    👉 «머리는 **덩어리**다» 를 그대로 잰다: 어느 행부터 아래 30행 안에 머리색이
#       2,000화소 이상 쌓이나. 연결성분(scipy)을 안 쓰는 이유는 이 스크립트가 numpy·PIL
#       만 있는 인터프리터로도 다시 실행되기 때문이다(scipy 는 anaconda 에만 있다).
CROWN_WIN, CROWN_PX = 30, 2000
# 🔴 이보다 크게 밀어야 하면 **프레이밍 자체가 틀린 것**이다. 막지는 않는다
#    (2026-09-05 사용자 확정 「자동으로 내리고 기록한다」) — 대신 소리 내어 알린다.
LOUD = 400
FPS = 10          # 창을 훑는 눈금


def _meta_of(folder):
    """편의 `meta` — 코너 버그 갈래인지 가르는 데 쓴다 (2026-09-08)."""
    sj = os.path.join(folder, "storyboard.json")
    if os.path.exists(sj):
        try:
            return json.load(open(sj, encoding="utf-8")).get("meta") or {}
        except (OSError, ValueError):
            pass
    return {}


def _band_bottom(folder):
    """띠 아랫변 — `check-render.py` 의 산식 한 곳에서 가져온다 (ADR-0153 계약 당사자 표).

    🔴 여기서 481 을 다시 적지 않는다. ADR-0153 이 생긴 이유가 바로 «다섯 파일이 같은
       값을 따로 들고 있다가 하나만 올라간» 드리프트였다.
    """
    p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "check-render.py")
    s = importlib.util.spec_from_file_location("_checkrender", p)
    m = importlib.util.module_from_spec(s)
    s.loader.exec_module(m)
    meta = {}
    sj = os.path.join(folder, "storyboard.json")
    if os.path.exists(sj):
        try:
            meta = json.load(open(sj, encoding="utf-8")).get("meta") or {}
        except (OSError, ValueError):
            meta = {}
    # 🔴 **코너 갈래에서는 «밀기»를 안 건다** (2026-09-23 실측 · 사장님 확인).
    #    이 자동 보정은 **전폭 제목 띠**(ADR-0305)를 위한 것이다 — 띠가 머리를 가로로
    #    깎으니 화면을 내려서 피했다. 그런데 코너 버그는 **좌상단 작은 판**이라, 화면을
    #    내리면 «판에 안 닿게» 하는 대신 **장면 전체가 무너진다**:
    #    실측(봐봐 컷4) 398px 을 내리자 엄마 머리가 통째로 잘리고 위에 검은 띠가 남았다.
    #    `BUG_BOTTOM` 을 R11-5 때문에 536 → 600 으로 올리자(간판 잉크가 실제로 y567 이다)
    #    이 보정이 그만큼 세게 걸린 것이고, **그 값은 «잉크 창»이지 «밀 거리»가 아니다.**
    #    👉 코너 편은 0 을 돌려준다. 판이 머리에 살짝 겹치는 것은 R11-13 이 사람에게
    #       보고하고, 고치는 길은 **그 컷 그림을 다시 굽는 것**이지 화면을 미는 게 아니다.
    if getattr(m, "has_bug", None) and m.has_bug(meta):
        return 0, m
    return int(m.ttl_band_bottom(meta)), m


def crown_in_window(clip, ss, sec, mod, _meta=None):
    """창 안에서 **가장 높이 올라온** 정수리 y — 못 찾으면 None.

    🔴 창의 최솟값을 쓴다(평균·첫 프레임이 아니라). 한 프레임이라도 깎이면 사람은 본다.
    """
    import numpy as np
    from PIL import Image
    td = tempfile.mkdtemp(prefix="lt-band-")
    try:
        r = subprocess.run(
            ["ffmpeg", "-v", "error", "-ss", f"{ss:.3f}", "-t", f"{sec:.3f}", "-i", clip,
             "-vf", "scale=1080:1920:force_original_aspect_ratio=increase,"
                    f"crop=1080:1920,fps={FPS}",
             "-y", os.path.join(td, "%03d.png")],
            capture_output=True, stdin=subprocess.DEVNULL)
        if r.returncode:
            return None
        def _crown(a):
            rr, gg, bb = a[:, :, 0], a[:, :, 1], a[:, :, 2]
            # 🔴 검출기는 `check-render.py` 의 상수를 그대로 쓴다 — 게이트와 합성이
            #    다른 자로 재면 「게이트는 통과인데 합성은 민다」가 난다.
            hair = ((rr > mod.HAIR_R) & (gg > mod.HAIR_G[0])
                    & (gg < mod.HAIR_G[1]) & (bb < mod.HAIR_B))
            # 🔴 **코너 버그 편은 «좌상단 표지»뿐이다 — 오른쪽에 선 사람은 못 깎는다**
            #    (2026-09-08). 이 함수는 `ttl_band_bottom()` 이 준 아랫변만 보고 전폭 띠처럼
            #    다뤘다. 실측 사고: 「그말이안나와」 컷1 에서 정수리를 y170 으로 읽고 화면을
            #    **205px 내려** 위에 검은 띠(0x14161B)를 만들었다 — 사용자가 「상단에 바가
            #    생겼다가 사라졌다가 한다」로 잡았다. 그 y170 은 사람이 아니라 3D 의 **따뜻한
            #    크림색 벽**이었고(K96 과 같은 오탐), 설령 사람이었어도 화면 오른쪽이라
            #    좌상단 표지가 못 깎는다. 표지가 덮는 폭 안만 본다.
            # 🔴 **훅 박스 v2 는 전폭 띠다 — 폭 제한을 걷는다** (2026-10-02 · ADR-0607).
            #    위 문단은 «좌상단 표지»를 전제로 오른쪽 520px 밖을 안 봤다. v2 의 띠는
            #    화면을 가로로 **다 덮으므로** 오른쪽에 선 인물도 깎인다. 그 전제를 그대로
            #    두면 이 함수가 **모든 컷을 «잴 것 없음»으로 건너뛴다** — 실측(EP.25 네 컷
            #    전부 ⏭)이고, 그래서 「엄마 어디 가!」 컷에서 눈·이마가 띠에 잘렸다.
            #    🔺 2026-09-08 의 오탐(크림색 벽을 정수리로 읽음)은 **폭이 아니라 색**의
            #       문제였다 — 그 방어는 `_crown` 의 덩어리 판정이 맡고, 여기선 안 겹친다.
            if (str((_meta or {}).get("layout") or "") != "hookbox-v2"
                    and getattr(mod, "has_bug", None) and mod.has_bug(_meta)):
                hair = hair.copy()
                hair[:, getattr(mod, "BUG_RIGHT", 520):] = False
            # 🔴 덩어리를 **찾고**, 그 안에서 진짜 맨 윗줄을 정수리로 삼는다.
            #    창(30행)만 쓰면 창이 정수리보다 최대 30행 위에서 열려 그만큼 더 민다 —
            #    안전한 쪽으로 틀리긴 해도 `R11-13` 이 보고하는 정수리와 값이 갈린다.
            #    게이트와 합성이 같은 수를 말해야 사람이 로그로 판정할 수 있다.
            per = hair.sum(1)
            cum = np.concatenate([[0], np.cumsum(per)])
            for t in range(len(per)):
                if cum[min(t + CROWN_WIN, len(per))] - cum[t] >= CROWN_PX:
                    win = np.where(per[t:t + CROWN_WIN] > 0)[0]
                    return int(t + win[0])
            return None

        tops = []
        for f in sorted(glob.glob(os.path.join(td, "*.png"))):
            a = np.asarray(Image.open(f).convert("RGB")).astype(int)
            got = _crown(a)
            if got is None:
                # 🔴 **어두운 장면에서 머리가 안 잡힌다** (2026-09-05 정정 · 깜깜한방 실측).
                #    `check-render.py` R11-13 은 이 되짚기를 갖고 있는데 여기로 안 옮겼다 —
                #    그래서 밤 편(깜깜한방)의 «머리가 띠에 깎인» 컷을 **0건**이라고 했다.
                #    색 판정은 그대로 두고 **노출만** 올린다(느슨하게 풀면 나무·피부까지 걸린다).
                mx = max(1, int(a.max()))
                if mx < 250:
                    got = _crown(np.clip(a * (255.0 / mx), 0, 255).astype(int))
            if got is not None:
                tops.append(got)
        return min(tops) if tops else None
    finally:
        import shutil
        shutil.rmtree(td, ignore_errors=True)


def shift_for(folder, n, ss, sec, clip=None):
    """(shiftY, 정수리y, 띠아랫변) — 안 밀어도 되면 shiftY 0. 못 재면 (0, None, 띠).

    🔴 `clip` 을 받는 이유: `cuts[].clipTail` 인 컷은 합성기가 **꼬리만 떠서 만든 임시
       파일**을 튼다(`$W/tail-NN.mp4`). 그 컷에서 `clips/cut{n}.mp4` 를 재면 화면에 안
       나가는 구간을 재게 된다 — ADR-0253 이 잡은 그 병을 새 자리에서 되풀이하는 셈이다.
    """
    band, mod = _band_bottom(folder)
    clip = clip or clip_path(folder, n)
    if clip is None:
        return 0, None, band
    top = crown_in_window(clip, ss, sec, mod, _meta_of(folder))
    if top is None:
        return 0, None, band
    # 🔴 **깎일 때만 민다 — 여유가 모자란 것은 깎인 게 아니다.** 문턱은 `R11-13` 과 **같은
    #    부등호**다(`정수리 < 띠 아랫변`). 처음 판은 「띠+여유」를 문턱으로 썼는데, 그러면
    #    정수리 y510(띠 밑이라 멀쩡하다)인 컷이 «1px 내려야 한다»로 걸렸다 — 아래쪽을
    #    1px 잘라 얻을 게 없고, 무엇보다 **게이트와 합성이 다른 자를 쓰게 된다**
    #    (게이트는 통과라는데 합성은 미는 상태 · ADR-0153 이 경고한 드리프트 그 자체).
    #    여유는 «걸린 뒤 얼마나 미나»에만 쓴다.
    if top >= band:
        return 0, top, band
    return (int(band + MARGIN - top), top, band)


def _tail_window(clip, sec):
    """창은 클립의 꼬리다 — `compose-reel-v2.sh` 와 같은 산식 (ADR-0253)."""
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", clip], capture_output=True, text=True)
    try:
        clen = float(out.stdout.strip())
    except ValueError:
        return 0.0
    return max(0.0, clen - sec)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    ap.add_argument("--ss", type=float)
    ap.add_argument("--sec", type=float)
    ap.add_argument("--clip", help="합성기가 실제로 트는 파일 (clipTail 이면 임시 꼬리다)")
    ap.add_argument("--all", action="store_true")
    a = ap.parse_args()
    folder = a.folder.rstrip("/")
    try:
        import numpy  # noqa: F401
        from PIL import Image  # noqa: F401
    except ImportError:
        # 🔴 «못 쟀다»를 «0 이다»로 내보내지 않는다 — 합성기가 그 둘을 구분해야 한다
        #    (CLAUDE.md §9 · 안 터지고 기능만 죽는 자리).
        print("⚠️ numpy/PIL 이 없어 띠 깎임을 못 쟀습니다", file=sys.stderr)
        return 2

    if a.all:
        d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
        hit = 0
        for c in d.get("cuts") or []:
            if c.get("kind") != "scene" or is_rc_cut(c) or not c.get("img"):
                continue
            n, sec = c.get("n"), float(c.get("sec") or 0)
            clip = clip_path(folder, n)
            if clip is None or not sec:
                print(f"  ⏭ 컷{n:<2} 안 쟀다 — 클립이 없다")
                continue
            sy, top, band = shift_for(folder, n, _tail_window(clip, sec), sec)
            if top is None:
                # 🔴 코너 버그 편에서는 «표지가 덮는 폭 안»만 보므로, 대부분의 컷은
                #    여기로 온다 — 그게 정상이다(표지는 좌상단 조각이라 오른쪽 인물을
                #    못 깎는다). 옛 문구(「밀리를 못 찾았다」)는 사람을 헷갈리게 했다.
                _bug = bool(str((_meta_of(folder) or {}).get("series") or "").strip())
                print(f"  ⏭ 컷{n:<2} 안 쟀다 — "
                      + ("좌상단 표지가 덮는 폭 안에 머리가 없다 (표지는 오른쪽 인물을 못 깎는다)"
                         if _bug else "밀리 머리(주황)를 못 찾았다 (부모만 선 컷이면 사람이 본다)"))
            elif sy:
                hit += 1
                print(f"  🔴 컷{n:<2} 정수리 y{top} < 띠 y{band} — **{sy}px 내려야 한다**"
                      + ("  ⚠️ 프레이밍을 다시 보세요" if sy > LOUD else ""))
            else:
                print(f"  ✅ 컷{n:<2} 정수리 y{top} (띠 y{band})")
        print(f"{'🔴' if hit else '✅'} 띠에 깎이는 컷 {hit}개")
        return 0

    if a.cut is None or a.ss is None or a.sec is None:
        print("❌ --cut · --ss · --sec 를 같이 주거나 --all 을 쓰세요", file=sys.stderr)
        return 2
    sy, top, band = shift_for(folder, a.cut, a.ss, a.sec, a.clip)
    # 🔴 stdout 은 **숫자 한 줄**이다 — 합성기가 그대로 읽는다. 설명은 stderr 로.
    print(sy)
    if top is not None and sy:
        print(f"컷{a.cut} 정수리 y{top} < 띠 y{band} — {sy}px 내린다", file=sys.stderr)
    # 🔴 **내린 것을 남긴다** (2026-09-05 사용자 확정 「자동으로 내리고 기록한다」).
    #    자동으로 고치는 기계는 «무엇을 고쳤나»를 안 남기면 다음 사람이 화면과 그림이
    #    왜 다른지 못 찾는다. 파일 계약은 `check-harness.py` CONTRACTS 에 있다.
    if top is not None:
        rec = os.path.join(folder, "clips", ".band-shift.json")
        try:
            cur = json.load(open(rec, encoding="utf-8"))
        except (OSError, ValueError):
            cur = {}
        cur[str(a.cut)] = {"shiftY": sy, "crown": top, "band": band}
        try:
            os.makedirs(os.path.dirname(rec), exist_ok=True)
            json.dump(cur, open(rec, "w", encoding="utf-8"),
                      ensure_ascii=False, indent=2, sort_keys=True)
        except OSError:
            pass          # 기록 실패가 합성을 막지는 않는다 — 화면이 먼저다
    return 0


if __name__ == "__main__":
    sys.exit(main())
