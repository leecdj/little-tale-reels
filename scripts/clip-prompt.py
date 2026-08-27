#!/usr/bin/env python3
"""클립 프롬프트를 **대본에서 조립**한다 — 컷마다 손으로 쓰지 않는다.

🔴 왜 생겼나 (2026-08-27 실측). 컷0(밀리)을 손으로 쓴 프롬프트로 태웠더니 5초 안에
   **자세가 재배치됐다**: 가리키던 두 손이 옆으로 내려가고, 왼쪽 아래를 보던 시선이
   카메라로 오고, 프레임 밖에 있어야 할 엄마 머리가 들어왔다. 프롬프트에
   「never turns to the camera」·「her head must NEVER enter the frame」를 **이미 썼는데도**
   안 지켰다 — make-reel 이 기록한 그 실패 모드다(「Kling 은 5초 안에 움직임을 자기
   마음대로 배치한다」).

   그리고 남은 컷이 열이었다. 손으로 쓰면 열 번 다르게 쓴다 — `scene-prompt.py` 가
   그림 프롬프트에서 이미 배운 것과 같다(「사람이 컷마다 영어 프롬프트를 쓰면 표정은
   결국 빠진다 — 적게 만들면 안 적는다」).

👉 그래서 조립한다: **자세 고정(공통) + 움직일 것(대본 `motion`·`shift.txt`) + 사람/물건 갈래.**
   자세 고정을 «첫 프레임을 5초 동안 붙잡는 것»으로 못박는다 — 「카메라를 보지 마라」처럼
   금지로 쓰면 모델이 딴 데를 보고, 「첫 프레임 그대로」로 쓰면 붙잡을 대상이 생긴다.

사용법:
    python3 scripts/clip-prompt.py output/drafts/{슬러그}            # 전 컷 출력
    python3 scripts/clip-prompt.py output/drafts/{슬러그} --cut 4    # 한 컷만 (그대로 CLI 에 넘긴다)
"""
import argparse
import json
import os
import sys

# 🔴 **자세 고정** — 이 편에서 실제로 표류한 셋을 «첫 프레임 유지»로 묶는다.
POSE_LOCK = (
    "The camera is locked off: no pan, no zoom, no dolly, no drift, no shake. "
    "🔴 POSE LOCK — the very first frame is the blocking for all 5 seconds. Every hand, arm, "
    "head angle and gaze direction stays exactly where the first frame put it. If a hand is "
    "pointing, it keeps pointing to the same spot the whole time; it never lowers, relaxes or "
    "moves to the body. If someone is looking down or to the side, they keep looking there and "
    "NEVER turn toward the camera. "
    "🔴 NOBODY AND NOTHING ENTERS OR LEAVES the frame — no new person, no new object, and "
    "nothing that is out of frame in the first frame comes into it. "
    "Do not add text, captions, subtitles, logos or watermarks anywhere."
)

PERSON = (
    "ONLY the following moves. {who}'s mouth opens and closes as if speaking, in small natural "
    "shapes — this is the whole point of the shot. {shift} "
    "Her shoulders may shift by a few pixels and she may blink once; nothing else about her "
    "body changes. "
    "🔴 Any adult in this frame stays a FRAGMENT — whatever part of them the first frame shows "
    "(an arm, a hand, a shoulder) is all that may ever be visible. Their face, head and torso "
    "must never come into frame, not even partly, not at the end."
)

PROP = (
    "ONLY the drawn cartoon face on the {who} animates: the painted mouth opens and closes "
    "repeatedly as if speaking, and the eyes blink shut and open once. {shift} "
    "🔴 The object itself does not move — it does not rotate, tilt, slide, sway, grow or "
    "breathe, and it stays on exactly the same spot. Its drawn arms keep the same overall "
    "gesture; only the fingers may flex slightly. The room, the furniture and every other "
    "object behind it stay perfectly still."
)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    a = ap.parse_args()
    folder = a.folder.rstrip("/")

    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    meta = d.get("meta") or {}
    propcast = {str(x).strip() for x in (meta.get("propCast") or [])}
    cuts = [c for c in (d.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard")]

    for c in cuts:
        n = c.get("n")
        if a.cut is not None and n != a.cut:
            continue
        f = c.get("face")
        names = list(f) if isinstance(f, dict) else []
        is_prop = bool(names) and bool(propcast) and all(k in propcast for k in names)
        who = names[0] if names else (meta.get("casting") or "밀리")

        # 🔴 전환(shift)은 «클립 안에서 얼굴이 지나가는 길»이다 (ADR-0019). 대본이 아니라
        #    파생이라 파일에서 읽는다 — 없으면 조용히 빠지므로 없으면 말한다.
        sp = os.path.join(folder, "scenes", f"cut{n}.shift.txt")
        # 🔴 줄 구조를 **필터 뒤에** 합친다 — 먼저 합치면 아래 어른 필터가 나눌 게 없다
        #    (2026-08-27 실측: 컷10 에서 필터가 조용히 헛돌았다)
        _lines = []
        if os.path.exists(sp):
            _lines = [l.strip() for l in open(sp, encoding="utf-8") if l.strip()]
        shift = " ".join(_lines)
        if not shift:
            print(f"⚠️ 컷{n}: shift 파일이 없다 — scene-prompt.py 를 먼저 돌려라",
                  file=sys.stderr)
        # 🔴 **어른 얼굴이 프레임 밖인 컷은 그 어른의 전환을 뺀다** (2026-08-27 실측).
        #    파생은 상대역에게도 얼굴 3단을 주는데, 이 편의 어른은 «팔·손 조각»이다.
        #    그 줄이 클립 프롬프트로 가면 「엄마: 눈이 상대에게 돌아온다」가 **없던 엄마
        #    얼굴을 만들어낸다** — 컷0 에서 실제로 갈색 머리가 프레임에 들어왔다.
        #    판정은 장면 글로 한다: 「얼굴」과 「없다」가 같이 있으면 조각 프레이밍이다.
        _sc = str(c.get("scene") or "")
        if "얼굴" in _sc and ("없다" in _sc or "밖이다" in _sc):
            shift = " ".join(l for l in _lines
                             if not any(w in l for w in ("MOTHER", "FATHER", "엄마", "아빠")))

        body = (PROP if is_prop else PERSON).format(who=who, shift=shift)
        # 대본의 `motion` 을 마지막에 한 번 더 얹는다 — 작가가 쓴 말이 최종 권위다
        motion = str(c.get("motion") or "").strip()
        out = f"{POSE_LOCK} {body}"
        if motion:
            out += f" Director's note (Korean, follow it): {motion}"

        if a.cut is not None:
            print(out)                      # 그대로 CLI 에 파이프한다
        else:
            print(f"── 컷{n} · {'물건' if is_prop else '사람'} · {who} "
                  f"· 그림 {c.get('img')} · {c.get('sec')}초")
            print(out)
            print()


if __name__ == "__main__":
    main()
