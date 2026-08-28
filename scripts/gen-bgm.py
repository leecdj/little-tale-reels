#!/usr/bin/env python3
"""릴스 BGM 생성 — 우리가 만든다. 저작권 0 · 표기 0 · 길이는 편에 맞춘다.

왜 생겼나 (2026-08-18):
  인스타 앱 음원을 얹으면 **대사가 묻힌다**(사용자 지적). 우리 합성은 대사 구간에서 음악을
  자동으로 눌러주는 더킹(`compose-reel.sh` sidechaincompress)을 이미 갖고 있어서,
  `bgm.mp3` 만 있으면 말이 안 묻힌다. 문제는 **곡을 어디서 얻느냐** 였다.

  · Pixabay CDN 직접 받기 → **403**   · Pixabay API → **음악 엔드포인트가 없다**(`/api/audio/` 403)
  · YouTube 오디오 보관함 → 로그인 필요   · CC BY 곡 → **캡션에 크레딧**이 들어가 자리를 먹는다
  → 그래서 만든다. 길이를 우리가 정하니 **릴스 내내 안 끊긴다**.

🔴 사용자 주문 (2026-08-18): *"좀 더 드라마 같으면 좋겠어. 너무 calm 하지 말고 집중 잘 되게
   악기들을 많이 넣어서."* → 패드만 깔지 않는다. 층을 넷 쌓는다:
     ① 스트링 패드(코드)  ② 아르페지오(뮤직박스/피아노 결)  ③ 베이스 펄스(심장)  ④ 셰이커
   그리고 **코드 진행**(Am–F–C–G)과 **후반 고조**로 «이야기가 진행되는» 느낌을 만든다.

사용법:
  python3 scripts/gen-bgm.py <출력.mp3> --sec 28.3            # 편 길이에 맞춰
  python3 scripts/gen-bgm.py <출력.mp3> --sec 28.3 --mood warm|tense|bright
"""
import argparse
import json
import os
import subprocess
import sys

import _needs_img  # noqa: F401  (PIL/numpy 없으면 가진 인터프리터로 재실행)
import numpy as np

SR = 44100
# 코드 진행 — 반음 오프셋(A마이너 기준). 드라마의 기본 골격이고 마지막 G가 «다음»을 연다.
MOODS = {
    "warm":   [(-3, [0, 3, 7, 10]), (-7, [0, 4, 7, 11]), (0, [0, 4, 7, 11]), (-5, [0, 4, 7, 10])],
    "tense":  [(-3, [0, 3, 7, 10]), (-4, [0, 3, 6, 10]), (-3, [0, 3, 7, 10]), (-1, [0, 4, 7, 10])],
    "bright": [(0, [0, 4, 7, 11]), (-5, [0, 4, 7, 11]), (-3, [0, 3, 7, 10]), (-7, [0, 4, 7, 11])],
    # 🔴 아래 둘은 2026-08-18 사용자 주문("노래를 다양하게 — 브랜드 곡을 여러 개")으로 추가.
    #    피드에서 편마다 같은 곡이 깔리면 «같은 영상»으로 읽힌다. 은행에서 돌려 쓴다.
    # hush — 잠자리·밤 편. 4도 진행으로 해결을 미루고 마지막에 제자리로 돌아온다
    "hush":   [(-5, [0, 4, 7, 11]), (-10, [0, 4, 7, 11]), (-3, [0, 3, 7, 10]), (-5, [0, 4, 7, 11])],
    # playful — 장난·놀이 편. 밝은 자리에서 2도 위로 튀어 «까부는» 느낌을 준다
    "playful": [(0, [0, 4, 7, 11]), (2, [0, 3, 7, 10]), (-3, [0, 3, 7, 10]), (-5, [0, 4, 7, 10])],
}


def hz(semi, base=220.0):
    return base * (2 ** (semi / 12.0))


def pad(t, freqs, amp):
    """스트링 패드 — 배음을 살짝 섞고 느린 흔들림을 준다(고정 사인은 «기계»로 들린다)."""
    out = np.zeros_like(t)
    for i, f in enumerate(freqs):
        det = 1 + 0.0015 * (i - 1)          # 살짝 디튠 = 여러 악기가 겹친 느낌
        out += np.sin(2 * np.pi * f * det * t) * (0.9 ** i)
        out += 0.25 * np.sin(2 * np.pi * 2 * f * t) * (0.7 ** i)
    lfo = 1 + 0.10 * np.sin(2 * np.pi * 0.22 * t)
    return out * amp * lfo / max(1, len(freqs))


def pluck(dur, f, amp, decay=6.0):
    """아르페지오 한 음 — 감쇠가 빠른 음이라 뮤직박스/피아노처럼 들린다."""
    t = np.arange(int(SR * dur)) / SR
    env = np.exp(-decay * t)
    w = np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) + 0.12 * np.sin(2 * np.pi * 3 * f * t)
    return w * env * amp


