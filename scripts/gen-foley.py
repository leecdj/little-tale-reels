#!/usr/bin/env python3
"""장면 효과음(폴리)을 ffmpeg 로 **합성한다** — 받아오지 않는다.

🔴 `gen-sfx.py` 와 무엇이 다른가: 그쪽은 «컷 전환에 얹는 타격음» 3종(tick·soft·pop)이라
   장면과 무관하다. 여기는 **화면에서 실제로 일어나는 일의 소리**다 — 문이 열리고, 가방이
   떨어지고, 배터리가 충전된다. 대사 없는 편은 이 소리들이 곧 대본이다.

🔴 왜 합성인가: 외부 음원이 전부 막혀 있다 (ADR-0034 ③ · `docs/EXTERNAL-FACTS.md`).
   저작권 0 · 표기 0 · 수급 0. 사람 목소리(웃음·탄성)만 TTS 로 따로 굽는다 — 그건
   합성으로 안 된다.

만드는 것:
  door-open    문고리 딸깍 → 경첩 삐걱 → 문짝이 열리며 나는 바람
  steps-tired  느리고 무거운 발소리 두 걸음
  bag-drop     가죽 가방이 마루에 떨어지는 둔탁한 소리 + 버클 잘그랑
  hug          품에 안기는 부드러운 옷깃 충격
  charge       배터리 충전 차임 — 낮은 펄스 4번 뒤 5음 상승 + 잔향

사용법:
  gen-foley.py <출력폴더> [--force]
"""
import argparse
import os
import subprocess
import sys

SR = 48000


def _run(args):
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0:
        sys.exit(f"❌ ffmpeg 실패: {' '.join(args[:6])} …\n{r.stderr[-600:]}")


def _make(out, inputs, filtergraph, dur):
    """inputs = lavfi 소스 목록, filtergraph 의 마지막 라벨은 [out]."""
    args = ["ffmpeg", "-y", "-v", "error"]
    for src in inputs:
        args += ["-f", "lavfi", "-i", src]
    args += ["-filter_complex", filtergraph, "-map", "[out]",
             "-t", f"{dur}", "-ac", "1", "-ar", str(SR), out]
    _run(args)


# ── 부품 ────────────────────────────────────────────────────────────
def _noise(d):
    return f"anoisesrc=d={d}:c=pink:r={SR}:a=0.9"


def _sine(f, d):
    return f"sine=frequency={f}:duration={d}:sample_rate={SR}"


def door_open(out):
    """딸깍(광대역 클릭) → 삐걱(비브라토 걸린 배음) → 열리는 바람(저역 노이즈 스웰)."""
    _make(
        out,
        [_noise(0.05), _noise(0.55), _noise(0.70)],
        # 0.00 딸깍 — 고역만 남긴 아주 짧은 노이즈
        "[0:a]highpass=f=2600,afade=t=out:st=0.004:d=0.04,volume=0.85[click];"
        # 0.10 삐걱 — 좁은 대역이 서서히 올라간다. 나무 경첩의 «끼익»
        "[1:a]bandpass=f=520:w=90,volume=1.9,"
        "afade=t=in:st=0:d=0.10,afade=t=out:st=0.34:d=0.20,"
        "adelay=100,volume=0.55[creak];"
        # 0.30 열리는 바람 — 낮게 부풀었다 가라앉는다
        "[2:a]lowpass=f=900,afade=t=in:st=0:d=0.25,afade=t=out:st=0.34:d=0.34,"
        "adelay=300,volume=0.40[swing];"
        "[click][creak][swing]amix=inputs=3:normalize=0,"
        "alimiter=limit=0.9,volume=0.9[out]",
        1.05,
    )


def steps_tired(out):
    """무거운 두 걸음 — 낮은 «쿵» + 신발 바닥이 쓸리는 잔가지."""
    parts, labels = [], []
    for i, at in enumerate((0.00, 0.62)):
        parts.append(
            f"[{i*2}:a]lowpass=f=180,afade=t=out:st=0.01:d=0.11,"
            f"adelay={int(at*1000)},volume=0.75[t{i}];"
            f"[{i*2+1}:a]highpass=f=1800,lowpass=f=6000,"
            f"afade=t=out:st=0.005:d=0.05,adelay={int(at*1000)+8},volume=0.16[s{i}]"
        )
        labels += [f"[t{i}]", f"[s{i}]"]
    _make(
        out,
        [_sine(70, 0.14), _noise(0.06), _sine(64, 0.14), _noise(0.06)],
        ";".join(parts) + ";" + "".join(labels)
        + f"amix=inputs={len(labels)}:normalize=0,volume=0.9[out]",
        1.00,
    )


