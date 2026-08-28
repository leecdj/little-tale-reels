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


# ── 2026-08-27 추가 — 무자막 2편(여권사진 · 엄마앞에서)이 쓰는 소리 ────────────
# 🔴 이 편들은 소리를 **사용자가 CapCut 에서 직접** 붙인다 (사용자 지시 2026-08-27).
#    여기서 굽는 건 «없으면 못 찾을 때 끌어다 쓰는 스템»이고, 정본은 편 폴더의 SOUND.md
#    큐시트다. 그래서 이름을 CapCut 검색어와 나란히 지어 뒀다.

def _swell(src, f_lo, f_hi, d, up, down, vol, delay=0):
    """노이즈를 대역으로 잘라 부풀렸다 가라앉히는 공통 부품."""
    g = f"bandpass=f={(f_lo+f_hi)//2}:w={f_hi-f_lo},"
    g += f"afade=t=in:st=0:d={up},afade=t=out:st={d-down:.2f}:d={down}"
    if delay:
        g += f",adelay={int(delay*1000)}"
    return g + f",volume={vol}"


def airport_amb(out):
    """공항 앰비언스 — 낮은 웅성거림 + 공조 소음. 22초 (편 전체에 깐다)."""
    _make(out, [_noise(22.0), _noise(22.0)],
          "[0:a]lowpass=f=420,volume=0.30[room];"
          "[1:a]bandpass=f=900:w=1100,volume=0.10,"
          "tremolo=f=0.7:d=0.35[murmur];"
          "[room][murmur]amix=inputs=2:normalize=0,volume=0.8[out]", 22.0)


def yawn(out):
    """하품 — 들이쉬며 열렸다가 «하아» 하고 내려앉는 숨. 사람 소리를 노이즈로 근사한다."""
    _make(out, [_noise(1.10), _noise(0.85), _sine(190, 0.9)],
          # 들이쉬기 — 대역이 위로 열린다
          "[0:a]bandpass=f=700:w=900,afade=t=in:st=0:d=0.45,"
          "afade=t=out:st=0.85:d=0.25,volume=0.55[in];"
          # 내쉬기 — 낮고 길게
          "[1:a]lowpass=f=1100,afade=t=in:st=0:d=0.10,afade=t=out:st=0.30:d=0.55,"
          "adelay=1000,volume=0.45[out1];"
          # 목이 울리는 저역 — 하품 특유의 «어어»
          "[2:a]vibrato=f=4:d=0.4,afade=t=in:st=0:d=0.30,afade=t=out:st=0.55:d=0.35,"
          "adelay=950,volume=0.16[voice];"
          "[in][out1][voice]amix=inputs=3:normalize=0,alimiter=limit=0.9,volume=0.9[out]", 2.00)


def paper_flip(out):
    """종이 넘김 — 짧고 밝은 스치는 소리 두 겹."""
    _make(out, [_noise(0.18), _noise(0.12)],
          "[0:a]highpass=f=2200,afade=t=in:st=0:d=0.03,afade=t=out:st=0.06:d=0.12,volume=0.55[a];"
          "[1:a]highpass=f=4000,afade=t=out:st=0.02:d=0.10,adelay=90,volume=0.30[b];"
          "[a][b]amix=inputs=2:normalize=0,volume=0.9[out]", 0.35)


def book_drop(out):
    """여권이 카운터에 놓이는 «툭» — bag-drop 보다 가볍고 짧다."""
    _make(out, [_sine(95, 0.12), _noise(0.14)],
          "[0:a]afade=t=out:st=0.01:d=0.11,volume=0.70[thud];"
          "[1:a]bandpass=f=1600:w=2000,afade=t=out:st=0.01:d=0.12,volume=0.28[slap];"
          "[thud][slap]amix=inputs=2:normalize=0,alimiter=limit=0.9,volume=0.85[out]", 0.30)