def shaker(n, every, amp):
    """셰이커 — 노이즈 짧은 감쇠. 리듬이 생기면 «집중»이 붙는다."""
    out = np.zeros(n)
    L = int(SR * 0.06)
    e = np.exp(-40 * np.arange(L) / SR)
    rng = np.random.RandomState(7)
    for s in range(0, n - L, int(SR * every)):
        out[s:s + L] += rng.randn(L) * e * amp
    return out


def build(sec, mood):
    prog = MOODS[mood]
    n = int(SR * sec)
    t = np.arange(n) / SR
    mix = np.zeros(n)
    bar = sec / len(prog)                      # 코드 하나가 차지하는 시간
    beat = bar / 4                             # 아르페지오 간격

    for bi, (root, chord) in enumerate(prog):
        s0, s1 = int(SR * bar * bi), min(n, int(SR * bar * (bi + 1)))
        tt = t[s0:s1] - t[s0]
        freqs = [hz(root + c) for c in chord]
        # ① 패드 — 후반으로 갈수록 커진다(고조)
        grow = 0.75 + 0.35 * (bi / max(1, len(prog) - 1))
        mix[s0:s1] += pad(tt, freqs, 0.16 * grow)
        # ③ 베이스 펄스 — 심장처럼. 낮은 음이 들어가면 «드라마»가 된다
        b = hz(root - 12)
        env = 0.5 + 0.5 * np.sin(2 * np.pi * (1 / (beat * 2)) * tt - np.pi / 2)
        mix[s0:s1] += np.sin(2 * np.pi * b * tt) * (env ** 3) * 0.22 * grow
        # ② 아르페지오 — 코드 음을 위아래로 훑는다
        seq = [0, 2, 1, 3, 2, 1] if bi % 2 == 0 else [3, 1, 2, 0, 1, 2]
        for k, ci in enumerate(seq):
            st = s0 + int(SR * beat * k * (4 / len(seq)))
            f = hz(root + chord[ci] + 12)
            p = pluck(min(beat * 1.6, (n - st) / SR), f, 0.13 * grow)
            mix[st:st + len(p)] += p[: max(0, n - st)]

    # ④ 셰이커 — 후반부에만 넣어 «조여드는» 느낌
    half = n // 2
    mix[half:] += shaker(n - half, beat / 2, 0.010)

    # 페이드 + 안전 마진(더킹이 눌러야 하므로 애초에 크게 만들지 않는다)
    fi, fo = int(SR * 1.2), int(SR * 1.8)
    mix[:fi] *= np.linspace(0, 1, fi)
    mix[-fo:] *= np.linspace(1, 0, fo)
    mix /= max(1e-9, np.abs(mix).max())
    return (mix * 0.72 * 32767).astype(np.int16)


