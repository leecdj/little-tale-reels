#!/usr/bin/env python3
"""앰비언스 — 그 편의 «방 소리»를 만든다. 저작권 0 · 길이는 편에 맞춘다.

🔴 왜 생겼나 (2026-08-20 리서치 이식):
   단편 사운드 디자인은 **대사 · 음악 · 효과음 · 폴리 · 앰비언스 · 의도적 침묵** 여섯 층이다.
   우리는 셋(대사·음악·전환 효과음)만 있었다. 실측하니 **마트편에 마트 소리가 없었다** —
   부모 수치심의 방아쇠가 「사람들이 본다」인데 **그 사람들 소리가 안 들렸다.**
   그림에는 구경꾼을 넣고 소리에는 안 넣은 것이다.

🔴 왜 만드나 (사는 게 아니라): `gen-bgm.py` 와 같은 이유다 — 길이를 우리가 정하니
   편 내내 안 끊기고, 크레딧·표기가 0이다. 앰비언스는 «소리의 벽지»라 합성으로 충분하다.

🔴 무드는 **대본에서 파생한다** (`meta.theme`). 사람이 컷마다 고르게 만들면 결국 안 고른다
   (ADR-0018 ② 와 같은 규율).

사용법:
  python3 scripts/gen-ambience.py <출력.mp3> --from output/drafts/{슬러그}
  python3 scripts/gen-ambience.py <출력.mp3> --sec 32.6 --place 마트
"""
import argparse
import json
import os
import subprocess
import sys

import _needs_img  # noqa: F401  (numpy 없으면 가진 인터프리터로 재실행)
import numpy as np

SR = 44100

# 무대 → (저역 웅성거림 세기, 고역 공기 세기, 사건 초당 횟수, 사건 종류)
# 🔴 값은 «귀로 안 거슬리는 벽지»가 기준이다. 앰비언스가 들리면 그건 이미 실패다 —
#    리서치: «훌륭한 사운드 디자인은 눈에 안 띈다. 관객을 이야기 안으로 끌어당길 뿐이다».
PLACES = {
    "마트":       dict(rumble=0.22, air=0.10, ev=0.55, kind="cart"),
    "밀리네 동네": dict(rumble=0.16, air=0.12, ev=0.35, kind="cart"),
    "밤":         dict(rumble=0.06, air=0.05, ev=0.05, kind="tick"),
    "가족":       dict(rumble=0.08, air=0.07, ev=0.12, kind="house"),
}
DEFAULT = dict(rumble=0.10, air=0.08, ev=0.15, kind="house")


def _noise(n, rng):
    return rng.standard_normal(n).astype(np.float32)


def _lowpass(x, cut, sr=SR):
    """한 극 저역통과 — 웅성거림은 «먼 소리»라 고역이 없다."""
    a = np.exp(-2 * np.pi * cut / sr)
    y = np.empty_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


def _chatter(n, rng, sr=SR):
    """사람 웅성거림 — 말소리 대역의 잡음을 **말하는 리듬**(3~6Hz)으로 흔든다.

    🔴 낱말이 들리면 안 된다. 들리는 순간 시청자가 그 말을 들으려 하고, 그러면
       우리 대사에서 주의가 떨어진다. «누군가 있다»만 전하는 게 목적이다.
    """
    x = _noise(n, rng)
    x = _lowpass(x, 1400) - _lowpass(x, 300)          # 300~1400Hz 대역만
    t = np.arange(n) / sr
    env = 0.5 + 0.5 * np.sin(2 * np.pi * 4.3 * t + rng.uniform(0, 6))
    env *= 0.5 + 0.5 * np.sin(2 * np.pi * 0.31 * t)   # 멀어졌다 가까워졌다
    return x * env


def _events(n, rng, per_sec, kind, sr=SR):
    """드문드문 나는 사건 — 카트 굴러가는 소리·시계·집 소리."""
    out = np.zeros(n, dtype=np.float32)
    k = max(0, int(per_sec * n / sr))
    for _ in range(k):
        s = rng.integers(0, max(1, n - sr))
        if kind == "cart":
            d = int(sr * rng.uniform(0.6, 1.4))
            e = _lowpass(_noise(d, rng), 900) * np.hanning(d) * 0.5
        elif kind == "tick":
            d = int(sr * 0.05)
            e = _noise(d, rng) * np.exp(-np.linspace(0, 9, d)) * 0.35
        else:
            d = int(sr * rng.uniform(0.2, 0.5))
            e = _lowpass(_noise(d, rng), 600) * np.hanning(d) * 0.4
        out[s:s + len(e)] += e[: max(0, n - s)]
    return out


def build(sec, place, seed=7):
    rng = np.random.default_rng(seed)
    n = int(SR * sec)
    p = PLACES.get(place, DEFAULT)
    x = _lowpass(_noise(n, rng), 220) * p["rumble"]           # 낮은 웅성거림
    x += (_noise(n, rng) - _lowpass(_noise(n, rng), 3000)) * p["air"] * 0.25   # 공기
    if p["ev"] > 0.3:
        x += _chatter(n, rng) * 0.35
    x += _events(n, rng, p["ev"], p["kind"])
    fade = int(SR * 0.8)
    x[:fade] *= np.linspace(0, 1, fade)
    x[-fade:] *= np.linspace(1, 0, fade)
    x /= max(1e-9, np.abs(x).max())
    return (x * 0.5 * 32767).astype(np.int16)


def from_folder(folder):
    """(초, 무대) — 🔴 무대는 `meta.place` 가 먼저다.

    `meta.theme` 은 **시리즈의 무대**(「밀리네 동네」)이지 그 편이 벌어지는 **장소**가 아니다.
    마트편은 theme 이 「밀리네 동네」라 마트 소리가 안 걸렸다(2026-08-20 실측).
    `place` 가 없으면 theme 으로 떨어지고, 그것도 표에 없으면 기본값이다.
    """
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    m, cuts = d.get("meta") or {}, d.get("cuts") or []
    sec = float(m.get("coverSec") or 0) + sum(float(c.get("sec", 0)) for c in cuts) \
        + float(m.get("landSec") or 0) + float((d.get("cta") or {}).get("sec") or 0)
    place = str(m.get("place") or m.get("theme") or "").strip()
    return round(sec, 1), place


def main():
    ap = argparse.ArgumentParser(description="편의 «방 소리»를 만든다")
    ap.add_argument("out")
    ap.add_argument("--sec", type=float)
    ap.add_argument("--place")
    ap.add_argument("--from", dest="folder", help="대본에서 무대·길이를 파생한다")
    a = ap.parse_args()
    if a.folder:
        s, pl = from_folder(a.folder)
        a.sec = a.sec or s
        a.place = a.place or pl
    if not a.sec:
        sys.exit("❌ --sec 또는 --from 이 필요합니다")
    known = a.place in PLACES
    raw = build(a.sec, a.place or "").tobytes()
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(SR), "-ac", "1",
                    "-i", "pipe:0", "-b:a", "128k", a.out], input=raw, check=True)
    print(f"✅ {a.out} · {a.sec:.1f}초 · 무대={a.place or '—'}"
          f"{'' if known else ' (표에 없어 기본값)'} · 저작권/표기 없음(우리 생성)")
    print("   👤 앰비언스가 «들리면» 실패다 — 소리의 벽지다. 합성이 대사 아래로 깐다")
    return 0


if __name__ == "__main__":
    sys.exit(main())
