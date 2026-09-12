#!/usr/bin/env python3
"""애니매틱(preview-reel.sh)용 — 아직 없는 장면 그림 자리를 **민무늬 판**으로 채운다 (ADR-0377).

왜 있나: 게이트 ① 은 글자만 보는 자리라 사용자는 mp4 를 보고서야 대사를 고쳤고, 그때는 이미
클립(크레딧)이 있어 대사 한 줄이 그 화자 전체 재굽기가 됐다. 프리뷰는 **그림 전·클립 전**에도
돌아야 하므로, 대본이 가리키는 png 가 없으면 여기서 판을 만든다 — 자막·목소리·타이밍을 듣고
보는 게 목적이라 그림은 색만 다르면 된다(컷마다 색상을 조금씩 돌린다).

    python3 scripts/_preview_placeholders.py <복사한 편 폴더>

🔴 실제 편 폴더에는 절대 쓰지 않는다 — preview-reel.sh 가 임시 사본에서만 부른다.
   PIL 이 없는 환경이라(`make-srt.py` 가 anaconda 로 도망가던 자리) 표준 라이브러리 zlib 로 PNG 를 쓴다.
"""
import colorsys
import json
import pathlib
import re
import struct
import sys
import zlib

W, H = 1080, 1920


def png(path, rgb):
    """단색 PNG (RGB, 8bit). 행마다 필터 0."""
    r, g, b = rgb
    row = b"\x00" + bytes((r, g, b)) * W
    raw = row * H

    def chunk(tag, data):
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0)
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
                     + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))


def main():
    folder = pathlib.Path(sys.argv[1])
    sb = json.loads((folder / "storyboard.json").read_text(encoding="utf-8"))
    scenes = folder / "scenes"
    scenes.mkdir(exist_ok=True)
    names = set(re.findall(r"[\w.-]+\.png", json.dumps(sb, ensure_ascii=False)))
    for c in sb.get("cuts", []):
        if c.get("kind", "scene") == "scene":
            names.add(f"cut{c.get('n')}.png")
    made = []
    for i, name in enumerate(sorted(names)):
        p = scenes / name
        if p.exists():
            continue
        hue = (0.08 + 0.061 * i) % 1.0                # 따뜻한 색부터 조금씩 돈다
        rgb = tuple(int(255 * v) for v in colorsys.hls_to_rgb(hue, 0.78, 0.35))
        png(p, rgb)
        made.append(name)
    print(f"· 자리 그림 {len(made)}장 (진짜 그림 {len(names) - len(made)}장은 그대로)"
          + (f": {', '.join(made[:6])}{' …' if len(made) > 6 else ''}" if made else ""))


if __name__ == "__main__":
    main()
