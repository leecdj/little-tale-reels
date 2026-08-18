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
· The top of her hair sits at about the 22% height line, with clear EMPTY space above it.
  Nothing important — no hair, no raised hand, no prop — may sit in the top 19% of the picture.
· 🔴 Her LEGS and BOOTS are fully drawn and clearly separated from whatever surrounds them.
  If anything covers her lap or legs, draw it following their shape so a viewer still reads
  two legs — never let the legs dissolve into a shapeless drape.
· Her chin ends above the 55% height line.
· The bottom 25% of the frame holds no face and no key prop — fill it with the floor,
  furniture or whatever the scene already describes, drawn like any other part of the room.
· 🔴 NEVER slice a person at the LEFT or RIGHT edge, and never let a torso, legs or an arm
  run off the side of the picture. A person may be cut ONLY by the BOTTOM edge, and only
  below the waist. If an adult does not fit, move them further INTO the frame and show them
  from the waist up — do not push them half out of the side.
· 🔴 Every visible body reads as one whole body: head, torso and limbs connected, nothing
  floating, no leg or arm ending in mid-air where the frame does not cut it.
· 🔴 GAZE — nobody looks at the camera. Each person looks at whoever or whatever the SCENE
  line says they look at. If the scene does not say, they look at the other person in the
  room. A face turned to the viewer breaks the shot: this is a scene being overheard, not
  someone addressing us.
· No text, letters, numbers, UI, arrows or logos anywhere in the picture.
· 🔴 THE WORDS OF THIS BRIEF ARE INSTRUCTIONS, NOT CONTENT. Never draw, print, caption or
  letter any part of this text — especially not the Korean sentences — inside the picture.
  If you are tempted to write a label, draw the thing instead."""

# 🔴 리스트 판 문단은 **F3 에만** 붙인다 (2026-08-18 실측).
#    F2 편(깜깜한방)에 그대로 들어가자 모델이 그 판을 **진짜로 그렸다** — 컷3 에 흰 박스,
#    컷1 에 빈 자막 박스 두 개, 컷4·5 에 반투명 띠. 6장 중 5장이 이 한 문단 때문에 반려됐다.
#    LESSONS §「화면 밖 사정을 프롬프트에 쓰면 모델이 화면 안에 그린다」의 재발이다.
LIST_PANEL = """· 🔴 LIST PANEL (F3 only) — THE SINGLE HARD RULE: her whole head and face, chin included,
  sit ABOVE the 35% height line. A wide information panel (width 78%, measured) is laid over
  the middle from the 40% line down, so her CHEST AND BODY WILL BE COVERED — **that is
  intended and fine**, and the panel reads better over a body than over an empty floor.
  Left-right position is FREE — center or either side, whichever frames the action best.
  🔴 Do NOT shrink her to leave empty space for the panel, and do not add left/right rules
  (2026-08-18: the panel is 78% wide, so "keep one half empty" was a false premise — two takes
  broke on it; and shrinking her produced the "child is small and far away" defect in 1호 컷2)."""

SAME = """Same picture as the reference in every way: same room, same camera distance, same head
size, same clothes, same background, same lighting, same style.
{frame}