def sparkle(out):
    """샤랄랑 — 변신·리빌에 얹는 반짝임. 높은 종 5음 + 고역 알갱이."""
    notes = [(0.00, 1567.98), (0.07, 2093.00), (0.15, 2637.02),
             (0.24, 3135.96), (0.34, 2093.00)]
    srcs, parts, labels = [], [], []
    for i, (at, f) in enumerate(notes):
        srcs.append(_sine(f, 0.55))
        parts.append(f"[{i}:a]afade=t=out:st=0.04:d=0.50,"
                     f"adelay={int(at*1000)},volume={0.30 - i*0.03:.2f}[n{i}]")
        labels.append(f"[n{i}]")
    srcs.append(_noise(1.00))
    parts.append(f"[{len(srcs)-1}:a]highpass=f=7000,"
                 "afade=t=in:st=0:d=0.06,afade=t=out:st=0.25:d=0.70,volume=0.22[dust]")
    labels.append("[dust]")
    _make(out, srcs, ";".join(parts) + ";" + "".join(labels)
          + f"amix=inputs={len(labels)}:normalize=0,"
            "aecho=0.8:0.9:110:0.30,alimiter=limit=0.9,volume=1.0[out]", 1.40)


def whoosh(out):
    """휙 — 시선·컷 이동. 대역이 아래에서 위로 훑고 지나간다."""
    _make(out, [_noise(0.40)],
          "[0:a]highpass=f=300,lowpass=f=7000,"
          "afade=t=in:st=0:d=0.12,afade=t=out:st=0.16:d=0.24,"
          "aecho=0.8:0.7:40:0.2,volume=0.55[out]", 0.42)


def ding(out):
    """띵 — 포인트음. 한 음 + 5도 위, 잔향."""
    _make(out, [_sine(1318.51, 1.20), _sine(1975.53, 1.00)],
          "[0:a]afade=t=out:st=0.05:d=1.10,volume=0.42[a];"
          "[1:a]afade=t=out:st=0.05:d=0.90,volume=0.16[b];"
          "[a][b]amix=inputs=2:normalize=0,aecho=0.8:0.85:90:0.28,volume=0.95[out]", 1.30)


def rummage(out):
    """가방 뒤지기 — 지퍼 한 번 + 부스럭 1.2초."""
    _make(out, [_noise(0.22), _noise(1.20)],
          "[0:a]bandpass=f=2800:w=2600,tremolo=f=38:d=0.9,"
          "afade=t=out:st=0.14:d=0.08,volume=0.45[zip];"
          "[1:a]bandpass=f=1900:w=2400,tremolo=f=9:d=0.7,"
          "afade=t=in:st=0:d=0.05,afade=t=out:st=0.80:d=0.40,"
          "adelay=250,volume=0.30[rustle];"
          "[zip][rustle]amix=inputs=2:normalize=0,volume=0.9[out]", 1.50)


def cap_click(out):
    """립스틱 뚜껑 «딸깍» — 아주 짧은 플라스틱 클릭 두 번."""
    _make(out, [_noise(0.04), _noise(0.03)],
          "[0:a]bandpass=f=3400:w=2800,afade=t=out:st=0.004:d=0.035,volume=0.75[a];"
          "[1:a]bandpass=f=4800:w=3000,afade=t=out:st=0.003:d=0.027,"
          "adelay=110,volume=0.45[b];"
          "[a][b]amix=inputs=2:normalize=0,volume=0.9[out]", 0.20)


def brush(out):
    """마스카라 «싹싹» — 짧은 브러시 스트로크 3회."""
    srcs, parts, labels = [], [], []
    for i, at in enumerate((0.00, 0.26, 0.50)):
        srcs.append(_noise(0.18))
        parts.append(f"[{i}:a]bandpass=f=5200:w=4200,"
                     f"afade=t=in:st=0:d=0.04,afade=t=out:st=0.08:d=0.10,"
                     f"adelay={int(at*1000)},volume={0.34 - i*0.04:.2f}[s{i}]")
        labels.append(f"[s{i}]")
    _make(out, srcs, ";".join(parts) + ";" + "".join(labels)
          + f"amix=inputs={len(labels)}:normalize=0,volume=0.9[out]", 0.80)


def hair_swish(out):
    """머리를 푸는 «후욱» — whoosh 보다 부드럽고 낮다."""
    _make(out, [_noise(0.55)],
          "[0:a]bandpass=f=1800:w=2600,"
          "afade=t=in:st=0:d=0.18,afade=t=out:st=0.24:d=0.31,volume=0.40[out]", 0.58)


