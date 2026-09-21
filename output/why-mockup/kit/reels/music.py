"""WHY? 시리즈 오리지널 BGM — 경쾌한 마림바 팝 (직접 합성, 저작권 없음)
장면에 맞춰 편곡이 바뀜: 훅/상황=가볍게, 슈퍼훅=빌드업, 퀴즈=긴장(드럼 빠짐), 정답~=풀밴드+멜로디, CTA=테마 멜로디 마무리"""
import json, sys
import numpy as np

SR = 44100
BPM = 112
BEAT = 60 / BPM
rng = np.random.default_rng(3)

N = lambda m: 440 * 2 ** ((m - 69) / 12)   # midi -> Hz

# F장조: F - C - Dm - Bb (I V vi IV)
CHORDS = [(53, [65, 69, 72]), (48, [64, 67, 72]), (50, [65, 69, 74]), (46, [65, 70, 74])]
ARP = [0, 1, 2, 1, 2, 1, 0, 2]      # 8분음표 아르페지오 패턴
# 2마디 테마 멜로디 (시리즈 시그니처): (beat offset, midi, len)
THEME = [(0, 77, .5), (.5, 81, .5), (1, 84, 1), (2.5, 81, .5), (3, 79, 1),
         (4, 76, .5), (4.5, 77, .5), (5, 79, .5), (5.5, 81, .5), (6, 77, 1.5)]


def env(n, a, r):
    t = np.arange(n) / SR
    return np.minimum(1, t / a) * np.exp(-t / r)


def marimba(f, dur=.5):
    n = int(dur * SR); t = np.arange(n) / SR
    return (np.sin(2*np.pi*f*t) + .25*np.sin(2*np.pi*f*4*t)*np.exp(-t/.03)) * env(n, .002, .16)


def bell(f, dur=.8):
    n = int(dur * SR); t = np.arange(n) / SR
    return (np.sin(2*np.pi*f*t) + .35*np.sin(2*np.pi*f*2*t) + .12*np.sin(2*np.pi*f*3*t)) * env(n, .004, .28)


def bass(f, dur):
    n = int(dur * SR); t = np.arange(n) / SR
    w = np.sin(2*np.pi*f*t) + .3*np.sin(2*np.pi*f*2*t)
    return w * np.minimum(1, t/.005) * np.exp(-t/.35) * np.minimum(1, (dur - t)/.02)


def kick():
    n = int(.25 * SR); t = np.arange(n) / SR
    f = 50 + 90 * np.exp(-t * 30)
    return np.sin(2*np.pi*np.cumsum(f)/SR) * env(n, .001, .1)


def snap():  # 부드러운 핑거스냅/클랩
    n = int(.12 * SR)
    x = rng.standard_normal(n); x = x - np.convolve(x, np.ones(8)/8, 'same')
    return x * env(n, .001, .025) * .5 + np.sin(2*np.pi*1900*np.arange(n)/SR) * env(n, .001, .01) * .2


def hat():
    n = int(.04 * SR)
    x = rng.standard_normal(n); x = x - np.convolve(x, np.ones(4)/4, 'same')
    return x * env(n, .0005, .008) * .25


def pad(fs, dur):
    n = int(dur * SR); t = np.arange(n) / SR
    w = sum(np.sin(2*np.pi*N(m)*t) + .2*np.sin(2*np.pi*N(m)*2.003*t) for m in fs)
    a = np.minimum(1, t/.4) * np.minimum(1, (dur - t)/.4)
    return w * a * .12


def riser(dur):
    n = int(dur * SR); t = np.arange(n) / SR
    f = 300 + 900 * (t/dur) ** 2
    return np.sin(2*np.pi*np.cumsum(f)/SR) * (t/dur) ** 2 * .25


def add(buf, x, t, g=1.0):
    s = int(t * SR)
    if s >= len(buf) or s < 0: return
    e = min(len(buf), s + len(x)); buf[s:e] += x[:e - s] * g


