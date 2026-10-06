#!/usr/bin/env python3
"""반복 재생 게이트 — **완성본에서** «화면이 되풀이되나»를 잰다 (2026-09-08 신설 · K97).

## 왜 이 자가 필요한가

2026-09-08 에 사용자가 「같은 영상이 반복 재생되잖아」를 **두 번** 짚었다. 파고 보니 «반복»
한 낱말 뒤에 **서로 다른 원인이 셋**이었고, **셋 다 모든 게이트를 통과했다**:

| 어디서 | 무엇이 | 왜 안 걸렸나 |
|---|---|---|
| 한 컷 **안** (줄 경계) | `lineClip:"tail"` 이 줄마다 클립 꼬리를 다시 튼다 | 재는 자가 없다 |
| 컷 **사이** | 흉상 컷 셋이 같은 그림 한 장을 깐다(6.5초) | 재는 자가 없다 |
| 클립 **안** | Kling 이 3초를 «멈춤·되돌아감·두 번 하기»로 채운다 | `check-clip-motion` 은 «정지»만 본다 — 되돌아감·두 번 하기는 움직임이라 통과한다 |

자막 규격·픽셀·화풍·배우·클립 정지 게이트가 전부 초록이었고, 사람이 눈으로 잡았다.
🔴 **이 레포의 원칙이 그 자리를 가리킨다 — 반복되는 지적 = 기계가 없다.** 게다가 첫째
원인은 ADR-0129(2026-08-28)가 **이미 한 번 고친 병**이고 그때 지적도 같은 말이었다.
그래서 사람이 재던 것을 여기에 굳힌다.

## 무엇을 재나 — 셋을 따로 잰다 (처방이 다르기 때문)

1. **줄 경계**(`LINE`) — 한 컷 안에서 줄 i 시작 ↔ 줄 i+1 시작.
   높으면 → `meta.lineClip:"tail"` 을 지운다(S100).
2. **컷 경계**(`CUT`) — 연속한 두 컷의 대표 프레임.
   높으면 → 흉상은 `cuts[].bustBg`, 장면은 구도를 갈라야 한다.
3. **컷 안 되돌아옴**(`BACK`) — 한 컷이 쓰는 창의 시작 ↔ 끝.
   높으면 → `trim-clips.py` 로 창을 옮기거나 클립을 다시 굽는다.

🔴 **정지 컷은 뺀다.** `cuts[].still` 은 «안 움직이는 것이 형식»이라(되감기 «정지») 재면
반드시 1.0 이 나온다 — 재는 것 자체가 틀린 질문이다.

🔴 **문턱은 실측에서 왔다** (2026-09-08 두 편 · 고치기 전후):
    줄 경계   정상 0.58~0.93   /  사고 0.984 · 0.986
    컷 경계   정상 0.00~0.41   /  사고 0.95
  정상과 사고가 자릿수로 갈리므로 문턱을 그 **사이**에 둔다. 애매하면 통과시킨다 —
  거짓 반려는 사람이 게이트를 안 믿게 만든다(A6).

사용법: python3 scripts/check-repeat.py <편폴더> [--json]
"""
import argparse
import io
import json
import os
import pathlib
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _needs_img  # noqa: F401,E402  — PIL/numpy 가진 파이썬으로 자신을 다시 실행한다

import numpy as np                                     # noqa: E402
from PIL import Image                                  # noqa: E402

# ── 문턱 (위 머리글의 실측에서) ──────────────────────────────────────────────
LINE_MAX = 0.97      # 줄 경계 — 이 위면 «줄이 바뀔 때 화면이 되감긴다»
# 🔴 **타임라인은 합성과 같은 프레임 격자로 센다** (2026-09-13 실측). 합성(compose-reel-v2)은 줄 자리를
#    30fps 격자에 올려(`grid`) 잇는데, 여기는 대본의 `sec`(격자 전 합)을 더해 왔다. 줄마다 최대 1/60초씩
#    어긋나 스무 줄 뒤엔 0.05초가 밀렸고, 줄 경계 +0.05초에 찍은 표본이 **아직 앞 줄**에 떨어져
#    「같은 화면(1.000)」으로 멀쩡한 편(동생만좋아하잖아 컷10)을 반려했다. 자막은 실제로 바뀌고 있었다.
FPS = 30
EDGE = 0.08          # 경계에서 이만큼 지나서 찍는다 (2.4프레임 · 격자를 맞춘 뒤의 여유)


def grid(sec):
    """합성과 같은 격자 — `compose-reel-v2.sh` 의 grid() 그대로."""
    return round(round(float(sec) * FPS) / FPS, 3)
CUT_MAX = 0.90       # 컷 경계 — 이 위면 «앞 컷과 같은 화면»
BACK_MAX = 0.985     # 컷 안 시작↔끝 — 이 위면 «시작 자세로 되돌아갔다»
W, H = 96, 171       # 재는 눈금 — 얼굴이 아니라 «화면 전체»가 되풀이되나를 본다