# ── SC(시트콤) — 비트를 따라가는 극음악 ─────────────────────────────────────────
# 🔴 2026-08-19 사용자 판정 「노래가 재미없어, 드라마틱하지 않아」.
#    무드 하나로 30초를 채우면 음악이 이야기를 «모르는» 채로 흐른다 — 시트콤 스코어는
#    비트를 따라간다: 평화 → 긴장 → 조임 → **반전 직전 무음 → 스팅** → 까불기 → 정산.
#    반전 직전의 0.35초 무음이 핵심이다 — 웃음의 «사이»를 음악이 만들어 준다.
def build_sc(sec, sections):
    """sections = [(t0, t1, beat)] — storyboard 컷 경계. 마지막 뒤는 CTA 로 본다."""
    n = int(SR * sec)
    t = np.arange(n) / SR
    mix = np.zeros(n)

    def seg(t0, t1):
        s0, s1 = max(0, int(SR * t0)), min(n, int(SR * t1))
        return s0, s1, t[s0:s1] - t0

    CH = {"maj": [0, 4, 7, 11], "min": [0, 3, 7, 10], "dim": [0, 3, 6, 10]}
    esc_i, esc_n = 0, max(1, sum(1 for *_, b in sections if b == "esc"))
    for t0, t1, beat in sections:
        s0, s1, tt = seg(t0, t1)
        if s1 <= s0:
            continue
        dur = t1 - t0
        if beat in ("setup",):                      # 평화 — C 메이저, 가볍게, 베이스 없음
            mix[s0:s1] += pad(tt, [hz(3 + c) for c in CH["maj"]], 0.14)
            for k in range(int(dur / 0.9)):
                st = s0 + int(SR * 0.9 * k)
                pl = pluck(0.8, hz(15 + [0, 4, 7][k % 3]), 0.10)
                mix[st:st + len(pl)] += pl[: max(0, n - st)]
        elif beat == "trigger":                     # 첫 그늘 — A 마이너, 베이스 심장 시작
            mix[s0:s1] += pad(tt, [hz(0 + c) for c in CH["min"]], 0.15)
            env = 0.5 + 0.5 * np.sin(2 * np.pi * 1.4 * tt - np.pi / 2)
            mix[s0:s1] += np.sin(2 * np.pi * hz(-12) * tt) * (env ** 3) * 0.16
        elif beat == "esc":                         # 조임 — 커지고 빨라진다
            esc_i += 1
            g = 0.9 + 0.45 * (esc_i / esc_n)
            root = 0 if esc_i % 2 else 5            # Am ↔ Dm
            mix[s0:s1] += pad(tt, [hz(root + c) for c in CH["min"]], 0.13 * g)
            env = 0.5 + 0.5 * np.sin(2 * np.pi * (1.4 + 0.5 * esc_i) * tt - np.pi / 2)
            mix[s0:s1] += np.sin(2 * np.pi * hz(root - 12) * tt) * (env ** 3) * 0.20 * g
            step = max(0.22, 0.45 - 0.08 * esc_i)   # 아르페지오가 점점 촘촘해진다
            for k in range(int(dur / step)):
                st = s0 + int(SR * step * k)
                pl = pluck(step * 1.5, hz(root + 12 + CH["min"][k % 4]), 0.11 * g)
                mix[st:st + len(pl)] += pl[: max(0, n - st)]
            mix[s0:s1] += shaker(s1 - s0, 0.22, 0.008 * g)
        elif beat == "turn":                        # 🔴 무음 한 박자 → 스팅 → 긴장 유지
            pre = int(SR * 0.35)
            mix[max(0, s0 - pre):s0] *= np.linspace(1, 0.05, min(pre, s0))
            boom = pluck(0.9, hz(-24), 0.34, decay=3.0)          # 낮은 쿵
            stab = sum(pluck(0.7, hz(5 + c), 0.16, decay=4.0) for c in CH["dim"][:3])
            for w in (boom, stab):
                mix[s0:s0 + len(w)] += w[: max(0, n - s0)]
            hold0 = s0 + int(SR * 0.5)
            if s1 > hold0:
                mix[hold0:s1] += pad(t[hold0:s1] - t[hold0], [hz(7 + c) for c in CH["min"]], 0.09)
        elif beat == "tag":                         # 까불기 — G 스타카토 + 셰이커
            for k in range(int(dur / 0.28)):
                st = s0 + int(SR * 0.28 * k)
                pl = pluck(0.22, hz(10 + [0, 4, 7, 12][k % 4]), 0.13, decay=9.0)
                mix[st:st + len(pl)] += pl[: max(0, n - st)]
            mix[s0:s1] += shaker(s1 - s0, 0.14, 0.010)
        elif beat == "button":                      # 정산 — F→C 해소, 따뜻하게
            half = s0 + (s1 - s0) // 2
            mix[s0:half] += pad(t[s0:half] - t0, [hz(8 + c) for c in CH["maj"]], 0.15)
            mix[half:s1] += pad(t[half:s1] - t[half], [hz(3 + c) for c in CH["maj"]], 0.16)
    # CTA 아웃트로 — 마지막 컷 뒤: 올라가는 아르페지오 + 마침 화음 («다음 편»을 연다)
    cta0 = sections[-1][1] if sections else 0
    s0, s1, tt = seg(cta0, sec)
    if s1 > s0:
        for k, semi in enumerate([3, 7, 10, 15]):
            st = s0 + int(SR * 0.22 * k)
            pl = pluck(0.9, hz(semi), 0.13)
            mix[st:st + len(pl)] += pl[: max(0, n - st)]
        mix[s0:s1] += pad(tt, [hz(-5 + c) for c in CH["maj"]], 0.13)
    fi, fo = int(SR * 0.6), int(SR * 1.5)
    mix[:fi] *= np.linspace(0, 1, fi)
    mix[-fo:] *= np.linspace(1, 0, fo)
    mix /= max(1e-9, np.abs(mix).max())
    return (mix * 0.72 * 32767).astype(np.int16)


# 🔴 무드는 **대본의 감정에서 파생한다** (2026-08-18 사용자 지시 — 사람이 매번 고르지 않는다).
#    기준은 «이 편이 어떻게 닫히나»다: 마지막 컷 감정이 편의 뒷맛을 정하기 때문이다.
#    미워 편(마지막 감정 «기쁨")이 사용자 청취로 bright 를 골랐고, 이 표가 같은 답을 낸다.
MOOD_BY_EMOTION = {
    "기쁨": "bright", "놀이": "bright", "관계": "bright",     # 해소로 닫힌다
    "쉼": "warm", "전개": "warm", "다짐": "warm",             # 잔잔하게 닫힌다
    "좌절": "tense", "이별": "tense", "호기심": "tense",       # 안 닫히고 열린다
}


