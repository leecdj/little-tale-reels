#!/usr/bin/env bash
# wave-endcard.py 짝 시험 — 「조용히 틀리는」 두 자리를 본다.
#   ① 아트 박스를 **재서** 찾나 (상수로 박으면 판 디자인이 바뀌는 날 조용히 어긋난다)
#   ② 구멍과 영상이 **어긋나지 않나** (1px 어긋나면 정지 띠가 남는다 — 실측으로 났다)
#   ③ 클립이 없으면 **옛 동작**인가 (재고 편은 한 프레임도 안 바뀐다는 약속)
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
W="$(mktemp -d "${TMPDIR:-/tmp}/lt-wave-test.$$.XXXXXX")"
trap 'rm -rf "$W"' EXIT
D="$W/2026-09-23-시험편"; mkdir -p "$D/frames"
FAIL=0
# 🔴 **이 시험은 PIL 이 있는 파이썬으로 가짜 판을 그린다** (2026-09-23). 맥 기본 python3 엔
#    PIL 이 없어서 시험이 첫 줄에서 죽었다 — 「기계가 본다」가 안 돌고 있던 자리다.
#    `wave-endcard.py` 는 스스로 갈아타지만, 시험이 쓰는 **제 파이썬**은 여기서 고른다.
PPY=""
for _c in ~/opt/anaconda3/bin/python3 /opt/homebrew/bin/python3 python3; do
  command -v "$_c" >/dev/null 2>&1 || [ -x "$_c" ] || continue
  "$_c" -c 'import numpy, PIL' >/dev/null 2>&1 && { PPY="$_c"; break; }
done
[ -n "$PPY" ] || { echo "❌ numpy·PIL 이 있는 python3 이 없다 — pip3 install pillow numpy"; exit 1; }
ok(){ echo "  ✓ $1"; }; no(){ echo "  ❌ $1"; FAIL=1; }

# 🔴 픽스처를 구울 파이썬을 먼저 찾는다 — 맨 `python3` 엔 numpy·PIL 이 없다
#    (`check-fonts.test.sh`·`check-render.test.sh` 와 같은 장치). 이 시험은 그게 없어서
#    첫 heredoc 이 ModuleNotFoundError 로 죽었고, **머지된 채로 빨갛게** 있었다.
#    본체(`wave-endcard.py`)는 `import _needs_img` 로 스스로 갈아타지만 heredoc 은 못 한다.
#    못 찾으면 «통과»가 아니라 **못 돌린 것**이다 — 조용히 0 으로 끝내지 않는다.
PY_IMG=""
for _c in "$(command -v python3)" ~/opt/*conda*/bin/python3 ~/*conda*/bin/python3 \
          /opt/*conda*/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  [ -x "$_c" ] || continue
  if "$_c" -c "import numpy, PIL" >/dev/null 2>&1; then PY_IMG="$_c"; break; fi
done
[ -n "$PY_IMG" ] || { echo "❌ numpy·PIL 을 가진 파이썬이 없다 — 이 시험을 못 돌립니다"; exit 1; }

# 가짜 판: 1080x1920 크림 배경 + x85 y180 908x1134 둥근 아트 박스(다른 색)
"$PY_IMG" - "$D" <<'PY'
import sys
from PIL import Image, ImageDraw
d = sys.argv[1]
im = Image.new("RGBA", (1080, 1920), (243, 231, 214, 255))
ImageDraw.Draw(im).rounded_rectangle([85, 180, 993, 1314], radius=45, fill=(237, 221, 198, 255))
im.save(d + "/frames/f-cta.png")
open(d + "/storyboard.json", "w").write('{"meta":{},"cuts":[],"cta":{"sec":2.5}}')
PY

# 가짜 클립: 9:16 에 4:3 내용 띠가 레터박스로 든 꼴 (Veo 산출물과 같은 모양)
ffmpeg -v error -y -f lavfi -i "color=c=white:s=720x538:d=1:r=30" \
  -vf "pad=720:1280:0:371:color=black" -frames:v 30 -c:v libx264 -pix_fmt yuv420p "$W/raw.mp4"

