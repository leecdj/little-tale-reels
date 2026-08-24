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
# 🔴 2026-08-21 재발: 판을 «설명»하는 문장이 F3 자신에게서도 샜다 — 신규 10장 중 4장에
#    반투명 흰 밴드가 40% 라인부터 그려졌고, 한 장은 «information panel»을 텍스트 패널로
#    읽어 로렘입숨까지 채웠다(거짓말 cut9). F2 사고(2026-08-18)와 같은 병, 같은 문단.
#    👉 프롬프트에는 **구도 요구만** 남긴다. 판의 존재·폭·위치는 화면 밖 사정이라
#    여기(주석)에만 산다: 판은 합성이 얹는다(폭 78% · 40% 라인 아래 · 몸통 가림은 정상 ·
#    좌우 자유 · 아이 축소 금지 — 근거 실측은 위 문단의 git 이력).
LIST_PANEL = """· 🔴 HEAD HIGH (F3 only) — THE SINGLE HARD RULE: her whole head and face, chin included,
  sit ABOVE the 35% height line. Achieve this by bringing the CAMERA CLOSER (waist-up or
  knee-up shot), never by shrinking her or leaving empty space — she stays LARGE.
  Left-right position is FREE — center or either side, whichever frames the action best.
  The middle of the picture below her face should hold only the room itself — her body,
  furniture, floor — drawn like any other part of the scene."""