THE ONLY DIFFERENCE: {diff}
Nothing else changes — same pose, same shoulders, same background, same framing."""



# 🔴 캐스팅 서명 — **시트가 정본**이다 (brand/assets/character/README.md · 커밋 9c66bc1).
#    카드뉴스는 규칙 36 이 imgPrompt 에 서명이 들어 있는지 기계로 보는데,
#    릴스 장면 프롬프트에는 그 배선이 없었다 — 2026-08-18 컷2 에서 밀리가 **갈색 머리 다른 아이**로
#    나왔다(참조 두 장을 섞었다). 그래서 여기서 프롬프트에 서명을 직접 붙인다.
SHEET = os.path.join(ROOT, "brand", "assets", "character", "README.md")


def signatures():
    """시트의 영문 서명 블록을 {한국어이름: 영문서명} 으로 읽는다."""
    txt = open(SHEET, encoding="utf-8").read()
    block = txt.split("프롬프트에 쓰는 영문 서명", 1)
    if len(block) < 2 or "```" not in block[1]:
        sys.exit("❌ 캐스팅 서명 블록을 못 찾았다 — brand/assets/character/README.md")
    body = block[1].split("```")[1]
    out, who = {}, None
    for line in body.splitlines():
        if not line.strip():
            continue
        head = line.split()[0]
        if head in ("밀리", "엄마", "아빠"):
            who = head
            out[who] = line[len(head):].strip()
        elif who:
            out[who] += " " + line.strip()
    return out


def props_block(d):
    """편 전체를 관통하는 **연속 소품·상태** (`meta.props`).

    🔴 왜 컷 대본이 아니라 여기인가 (2026-08-19 실측):
      「밀리는 한 짝만 신었다」는 편 전체 상태인데 컷마다 따로 적혀 있어서 모델이 매번 새로
      해석했다 — 한 컷은 장화가 **세 개**(신은 두 짝 + 손에 든 하나), 다음 컷은 **양쪽 다** 신었다.
      캐스팅 서명(CAST)을 컷마다 붙이는 것과 같은 이유다: 편을 관통하는 것은 편 단위로 준다.
      작가는 `meta.props` 에 한 번만 쓰고, 여기가 모든 컷에 넣는다.
    """
    props = str((d.get("meta") or {}).get("props") or "").strip()
    if not props:
        return ""
    return ("🔴 CONTINUITY (identical in every cut of this episode — never drift): "
            + props + "\n")


def cast_block(d, cut):
    """이 컷에 나오는 배우의 서명만 붙인다."""
    sig = signatures()
    text = str(cut.get("scene", "")) + str(cut.get("motion", "")) + str((d.get("meta") or {}).get("casting", ""))
    who = ["밀리"] + [n for n in ("엄마", "아빠") if n in text]
    lines = "\n".join("· " + sig[n] for n in who if n in sig)
    return ("\n\nCAST (fixed actors — draw them EXACTLY like this, never swap hair colour,\n"
            "hair length or clothing, and never blend two people into one):\n" + lines)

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
    speaker = (d.get("meta") or {}).get("speaker") or "child"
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
        # 🔴 `faceStart` — «시작 표정»도 덮어쓴다 (2026-08-18 신설).
        #    왜: acting-map 의 훅 규칙은 `seg: H` 로 먼저 걸려 **감정을 안 본다** — 겁먹은 훅도
        #    「털어놓기(입술을 물고 눈은 아래)」로 고정된다. 깜깜한방 컷0 클립이 5초 내내
        #    «짜증난 얼굴»로 나온 원인이 그것이었다. 감정 규칙을 늘리는 것은 음성 레인 소관이라
        #    (ADR-0018 담당 분담) 여기서는 **대본이 덮어쓰는 자리**만 끝 표정과 대칭으로 넓혔다.
        start = str(c.get("faceStart") or "").strip() or start
        # 클로즈업이면 머리를 더 크게 — 대본 장면에 «클로즈업»이 있으면 잡는다
        close = "클로즈업" in str(c.get("scene", ""))
        frame = FRAME.format(hw="55-65%" if close else "30-45%")
        # 🔴 **카메라도 화자를 따른다** (2026-08-19 · 표정 배선과 같은 구멍).
        #    FRAME 은 「Milli's head is LARGE (30-45%)」로 밀리에 고정돼 있다. 부모 편에서
        #    그대로 두면 모델이 «밀리를 크게» + «엄마도 넣기»를 동시에 못 해서 둘 중 하나를 한다 —
        #    카메라를 물리거나(얼굴이 작아져 표정이 안 읽힌다) 엄마를 옆에서 자른다.
        #    컷0 에서 **두 번 다** 났다. 감정의 주인이 엄마면 크기 기준도 엄마다.
        if speaker == "parent":
            frame = frame.replace(
                "· Milli's head is LARGE: head width is about {} of the picture width.".format(
                    "55-65%" if close else "30-45%"),
                "· 🔴 The MOTHER is the subject of this shot. HER head is the large one: "
                "head width about {} of the picture width, and her whole upper body from the "
                "waist up sits INSIDE the frame with at least 8% of the picture width of empty "
                "room between her and the left/right edge. If both people cannot fit at this "
                "size, keep the MOTHER at this size and let MILLI be the smaller one — "
                "never solve it by cutting the MOTHER at a side edge or by pulling the camera back."
                .format("55-65%" if close else "30-45%"))
        if str((d.get("meta") or {}).get("format", "")).upper() == "F3":
            frame += "\n" + LIST_PANEL

        # 🔴 **표정은 «화자»의 얼굴에 붙는다** (2026-08-19 · parent 1호에서 잡았다).
        #    옛 프롬프트는 표정 줄이 언제나 `her face` 였다 — 그림에서 «she」는 밀리다.
        #    그래서 parent 편(감정의 주인이 엄마)에서 **엄마 표정이 프롬프트에 한 글자도
        #    안 들어갔고**, 모델이 기본값인 «흐뭇하게 웃는 엄마»를 그렸다. 「십 분째 신발을
        #    안 신어」의 급한 아침에 엄마가 웃고 있었고, 층 2 는 그걸 통과시켰다.
        #    ADR-0033 이 화자 축을 세웠는데 **그림 쪽 배선이 안 따라와 있었다.**
        subj = "the MOTHER" if speaker == "parent" else "Milli"
        other = "Milli" if speaker == "parent" else "the other character"
        endp = (f"{frame}\n\n"
                f"SCENE: {c.get('scene','')}\n"
                + props_block(d)
                + f"BODY: {c.get('motion','')}\n"
                f"🔴 FACE — this is the point of the shot, and it is **{subj}'s face**: {end}\n"
                f"{subj}'s expression must read clearly at this size — eyebrows and mouth line first. "
                f"🔴 Do NOT give {subj} a pleasant smile by default; draw exactly the face described above. "
                f"{other} is present but is NOT the emotional subject of this shot — "
                f"draw {other} doing what SCENE says, with a plain face, not a big smile."
                + cast_block(d, c))
        startp = SAME.format(frame=frame, diff=(
            f"{subj}'s face has NOT arrived yet — {start}. "
            f"This is the moment BEFORE the event of the shot. "
            f"(In the clip {subj}'s face will pass through: {turn}.)")) + cast_block(d, c)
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
