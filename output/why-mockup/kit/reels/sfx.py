"""효과음 합성 + 이벤트 타임라인 믹스 → wav"""
import json, sys, wave
import numpy as np

SR = 44100
rng = np.random.default_rng(7)


def env(n, a=0.005, r=0.1):
    t = np.arange(n) / SR
    e = np.minimum(1, t / a) * np.exp(-t / r)
    return e


def tone(f, dur, r=0.15, a=0.004, harm=(1, .5, .25)):
    n = int(dur * SR); t = np.arange(n) / SR
    w = sum(h * np.sin(2 * np.pi * f * (k + 1) * t) for k, h in enumerate(harm))
    return w * env(n, a, r)


def noise(dur):
    return rng.standard_normal(int(dur * SR))


def lp(x, k):  # 간단한 이동평균 로우패스
    return np.convolve(x, np.ones(k) / k, mode='same')


def pop():
    n = int(.12 * SR); t = np.arange(n) / SR
    f = 900 * np.exp(-t * 18) + 350
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, .002, .035) * .8


def tick():
    return tone(2200, .04, .008, .001, (1,)) * .35


def whoosh():
    n = int(.42 * SR); t = np.arange(n) / SR
    x = noise(.42); x = lp(x, 9) - lp(x, 60)
    e = np.sin(np.pi * t / .42) ** 2
    return x * e * 1.4


def swish():
    return whoosh()[: int(.25 * SR)] * .6


def stamp():
    n = int(.35 * SR); t = np.arange(n) / SR
    body = np.sin(2 * np.pi * (140 * np.exp(-t * 9) + 55) * t) * env(n, .001, .09)
    crack = lp(noise(.35), 3) * env(n, .0005, .012) * .6
    return (body + crack) * 1.0


def thud():
    return np.concatenate([stamp() * 1.2, np.zeros(1)])


def ding():
    return tone(1318.5, .7, .22, .002, (1, .35, .12)) * .45 + tone(1975.5, .7, .16, .002, (1,)) * .2


def dingdong():
    a = tone(1046.5, 1.0, .35, .003, (1, .4, .15)) * .5   # C6
    b = tone(830.6, 1.3, .45, .003, (1, .4, .15)) * .5    # G#5
    out = np.zeros(int(1.8 * SR)); out[:len(a)] += a; s = int(.32 * SR); out[s:s + len(b)] += b
    return out


def click():
    return lp(noise(.05), 2) * env(int(.05 * SR), .0005, .006) * .7 + tone(1800, .05, .01, .001, (1,)) * .2


def rise():
    n = int(.9 * SR); t = np.arange(n) / SR
    f = 300 + 500 * t / .9
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.sin(np.pi * t / .9) * .18


def scratch():
    n = int(.3 * SR); t = np.arange(n) / SR
    x = lp(noise(.3), 4) * np.sin(np.pi * t / .3)
    return x * .5


def sweep(f0, f1, dur, r=.08, harm=(1, .3), curve=1.0):
    n = int(dur * SR); t = np.arange(n) / SR
    f = f0 + (f1 - f0) * (t / dur) ** curve
    ph = 2 * np.pi * np.cumsum(f) / SR
    w = sum(h * np.sin(ph * (k + 1)) for k, h in enumerate(harm))
    e = np.minimum(1, t / .004) * np.minimum(1, (dur - t) / .03)
    return w * e


def cat(*xs, gap=0.0):
    g = np.zeros(int(gap * SR)); out = []
    for x in xs: out += [x, g]
    return np.concatenate(out)


def tr_wipe():   # 쀼웅↑ 슬라이드 휘슬
    return sweep(420, 1500, .16, curve=.7) * .5


def tr_iris():   # 뽀-용 두 음
    a = tone(784, .09, .05, .002, (1, .4)) * .5
    b = tone(1175, .16, .08, .002, (1, .4)) * .5
    return cat(a, b)


def tr_bars():   # 따다닥 세 계단
    return cat(*[tone(f, .06, .03, .001, (1, .5, .2)) * .45 for f in (660, 880, 1320)], gap=.012)


def tr_zoom():   # 뾰로롱↓ 보잉
    n = int(.26 * SR); t = np.arange(n) / SR
    f = 520 + 260 * np.exp(-t * 14) * np.cos(2 * np.pi * 22 * t)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, .002, .09) * .6


def blip():      # 제목 강조용 짧은 뿅
    return sweep(700, 1400, .07, harm=(1,)) * .35


def zipdown():   # 취소선 찍-
    return sweep(1600, 500, .12, harm=(1, .25)) * .35


BANK = dict(pop=pop(), tick=tick(), whoosh=tr_wipe(), swish=blip(), tr_wipe=tr_wipe(), tr_iris=tr_iris(), tr_bars=tr_bars(), tr_zoom=tr_zoom(), stamp=stamp(), thud=thud(), ding=ding(),
            dingdong=dingdong(), click=click(), rise=rise(), scratch=zipdown())
GAIN = dict(tr_wipe=.8, tr_iris=.8, tr_bars=.8, tr_zoom=.8, whoosh=.6, swish=.7, tick=.6, pop=.55, stamp=.8, thud=1.0, ding=.7, dingdong=1.0, click=.8, rise=.5, scratch=.8)


MUSIC_GAIN = .45


def render(ep, total, speed):
    ev = json.load(open(f'sfx{ep}.json'))
    out = np.zeros(int((total + 2) * SR))
    for t, k in ev:
        s = int(max(0, t / speed) * SR)
        x = BANK[k] * GAIN[k]
        out[s:s + len(x)] += x[: len(out) - s]
    out = out[: int(total * SR)]
    st = np.stack([out, out], 1)
    import os
    if os.path.exists(f'out/music{ep}.npy'):
        mus = np.load(f'out/music{ep}.npy')[: len(st)]
        # 효과음 나올 때 음악 살짝 줄이기(덕킹)
        lvl = np.convolve(np.abs(out), np.ones(2205) / 2205, 'same')
        duck = 1 - np.clip(lvl * 3, 0, .45)
        st[: len(mus)] += mus * (MUSIC_GAIN * duck[: len(mus), None])
    st = np.tanh(st * 1.2) * .85
    pcm = (st * 32767).astype('<i2')
    with wave.open(f'out/sfx{ep}.wav', 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(pcm.tobytes())


if __name__ == '__main__':
    ep, total, speed = int(sys.argv[1]), float(sys.argv[2]), float(sys.argv[3])
    render(ep, total, speed)