def bag_drop(out):
    """가죽 가방 — 둔탁한 저역 «턱» + 버클이 뒤늦게 «잘그랑»."""
    _make(
        out,
        [_sine(62, 0.20), _noise(0.22), _noise(0.16)],
        "[0:a]afade=t=out:st=0.015:d=0.18,volume=1.0[thud];"
        "[1:a]lowpass=f=1400,afade=t=out:st=0.01:d=0.20,volume=0.34[body];"
        # 버클 — 늦게, 짧고 밝게
        "[2:a]highpass=f=3200,afade=t=out:st=0.01:d=0.14,adelay=70,volume=0.22[buckle];"
        "[thud][body][buckle]amix=inputs=3:normalize=0,alimiter=limit=0.9,volume=0.85[out]",
        0.55,
    )


def hug(out):
    """품에 안기는 소리 — 옷이 눌리는 부드러운 저역 충격. 때리는 소리가 아니다."""
    _make(
        out,
        [_noise(0.30), _sine(110, 0.14)],
        "[0:a]lowpass=f=700,afade=t=in:st=0:d=0.02,afade=t=out:st=0.06:d=0.23,volume=0.55[cloth];"
        "[1:a]afade=t=out:st=0.01:d=0.13,volume=0.30[body];"
        "[cloth][body]amix=inputs=2:normalize=0,volume=0.85[out]",
        0.38,
    )


def charge(out):
    """충전 차임 — 낮은 펄스 4번(«차오른다») 뒤 5음 상승 + 반짝임.

    🔴 상승이 이 편의 페이오프다. 마지막 음을 제일 밝고 길게 두고 잔향을 남긴다.

    🔴 볼륨을 한 번 올렸다 (2026-08-27). 첫 판은 최대 −22.7dB 로 **효과음 중 제일 조용했고**,
       같은 구간에 아빠 웃음(−1.1dB)과 배경음악이 겹쳐서 페이오프가 묻힐 값이었다.
       사인파 합성은 «귀로 크게 들리는 정도»가 파형 진폭과 안 맞는다 — 순음이라 같은 dB 에서
       노이즈·목소리보다 작게 들린다. 잴 때 다른 효과음과 **나란히 놓고** 본다.
    """
    pulses = [(0.00, 180), (0.16, 200), (0.32, 220), (0.48, 245)]
    notes = [(0.62, 523.25), (0.74, 659.25), (0.86, 783.99),
             (0.98, 1046.50), (1.12, 1318.51)]
    srcs, parts, labels = [], [], []
    for i, (at, f) in enumerate(pulses):
        srcs.append(_sine(f, 0.13))
        parts.append(f"[{i}:a]afade=t=out:st=0.02:d=0.11,"
                     f"adelay={int(at*1000)},volume=0.45[p{i}]")
        labels.append(f"[p{i}]")
    off = len(pulses)
    for i, (at, f) in enumerate(notes):
        last = i == len(notes) - 1
        d = 0.85 if last else 0.32
        srcs.append(_sine(f, d))
        parts.append(f"[{off+i}:a]afade=t=out:st=0.05:d={d-0.05:.2f},"
                     f"adelay={int(at*1000)},volume={0.80 if last else 0.58}[n{i}]")
        labels.append(f"[n{i}]")
    # 반짝임 — 마지막 음 위에 얹는 아주 짧은 고역 알갱이들
    srcs.append(_noise(0.60))
    parts.append(f"[{len(srcs)-1}:a]highpass=f=6000,"
                 f"afade=t=in:st=0:d=0.05,afade=t=out:st=0.20:d=0.40,"
                 f"adelay={int(1.10*1000)},volume=0.20[shimmer]")
    labels.append("[shimmer]")
    _make(out, srcs,
          ";".join(parts) + ";" + "".join(labels)
          + f"amix=inputs={len(labels)}:normalize=0,"
            "aecho=0.8:0.85:60:0.25,alimiter=limit=0.9,volume=1.0[out]",
          2.10)


FOLEY = {
    "door-open": door_open,
    "steps-tired": steps_tired,
    "bag-drop": bag_drop,
    "hug": hug,
    "charge": charge,
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--force", action="store_true")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    for name, fn in FOLEY.items():
        p = os.path.join(a.out, f"{name}.wav")
        if os.path.exists(p) and not a.force:
            print(f"  ⏭  {p}")
            continue
        fn(p)
        print(f"  ✓ {p}")


if __name__ == "__main__":
    main()