# ─────────────────────────────────────────────────────────────────────────────
# Lyria 3 — 편마다 «상황에 맞는» 곡을 진짜 음악 모델로 만든다 (2026-08-19 사용자 확정)
#
# 왜 바꿨나: 위의 사인파 합성은 **사건이 안 일어난다.** 실측(깜깜한방 재료로 비교):
#     온셋 밀도  사인파 0.9회/초  ·  Lyria 2.7~4.0회/초   ← 3~4배
#   사용자 판정도 같았다 — 「노래가 별로야, 청각적으로 몰입감을 주는 노래가 아니네」,
#   「드라마처럼, 잔잔하지 않아야 해」. 얇은 게 아니라 **비어 있는** 것이었다.
#
# 🔴 프롬프트는 **대본에서 파생한다.** 사람이 매번 고르지 않는다 — 위 `MOOD_BY_EMOTION`
#    과 같은 규율이다. 다만 그 표는 **마지막 컷 감정 하나**만 봐서, 밤에 무서워하는
#    편(깜깜한방)이 마지막이 «기쁨»이라는 이유로 `bright`(밝은 장조)를 받았다.
#    여기서는 **감정 곡선 전체 + 무대(theme) + 형식**을 태운다. 곡선이 곧 드라마다.
#
# 🔴 드라마 강도는 **고정**이다. 편마다 바뀌는 건 «색»(악기·무대)이지 «세기»가 아니다.
#    3안 청음에서 이긴 B안의 성질을 그대로 뼈대로 굳혔다 — 스타카토 아티큘레이션 ·
#    악기 많이 · 타악으로 박아주기 · 끝으로 갈수록 세짐(실측 +4.9dB).
#
# 비용: $X/곡 (Lyria 3 Clip 30s · 공식 가격표 2026-08-19 확인). 릴스 1편 원가
#    $X 대비 3%. 🔴 그래도 **캐시한다** — 재합성은 한 편에 여러 번 돈다.
# 🔴 모델은 **편 길이가 고른다.** 짧은 걸 쓰면 뒤가 조용히 잘린다 —
#    합성은 성공하고 마지막 몇 초만 무음이라 **아무도 못 잡는다**(ffmpeg 은 -t 가 원본보다
#    길면 원본 길이만 낸다. 오류가 아니다).  실측 2026-08-19:
#      lyria-3-clip-preview  →  30.72초  ·  $X
#      lyria-3-pro-preview   →  65.41초  ·  $X
LYRIA_MODELS = [("lyria-3-clip-preview", 30.7, 0.04),
                ("lyria-3-pro-preview", 65.4, 0.08)]


# ── 카드뉴스에서 구운 릴스 (2026-08-26 · ADR-0075) ─────────────────────────
# 🔴 이 경로는 **Lyria 를 한 번도 못 쓰고 있었다.** `lyria_prompt()` 가 `storyboard.json`
#    을 읽는데 카드뉴스 편에는 그 파일이 없다 — 그래서 조용히 사인파 폴백으로 떨어졌고,
#    그 폴백은 **2026-08-19 에 이미 반려된 소리**다(「사건이 안 일어난다」).
#    게다가 `build()` 는 코드 4개를 **편 길이 전체에** 늘여서 40초 편이면 코드 하나가
#    10초다. 사용자 판정: 「4편 다 노래들이 우울하다」(2026-08-26). 원인이 이것이다.
#
# 🔴 그리고 «우울»의 절반은 **레퍼런스 선택**이었다 — meta.json 의 `music` 이 네 편 다
#    느린 단조 피아노였다(Clair de Lune · Nuvole Bianche · River Flows in You ·
#    Energy Flow). 그래서 여기서는 그 이름을 프롬프트에 **안 태운다.**
_CN_PALETTE = {
    "부부":   "warm strings, felt piano, gentle horn, soft mallets",
    "엄마":   "felt piano, glockenspiel, warm strings, light woodwind",
    "아빠":   "acoustic guitar, felt piano, warm strings, soft brush percussion",
    "가족":   "storybook orchestra — warm strings, glockenspiel, woodwinds, hand percussion",
}
_CN_PALETTE_DEFAULT = "storybook orchestra — warm strings, glockenspiel, woodwinds"

# 🔴 «따뜻하고 잔잔하게»가 모든 편에 맞는 건 아니다 (2026-08-26 사용자 지시:
#    「노래도 좀 자극적이게 빠르게 하던가 재밌는 노래로」).
#    위 3박자는 감정을 내려놓는 편(내사람·내일이면)의 것이다. 상태가 컷마다
#    **바뀌는 걸 보여 주는** 편(배터리 %)에서는 곡도 같이 움직여야 «넘어간다»가 산다.
#    고르는 자리: `meta.json` 의 `bgm_mood` 또는 `--mood`. 없으면 예전 그대로다.
_CN_MOODS = {
    "warm": {
        "shape": ("SHAPE: open with one clear question — a single held chord answered by a small "
                  "motif; keep gentle forward motion through the middle with layers joining one at "
                  "a time; land warm and resolved, settled rather than triumphant."),
        "feel": ("🔴 FEELING: hopeful, warm, tender. MAJOR tonality throughout. "
                 "This must NOT be sad. No melancholy solo-piano ballad, no somber minor-key "
                 "lament, no funeral pace, no ambient drone."),
        "craft": ("CRAFT: audible steady pulse from the first bar, light percussion keeping time, "
                  "staccato articulation, many instruments rather than a thin pad, "
                  "growing steadily toward the end."),
        "tempo": "TEMPO: 78-88 BPM.",
        "extra": "",
    },
    "playful": {
        "shape": ("SHAPE: start immediately with the full groove — no slow intro, no fade-in. "
                  "Keep one bouncy repeating hook running the whole way through and add a new "
                  "layer every few bars so it keeps lifting; finish on a bright confident tag."),
        "feel": ("🔴 FEELING: bright, playful, upbeat, a little cheeky — the feel of a fun explainer "
                 "clip, not a lullaby. MAJOR tonality throughout. This must NOT be sad, sleepy, "
                 "tender or ambient. No felt piano ballad, no soft pad, no rubato."),
        "craft": ("CRAFT: strong danceable backbeat with claps and shaker from bar one, bouncy "
                  "staccato bassline, plucked and mallet instruments carrying the hook, playful "
                  "syncopation, short bright stabs. Keep it busy and moving — never a thin pad."),
        "tempo": "TEMPO: 108-120 BPM.",
        "extra": ("INSTRUMENT OVERRIDE: marimba, pizzicato strings, ukulele, glockenspiel, "
                  "hand claps, shaker, light kick and snare, bright synth plucks.\n"),
    },
}


