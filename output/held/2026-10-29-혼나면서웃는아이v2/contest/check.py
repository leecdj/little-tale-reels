#!/usr/bin/env python3
"""먹인 소리(.say-2.mp3) ↔ 돌아온 클립 소리 — 상호상관으로 지연·유사도를 잰다. 이것 하나만 믿는다."""
import subprocess, sys, pathlib, numpy as np
HERE = pathlib.Path(__file__).resolve().parent
REF  = HERE.parent / "clips" / ".say-2.mp3"
SR = 16000
def wav(p):
    r = subprocess.run(["ffmpeg","-v","error","-i",str(p),"-ac","1","-ar",str(SR),"-f","f32le","-"],capture_output=True)
    return np.frombuffer(r.stdout, dtype=np.float32)
ref = wav(REF); ref = ref - ref.mean()
print(f"{'판':<44}{'길이':>6}{'지연(ms)':>10}{'상관':>7}")
for f in sorted(HERE.glob("A*.mp4")):
    x = wav(f); x = x - x.mean()
    n = min(len(x), len(ref))
    a, b = x[:n], ref[:n]
    # ±1초 범위 지연 탐색
    best = (0, -1.0)
    for lag in range(-SR, SR+1, 8):
        if lag >= 0: aa, bb = a[lag:], b[:n-lag]
        else:        aa, bb = a[:n+lag], b[-lag:]
        if len(aa) < SR: continue
        c = float(np.dot(aa, bb) / (np.linalg.norm(aa)*np.linalg.norm(bb) + 1e-9))
        if c > best[1]: best = (lag, c)
    lag, c = best
    print(f"{f.name:<44}{len(x)/SR:>6.2f}{lag*1000/SR:>+10.0f}{c:>7.3f}")
