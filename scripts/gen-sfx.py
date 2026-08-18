#!/usr/bin/env python3
"""효과음 3종을 ffmpeg 로 **합성한다** — 받아오지 않는다 (ADR-0034 ③).

🔴 왜 합성인가: 외부 음원이 전부 막혀 있다 (`docs/EXTERNAL-FACTS.md` 2026-08-18) —
   Pixabay API 에 음악 엔드포인트가 없고(`/api/audio/` 403), CDN 직접 받기도 403,
   YouTube 오디오 보관함은 로그인이 필요하다. CC BY 곡은 **캡션에 크레딧**이 들어가
   절대룰 3(CTA 최대 2개)과 캡션 첫 두 줄을 깎는다.
   합성하면 이 문제를 우회하는 게 아니라 **아예 안 만난다**: 저작권 0 · 표기 0 · 수급 0.

🔴 사람이 컷마다 안 적는다 — [ADR-0018](../docs/decisions/0018-reel-acting-derived-from-emotion.md) ①
   의 파생 원칙과 같은 계열이다. *"적게 만들면 안 적고, 안 적으면 기본값으로 나간다."*
   대본에 `sfx` 필드를 만들지 않는다. `compose-reel.sh` 가 컷의 `seg`·`reveal`·`rank` 에서
   고른다.

무엇을 만드나 — 컷 전환에 얹을 짧은 타격음 3종:
  tick  마른 클릭.   일반 컷 전환
  soft  둥근 저역.   훅·약속 등 «열리는» 자리
  pop   위로 튀는.   폭로(reveal)·순위(rank) 컷

사용법:
  gen-sfx.py                 # brand/sfx/ 에 굽는다 (있으면 건너뛴다)
  gen-sfx.py --out <폴더>    # 다른 곳에
  gen-sfx.py --force         # 있어도 다시 굽는다
"""
import argparse
import os
import subprocess
import sys

SR = 48000

# (lavfi 소스, 출력 길이, 뒤에 붙일 필터)
# 🔴 전부 **감쇠 포락선**(afade out)을 건다. 안 걸면 끝이 «뚝» 끊겨 그 자체가 클릭 노이즈가 된다.
# 🔴 볼륨을 0.5 언저리로 낮게 잡는다 — 효과음이 대사를 덮으면 ADR-0020 이 음원을 우리가
#    굽기로 한 이유(*"인스타 노래로 하니까 대사가 잘 안 들려서"*)를 그대로 재현하는 셈이다.
SFX = {
    "tick": (f"sine=frequency=1800:duration=0.08:sample_rate={SR}", 0.10,
             "afade=t=out:st=0.01:d=0.07,volume=0.45"),
    "soft": (f"sine=frequency=320:duration=0.24:sample_rate={SR}", 0.25,
             "afade=t=out:st=0.02:d=0.22,volume=0.40"),
    # 위로 튀는 소리 — asetrate 로 피치를 올리면 **길이가 그만큼 줄어든다**.
    # 그래서 소스 duration 을 미리 길게 잡아 둔다 (0.28 × 0.5 ≈ 0.14).
    "pop":  (f"sine=frequency=760:duration=0.28:sample_rate={SR}", 0.16,
             f"asetrate={SR * 2},aresample={SR},afade=t=out:st=0.02:d=0.11,volume=0.50"),
}


def bake(name, out_dir, force=False):
    src, dur, filt = SFX[name]
    path = os.path.join(out_dir, f"{name}.wav")
    if os.path.exists(path) and not force:
        return path, False
    cmd = ["ffmpeg", "-nostdin", "-y", "-f", "lavfi", "-i", src,
           "-af", filt, "-t", str(dur), "-ac", "1", "-ar", str(SR),
           "-c:a", "pcm_s16le", path]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0 or not os.path.exists(path):
        sys.exit(f"❌ {name} 합성 실패:\n{r.stderr[-600:]}")
    return path, True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default=None)
    ap.add_argument("--force", action="store_true")
    a = ap.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = a.out or os.path.join(root, "brand", "sfx")
    os.makedirs(out_dir, exist_ok=True)
    for name in SFX:
        path, made = bake(name, out_dir, a.force)
        print(f"  {'✓ 구웠어요' if made else '· 있어요'} {path}")
    print(f"✅ 효과음 {len(SFX)}종 — {out_dir}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