def lyria_prompt_cardnews(folder, mood=None):
    """카드뉴스 슬라이드 → 영어 음악 프롬프트. (프롬프트, 초) 를 돌려준다.

    대본이 없으니 «컷별 감정 곡선» 대신 이 포맷이 늘 같은 **3박자**를 쓴다:
    질문을 던지고 → 부모 옆에 앉아 같이 걷고 → 따뜻하게 내려놓는다.
    """
    meta = {}
    mp = os.path.join(folder, "meta.json")
    if os.path.exists(mp):
        meta = json.load(open(mp, encoding="utf-8"))
    plan_p = os.path.join(folder, ".reel-plan.json")
    if os.path.exists(plan_p):
        _plan = json.load(open(plan_p, encoding="utf-8"))
        # 🔴 «total» 은 컷 초의 **합계**고, 실제 영상은 페이지 넘김만큼 짧다.
        #    total_xf 가 있으면 그게 진짜 길이다 — 합계로 곡을 잡으면 매 편 2~3초 길다.
        sec = float(_plan.get("total_xf") or _plan["total"])
    else:
        raise FileNotFoundError(".reel-plan.json 이 없습니다 — cardnews-to-reel.sh 를 먼저 도세요")

    palette = _CN_PALETTE.get(str(meta.get("casting", "")), _CN_PALETTE_DEFAULT)
    subject = str(meta.get("subtopic") or meta.get("title") or "a parent at the end of the day")
    m = _CN_MOODS.get(mood or str(meta.get("bgm_mood") or "warm"), _CN_MOODS["warm"])

    return ("Instrumental score for a short vertical storybook video about "
            f"{subject}. No vocals, no lyrics, no sound effects, no spoken word.\n"
            f"INSTRUMENTS: {palette}, plus glockenspiel and celesta in the high register.\n"
            f"{m['extra']}"
            f"{m['shape']}\n{m['feel']}\n{m['craft']}\n{m['tempo']}", round(sec, 1))


def lyria_model_for(sec):
    """(모델, 단가) — 편 길이를 담을 수 있는 **가장 싼** 모델."""
    for name, cap, price in LYRIA_MODELS:
        if sec <= cap - 0.5:                 # 0.5초는 페이드·반올림 여유
            return name, price
    return LYRIA_MODELS[-1][0], LYRIA_MODELS[-1][2]

# 감정 → 곡이 그 자리에서 무엇을 하나. 대본 감정 이름은 acting-map 과 같은 어휘다.
_ARC = {
    "좌절": "sinking, weight pressing down",
    "호기심": "tiptoeing, small curious steps",
    "전개": "unfolding, moving forward",
    "다짐": "steadying, gathering resolve",
    "관계": "warming, two voices meeting",
    "기쁨": "bright release, opening up",
    "이별": "aching, pulling away",
    "쉼": "settling, letting go",
    "놀이": "bouncing, mischief",
    "안심": "easy and settled",
    "불안": "uneasy, something is off",
    "당황": "flustered, tripping over itself",
    "폭로": "the reveal — everything lands at once",
}

# 무대 → 악기 색. 세기가 아니라 **색**만 바꾼다 (드라마 강도는 아래 뼈대가 고정).
_PALETTE = {
    "밤": "music box, celesta, hushed low strings, soft mallets",
    "가족": "warm strings, felt piano, gentle horn",
    "밀리네 동네": "pizzicato strings, clarinet, hand percussion, wood blocks",
}
_PALETTE_DEFAULT = "storybook orchestra — strings, glockenspiel, woodwinds"


