#!/usr/bin/env python3
"""장면 그림 프롬프트를 **대본에서 조립**한다 — 표정을 손으로 안 적게 만든다.

왜 생겼나 (2026-08-18 · ADR-0019):
  사용자 판정이 「표정 연기를 못한다」였고, 원인의 하나가 **프롬프트에 표정이 없던 것**이었다.
  사람이 컷마다 영어 프롬프트를 쓰면 표정은 결국 빠진다 — 적게 만들면 안 적는다.
  그래서 프롬프트를 조립한다: 공통 프레이밍 + 장면(대본) + 동작(대본) + **표정(파생)**.

🔴 **프레이밍은 말이 아니라 숫자로 준다** (실측 2026-08-18). 파일럿 컷을 네 번 태우며 배웠다:
  · 「머리가 잘리지 않게」 → 모델이 **카메라를 통째로 물렸다**. 얼굴이 작아져 표정이 안 읽혔다.
  · 「얼굴을 크게」 → 정수리가 잘렸다.
  · 🔴 「머리 폭 55~65% · 정수리 8% 선 · 턱 55% 선」 → **한 번에 맞았다.**
  구도를 말로 고치면 매번 반대편으로 튄다.

사용법:
  python3 scripts/scene-prompt.py <폴더>            # 컷별 프롬프트를 scenes/*.prompt.txt 로
  python3 scripts/scene-prompt.py <폴더> --cut 3    # 한 컷만
  python3 scripts/scene-prompt.py <폴더> --show 3   # 파일로 안 쓰고 화면에만
"""
import argparse
import importlib.util
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 🔴 공통 프레이밍 — 실측으로 얻은 숫자다. 바꾸려면 파일럿을 다시 태워라.
FRAME = """ONE SINGLE UNBROKEN IMAGE. No panels, no split screen, no strip or band across the
picture, no border, no second scene stacked below. One continuous moment in one room.

FRAMING BY NUMBERS (follow exactly — do not pull the camera back to "fit" anything):
· Milli's head is LARGE: head width is about {hw} of the picture width.
· The top of her hair sits at about the 8% height line, INSIDE the frame with a small gap
  above it. Her hair must not touch or be cut by the top edge.
· Her chin ends above the 55% height line.
· The bottom 25% of the frame holds no face and no key prop — a caption box sits there.
· 🔴 LIST PANEL (F3 only) — THE SINGLE HARD RULE: her whole head and face, chin included,
  sit ABOVE the 35% height line. A wide information panel (width 78%, measured) is laid over
  the middle from the 40% line down, so her CHEST AND BODY WILL BE COVERED — **that is
  intended and fine**, and the panel reads better over a body than over an empty floor.
  Left-right position is FREE — center or either side, whichever frames the action best.
  🔴 Do NOT shrink her to leave empty space for the panel, and do not add left/right rules
  (2026-08-18: the panel is 78% wide, so "keep one half empty" was a false premise — two takes
  broke on it; and shrinking her produced the "child is small and far away" defect in 1호 컷2).
· No text, letters, numbers, UI, arrows or logos anywhere in the picture.
· 🔴 THE WORDS OF THIS BRIEF ARE INSTRUCTIONS, NOT CONTENT. Never draw, print, caption or
  letter any part of this text — especially not the Korean sentences — inside the picture.
  If you are tempted to write a label, draw the thing instead."""

SAME = """Same picture as the reference in every way: same room, same camera distance, same head
size, same clothes, same background, same lighting, same style.
{frame}

THE ONLY DIFFERENCE: {diff}
Nothing else changes — same pose, same shoulders, same background, same framing."""


def mod(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def build(folder, only=None):
    vd = mod("vd", os.path.join(ROOT, "scripts", "acting-direction.py"))
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    vmap = vd.load_map()
    out = []
    for c in d.get("cuts", []):
        n = c.get("n")
        if only is not None and n != only:
            continue
        got = vd.face(vmap, d, c)
        if not got:
            sys.exit(f"❌ 컷{n}: 연기 지시를 못 찾았다 — brand/acting-map.json 을 먼저 고쳐라")
        tone, start, turn, end, shift = got
        # 대본의 face 는 «끝 표정»을 덮어쓴다 (ADR-0018 ②)
        end = str(c.get("face") or "").strip() or end
        # 클로즈업이면 머리를 더 크게 — 대본 장면에 «클로즈업»이 있으면 잡는다
        close = "클로즈업" in str(c.get("scene", ""))
        frame = FRAME.format(hw="55-65%" if close else "30-45%")

        endp = (f"{frame}\n\n"
                f"SCENE: {c.get('scene','')}\n"
                f"BODY: {c.get('motion','')}\n"
                f"🔴 FACE (this is the point of the shot): {end}\n"
                f"The expression must read clearly at this size — eyebrows and mouth line first.")
        startp = SAME.format(frame=frame, diff=(
            f"her face has NOT arrived yet — {start}. "
            f"This is the moment BEFORE the event of the shot. "
            f"(In the clip her face will pass through: {turn}.)"))
        out.append((n, tone, endp, startp, shift))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    ap.add_argument("--show", type=int)
    a = ap.parse_args()
    only = a.show if a.show is not None else a.cut
    rows = build(a.folder, only)
    if a.show is not None:
        for n, tone, endp, startp, shift in rows:
            print(f"── 컷{n} · {tone}\n[끝 그림]\n{endp}\n\n[시작 그림]\n{startp}\n\n[클립 표정]\n{shift}")
        return 0
    sc = os.path.join(a.folder, "scenes")
    os.makedirs(sc, exist_ok=True)
    for n, tone, endp, startp, shift in rows:
        open(os.path.join(sc, f"cut{n}.prompt.txt"), "w", encoding="utf-8").write(endp + "\n")
        open(os.path.join(sc, f"cut{n}-a.prompt.txt"), "w", encoding="utf-8").write(startp + "\n")
        open(os.path.join(sc, f"cut{n}.shift.txt"), "w", encoding="utf-8").write(shift + "\n")
        print(f"  ✓ 컷{n} ({tone}) — cut{n}.prompt.txt · cut{n}-a.prompt.txt · cut{n}.shift.txt")
    print(f"✅ {sc}/ · 컷 {len(rows)}개")
    print("   👤 클립 프롬프트에는 BODY 와 **다른 줄**로 cut{n}.shift.txt 를 넣는다 (ADR-0019)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