SECTION = {  # arp, bass, kick, snap, hat, pad, lead
    'hook':    (1, 1, 1, 0, 1, 0, 1),
    'context': (1, 1, 0, 0, 1, 1, 0),
    'super':   (1, 1, 1, 1, 1, 0, 0),
    'quiz':    (1, 0, 0, 0, 0, 1, 0),
    'bars':    (1, 1, 1, 1, 1, 0, 1),
    'compare': (1, 1, 1, 1, 1, 0, 1),
    'twist':   (1, 1, 1, 1, 1, 0, 0),
    'facts':   (1, 1, 0, 1, 1, 1, 0),
    'verdict': (0, 1, 1, 1, 0, 0, 0),
    'script':  (1, 1, 0, 1, 1, 1, 0),
    'cta':     (1, 1, 1, 1, 1, 0, 1),
}


def compose(ep, total, speed):
    sc = [(s / speed, k) for s, k in json.load(open(f'scenes{ep}.json'))]
    sec_at = lambda t: [k for s, k in sc if s <= t + 1e-6][-1]
    L = np.zeros(int((total + 3) * SR)); R = np.zeros_like(L)
    nbeats = int(total / BEAT) + 2
    theme_start = {}
    for b in range(nbeats):
        t0 = b * BEAT
        k = sec_at(t0); arp, bs, kk, sn, hh, pd, ld = SECTION[k]
        bar, beat = divmod(b, 4)
        root, tri = CHORDS[bar % 4]
        if beat == 0 and pd:
            p = pad(tri, 4 * BEAT); add(L, p, t0); add(R, p, t0)
        for h in range(2):   # 8분 음표
            t = t0 + h * BEAT / 2
            if arp:
                m = tri[ARP[(beat*2 + h) % 8]] + (12 if (k in ('quiz',) and h) else 0)
                x = marimba(N(m + 12)) * (.32 if k != 'quiz' else .24)
                add(L, x, t, .9 if h else 1.1); add(R, x, t, 1.1 if h else .9)
            if hh:
                x = hat(); add(L, x, t + (0.012 if h else 0), .8); add(R, x, t, .6)
        if bs and beat in (0, 2):
            x = bass(N(root - 12 + (7 if beat == 2 and bar % 2 else 0)), BEAT * 1.8) * .55
            add(L, x, t0); add(R, x, t0)
        if kk and beat in (0, 2):
            x = kick() * .7; add(L, x, t0); add(R, x, t0)
        if sn and beat in (1, 3):
            x = snap(); add(L, x, t0, .7); add(R, x, t0, .9)
        # 테마 멜로디: 해당 섹션 시작 후 첫 마디 경계에서 2마디 연주
        if ld and beat == 0 and bar % 2 == 0 and theme_start.get(k) is None:
            theme_start[k] = t0
            for off, m, ln in THEME:
                x = bell(N(m), ln * BEAT + .3) * .28
                add(L, x, t0 + off * BEAT, .9); add(R, x, t0 + off * BEAT, 1.1)
    # 퀴즈 끝 → 정답 직전 라이저
    for i, (s, k) in enumerate(sc):
        if k == 'quiz' and i + 1 < len(sc):
            nxt = sc[i + 1][0]; x = riser(1.2); add(L, x, nxt - 1.2); add(R, x, nxt - 1.2)
    out = np.stack([L, R], 1)[: int(total * SR)]
    fade = int(1.2 * SR); out[-fade:] *= np.linspace(1, 0, fade)[:, None]
    fin = int(.05 * SR); out[:fin] *= np.linspace(0, 1, fin)[:, None]
    return out / (np.abs(out).max() + 1e-9)


if __name__ == '__main__':
    ep, total, speed = int(sys.argv[1]), float(sys.argv[2]), float(sys.argv[3])
    np.save(f'out/music{ep}.npy', compose(ep, total, speed))