def stamp(out):
    """여권 도장 «쿵» — 무거운 저역 + 나무 카운터의 짧은 울림."""
    _make(out, [_sine(58, 0.22), _noise(0.18), _sine(150, 0.16)],
          "[0:a]afade=t=out:st=0.02:d=0.20,volume=0.95[low];"
          "[1:a]bandpass=f=1200:w=1600,afade=t=out:st=0.01:d=0.16,volume=0.35[wood];"
          "[2:a]afade=t=out:st=0.01:d=0.14,volume=0.30[mid];"
          "[low][wood][mid]amix=inputs=3:normalize=0,alimiter=limit=0.9,volume=0.9[out]", 0.55)


def suitcase_roll(out):
    """캐리어 바퀴 — 매끄러운 바닥 위를 구르는 4초 지속음."""
    _make(out, [_noise(4.0), _noise(4.0)],
          "[0:a]bandpass=f=260:w=280,volume=0.34[rumble];"
          "[1:a]bandpass=f=3000:w=2600,tremolo=f=17:d=0.5,volume=0.10[roll];"
          "[rumble][roll]amix=inputs=2:normalize=0,"
          "afade=t=in:st=0:d=0.25,afade=t=out:st=3.4:d=0.6,volume=0.9[out]", 4.0)


def pop(out):
    """마무리 «톡» — 짧고 둥근 한 방울."""
    _make(out, [_sine(660, 0.10), _noise(0.05)],
          "[0:a]afade=t=out:st=0.01:d=0.09,volume=0.50[t];"
          "[1:a]highpass=f=3000,afade=t=out:st=0.004:d=0.045,volume=0.22[c];"
          "[t][c]amix=inputs=2:normalize=0,volume=0.9[out]", 0.20)


def tv_murmur(out):
    """TV 소리 — 옆방에서 새어 나오는 웅얼거림. 알아들을 수 없어야 한다. 4초."""
    _make(out, [_noise(4.0)],
          "[0:a]lowpass=f=800,bandpass=f=420:w=520,"
          "tremolo=f=2.6:d=0.55,volume=0.22,"
          "afade=t=in:st=0:d=0.4,afade=t=out:st=3.4:d=0.6[out]", 4.0)


def blocks(out):
    """나무 블록이 부딪는 소리 — 짧고 마른 «딱» 두 번."""
    _make(out, [_sine(420, 0.10), _noise(0.06), _sine(360, 0.09), _noise(0.05)],
          "[0:a]afade=t=out:st=0.01:d=0.09,volume=0.42[a1];"
          "[1:a]bandpass=f=2600:w=2400,afade=t=out:st=0.005:d=0.055,volume=0.25[a2];"
          "[2:a]afade=t=out:st=0.01:d=0.08,adelay=330,volume=0.34[b1];"
          "[3:a]bandpass=f=2200:w=2200,afade=t=out:st=0.005:d=0.045,adelay=332,volume=0.20[b2];"
          "[a1][a2][b1][b2]amix=inputs=4:normalize=0,volume=0.9[out]", 0.55)


def water_run(out):
    """설거지 물소리 — 수도에서 떨어지는 물. 3초 지속. 🔴 뚝 끊을 자리를 위해 끝을 안 페이드한다."""
    _make(out, [_noise(3.0), _noise(3.0)],
          "[0:a]highpass=f=1400,lowpass=f=9000,volume=0.30[jet];"
          "[1:a]bandpass=f=600:w=700,tremolo=f=11:d=0.4,volume=0.14[splash];"
          "[jet][splash]amix=inputs=2:normalize=0,afade=t=in:st=0:d=0.2,volume=0.9[out]", 3.0)


def barefoot_run(out):
    """맨발로 마루를 달리는 소리 — 가볍고 빠른 걸음 6번. 아이 걸음이라 높고 짧다."""
    srcs, parts, labels = [], [], []
    for i, at in enumerate((0.00, 0.28, 0.55, 0.82, 1.09, 1.36)):
        srcs += [_sine(120 - i * 3, 0.09), _noise(0.05)]
        parts.append(f"[{i*2}:a]afade=t=out:st=0.008:d=0.08,"
                     f"adelay={int(at*1000)},volume=0.34[t{i}];"
                     f"[{i*2+1}:a]bandpass=f=2400:w=2600,afade=t=out:st=0.004:d=0.045,"
                     f"adelay={int(at*1000)+6},volume=0.16[s{i}]")
        labels += [f"[t{i}]", f"[s{i}]"]
    _make(out, srcs, ";".join(parts) + ";" + "".join(labels)
          + f"amix=inputs={len(labels)}:normalize=0,volume=0.9[out]", 1.70)