echo "① 아트 박스를 재서 찾나"
OUT="$("$PY_IMG" "$ROOT/scripts/wave-endcard.py" "$D" --raw "$W/raw.mp4" --ss 0 2>&1)" || { echo "$OUT"; no "돌다가 죽었다"; }
# 🔴 ±2px 를 받는다 — 가짜 판은 경계가 «칼»이고 실물 렌더는 **안티에일리어싱**이라
#    기울기 최댓값이 한 픽셀 옆에 설 수 있다. 실측: 실물 x85 y180 908x1134 ·
#    이 가짜 판 x84 y179 909x1135. 둘 다 맞다. 1px 을 시험이 틀렸다고 하면 «맞는
#    코드를 고치게» 되고, 그게 이 레포가 제일 비싸게 배운 종류의 실패다.
#    정말 봐야 하는 건 «상수를 박았나»(자리)와 «비율»(4:5)이고 둘 다 아래에서 본다.
"$PY_IMG" - "$OUT" <<'PY' && ok "잰 값이 맞다 (상수가 아니라 잰 값 · ±2px · 비율 4:5)" || { echo "$OUT"; no "잰 값이 틀리다"; }
import re, sys
m = re.search(r"x(\d+) y(\d+) (\d+)x(\d+) \(비율 ([\d.]+)\)", sys.argv[1])
if not m:
    print("   측정 줄을 못 찾았다"); sys.exit(1)
x, y, w, h, r = int(m[1]), int(m[2]), int(m[3]), int(m[4]), float(m[5])
bad = [n for n, got, want in (("x", x, 85), ("y", y, 180), ("w", w, 908), ("h", h, 1134))
       if abs(got - want) > 2]
if bad: print(f"   {bad} 가 ±2px 밖이다: x{x} y{y} {w}x{h}"); sys.exit(1)
if abs(r - 0.8) > 0.02: print(f"   비율 {r} 가 4:5 가 아니다"); sys.exit(1)
PY

echo "② 구멍과 영상이 맞나"
"$PY_IMG" - "$D" <<'PY' || exit 1
import sys, subprocess, io
import numpy as np
from PIL import Image
d = sys.argv[1]
a = np.array(Image.open(d + "/frames/f-cta.png").convert("RGBA"))[:, :, 3]
ys, xs = np.where(a == 0)
hx0, hx1, hy0, hy1 = xs.min(), xs.max(), ys.min(), ys.max()
png = subprocess.run(["ffmpeg", "-v", "error", "-i", d + "/frames/_cta-wave-bg.mp4",
                      "-frames:v", "1", "-f", "image2pipe", "-vcodec", "png", "-"],
                     capture_output=True, check=True).stdout
v = np.array(Image.open(io.BytesIO(png)).convert("L"))
vy, vx = np.where(v > 40)
print(f"   구멍 x{hx0}..{hx1} y{hy0}..{hy1}   영상 x{vx.min()}..{vx.max()} y{vy.min()}..{vy.max()}")
bad = (vx.min() > hx0 or vx.max() < hx1 or vy.min() > hy0 or vy.max() < hy1)
sys.exit(1 if bad else 0)
PY
[ $? -eq 0 ] && ok "영상이 구멍을 완전히 덮는다 (정지 띠 없음)" || no "구멍이 영상 밖으로 나간다 — 정지 띠가 남는다"

echo "③ 클립이 없으면 옛 동작인가"
"$PY_IMG" "$ROOT/scripts/wave-endcard.py" "$D" --revert >/dev/null
[ -f "$D/frames/_cta-wave-bg.mp4" ] && no "되돌렸는데 배경 영상이 남아 있다" || ok "되돌리면 배경 영상이 사라진다"
"$PY_IMG" -c "
import sys, numpy as np
from PIL import Image
a = np.array(Image.open('$D/frames/f-cta.png').convert('RGBA'))[:, :, 3]
sys.exit(0 if (a == 255).all() else 1)" && ok "되돌리면 판이 다시 꽉 찬다(알파 0 없음)" \
  || no "되돌렸는데 구멍이 남아 있다"

[ $FAIL -eq 0 ] && echo "✅ wave-endcard 시험 통과" || { echo "❌ wave-endcard 시험 실패"; exit 1; }
