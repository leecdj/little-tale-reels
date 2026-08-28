#!/usr/bin/env python3
"""컷 번호 → 클립 파일. **이름이 세 가지**라 고르는 자리를 하나로 둔다.

🔴 왜 있나 (2026-08-28 실측):
   2026-08-27 커밋 `d7ebcb8` 이 `stills-to-clips.sh` 의 출력을 `v-{n}.mp4` →
   `cut{n}.mp4` 로 옮겼다. 합성기(`compose-reel-v2.sh`)가 읽는 이름에 맞춘 것이라
   그 자체는 옳았는데, **읽는 쪽 여섯이 안 따라왔다.** 그리고 `v-{n}.mp4` 를
   **쓰는 스크립트는 이제 하나도 없다** — 남은 건 전부 읽는 쪽이다.

   그 여섯이 죽는 방식이 갈렸고, 나쁜 쪽이 더 많았다:
     · `check-clip-motion.py` — 파일이 없으면 `continue`. 한 컷도 안 열고
       **«✅ 모든 컷이 살아 있는 창을 쓴다»** 를 찍었다 (거짓 초록)
     · `check-layer2.py` — 「클립이 없으니 표정 판정은 잠정」으로 새서
       **표정 대조표 강제가 통째로 면제**됐다 (거짓 초록)
     · `check-storyboard.py` S38 — 상수 5.04 로 조용히 떨어졌다 (ADR-0097 이 심은
       «파일을 잰다»가 한 번도 안 돌았다). `feat/clip-duration-from-dialogue` 가 고쳤다
     · `compose-reel.sh` · `face-sheet.sh` — 하드 실패 (그나마 보인다)
   재고가 안 터진 건 규칙이 맞아서가 아니라 **사람이 `cut*.mp4` 를 `v-*.mp4` 로 손으로
   복사해 뒀기** 때문이다 (위험한물건 편 `clips/` mtime: cut 01:03 → v- 13:35).

   👉 이름을 고르는 자리를 **여기 하나로** 둔다. 갈리면 또 «조용히 0건»이 된다
      (CLAUDE.md §9 · 원칙 [[dev-same-number-in-two-places-drifts]]).

이름의 뜻 — 순서가 곧 «어느 것이 진짜인가»다:
  ① `cut{n}.mp4`      합성 입력. `compose-reel-v2.sh` 가 읽고 `stills-to-clips.sh` 가 쓴다
  ② `cut{n}.raw.mp4`  자르기 전 원본. `gen-clips.sh` · `gen-silent-clips.sh` 산출
  ③ `v-{n}.mp4`       🔴 **재고 전용.** 쓰는 스크립트가 없다 — 2026-08-27 이전 편
                      11편(99개)이 이 이름뿐이라 읽기만 남긴다. 새로 만들지 마라

🔴 **읽기용이다. 덮어쓰는 쪽은 이걸 그대로 쓰면 안 된다.**
   ②(`cut{n}.raw.mp4`)는 **자르기 전 원본**이고 「지우지 않는다」가 규칙이다
   (`gen-clips.sh:17`). `smooth-clip.py` 처럼 고른 파일을 **제자리에서 덮는** 코드가
   이걸 받으면 원본을 뭉갠다 — 그 스크립트는 `clip.replace(".mp4", ".raw.mp4")` 로
   백업을 뜨는데, 이미 `.raw.mp4` 를 받았으면 백업 이름이 `.raw.raw.mp4` 가 되고
   원본이 사라진다. 그래서 `smooth-clip.py` 는 **일부러 안 옮겼다**(ADR-0135).
   덮어쓰는 쪽을 여기로 옮길 일이 생기면 `.raw` 를 빼는 갈래를 먼저 만든다.

쓰는 법:
    import sys, os
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__))))
    from _clip_path import clip_path, clip_map, CLIP_NAMES

    p = clip_path(folder, 3)        # → ".../clips/cut3.mp4" 또는 None
    clip_map(folder)                # → {3: ".../clips/cut3.mp4", ...} (clips/ 를 훑는다)

CLI (셸에서 쓰는 쪽 — `face-sheet.sh`):
    python3 scripts/_clip_path.py <폴더>          # "n<TAB>경로" 를 줄마다
    python3 scripts/_clip_path.py <폴더> --cut 3  # 한 컷만 (없으면 exit 1)
"""
import os
import re
import sys

# 🔴 이 순서를 바꾸면 «어느 파일이 진짜인가»가 바뀐다. 바꿀 일이 있으면 ADR 을 먼저 쓴다.
CLIP_NAMES = ("cut{n}.mp4", "cut{n}.raw.mp4", "v-{n}.mp4")
LEGACY_NAMES = ("v-{n}.mp4",)      # 쓰는 쪽이 없는 이름 — 재고를 읽기 위해서만 남는다


def clip_names(n):
    """컷 `n` 이 가질 수 있는 파일 이름 — 우선순위 순."""
    return tuple(p.format(n=n) for p in CLIP_NAMES)


def clip_all(folder, n):
    """실재하는 파일 **전부**, 우선순위 순. 둘 이상이면 이름이 갈린 자리다."""
    out = []
    for name in clip_names(n):
        p = os.path.join(folder, "clips", name)
        if os.path.exists(p):
            out.append(p)
    return out


def clip_path(folder, n):
    """컷 `n` 의 클립 — 없으면 **None**.

    🔴 «없음»을 빈 문자열이나 상수로 돌려주지 않는다. 부르는 쪽이 `if not p:` 를
       그냥 지나칠 수 있게 두면 이 파일이 막으려는 그 병이 다시 난다 —
       없으면 **말하고 세거나 죽어야** 한다.
    """
    got = clip_all(folder, n)
    return got[0] if got else None


def clip_map(folder):
    """`clips/` 를 훑어 {컷 번호: 경로}. 대본 없이도 돈다(재고·부분 산출물용).

    🔴 `glob("cut*.mp4")` 를 쓰지 않는다 — `cut0.cut.mp4`(무음 트랙 산출물)까지
       빨려 들어와 컷 0 이 두 번 잡힌다. 이름을 **정확히** 맞춘다.
    """
    d = os.path.join(folder, "clips")
    if not os.path.isdir(d):
        return {}
    # 🔴 `re.escape` 가 `{` 를 이스케이프하는지에 기대지 않는다 — 파이썬 판마다 갈렸다.
    #    자리표시자에서 **쪼개서** 짓는다.
    pats = []
    for i, p in enumerate(CLIP_NAMES):
        head, tail = p.split("{n}")
        pats.append((re.compile(re.escape(head) + r"(\d+)" + re.escape(tail)), i))
    best = {}
    for b in os.listdir(d):
        for rx, rank in pats:
            m = rx.fullmatch(b)
            if not m:
                continue
            n = int(m.group(1))
            if n not in best or rank < best[n][0]:
                best[n] = (rank, os.path.join(d, b))
            break
    return {n: p for n, (_, p) in sorted(best.items())}


def main():
    args = [a for a in sys.argv[1:]]
    if not args:
        sys.exit("사용법: _clip_path.py <폴더> [--cut N]")
    folder = args[0].rstrip("/")
    if "--cut" in args:
        n = args[args.index("--cut") + 1]
        p = clip_path(folder, n)
        if not p:
            sys.stderr.write(f"❌ 컷{n} 클립 없음 — 찾은 이름: "
                             f"{' · '.join(clip_names(n))}\n")
            return 1
        print(p)
        return 0
    m = clip_map(folder)
    for n, p in m.items():
        print(f"{n}\t{p}")
    return 0 if m else 1


if __name__ == "__main__":
    sys.exit(main())