def riser_warm(out):
    """문틈에서 빛이 쏟아지는 «화아» — 따뜻하게 부풀어 오르는 라이저 1.4초."""
    _make(out, [_noise(1.40), _sine(261.63, 1.40), _sine(392.00, 1.40)],
          "[0:a]lowpass=f=2400,afade=t=in:st=0:d=1.10,afade=t=out:st=1.20:d=0.20,volume=0.26[air];"
          "[1:a]afade=t=in:st=0:d=1.00,afade=t=out:st=1.25:d=0.15,volume=0.20[lo];"
          "[2:a]afade=t=in:st=0.30:d=0.90,afade=t=out:st=1.25:d=0.15,volume=0.14[hi];"
          "[air][lo][hi]amix=inputs=3:normalize=0,alimiter=limit=0.9,volume=0.95[out]", 1.40)


def strings_swell(out):
    """현악 스웰 — 기억이 밀려오는 자리. 3화음이 부풀었다 가라앉는다 1.6초."""
    _make(out, [_sine(220.00, 1.60), _sine(329.63, 1.60), _sine(440.00, 1.60)],
          "[0:a]vibrato=f=5:d=0.15,afade=t=in:st=0:d=0.70,afade=t=out:st=1.10:d=0.50,volume=0.26[a];"
          "[1:a]vibrato=f=5:d=0.15,afade=t=in:st=0.10:d=0.70,afade=t=out:st=1.10:d=0.50,volume=0.20[b];"
          "[2:a]vibrato=f=5:d=0.15,afade=t=in:st=0.20:d=0.70,afade=t=out:st=1.10:d=0.50,volume=0.14[c];"
          "[a][b][c]amix=inputs=3:normalize=0,aecho=0.8:0.85:130:0.25,volume=0.95[out]", 1.65)


def cricket(out):
    """정적 강조 — 귀뚜라미 한 마리. 짧은 트릴 3회."""
    srcs, parts, labels = [], [], []
    for i, at in enumerate((0.00, 0.42, 0.84)):
        srcs.append(_sine(4400, 0.16))
        parts.append(f"[{i}:a]tremolo=f=42:d=0.95,"
                     f"afade=t=in:st=0:d=0.03,afade=t=out:st=0.09:d=0.07,"
                     f"adelay={int(at*1000)},volume=0.30[c{i}]")
        labels.append(f"[c{i}]")
    _make(out, srcs, ";".join(parts) + ";" + "".join(labels)
          + f"amix=inputs={len(labels)}:normalize=0,volume=0.9[out]", 1.10)


def clock_tick(out):
    """벽시계 초침 두 번 — 마르고 짧은 «틱»."""
    _make(out, [_noise(0.04), _sine(1800, 0.05), _noise(0.04), _sine(1600, 0.05)],
          "[0:a]highpass=f=3000,afade=t=out:st=0.004:d=0.035,volume=0.55[a1];"
          "[1:a]afade=t=out:st=0.005:d=0.045,volume=0.20[a2];"
          "[2:a]highpass=f=3000,afade=t=out:st=0.004:d=0.035,adelay=1000,volume=0.50[b1];"
          "[3:a]afade=t=out:st=0.005:d=0.045,adelay=1000,volume=0.18[b2];"
          "[a1][a2][b1][b2]amix=inputs=4:normalize=0,volume=0.9[out]", 1.20)


