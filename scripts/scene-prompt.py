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

# 프롬프트 본문이 영어라 배우도 영어로 부른다. 시트 서명과 같은 사람을 가리켜야 한다.
# 🔴 시트콤 신규 배우(ADR-0037): 토리·오냐(할머니). 시트의 서명 머리글과 같은 낱말이어야 한다.
EN = {"밀리": "Milli", "엄마": "the MOTHER", "아빠": "the FATHER",
      "토리": "Tori", "오냐": "Grandma Onya"}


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
        if head in ("밀리", "엄마", "아빠", "토리", "오냐"):
            who = head
            out[who] = line[len(head):].strip()
        elif who:
            out[who] += " " + line.strip()
    return out


# 🔴 **화풍·배우 색 앵커** (2026-08-19 · 사용자 판정 「밀리 머리·화풍이 계속 바뀐다」).
#    파이프라인이 재해석을 세 번 통과한다(시트→장면 · 장면→장면 체인 · 그림→클립) —
#    텍스트로 잠그지 않은 것은 매번 새로 주사위다. 색은 시트에서 **실측**한 HEX 다
#    (밀리 머리 #E07850 · 토리 머리 #603830 — brand/assets/character/*-cut.png 상단 표본).
STYLE_ANCHOR = (
    "STYLE LOCK (identical in every cut of every episode): flat cartoon, UNIFORM THIN dark "
    "outlines everywhere (same stroke weight on every character and prop — never thick chunky "
    "outlines), soft pastel palette. COLOUR LOCK: Milli's curly bob is LIGHT AUBURN #E07850 "
    "(pale orange-apricot) — NEVER dark brown; Tori's spiky hair is DARK BROWN #603830. "
    "The two children's hair colours must stay clearly different.")


def lighting_block(d):
    """편 전체의 **조명 앵커** (`meta.lighting`) — 컷마다 조명을 새로 지으면 배우 얼굴이 바뀐다.

    🔴 2026-08-19 리서치 이식: «조명 방향·색이 크게 바뀌면 모델이 프롬프트에는 맞는
    **다른 얼굴**을 만든다» (magichour.ai·kittl 2026 캐릭터 일관성 가이드 — 둘이 같은 결론).
    props 와 같은 처방이다: 작가는 meta 에 한 번만 쓰고, 여기가 모든 컷에 주입한다."""
    lt = str((d.get("meta") or {}).get("lighting") or "").strip()
    return f"LIGHTING (IDENTICAL in every cut of this episode — do not restyle): {lt}\n" if lt else ""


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


def cast_block(d, cut, who=None):
    """이 컷에 나오는 배우의 서명만 붙인다.

    🔴 `who` 는 `acting-direction.people()` 이 준다 — 표정 목록과 **같은 판정**이어야 한다.
      각자 텍스트를 훑으면 언젠가 어긋나고, 어긋나면 «서명은 붙었는데 얼굴엔 지시가 없는
      배우»가 화면에 남는다. 그게 이번에 고친 병이다.
    """
    sig = signatures()
    if who is None:
        text = str(cut.get("scene", "")) + str(cut.get("motion", "")) + str((d.get("meta") or {}).get("casting", ""))
        who = ["밀리"] + [n for n in ("엄마", "아빠", "토리", "오냐") if n in text]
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
        # 🔴 덮어쓰기(`cuts[].face`·`cuts[].faceStart`)는 `acting-direction.faces()` 안에서
        #    적용된다 (ADR-0018 ②). 문자열이면 «감정의 주인» 몫, 딕셔너리면 배우별이다.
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

        # 🔴 **화면에 선 사람은 전부 얼굴을 받는다** (2026-08-19 사용자 지시 「엄마 아빠 표정도
        #    카드뉴스·릴스 상황을 잘 반영하게 — 표정연기가 제일 중요하다, 일순위로」).
        #    바로 앞 판은 감정의 주인만 표정을 받고 상대역은 「plain face, not a big smile」
        #    이었다. 그건 «흐뭇하게 웃는 엄마»를 급히 막은 것이지 연기가 아니다 — 빈칸을 다른
        #    빈칸으로 바꾼 셈이고, 재고 5편 33컷 중 22컷이 그 상태였다.
        #    이제 상대역도 3단(시작·전환·끝)을 `acting-map.json` 의 `face.other` 에서 받는다.
        fs = vd.faces(vmap, d, c)
        if not fs:
            sys.exit(f"❌ 컷{n}: 상대역 표정(face.other)이 비었다 — "
                     f"brand/acting-map.json 을 먼저 고쳐라 "
                     f"(python3 scripts/acting-direction.py {folder} --check)")
        who = list(fs)
        subj = who[0]
        ends = "\n".join(f"· {EN.get(k, k)}: {v[2]}" for k, v in fs.items())
        starts = "\n".join(
            f"· {EN.get(k, k)}: {v[0]} — and in the clip this face will pass through: {v[1]}"
            for k, v in fs.items())
        shift = "\n".join(f"{EN.get(k, k)}: {v[3]}" for k, v in fs.items())

        endp = (f"{frame}\n\n"
                f"SCENE: {c.get('scene','')}\n"
                + props_block(d)
                + lighting_block(d)
                + STYLE_ANCHOR + "\n"
                + f"BODY: {c.get('motion','')}\n"
                f"🔴 FACES — this is the point of the shot. Draw EVERY face on this list, "
                f"not just the first one. {EN.get(subj, subj)} is the emotional subject, but "
                f"nobody in this room is furniture:\n{ends}\n"
                f"Each expression must read clearly at this size — eyebrows and mouth line first. "
                f"🔴 NOBODY gets a pleasant default smile. If you are about to draw a warm smile "
                f"that is not written above, you are drawing the wrong shot."
                + cast_block(d, c, who))
        startp = SAME.format(frame=frame, diff=(
            f"NO face has arrived yet. Each person wears the EARLIER face below, and the "
            f"expressions of the finished shot are NOT here yet:\n{starts}\n"
            f"This is the moment BEFORE the event of the shot.")) + cast_block(d, c, who)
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