def grab(mp4, t):
    d = subprocess.run(["ffmpeg", "-v", "error", "-ss", f"{t:.3f}", "-i", str(mp4),
                        "-frames:v", "1", "-vf", f"scale={W}:{H}",
                        "-f", "image2pipe", "-vcodec", "png", "-"],
                       capture_output=True, stdin=subprocess.DEVNULL).stdout
    if not d:
        return None
    return np.asarray(Image.open(io.BytesIO(d)).convert("L")).astype(float).ravel()


def cos(x, y):
    if x is None or y is None or x.shape != y.shape:
        return None
    x = x - x.mean()
    y = y - y.mean()
    nx, ny = np.linalg.norm(x), np.linalg.norm(y)
    if nx == 0 or ny == 0:
        return None
    return float(x @ y / (nx * ny))


# 🔴 **판편의 연구 구간은 이 자가 안 맞는다** (2026-09-18 사용자 확정 · 갈래 A).
#
#    이 검사는 2026-09-08 에 **흉상편**에서 생겼다 — 판 없이 선생님만 서고 뒤는 장면
#    그림이라, 그림이 안 바뀌면 「끝 6.5초가 한 장짜리 정지 화면」이 된다. 그게 사고였다.
#
#    **판편**(`meta.research` 있음)은 다르다. 화면의 65%를 연구 카드가 채우고, 그 카드는
#    2~3초 서 있는 것이 **설계다** — 부모가 숫자와 사다리를 읽는 시간이다. 행 점등
#    (컷마다 한 행씩 켜기)은 2026-08-25 에 사용자가 직접 철회했다(「실제로 말하는
#    보드에서는…」). 그래서 판은 안 바뀌고, 바뀌는 것은 자막과 뒤에 깐 클립뿐이다.
#    실측(밥먹다일어나): 뒤에 클립을 깔아 0.987 → 0.971 까지 내렸지만 문턱 0.9 는
#    카드가 화면을 채우는 한 못 넘는다. **포맷의 성질이지 사고가 아니다.**
#
#    👉 `rcard` 컷은 이 검사에서 뺀다. 장면 컷에는 그대로 건다 — 원래 잡으려던 사고
#       (같은 장면 클립이 되풀이되는 것)는 장면 컷에서 나고, 거기선 자가 유효하다.
#    🔴 판편이 아니면(= 흉상편) 옛 동작 그대로다. 한 글자도 안 바뀐다.
def _board_episode(sb):
    return bool((sb.get("meta") or {}).get("research"))


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()

    d = pathlib.Path(a.folder)
    sb = json.loads((d / "storyboard.json").read_text(encoding="utf-8"))
    mp4 = d / "reel.mp4"
    if not mp4.exists():
        sys.exit(f"❌ 완성본이 없다: {mp4} — 합성 뒤에 도는 게이트다")

    # 🔴 **커버를 건너뛴다.** `prepend-cover.sh` 가 앞에 커버를 붙이므로 대본의 시각과
    #    완성본의 시각이 그만큼 어긋난다 — 안 빼면 전부 한 칸씩 밀려서 잰다.
    # 🔴 **`meta.coverSec` 를 믿지 않는다** (2026-09-08 실측). 두 편 다 그 값이 **없는데**
    #    커버는 0.407초 붙어 있었다 — 그대로 쓰면 모든 시각이 0.4초씩 어긋난다(첫 판이
    #    그랬다). 실물끼리 재는 게 정본이다: `reel.mp4` − `.reel.pre-cover.mp4`.
    #    그 파일이 없을 때만 대본 값으로 내려간다.
    def _dur(q):
        o = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                            "-of", "csv=p=0", str(q)], capture_output=True, text=True).stdout
        try:
            return float(o.strip())
        except ValueError:
            return None
    pre = d / ".reel.pre-cover.mp4"
    t0 = None
    if pre.exists():
        _full, _pre = _dur(mp4), _dur(pre)      # 🔴 `a` 는 argparse 네임스페이스다 — 가리지 않는다
        if _full and _pre and _full - _pre > 0.01:
            t0 = round(_full - _pre, 3)
    if t0 is None:
        t0 = float((sb.get("meta") or {}).get("coverSec") or 0)
    fails, warns, rows = [], [], []
    # 🔴 **못 잰 자리를 세서 말한다.** 무늬가 없는 화면(단색·완전 암전)은 상관계수가
    #    정의되지 않아 건너뛰는데, 조용히 넘기면 «0곳을 재고 통과»가 통과처럼 보인다
    #    (CLAUDE.md §9). 실제로 이 검사기의 첫 짝 시험이 그렇게 헛돌았다.
    skipped = []

    t = t0
    prev_mid, prev_n = None, None
    _prev_rc = False
    _board = _board_episode(sb)
    if _board:
        print("   ⏭ 판편 — 연구 카드 구간은 이 자에서 뺀다 (카드가 화면을 채우는 것이 설계다)")
    for c in sb.get("cuts", []):
        n = c.get("n")
        sec = float(c.get("sec") or 0)
        if sec <= 0:
            continue
        still = bool(c.get("still"))
        lines = c.get("vo") or []
        vos = c.get("voSec") or []
        slots = [grid(v) for v in vos] if (lines and vos) else []
        span = round(sum(slots), 3) if slots else grid(sec)     # 합성이 실제로 쓰는 컷 길이

        mid = grab(mp4, t + span / 2)
        # ① 컷 경계 — 정지 컷도 «앞 컷과 같은가»는 유효한 질문이다(그림이 달라야 한다)
        _skip_rc = _board and (bool(c.get("rcard")) or bool(_prev_rc))
        if prev_mid is not None and not _skip_rc:
            v = cos(mid, prev_mid)
            if v is None:
                skipped.append(f"컷{prev_n}→컷{n}")
            else:
                rows.append(("CUT", f"컷{prev_n}→컷{n}", v))
                if v > CUT_MAX:
                    fails.append(f"CUT 컷{prev_n}→컷{n} 화면이 거의 같다 ({v:.3f} > {CUT_MAX}) — "
                                 f"흉상 컷이면 `cuts[].bustBg` 로 컷마다 다른 그림을 깔고, "
                                 f"장면 컷이면 구도를 갈라라")
        prev_mid, prev_n = mid, n
        _prev_rc = bool(c.get("rcard"))

        if not still and not (_board and c.get("rcard")):
            # ② 줄 경계 — 한 컷 안에서 줄이 바뀔 때 영상이 되감기나
            if len(lines) >= 2 and vos:
                acc = 0.0
                # 🔴 **손 안 댄 대사 클립(`clipVoice`)은 줄 경계를 안 잰다** (2026-10-06 · ADR-0662). 줄은 한
                #    연속 클립 위에 얹히므로(합성 「컷 영상에 얹힘」) 되감김이 **구조상 없다.** 카메라가 서 있는
                #    토킹 컷은 줄0 시작 ↔ 줄1 시작 프레임이 당연히 닮는다(실측 0.96~0.98) — 되감긴 게 아니다.
                if not c.get("clipVoice"):
                    for i in range(len(lines) - 1):
                        s1 = t + acc
                        acc += float(slots[i] if i < len(slots) else 0)
                        s2 = t + acc
                        v = cos(grab(mp4, s1 + EDGE), grab(mp4, s2 + EDGE))
                        if v is None:
                            skipped.append(f"컷{n} 줄{i}→줄{i+1}")
                            continue
                        rows.append(("LINE", f"컷{n} 줄{i}→줄{i+1}", v))
                        if v > LINE_MAX:
                            fails.append(f"LINE 컷{n} 줄{i}→줄{i+1} 이 같은 화면이다 ({v:.3f} > {LINE_MAX}) "
                                         f"— 줄마다 클립 꼬리를 다시 트는 **옛 동작**이다. "
                                         f"`meta.lineClip:\"tail\"` 을 지워라 (S100 · ADR-0129)")
            # ③ 컷 안 되돌아옴 — 시작 자세로 돌아오면 «반복»으로 읽힌다
            v = cos(grab(mp4, t + EDGE), grab(mp4, t + span - EDGE))
            if v is None:
                skipped.append(f"컷{n} 시작↔끝")
            else:
                rows.append(("BACK", f"컷{n} 시작↔끝", v))
                if v > BACK_MAX:
                    warns.append(f"BACK 컷{n} 끝이 시작으로 되돌아갔다 ({v:.3f} > {BACK_MAX}) — "
                                 f"`trim-clips.py` 로 창을 옮기거나 클립을 다시 굽는다(유료)")
        t += span

    if a.json:
        print(json.dumps({"fails": fails, "warns": warns,
                          "rows": [{"kind": k, "at": w, "sim": round(v, 3)} for k, w, v in rows]},
                         ensure_ascii=False, indent=1))
    else:
        for k, w, v in rows:
            mark = ""
            if k == "LINE" and v > LINE_MAX:
                mark = " 🔴"
            elif k == "CUT" and v > CUT_MAX:
                mark = " 🔴"
            elif k == "BACK" and v > BACK_MAX:
                mark = " 🔺"
            print(f"   {k:<4} {w:<18} {v:.3f}{mark}")
        for w in warns:
            print(f"   🔺 {w}")
    if fails:
        print("❌ 반복 재생 검사 실패:", file=sys.stderr)
        for f in fails:
            print(f"   - {f}", file=sys.stderr)
        sys.exit(1)
    if skipped:
        print(f"   🔺 못 잰 자리 {len(skipped)}곳 — 무늬가 없어 견줄 수 없다(단색·암전): "
              + ", ".join(skipped[:6]) + (" …" if len(skipped) > 6 else ""))
    if not rows:
        sys.exit("❌ 잰 자리가 0곳이다 — 검사기가 헛돌았다. 대본의 sec·voSec 과 "
                 "완성본 길이가 맞는지, 화면에 무늬가 있는지 본다")
    print(f"✅ 반복 재생 검사 통과 — 잰 자리 {len(rows)}곳"
          + (f" · 🔺 경고 {len(warns)}건" if warns else "")
          + (f" · 🔺 못 잰 자리 {len(skipped)}곳" if skipped else ""))


if __name__ == "__main__":
    main()