# ── 🔴 라우드니스 정규화 (2026-08-27 신설) ──────────────────────────
# 왜 생겼나: 새로 만든 효과음 6종이 **−49 ~ −69dB** 로 나왔다. 안 터졌고, 파일도 멀쩡했고,
# 「✓」도 찍혔다 — 그냥 **안 들렸다.** 원인은 `bandpass=f=X:w=W` 다. 대역을 좁게 잡을수록
# 통과 에너지가 급격히 줄어드는데 ffmpeg 의 bandpass 에는 메이크업 게인이 없다.
# 필터를 손으로 맞추는 대신 **만든 뒤에 재서 맞춘다** — 귀가 아니라 숫자가 기준이다.
#
# 🔴 배터리 편(door-open·steps-tired·bag-drop·hug·charge)은 **정규화하지 않는다.**
#    그 편의 compose.sh 가 개별 volume 값을 손으로 맞춰 뒀다. 여기서 레벨을 바꾸면
#    이미 통과한 편의 믹스가 조용히 달라진다.
PEAK = {
    # 한 방 효과음 — 자막이 없는 편이라 이것들이 «대사»다. 또렷해야 한다
    "yawn": -10.0, "book-drop": -12.0, "paper-flip": -12.0, "sparkle": -12.0,
    "whoosh": -12.0, "ding": -12.0, "rummage": -14.0, "cap-click": -12.0,
    "brush": -14.0, "hair-swish": -14.0, "stamp": -10.0, "pop": -12.0,
    "blocks": -14.0, "barefoot-run": -14.0, "riser-warm": -12.0,
    "strings-swell": -12.0,
    # 배경에 까는 것 — 낮게. 있는 줄 모를 만큼이 목표다
    "airport-amb": -24.0, "tv-murmur": -26.0, "water-run": -20.0,
    "suitcase-roll": -22.0,
    "cricket": -18.0, "clock-tick": -18.0,
}


def _peak_db(path):
    r = subprocess.run(["ffmpeg", "-v", "info", "-i", path, "-af", "volumedetect",
                        "-f", "null", "-"], capture_output=True, text=True)
    for line in r.stderr.splitlines():
        if "max_volume:" in line:
            return float(line.split("max_volume:")[1].split("dB")[0].strip())
    return None


def _normalize(path, target):
    """최대 레벨을 target 으로 맞춘다. 못 재면 건드리지 않는다."""
    cur = _peak_db(path)
    if cur is None or cur < -120:      # 완전 무음이면 게인을 걸어도 소용없다
        return cur, None
    gain = target - cur
    if abs(gain) < 0.5:
        return cur, cur
    tmp = path + ".norm.wav"
    _run(["ffmpeg", "-y", "-v", "error", "-i", path,
          "-af", f"volume={gain:.2f}dB,alimiter=limit=0.95",
          "-ac", "1", "-ar", str(SR), tmp])
    os.replace(tmp, path)
    return cur, _peak_db(path)


FOLEY = {
    "door-open": door_open,
    "steps-tired": steps_tired,
    "bag-drop": bag_drop,
    "hug": hug,
    "charge": charge,
    # 2026-08-27 추가
    "airport-amb": airport_amb,
    "yawn": yawn,
    "paper-flip": paper_flip,
    "book-drop": book_drop,
    "sparkle": sparkle,
    "whoosh": whoosh,
    "ding": ding,
    "rummage": rummage,
    "cap-click": cap_click,
    "brush": brush,
    "hair-swish": hair_swish,
    "stamp": stamp,
    "suitcase-roll": suitcase_roll,
    "pop": pop,
    "tv-murmur": tv_murmur,
    "blocks": blocks,
    "water-run": water_run,
    "barefoot-run": barefoot_run,
    "riser-warm": riser_warm,
    "strings-swell": strings_swell,
    "cricket": cricket,
    "clock-tick": clock_tick,
}


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--force", action="store_true")
    ap.add_argument("--only", default="",
                    help="쉼표로 고른 것만 굽는다 (편마다 쓰는 소리가 다르다)")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    pick = [x.strip() for x in a.only.split(",") if x.strip()]
    unknown = [x for x in pick if x not in FOLEY]
    if unknown:
        sys.exit("❌ 모르는 이름: %s\n   있는 것: %s"
                 % (", ".join(unknown), ", ".join(sorted(FOLEY))))
    items = [(n, f) for n, f in FOLEY.items() if not pick or n in pick]
    for name, fn in items:
        p = os.path.join(a.out, f"{name}.wav")
        if os.path.exists(p) and not a.force:
            print(f"  ⏭  {p}")
            continue
        fn(p)
        if name in PEAK:
            before, after = _normalize(p, PEAK[name])
            if after is None:
                print(f"  ❌ {p} — 무음이다 (최대 {before}dB). 필터를 고쳐야 한다")
                sys.exit(1)
            print(f"  ✓ {p}  {before:.1f} → {after:.1f}dB")
            continue
        print(f"  ✓ {p}")


if __name__ == "__main__":
    main()
