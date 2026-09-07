#!/usr/bin/env python3
"""BGM 을 «어디서부터» 깔지 재서 고른다 — `meta.bgmFrom` 값.

🔴 왜 있나 (2026-08-27 실측 · 사용자 「음악이 잘 쭉 잘 깔린게 맞나? 앞에서 좀
   버벅거리는거같아서 소리가」). Lyria 는 «도입부 → 전개»로 굽는다. 위험한물건 편
   `bgm.mp3` 를 1초 구간으로 재니 앞 19초가 −21~−32dB 로 성기고 20초 뒤가 −17~−13dB
   로 고르다. 우리는 그 성긴 도입부를 **대사 밑에** 깔고 있었다.

   곡이 들락날락하는 것이지 합성이 끊긴 게 아니라서 **어느 게이트도 안 걸렸다** —
   길이·정지·자막·픽셀 전부 통과하고 귀로만 잡힌다(CLAUDE.md §9 의 그 자리).

👉 «가장 고른 창»을 고른다: 편 길이만큼의 창을 0.5초씩 밀며 ① 평균이 높고
   ② 구간 간 흔들림(표준편차)이 작고 ③ 아주 조용한 구간(중앙값 −6dB 아래)이 적은
   창을 점수로 뽑는다. `aloop` 이 무한 반복이므로 시작점만 옮기면 편 전체가 그 구간을 쓴다.

사용법:
    python3 scripts/pick-bgm-start.py output/drafts/{슬러그}            # 추천만
    python3 scripts/pick-bgm-start.py output/drafts/{슬러그} --write    # meta.bgmFrom 에 쓴다
"""
import argparse
import json
import os
import re
import subprocess
import sys

STEP = 1.0     # 재는 눈금 (초)
SLIDE = 0.5    # 창을 미는 간격 (초)


def level_curve(path, dur):
    """1초 구간별 mean_volume(dB) 목록."""
    out = []
    t = 0.0
    while t < dur - 0.2:
        r = subprocess.run(["ffmpeg", "-v", "info", "-ss", f"{t:.2f}", "-t", f"{STEP}",
                            "-i", path, "-af", "volumedetect", "-f", "null", "-"],
                           capture_output=True, text=True).stderr
        m = re.search(r"mean_volume:\s*(-?[0-9.]+)", r)
        out.append((t, float(m.group(1)) if m else -90.0))
        t += STEP
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--write", action="store_true")
    a = ap.parse_args()
    folder = a.folder.rstrip("/")
    bgm = os.path.join(folder, "bgm.mp3")
    if not os.path.exists(bgm):
        sys.exit(f"❌ {bgm} 없음 — python3 scripts/gen-bgm.py 로 먼저 구우세요")

    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    cuts = [c for c in (d.get("cuts") or []) if c.get("kind") == "scene"]
    need = sum(float(c.get("sec") or 0) for c in cuts) + float((d.get("cta") or {}).get("sec") or 0)
    dur = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                "-of", "csv=p=0", bgm], capture_output=True,
                               text=True).stdout.strip())
    curve = level_curve(bgm, dur)
    vals = sorted(v for _, v in curve)
    med = vals[len(vals) // 2]
    quiet = med - 6.0

    # 🔴 창이 음원보다 길면 «반복»이므로 시작점 하나가 전체를 정한다 — 그때는 음원 전체에서
    #    가장 고른 «절반»을 본다. 창이 음원보다 짧으면 그 길이만큼 본다.
    win = min(need, dur / 2) if need >= dur else need
    n = max(1, int(round(win / STEP)))
    best = None
    t = 0.0
    while t + win <= dur + 0.01:
        i = int(round(t / STEP))
        seg = [v for _, v in curve[i:i + n]]
        if len(seg) < n:
            break
        avg = sum(seg) / len(seg)
        sd = (sum((v - avg) ** 2 for v in seg) / len(seg)) ** 0.5
        dips = sum(1 for v in seg if v < quiet)
        score = avg - sd - 3.0 * dips          # 조용한 구간에 무게를 크게 준다
        if best is None or score > best[0]:
            best = (score, t, avg, sd, dips)
        t += SLIDE

    _, at, avg, sd, dips = best
    head = [v for _, v in curve[:n]]
    h_avg = sum(head) / len(head)
    h_dips = sum(1 for v in head if v < quiet)
    print(f"▶ {os.path.basename(bgm)} · {dur:.1f}초 · 중앙값 {med:.1f}dB · "
          f"«조용함» 문턱 {quiet:.1f}dB · 필요 {need:.1f}초 (창 {win:.1f}초)")
    print(f"   지금(0초부터)  평균 {h_avg:5.1f}dB · 조용한 구간 {h_dips}개")
    print(f"   추천({at:.1f}초부터) 평균 {avg:5.1f}dB · 흔들림 {sd:.1f}dB · 조용한 구간 {dips}개")
    if at < 0.5:
        print("   ✅ 도입부가 이미 고릅니다 — bgmFrom 을 안 씁니다")
    else:
        print(f"   👉 meta.bgmFrom = {at:.1f}  (평균 {avg - h_avg:+.1f}dB · "
              f"조용한 구간 {h_dips} → {dips}개)")
    if a.write:
        p = os.path.join(folder, "storyboard.json")
        d.setdefault("meta", {})["bgmFrom"] = round(at, 1)
        d["meta"]["bgmFromNote"] = (
            f"재서 골랐다 (scripts/pick-bgm-start.py · 2026-08-27). 0초부터는 평균 "
            f"{h_avg:.1f}dB·조용한 구간 {h_dips}개였고 {at:.1f}초부터는 평균 {avg:.1f}dB·"
            f"{dips}개다. Lyria 가 «도입부 → 전개»로 굽기 때문이고, 그 도입부를 대사 밑에 "
            f"깔면 «음악이 들락날락한다»로 들린다(사용자 지적). aloop 이 무한 반복이라 "
            f"시작점만 옮기면 편 전체가 고른 구간을 쓴다.")
        json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
        print(f"   ✅ {p} · meta.bgmFrom = {round(at, 1)}")


if __name__ == "__main__":
    main()
