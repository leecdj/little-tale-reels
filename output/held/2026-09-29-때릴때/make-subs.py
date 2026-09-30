#!/usr/bin/env python3
"""자막 오버레이 PNG + 타임라인을 굽는다 (연기 자막 1종 · 흰 형광펜 · 하단 19%).

규격 출처는 brand/reel-frame.css `.frame.s:not(.rc) .cap` —
  흰 형광펜 rgba(255,255,255,.92) · 글씨 #17131F · bottom 19% · max-width 84% · Jua
🔴 이 편은 표준 렌더 경로(render-reel-frames.sh)를 안 탄다. 컷 길이를 음성이 아니라
   원본이 정하기 때문이다(README). 그래서 자막도 여기서 직접 굽는다.

산출: subs/s{n}-{i}.png (투명 1080x1920) · subs/timeline.json (초 단위 자리)
"""
import io, json, pathlib
from PIL import Image, ImageDraw, ImageFont

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FONT = ROOT / "brand" / "fonts" / "Jua-Regular.ttf"
W, H = 1080, 1920
# 🔴 벤치마크 실측에 맞춘다 — 원본 자막은 화면 높이의 5.7% 다(2026-09-19 측정).
#    62px 로 구웠더니 4.7% 라 원본보다 작았다. 75px 이 5.7% 를 낸다.
SIZE = 75

sb = json.load(io.open(HERE / "storyboard.json", encoding="utf-8"))
contig = json.load(io.open(HERE / "voice" / ".contig.json", encoding="utf-8"))
gaps = json.load(io.open(HERE / "voice" / ".gaps.json", encoding="utf-8"))

LEAD = 0.15   # 말보다 자막이 먼저 뜨는 여유
TAIL = 0.35   # 말이 끝나고 남는 여운


def draw(text, out):
    f = ImageFont.truetype(str(FONT), SIZE)
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    b = f.getbbox(text)
    tw, th = b[2] - b[0], b[3] - b[1]
    padx, pady = int(W * 0.022), int(SIZE * 0.30)
    bw, bh = tw + padx * 2, th + pady * 2
    x = (W - bw) // 2
    y = int(H * (1 - 0.19)) - bh
    d.rounded_rectangle([x, y, x + bw, y + bh], radius=int(W * 0.008),
                        fill=(255, 255, 255, 235))
    d.text((x + padx - b[0], y + pady - b[1]), text, font=f, fill=(23, 19, 31, 255))
    img.save(out)


def main():
    """🔴 2026-09-19 개정 — 자막·음성이 «중간 공백 없이 쭉 이어진다» (사장님 지시).
    컷 길이를 그 컷의 말 길이 합으로 잡았으므로, 줄을 앞에서부터 붙여 놓기만 하면
    빈 구간이 0 이 된다. 앞선 판은 컷 안에 여백을 만들어 자막 없는 초가 생겼다."""
    (HERE / "subs").mkdir(exist_ok=True)
    timeline, t = [], 0.0
    for c in sb["cuts"]:
        for i, text in enumerate(c.get("vo") or []):
            key = f"{c['n']}-{i}"
            dur = contig[key] + gaps.get(key, 0.0)
            png = f"subs/s{key}.png"
            draw(text, HERE / png)
            timeline.append({"cut": c["n"], "i": i, "text": text, "png": png,
                             "voice": f"voice/v-{key}.mp3",
                             "start": round(t, 3), "end": round(t + dur, 3),
                             "voiceAt": round(t, 3), "dur": round(dur, 3)})
            t += dur
    json.dump({"total": round(t, 3), "lines": timeline},
              io.open(HERE / "subs" / "timeline.json", "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)
    print(f"✅ 자막 {len(timeline)}줄 · 본편 {t:.2f}초 · 빈 구간 0")
    for l in timeline:
        print(f"   컷{l['cut']} {l['start']:5.2f}~{l['end']:5.2f}s  「{l['text']}」")


if __name__ == "__main__":
    main()