def lyria_prompt(folder):
    """대본 → 영어 음악 프롬프트. (프롬프트, 초) 를 돌려준다."""
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    m = d.get("meta") or {}
    cuts = [c for c in (d.get("cuts") or []) if c.get("kind") == "scene"]
    sec = float(m.get("coverSec") or 0) + sum(float(c.get("sec", 0)) for c in cuts) \
        + float(m.get("landSec") or 0) + float((d.get("cta") or {}).get("sec") or 0)
    sec = round(sec, 1)

    arc = [_ARC[e] for c in cuts if (e := c.get("emotion")) in _ARC]
    # 곡선이 길면 앞·중간·끝 셋으로 줄인다 — 지시문이 길수록 모델이 다 못 듣는다
    if len(arc) > 3:
        arc = [arc[0], arc[len(arc) // 2], arc[-1]]
    # 고음역 악기는 어느 편에나 들어간다 — 목소리 «위»에 앉는 자리가 비면 곡이 심심해진다.
    # 무대별 팔레트와 겹치면 같은 악기를 두 번 부르게 되므로 합치면서 중복을 턴다.
    _seen, _merged = set(), []
    for w in (_PALETTE.get(m.get("theme"), _PALETTE_DEFAULT)
              + ", glockenspiel, celesta, harp harmonics").split(", "):
        if w not in _seen:
            _seen.add(w); _merged.append(w)
    palette = ", ".join(_merged)

    # 🔴 SC(시트콤) 편은 «비트»가 곡의 뼈대다 — 평화·조임·반전·까불기가 초 단위로 박혀 있다.
    #    이걸 안 태우면 build_sc 가 만들던 «반전 직전의 사이»가 사라진다 (릴스 세션 요청).
    beats = ""
    if m.get("format") == "SC":
        try:
            secs, _ = sections_of(folder)
            names = [b for *_, b in secs if b]
            if names:
                beats = (f" Follow this comedic beat map in order: {', '.join(names)}. "
                         f"Leave a beat of near-silence right before the reveal.")
        except Exception:
            pass

    # 🔴 클립은 30초인데 편은 20~30초다. 뒤를 자르면 **고조를 잘라 버린다.**
    #    그래서 「정점을 여기까지 올려라」를 초로 박아 우리 창 안에서 절정이 오게 한다.
    peak = max(6, int(sec) - 4)

    # 🔴 템포도 **장면이 정한다.** 104 고정이 불 끈 방 이야기에 그대로 걸렸다.
    #    빠른 감정이 몇 개인지로 고른다 — 대본이 급하면 곡도 급하다.
    fast = sum(1 for c in cuts if c.get("emotion") in ("놀이", "기쁨", "당황", "호기심"))
    tempo = 78 + min(3, fast) * 9          # 78 · 87 · 96 · 105

    # 🔴 **음악을 목소리가 «없는» 자리에 놓는다** (2026-08-19 실측으로 다시 씀).
    #    첫 판은 사용자 주문(「드라마처럼, 잔잔하지 않게」)을 **모든 편에 상수로** 박았다 —
    #    `busy, many instruments, never calm, 104 BPM`. 결과는 「다 이상한데, 너무 안 어울려」.
    #    재보니 어긴 게 셋이었다:
    #      · 우리 릴스는 **말이 79%** 를 덮는다 → 실무는 VO 가 많으면 편성을 **비운다**
    #      · 음악 에너지의 **59% 가 말 대역(250~5kHz)** 에 있었다 → 정면충돌
    #      · 고역(>5kHz) 이 **0.2%** → 탁하면서 동시에 심심하다
    #    그래서 «세기»가 아니라 **«자리»**로 푼다: 저음은 목소리 아래, 반짝임은 목소리 위,
    #    가운데는 비운다. 드라마는 악기 수가 아니라 **리듬과 셈여림**에서 나온다.
    #    (실무 근거: voiceover-heavy 영상은 restrained melody · room in the midrange)
    return (
        f"Score for a children's animation short. A narrator speaks over this "
        f"almost the entire time — the music must leave room for a voice. "
        f"🔑 Arrangement: keep the midrange (250Hz-5kHz) mostly EMPTY. "
        f"Put the melody HIGH and delicate ({palette}) "
        f"and the weight LOW (soft upright bass, low piano, timpani rolls). "
        f"Few instruments sounding at once — sparse, lots of air. "
        f"Energy comes from RHYTHM and DYNAMIC SWELLS, not from stacking instruments. "
        f"It should feel like it is going somewhere, never a static ambient pad. "
        f"The piece moves through: {'; then '.join(arc)}. "
        f"It should reach its emotional peak by {peak} seconds. "
        f"Instrumental only — no vocals, no lyrics, no singing, no choir. "
        f"Tempo around {tempo} BPM.{beats}"
    ), sec


def _lyria_key():
    """GEMINI_API_KEY — 환경 우선, 없으면 마케팅 .env 의 마지막 값 (gen-voice.sh 와 같은 규율)."""
    k = os.environ.get("GEMINI_API_KEY")
    if k:
        return k
    env = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), ".env")
    if os.path.exists(env):
        for line in open(env, encoding="utf-8"):
            if line.startswith("GEMINI_API_KEY="):
                v = line.split("=", 1)[1].strip().strip('"').strip("'")
                if v:
                    k = v
    return k


