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
    a = ap.parse_args()
    if a.folder:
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