# 🔴 시작 그림이 **전부 2D 로 나왔다** (2026-08-24 실측 · 8/8). 끝 그림은 3D 인데
#    시작만 2D 였고, 원인이 이 문장의 「same style」이다 — 참조를 가리키긴 하는데
#    **무엇을 가져올지 말하지 않는다.** 같은 날 캐스팅·장면에서 배운 것과 같다:
#    참조는 «붙어 있는» 것만으로 안 듣고 «렌더 기법을 가져와라»까지 말해야 듣는다.
SAME = """🔴 MATCH THE RENDERING STYLE OF THE ATTACHED REFERENCE IMAGE EXACTLY. Take from it
BOTH the identity AND the rendering technique — the volumetric 3D geometry, the skin shading,
the fabric thickness, the lighting and the floor shadow. This is a Pixar-quality 3D animation
render with NO outlines and NO cel-shading — never a flat vector illustration.
Same picture as the reference in every way: same room, same camera distance, same head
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
# 🔴 **2D → 3D** (2026-08-24 · ADR-0050). 캐스팅을 3D 로 옮기면서 참조 시트는
#    바꿨는데(`gen-scenes.sh`) **이 앵커가 2D 를 명령하고 있었다** — 「flat cartoon,
#    UNIFORM THIN dark outlines」. 참조와 프롬프트가 정면으로 싸우는 상태였다.
#    ADR-0050 이 「장면 생성이 2D 시트를 붙이면 3D 가 무의미하다」를 위험으로 적었는데
#    **참조만 보고 이 상수는 못 봤다** — 딸린 상수를 또 놓쳤다(오늘 네 번째).
#    🔴 3D 는 외곽선이 없다. 「UNIFORM THIN outlines」를 그대로 두면 3D 위에 선을
#    덧그린 «셀셰이딩»이 나온다 — 그건 3D 도 2D 도 아니다.
#    색 잠금(HEX)은 그대로 둔다 — 화풍이 바뀌어도 배우는 같은 사람이어야 한다.
STYLE_ANCHOR = (
    "🔴 MATCH THE RENDERING STYLE OF THE ATTACHED CHARACTER SHEETS EXACTLY. From those "
    "sheets take BOTH the identity AND the rendering technique — the volumetric 3D geometry, "
    "the skin shading, the fabric thickness, the lighting and the floor shadow. Render the "
    "room and every prop in that same 3D technique, never as a flat drawing behind a 3D figure. "
    "STYLE LOCK (identical in every cut of every episode): Pixar-quality 3D animation render — "
    "real volumetric geometry, soft subsurface-scattering skin, fabric with visible weave and "
    "thickness, individually shaded hair, cinematic soft key light with a warm rim light, gentle "
    "contact shadows on the floor. NO outlines and NO cel-shading — this is a 3D render, never a "
    "flat vector illustration and never a sticker. Soft pastel palette. "
    "COLOUR LOCK: Milli's curly bob is LIGHT AUBURN #E07850 "
    "(pale orange-apricot) — NEVER dark brown; Tori's spiky hair is DARK BROWN #603830. "
    "The two children's hair colours must stay clearly different.")


# 🔴 **컬러 스크립트** — 색이 감정 곡선을 따라 움직인다 (2026-08-20 리서치 이식).
#    Pixar 는 한 편에 35~60장의 색 썸네일을 그려 «캐릭터도 대사도 없이 색만으로»
#    감정을 읽히게 만든다. 우리 릴스는 그게 없었다 — 실측(2026-08-20, 재고 4편):
#      미워 14°  ·  다들가잖아 5°  ·  마트드러눕기 8°  ·  깜깜한방 33°
#    편 전체가 **한 색**이었다. 원인은 아래 조명 블록이 컷마다 «IDENTICAL» 을 강제한 것이다.
#
# 🔴 그 잠금은 이유가 있었다 — 조명 방향·색이 크게 바뀌면 모델이 **다른 얼굴**을 그린다
#    (2026-08-19 리서치). 그래서 **없애지 않고 가른다**:
#      · 잠근다 — 광원의 **위치·종류** (어디서 오는 빛인가). 얼굴이 바뀌는 건 이쪽이다
#      · 움직인다 — **온도·광량·채도**. 감정 곡선을 따른다. 얼굴 형태는 안 건드린다
#    그리고 잠금은 원래 **캐릭터 일관성의 대리 장치**였다. 이제 `gen-scenes.sh` 가 모든 컷에
#    캐릭터 시트를 붙이므로 진짜 장치가 생겼다 — 대리 장치를 그만큼 풀어도 된다.
GRADE = {
    "안심":   "warm and evenly lit, colours at full saturation",
    "쉼":     "warm and soft, contrast a step lower",
    "관계":   "the warmest light of the episode, colours full and glowing",
    "기쁨":   "bright and warm, the highest key in the episode",
    "놀이":   "bright and saturated, light bouncing",
    "전개":   "neutral temperature, flat even light",
    "호기심": "a step cooler, contrast a little firmer",
    "불안":   "cooler light, shadows deepening, contrast rising",
    "당황":   "colours drained one step, light flatter and dimmer",
    "좌절":   "the coolest and dimmest point of the episode, saturation at its lowest",
    "이별":   "cool and low, long soft shadows",
    "다짐":   "light beginning to return, contrast firm again",
    "폭로":   "light snaps back in, saturation returns, the highest contrast in the episode",
}


def lighting_block(d, cut=None):
    """조명 = **고정 앵커(광원)** + **감정 파생 그레이드(온도·광량·채도)**.

    작가는 `meta.lighting` 에 광원을 한 번만 쓴다. 그레이드는 `cuts[].emotion` 에서
    기계로 나온다 (ADR-0018 ② 와 같은 규율 — 사람이 컷마다 고르게 만들면 결국 안 고른다).
    """
    lt = str((d.get("meta") or {}).get("lighting") or "").strip()
    out = ""
    if lt:
        out += (f"LIGHT SOURCE (same in every cut — never move it): {lt}\n")
    g = GRADE.get(str((cut or {}).get("emotion") or "").strip())
    if g:
        out += (f"COLOUR GRADE for THIS cut only (the light source above does not move — "
                f"only its warmth, brightness and saturation): {g}\n")
    return out


# 🔴 **깊이 층** — 인물이 배경에 붙어 있으면 그림이 납작하다. Pixar 는 프레임을 층으로 쌓아
#    «중경의 인물이 흐린 배경 앞에 선다». 우리 프롬프트에는 이 지시가 **0건**이었다(실측).
# 🔴 **보색** — 한 프레임 안에서 색이 부딪혀야 눈이 붙는다. 밀리의 노란 우비가 기준색이라
#    그 반대편(청록·남색)을 그림자·배경에 놓으면 인물이 저절로 떠오른다.
DEPTH_BLOCK = (
    "DEPTH — build the frame in three layers so it does not read flat:\n"
    "· FOREGROUND: something of the room closest to us, cropped by the frame edge and drawn "
    "slightly softer and darker — a shelf corner, a cart rail, a doorframe. It must not cover "
    "any face.\n"
    "· MIDGROUND: the people. This is the sharpest, most saturated layer — the eye lands here.\n"
    "· BACKGROUND: the rest of the room, lighter and lower in contrast so the people separate "
    "from it.\n"
    "COLOUR CONTRAST: Milli's yellow raincoat is the anchor colour. Put its opposite "
    "(teal, deep blue-green) in the shadows or the background nearest her so she lifts off the "
    "picture. Never let a large area sit at the same colour and brightness as her coat.\n")


CAST_NAMES = ("밀리", "엄마", "아빠", "토리", "오냐", "선생님")


def faces_of(d, cut):
    """이 컷에 실제로 나오는 배우 — `acting-direction.faces()` 가 권위다."""
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "ad", os.path.join(ROOT, "scripts", "acting-direction.py"))
    ad = importlib.util.module_from_spec(spec); spec.loader.exec_module(ad)
    vmap = json.load(open(os.path.join(ROOT, "brand/acting-map.json"), encoding="utf-8"))
    return list((ad.faces(vmap, d, cut) or {}).keys())


def props_block(d, cut=None):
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
    # 🔴 **그 컷에 안 나오는 배우의 줄은 뺀다** (2026-08-20 실측).
    #    `props` 는 편을 관통하는 연속성이라 전 컷에 주입되는데, 그 안에 「토리는 초록 후드」가
    #    있으면 **토리가 안 나와야 할 컷에도 토리가 그려진다.** 실제로 마트편 컷1(trigger)에
    #    토리가 서 있었고, 그러면 컷5 의 반전(「누가 와서 말리더라」)이 죽는다 —
    #    관객이 «아까 그 애»로 읽어 미스디렉션이 무너진다.
    #    연속성을 지키려던 장치가 **이야기를 깨는** 자리다. 문장 단위로 거른다.
    if cut is not None:
        try:
            here = set(faces_of(d, cut))
        except Exception:
            here = None
        if here:
            keep = []
            for sent in props.replace("。", ".").split("."):
                t = sent.strip()
                if not t:
                    continue
                named = [w for w in CAST_NAMES if w in t]
                if named and not (set(named) & here):
                    continue          # 이 컷에 없는 배우만 말하는 문장 — 뺀다
                keep.append(t)
            props = ". ".join(keep) + ("." if keep else "")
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
    _text = str(cut.get("scene", "")) + str(cut.get("motion", ""))
    if who is None:
        # 🔴 `meta.casting` 을 텍스트에 섞지 않는다 (2026-08-24). 그건 «이 편의 상대역이
        #    누구인가»지 «이 컷에 나오는가»가 아니다 — 섞으면 엄마가 **모든 컷**에 들어간다.
        who = ["밀리"] + [n for n in ("엄마", "아빠", "토리", "오냐") if n in _text]
    # 🔴 **장면에 안 적힌 배우는 뺀다** (2026-08-24 실측). `who` 는 `faces()` 가 주는데
    #    `speaker=parent` 편에서는 엄마가 **항상** 들어간다 — 그래서 「어린이집 놀이 매트,
    #    아이 셋이 블록을 쌓으며…」처럼 어른이 없는 컷에도 엄마 서명이 붙었고, 모델은
    #    서명이 붙은 배우를 그린다. 실제로 컷2·8(어린이집)에 엄마가 서 있었다.
    #    `shotOf` 는 «주체»만 고쳤지 «누가 프레임에 있나»는 안 고쳤다 — 그 짝이 이것이다.
    #    🔴 장면 설명이 정본이다. 거기 안 쓴 사람은 화면에 없어야 한다.
    _who = [n for n in who if n == "밀리" or n in _text]
    if not _who:
        _who = ["밀리"]
    lines = "\n".join("· " + sig[n] for n in _who if n in sig)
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
        # 🔴 **연구 컷은 장면 그림이 없다** (2026-08-24). `compose-reel-v2.sh:9` 가 명시한다 —
        #    「clips/cutN.mp4 … 연구 컷(rcard)에는 없다(카드가 화면을 채운다)」. 승인 화면도
        #    「카드 프레임 — 장면 그림 없음」이라고 쓴다. **생성기만 몰라서** 컷 하나에 두 장을
        #    낭비로 구웠다(2026-08-24 실측). ADR-0046 이 만든 새 컷 종류를 옛 스크립트가
        #    모르는 다섯 번째 자리다(R11-5/7/11 · S50 · S9 에 이어).
        if c.get("rcard"):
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
        # 🔴 **컷 단위 예외** (2026-08-23). 위 규칙은 «편»에 걸려서 부모 화자 편의
        #    **밀리 리액션 컷까지** 엄마를 크게 만든다 — 실측: 「밀리 얼굴 클로즈업」이라고
        #    쓴 컷1·컷3 이 엄마 중심으로 나왔고, 밀리는 화면 아래 구석에 얼굴만 걸쳐
        #    **자막 밴드와 겹쳤다.** 감정의 주인(표정·목소리)은 편이 정하지만,
        #    **누구를 크게 잡을지는 컷이 정한다** — `cuts[].shotOf: "밀리"` 로 되돌린다.
        if speaker == "parent" and str(c.get("shotOf") or "").strip() != "밀리":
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
            # 🔴 F3 는 머리 크기부터 줄인다 (2026-08-21 · 거짓말 cut8 5롤 실측으로 확정).
            #    기본 hw 30-45% 면 정수리 22% 라인에서 시작해도 머리 아랫변이 산술적으로
            #    화면 42~52% — 판 윗변(38.5%)을 **원리적으로** 못 넘는다. HEAD HIGH 를
            #    아무리 강조해도 크기 지시가 이긴다. 판과 같이 사는 크기는 20-28% 다.
            #    (말안듣 cut6·7 통과는 달리는 자세로 머리가 위로 쏠린 운이었다 — 여유 10~14px)
            frame = frame.replace("head width is about 30-45% of",
                                  "head width is about 20-28% of")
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
        # 🔴 **장면에 없는 배우는 클립 지시에서도 뺀다** (2026-08-24). `faces()` 가
        #    `speaker=parent` 편에서 엄마를 항상 넣어서, 「어른은 프레임에 넣지 않는다」고
        #    쓴 컷0 의 shift 에 「the MOTHER: 입이 벌어진다」가 들어가 있었다 —
        #    그 줄이 Kling 프롬프트로 가면 **없던 엄마를 만들어낸다.** 클립을 태우기
        #    직전에 잡았다.
        #    🔴 같은 판정을 오늘 **세 곳**에서 고쳤다: `cast_block`(서명) ·
        #    `gen-scenes.sh`(참조 시트) · 여기(클립 표정). 한 곳을 고칠 때 나머지를
        #    안 세면 반드시 남는다 — 판정을 옮길 땐 **그 판정을 쓰는 곳을 전부 센다.**
        _here = str(c.get("scene", "")) + str(c.get("motion", ""))
        shift = "\n".join(f"{EN.get(k, k)}: {v[3]}" for k, v in fs.items()
                          if k == "밀리" or k in _here)

        # 🔴 **화풍을 맨 앞으로** (2026-08-24 실측). STYLE_ANCHOR 가 50줄 프롬프트의
        #    38번째 줄에 묻혀 있었고, 3D 로 바꿔도 결과가 3D·2D 로 **섞여 나왔다**
        #    (컷2 는 3롤 중 2롤이 2D). 성공한 캐스팅 시트 프롬프트는 **첫 문장이 화풍**이었다.
        #    길고 구조적인 프롬프트에서는 뒤쪽 지시가 앞쪽 구성 지시에 묻힌다.
        endp = (STYLE_ANCHOR + "\n\n"
                f"{frame}\n\n"
                f"SCENE: {c.get('scene','')}\n"
                + props_block(d, c)
                + lighting_block(d, c)
                + DEPTH_BLOCK + "\n"
                + f"BODY: {c.get('motion','')}\n"
                f"🔴 FACES — this is the point of the shot. Draw EVERY face on this list, "
                f"not just the first one. {EN.get(subj, subj)} is the emotional subject, but "
                f"nobody in this room is furniture:\n{ends}\n"
                f"Each expression must read clearly at this size — eyebrows and mouth line first. "
                f"🔴 PUSH EVERY EXPRESSION TO THE TOP OF ITS RANGE. This is drama, not a "
                f"documentary — a face that is merely 'a bit' anything reads as nothing on a "
                f"phone. Teeth may show, brows may go all the way, eyes may go wide. "
                f"If you are unsure between a restrained version and a strong one, draw the strong one. "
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