def lyria_fetch(prompt, cache_dir, model):
    """프롬프트 → 30초 mp3 경로. 같은 프롬프트면 **다시 결제하지 않는다.**

    🔴 캐시가 필수인 이유: 재합성(`recompose-reel.sh`)은 한 편에 여러 번 돈다.
       오늘 깜깜한방 하나에 5번 돌았다 — 캐시가 없으면 그게 그대로 5번 청구다.
    """
    import base64
    import hashlib
    import urllib.error
    import urllib.request

    h = hashlib.sha256((model + "|" + prompt).encode()).hexdigest()[:12]
    os.makedirs(cache_dir, exist_ok=True)
    dst = os.path.join(cache_dir, f"lyria-{h}.mp3")
    if os.path.exists(dst) and os.path.getsize(dst) > 10000:
        return dst, True                                  # (경로, 캐시적중)

    key = _lyria_key()
    if not key:
        raise RuntimeError("GEMINI_API_KEY 없음")
    body = json.dumps({"contents": [{"parts": [{"text": prompt}]}]}).encode()
    url = (f"https://generativelanguage.googleapis.com/v1beta/models/"
           f"{model}:generateContent?key={key}")
    req = urllib.request.Request(url, data=body,
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=180) as res:
        d = json.loads(res.read())
    for c in d.get("candidates", []):
        for p in (c.get("content") or {}).get("parts", []):
            if "inlineData" in p:
                raw = base64.b64decode(p["inlineData"]["data"])
                if len(raw) < 10000:
                    raise RuntimeError(f"오디오가 너무 작다 ({len(raw)}바이트)")
                open(dst, "wb").write(raw)
                return dst, False
    raise RuntimeError(f"오디오가 안 왔다 (finishReason="
                       f"{[c.get('finishReason') for c in d.get('candidates', [])]})")


def lyria_fit(src, out, sec):
    """30초 클립을 편 길이로 자르고 끝을 접는다. 🔴 시작은 그대로 둔다 —
       훅 3초가 곡의 도입이라 여기를 건드리면 첫인상이 바뀐다."""
    have = float(subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", src],
        capture_output=True, text=True).stdout.strip() or 0)
    # 🔴 ffmpeg 은 -t 가 원본보다 길어도 **오류를 안 낸다** — 원본 길이만 내고 끝난다.
    #    그러면 릴스 뒤쪽이 조용히 무음이 되고, 합성도 게이트도 다 통과한다.
    if have < sec - 0.3:
        raise RuntimeError(f"곡이 {have:.1f}초인데 편은 {sec:.1f}초다 — 뒤가 잘린다")
    fade = min(1.2, sec * 0.08)

    # 🔴 **보이스오버 카브** — 목소리 대역을 곡에서 파낸다.
    #    사람 목소리는 250Hz~5kHz 에 산다. 우리 곡은 에너지의 **59%** 가 거기 있었고
    #    말이 영상의 **79%** 를 덮으니 둘이 내내 같은 자리를 놓고 싸운다.
    #    프롬프트로 「가운데를 비워라」를 지시해도 모델이 다 지키진 않으므로 **뒤에서 한 번 더 판다.**
    #    · 1.2kHz 중심 · 2.6옥타브 폭 ≈ 290Hz~4.9kHz 를 -5dB
    #    실무 권고는 2~4dB 인데, 그건 **이미 성긴 곡을 고른 뒤**의 값이다. 우리는 아직
    #    곡 자체가 가운데에 몰려 있어 더 판다. 프롬프트가 자리를 잡으면 이 값을 줄여야 한다.
    #    ⚠️ 레벨(-18dB)은 여기가 아니라 **합성**이 정한다 (compose-reel.sh) — 두 곳에서
    #       각각 줄이면 얼마나 줄었는지 아무도 모른다.
    # 첫 판은 중심을 1.2kHz 에 뒀는데 **거긴 에너지가 3.7% 뿐이었다** — 엉뚱한 데를 팠다.
    # 옥타브별로 다시 재고 자리를 잡았다 (2026-08-19 · 깜깜한방 실측):
    #     250~500Hz  33.7%  ← 음악에서 **제일 큰 대역**
    #     500~1k     14.3%
    #     1k~2k       3.7%   ← 첫 카브가 겨눴던 자리
    # 그리고 같은 날 잰 **아이 목소리 기본음이 208~390Hz** 였다. 둘이 같은 음을 낸다.
    # 그래서 ① 기본음 자리를 깊게 ② 명료도 대역을 얕게 ③ 위쪽은 살짝 올려 «반짝임»을 되찾는다.
    # (고역은 잘린 게 아니라 원래 41dB 낮았다 — 상한은 15.8kHz 로 멀쩡하다)
    carve = ("equalizer=f=350:t=o:w=1.3:g=-7,"      # ① 아이 목소리 기본음
             "equalizer=f=1500:t=o:w=1.5:g=-3,"     # ② 자음·명료도
             "treble=g=4:f=6000")                   # ③ 목소리 «위»는 안 겹친다
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", src, "-t", f"{sec:.2f}",
                    "-af", f"{carve},afade=t=out:st={max(0, sec - fade):.2f}:d={fade:.2f}",
                    "-ac", "2", "-b:a", "192k", out], check=True)


def _write(out, raw):
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(SR), "-ac", "1",
                    "-i", "pipe:0", "-b:a", "192k", out], input=raw, check=True)


def sections_of(folder):
    """SC 편의 (t0, t1, beat) 목록과 총 길이 — 커버는 1프레임이라 0에서 시작한다."""
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    cuts = [c for c in d.get("cuts", []) if c.get("kind") == "scene"]
    out, t0 = [], 0.0
    for c in cuts:
        sec = float(c.get("sec") or 0)
        out.append((round(t0, 2), round(t0 + sec, 2), c.get("beat") or ""))
        t0 += sec
    total = t0 + float((d.get("cta") or {}).get("sec") or 0)
    return out, round(total, 1)


def mood_of(folder):
    """(무드, 초) — 대본에서 파생. 마지막 컷 감정 · 총 길이(커버·착지·CTA 포함)."""
    import json
    d = json.load(open(f"{folder}/storyboard.json", encoding="utf-8"))
    m, cuts = d.get("meta") or {}, d.get("cuts") or []
    mood = MOOD_BY_EMOTION.get((cuts[-1] if cuts else {}).get("emotion"), "warm")
    sec = float(m.get("coverSec") or 0) + sum(float(c.get("sec", 0)) for c in cuts) \
        + float(m.get("landSec") or 0) + float((d.get("cta") or {}).get("sec") or 0)
    return mood, round(sec, 1)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out")
    ap.add_argument("--sec", type=float)
    ap.add_argument("--mood", choices=sorted(MOODS))
    ap.add_argument("--from", dest="folder", help="대본에서 무드·길이를 파생한다")
    ap.add_argument("--no-lyria", action="store_true",
                    help="Lyria 를 안 쓰고 사인파 합성으로 만든다(오프라인·시험용)")
    a = ap.parse_args()

    # 🔴 **Lyria 가 기본이다** (2026-08-19 사용자 확정). 아래 사인파 합성은 **폴백**으로 남는다 —
    #    API 가 죽었을 때 무음보다 낫고, 오프라인에서 파이프라인이 안 멈춘다.
    #    실패해도 절대 예외로 죽이지 않는다: BGM 은 릴스의 필수 부품이 아니다.
    if a.folder and not a.no_lyria:
        try:
            # 대본이 있으면 대본에서, 없으면 카드뉴스 슬라이드에서 (2026-08-26)
            if os.path.exists(os.path.join(a.folder, "storyboard.json")):
                prompt, sec = lyria_prompt(a.folder)
            else:
                prompt, sec = lyria_prompt_cardnews(a.folder, a.mood)
            sec = a.sec or sec
            model, price = lyria_model_for(sec)
            src, hit = lyria_fetch(prompt, os.path.join(a.folder, ".bgm-cache"), model)
            lyria_fit(src, a.out, sec)
            print(f"✅ {a.out} · {sec:.1f}초 · {model}"
                  f"{' (캐시 — 추가 결제 없음)' if hit else f' (신규 생성 ${price:.2f})'}"
                  f" · 저작권/표기 없음(우리 생성)")
            print(f"   🎵 {prompt[:110]}…")
            print("   👤 편 폴더에 두면 합성이 대사 구간에서 자동으로 눌러 깝니다(더킹)")
            return 0
        except Exception as e:
            # 🔴 이 폴백은 **2026-08-19 에 반려된 소리**다(「사건이 안 일어난다」).
            #    2026-08-26 에 카드뉴스 릴스 4편이 여기로 조용히 떨어져 나갔고
            #    사용자가 「노래들이 우울하다」로 잡았다. 이제 크게 알린다.
            print(f"🔴 Lyria 실패 — **반려된 사인파 폴백**으로 갑니다: {e}", file=sys.stderr)
            print("   👤 이 소리로 발행하지 마세요. 원인을 고치고 다시 도세요.", file=sys.stderr)

    if a.folder and os.path.exists(os.path.join(a.folder, "storyboard.json")):
        _d = json.load(open(os.path.join(a.folder, "storyboard.json"), encoding="utf-8"))
        if (_d.get("meta") or {}).get("format") == "SC":
            secs, total = sections_of(a.folder)
            raw = build_sc(total, secs).tobytes()
            _write(a.out, raw)
            print(f"✅ {a.out} · {total}초 · SC 극음악(비트 추종: "
                  f"{'·'.join(b for *_, b in secs)}) · 저작권/표기 없음(우리 생성)")
            print("   👤 반전 직전 0.35초 무음 → 스팅이 «사이»를 만든다 (REEL-SITCOM §4)")
            return
        dm, ds = mood_of(a.folder)
        a.mood = a.mood or dm
        a.sec = a.sec or ds
        print(f"· 대본에서 파생: 무드={dm} · 길이={ds}초 (마지막 컷 감정 기준)")
    if not a.sec:
        sys.exit("❌ --sec 또는 --from 이 필요합니다")
    a.mood = a.mood or "warm"
    raw = build(a.sec, a.mood).tobytes()
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "s16le", "-ar", str(SR), "-ac", "1",
                    "-i", "pipe:0", "-b:a", "192k", a.out], input=raw, check=True)
    print(f"✅ {a.out} · {a.sec:.1f}초 · {a.mood} · 저작권/표기 없음(우리 생성)")
    print("   👤 편 폴더에 bgm.mp3 로 두면 합성이 대사 구간에서 자동으로 눌러 깝니다(더킹)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
