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
import glob
import re
import importlib.util
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 🔴 공통 프레이밍 — 실측으로 얻은 숫자다. 바꾸려면 파일럿을 다시 태워라.
# 🔴 머리 창 4% 하향(22→26%)은 **철회됐다** (2026-08-25 심야 사용자 정정 「썸네일용으로만
#    따로 제작, 영상은 그대로」). 근거였던 24cqw 큰 띠가 철회돼 띠 아랫변이 302 로 복귀 —
#    정수리 22%(y422)면 띠 아래 여유 120px 로 원래 안전하다. 파일럿 실측값(22/19/55)으로
#    복귀. `check-render.py` R11-13(TTL_BAND_BOTTOM=302) 이 픽셀에서 계약을 지킨다.
# 🔴 22 → 24% (2026-08-26 · 띠 표준 399px 확정). 위 문단의 «여유 120px» 은 띠 302 시절
#    산수다 — 띠가 399 로 서면 정수리 22%(y422)의 여유가 **23px** 밖에 안 남아 반올림
#    한 번에 머리가 깎인다. 24%(y460)면 여유 61px 다. 위 창(19→22%)도 같이 내려서
#    «중요한 것이 띠 자리(y399)에 안 들어온다»가 산수로 성립하게 둔다.
#    🔴 `check-render.py` TTL_BAND_BOTTOM 과 **계약 관계**다 — 한쪽만 고치면 그림이
#    게이트를 못 넘거나(띠만 키움), 게이트가 헛돈다(창만 내림).
# 🔴 **24% → 28.2%** (2026-09-01 사용자 확정 ⓑ · [ADR-0153] · 띠 아랫변 **481px** 확정).
#    위 문단들은 «띠 399» 위의 산수다. 실측은 481 이었고(CSS 기본 23.7cqw × 10.8 + 225
#    = 480.96), 그 위에서 정수리 24%(y460)는 띠 **안쪽 21px** 이다 — 지시대로 그리면
#    머리가 깎이고 R11-13 이 반려한다. 여유 60px 를 되찾은 값이 **28.2%(y541)** 다.
#    띠가 내려온 만큼 창도 같이 내린다(ADR-0153 이 이 규칙의 주인이다).
# 🔴 **아래 두 상수가 그 계약의 «한 자리»다.** 프롬프트 문단은 숫자를 손으로 적지 않고
#    이 둘을 끼워 넣는다 — 같은 지시의 사본이 셋(FRAME · PROP_FRAME · LIST_PANEL_WIDE)이라
#    손으로 적으면 이번에 푼 드리프트가 그대로 재발한다.
TTL_BAND_PCT = "25"     # 띠가 실제로 덮는 구간 y0~481 (=25.1%) — check-render.py TTL_BAND_BOTTOM
HEAD_TOP_PCT = "28.2"   # 정수리 하한 y541 = 띠 481 + 여유 60px — R11-13 의 그림 쪽 짝
# 🔴 **코너 버그 갈래** (2026-09-05 · ADR-0314 §A-2). `meta.series` 가 있는 편은 띠 대신
#    좌상단 2행 표지를 쓰고, 그 아랫변이 **300px** 이다(check-render.py `BUG_BOTTOM`).
#    정수리 하한 = 300 + 여유 60 = 360 → **18.8% → 19%**. 옛 띠보다 세로 181px 를 그림에
#    돌려준다. 🔴 값의 진실은 `brand/reel-frame.css` 의 `.bug` 주석이다 — 다섯이 계약이다.
# 🔴 **2026-09-14 — 표지 둘째 줄이 «LITTLE TALE» 에서 편 제목이 됐다**(사장님 지시).
#    제목은 두 줄이 될 수 있어 블록이 자랐고, 아랫변이 468 → **536** 이다.
#    그래서 이 두 값도 같이 내려간다 — 표지가 커진 만큼 인물이 아래에서 시작해야 한다.
BUG_BAND_PCT = "28"     # 코너 버그가 덮는 구간 y0~536 (=27.9%) — check-render.py BUG_BOTTOM
BUG_HEAD_TOP_PCT = "35.0" # 정수리 하한 y672 = 간판 아랫변(실측 y637) + 여유 35px


def geom(meta):
    """이 편의 (띠 구간%, 정수리 하한%) — 코너 버그 갈래면 새 값이다."""
    if str((meta or {}).get("series") or "").strip():
        return BUG_BAND_PCT, BUG_HEAD_TOP_PCT
    return TTL_BAND_PCT, HEAD_TOP_PCT


def apply_geom(text, meta):
    """조립이 끝난 프롬프트에서 옛 기하 수치를 이 편의 값으로 바꾼다.

    🔴 왜 여기서 바꾸나: 위 상수들이 **모듈 로드 때** 큰 프롬프트 문자열에 박힌다
       (`.replace("{HEADTOP}", HEAD_TOP_PCT)`). 편마다 값을 바꾸려면 로드 시점이 아니라
       **쓰는 시점**에 한 번 더 지나가야 한다. 상수를 편별로 만들려면 세 자리의
       템플릿 조립을 다 뜯어야 하는데, 그건 이 변경의 범위가 아니다.
    🔴 옛값이 그대로 남으면 그림이 필요 이상으로 낮게 나온다 — 틀리진 않지만
       되찾은 181px 를 못 쓴다. 그래서 조용히 지나가지 않고 **바꾼 자리를 센다**.
    """
    _band, _head = geom(meta)
    if _head == HEAD_TOP_PCT:
        return text
    return (text.replace(HEAD_TOP_PCT + "%", _head + "%")
                .replace(TTL_BAND_PCT + "%", _band + "%"))


# ── 시선 — 기본은 «아무도 카메라를 안 본다», v2 편의 그 컷만 뒤집는다 ──────────────
#    (2026-10-05 신설 · ADR-0629)
#
# 🔴 **왜 상수로 뗐나.** 금지문이 `FRAME` 안의 네 줄짜리 문단이라, 예외를 두려면
#    그 문단을 글자 단위로 다시 적어 맞춰야 했다. 그러면 사본이 둘이 되고 — 이 레포가
#    「같은 지시의 사본이 셋」으로 이미 앓은 자리다(이 파일 머리 주석 §47) — 한쪽을
#    고치면 다른 쪽이 조용히 낡는다. 그래서 **금지문의 집을 여기 하나로** 두고
#    `FRAME` 은 `{GAZE}` 자리만 비워 둔다. 바꿔 끼우는 쪽도 같은 상수를 쓴다.
#
# 🔴 **왜 편 단위가 아니라 컷 단위인가.** v2 편에서도 **마지막 해결 컷은 카메라를 안 본다**
#    (세 시트 전부 컷4 가 그렇다 — 아이와 부모가 서로를 본다). 편 단위 손잡이였으면
#    그 컷까지 같이 뒤집혀서, 「반쯤 켜진 꼬리」(S131)와 같은 모양의 사고가 **시선에서**
#    난다. 그러니 손잡이는 `cuts[].gazeCamera` 다.
GAZE_BAN = """· 🔴 GAZE — nobody looks at the camera. Each person looks at whoever or whatever the SCENE
  line says they look at. If the scene does not say, they look at the other person in the
  room. A face turned to the viewer breaks the shot: this is a scene being overheard, not
  someone addressing us."""

# 🔴 길이를 금지문과 비슷하게 맞춘다 — 프롬프트는 예산이 있는 칸이고, 한 줄을 넣으면
#    어딘가 한 줄이 밀린다(clip-prompt.py 의 「컷5 가 통째로 빠졌다」 실측).
GAZE_CAMERA = """· 🔴 GAZE — she looks STRAIGHT INTO THE CAMERA LENS, eyes meeting the viewer's. The camera
  is the parent she is speaking to, so her face is turned fully to it and her pupils are
  centred on it — not past it, not at the floor. Everyone ELSE in the picture looks where
  the SCENE line says, never at the camera."""


def apply_gaze(text, cut):
    """그 컷이 `gazeCamera` 면 시선 금지문을 «카메라를 본다»로 바꿔 끼운다.

    🔴 **못 찾으면 조용히 지나가지 않고 죽는다.** 금지문이 안 박힌 프롬프트(인서트·물건
       컷의 `PROP_FRAME`)에 이 깃발이 서면, 바꿀 것이 없으니 **금지문도 허가문도 없는**
       브리프가 나간다 — 모델이 알아서 고르고, 아무것도 실패하지 않는다. 이 레포가
       제일 비싸게 배운 꼴이라(CLAUDE.md §9) 여기서 멈춘다. 계약 쪽은 `S132` 가 본다.
    """
    if not cut.get("gazeCamera"):
        return text
    if GAZE_BAN not in text:
        sys.exit(f"❌ 컷{cut.get('n')}: cuts[].gazeCamera 가 켜져 있는데 이 프롬프트에 시선 "
                 f"금지문이 없다 — 얼굴이 없는 컷(인서트·물건)에는 시선이 없다. "
                 f"깃발을 내려라 (ADR-0629 · S132)")
    return text.replace(GAZE_BAN, GAZE_CAMERA, 1)


FRAME = """ONE SINGLE UNBROKEN IMAGE. No panels, no split screen, no strip or band across the
picture, no border, no second scene stacked below. One continuous moment in one room.

FRAMING BY NUMBERS (follow exactly — do not pull the camera back to "fit" anything):
· Milli's head is LARGE: head width is about {hw} of the picture width.
· 🔴 THE TOP {HEADTOP}% OF THE PICTURE IS EMPTY BACKGROUND ONLY — plain wall, ceiling, sky or open
  room. NOTHING enters that strip: no hair, no head, no raised hand, no prop, no furniture.
  Anything drawn inside that strip is destroyed later — a head that reaches into it comes
  out with the top sliced off. Leave it as bare background.
· Because of that strip, the top of her hair starts at its lower edge — about the {HEADTOP}%
  height line — and never above it.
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
{GAZE}
· No text, letters, numbers, UI, arrows or logos anywhere in the picture.
· 🔴 THE NUMBERS IN THIS FRAME BLOCK ARE INSTRUCTIONS FOR YOU, NOT CONTENT. Never draw a percentage, a number, a measuring line, a guide, a caption, a label, a watermark or any text ANYWHERE in the picture — not in the sky, not on a wall, not floating over the scene. (Measured 2026-09-03: «28.2%» and «55%» — the two layout percentages from these very lines — came back rendered as white text with leader lines across the sky.)
· 🔴 THE PROPS ARE WHERE TEXT LEAKS IN. Book spines, worksheet pages, name tags, backpack patches, wall posters, calendars, toy blocks and box labels must be BLANK or carry only a small drawn picture — never Korean syllables, never Latin words like «Name». If a prop would normally be printed, draw it printed with a PICTURE instead. (Measured 2026-08-26: a worksheet and a backpack both came back with broken lettering while this line was missing.)
· 🔴 THE WORDS OF THIS BRIEF ARE INSTRUCTIONS, NOT CONTENT. Never draw, print, caption or
  letter any part of this text — especially not the Korean sentences — inside the picture.
  If you are tempted to write a label, draw the thing instead.""".replace(
    "{HEADTOP}", HEAD_TOP_PCT).replace("{GAZE}", GAZE_BAN)

# 🔴 **한 자리만 글자를 허용한다 — 펼친 그림책 안** (2026-08-26 사용자 「글 읽는 장면할 때
#    한국어로 실제 동화책 한 줄과 그림이 있도록 진짜 책처럼 보이게 해」).
#
#    위 금지는 사고에서 나왔다: 프롬프트의 한국어 표정 설명이 화면 왼쪽 아래에 **캡션처럼
#    그려졌다**(LESSONS §2). 그래서 「이 브리프의 낱말은 지시지 내용이 아니다」까지 붙였다.
#    그런데 이 편은 «아이가 책을 읽는다»가 주제라, 페이지가 백지면 **책으로 안 읽힌다.**
#
#    🔴 그래서 금지를 풀지 않고 **자리를 못 박는다**: 글자가 허용되는 곳은 «펼친 책의
#    오른쪽 페이지 한 줄» 하나이고, 그 문장은 `cuts[].pageText` 에 적힌 것뿐이다.
#    브리프의 다른 한국어(자막·표정·장면 설명)는 여전히 그리면 안 된다.
#
#    ⚠️ **모델이 한글을 제대로 못 쓸 수 있다.** 그래서 이 자리는 Phase 4 의 «한 컷 먼저»로
#    확인한다 — 글씨가 깨지면 페이지를 그림만으로 돌리고 이 필드를 뺀다(그림값 1장).
def _page_block(spec):
    """글자 자리를 **평평한 마젠타 판**으로 그리게 한다 (2026-08-26 · overlay-page-text.py).

    🔴 전에는 여기서 모델에게 한국어를 «쓰라»고 시켰다. 세 번 다 틀렸다 — 배경 소품으로
    새고(1차), 페이지 글자가 **180도 뒤집히고**(2차), 「가나다라」가 가나다라가 아니었다(3차).
    **이미지 모델은 한글 자소를 정확히 못 쓴다.** 더 세게 쓰는 건 도박이고 매번 돈이다.

    이 레포는 이미 답을 알고 있었다 — 자막·리스트 판·연구 카드·CTA 가 전부 «글자는 폰트가,
    그림은 모델이»로 갈라져 있다. 장면 **안**의 글자만 그 예외였다. 예외를 없앤다:
    모델은 **색 면**만 그리고(잘하는 일), 글자는 `overlay-page-text.py` 가 진짜 폰트로
    원근 변환해 얹는다(확실한 일).
    """
    if not spec:
        return ""
    kind = str((spec or {}).get("kind") or "line")
    where = ("the printed line of text under the illustration"
             if kind == "line" else "the printed practice grid on the worksheet")
    return (
        "\n\n\U0001F534 THE PRINTED AREA IS A FLAT MAGENTA PLATE — do not write anything in it.\n"
        "\u00b7 Where " + where + " would be, paint a PERFECTLY FLAT SOLID MAGENTA (#FF00FF) "
        "rectangle.\n"
        "\u00b7 It is a clean four-cornered rectangle lying ON the paper, following the paper's "
        "own tilt and perspective exactly, with crisp straight edges and NO texture, NO shading, "
        "NO gradient, NO shadow and NO highlight across it.\n"
        "\u00b7 \U0001F534 Put NO letters, numbers or marks inside it. The magenta plate is the "
        "whole content of that area — real type is printed onto it afterwards, outside this picture.\n"
        "\u00b7 Magenta appears NOWHERE else in the frame — not on clothes, toys, walls or bedding.\n"
        "\u00b7 Everything around the plate is drawn normally: the illustration above it, the "
        "paper, the binding, the hands."
    )

# 🔴 **«TITLE BAR» 가 그림에 글자로 나왔다** (2026-08-26 실측 · 친구가안놀아준대 cut3).
#    12b756d 가 상단 금지 문단에 「A solid TITLE BAR is printed over that strip」을 넣었는데,
#    모델이 그 대문자 낱말을 **그려야 할 물건 이름**으로 읽고 화면 맨 위에 «TITLE BAR» 라고
#    적었다. 아래 마지막 줄(「이 브리프의 낱말은 지시지 내용이 아니다」)이 이미 막고 있는데도
#    뚫렸다 — 금지 문장 하나로는 **대문자로 적힌 명사**를 못 막는다.
#    LESSONS 의 「화면 밖 사정을 프롬프트에 쓰면 모델이 화면 안에 그린다」의 세 번째 재발이고,
#    바로 아래 LIST_PANEL 문단이 같은 병으로 두 번 앓았다(2026-08-18 F2 · 2026-08-21 F3).
#    👉 화면 밖 사정은 **이름을 주지 않고 결과만** 말한다: 「띠가 덮는다」가 아니라
#    「거기 그린 것은 나중에 없어진다」. 물건 이름이 없으면 그릴 것도 없다.

# 🔴 **얼굴 잠금** (2026-08-26 사용자 확정 「옷은 바껴도 되는데 얼굴 외모는 항상
#    동일해야 해 · 얼굴 잠금 파이프라인 기본으로 넣자」).
#    실측이 근거다 — 잘크는신호 다섯 컷에서 밀리 얼굴이 컷마다 갈렸고(머리 길이·얼굴형·
#    눈 크기), 사용자가 「유일하게 셋째만 일관성 있다」고 집어냈다. 그때 잠금은 반쪽이었다:
#      참조 시트 자동 부착 ✅ · 머리 **색** HEX 잠금 ✅ · **얼굴** 잠금 ❌ 0곳
#    색만 잠그니 «머리색은 늘 주황인데 생김새가 갈리는» 상태가 나왔다.
#    🔴 «참조를 붙였으니 됐다»가 아니다 — 모델은 참조에서 **무엇을 가져올지** 말해야 듣는다
#    (2026-08-24 SAME 문단이 「same style」만으로 안 들어 3D 지시를 명시한 것과 같은 병).
#    🔴 물건 이름을 안 쓴다 — 「얼굴형·눈 간격」은 그릴 대상의 성질이라 안전하지만,
#    화면 밖 사정(띠·판)은 여기 쓰지 않는다(TITLE BAR 누출 · 2026-08-26).
# 🔴 **말하는 물건 컷의 프레임** (2026-08-26 · ADR-0082 ⑥). 벤치마크 RefPost0005 실측에서
#    떠낸 규격이다: 물건이 화면 가운데를 채우고, 얼굴(눈·입)이 상단 자막 띠와 하단 자막
#    사이에 앉고, 사람은 한 명도 없다. 얼굴은 **실사 몸 위에 얹힌 2D 만화 얼굴**이다 —
#    원본이 그렇게 생겼고(유리병은 굴절까지 실사인데 눈·입만 그림), 그 대비가 이 포맷의 얼굴이다.
PROP_FRAME = """ONE SINGLE UNBROKEN IMAGE. No panels, no split screen, no strip or band across the
picture, no border, no second scene stacked below. One continuous moment in one room.

🔴 THE SUBJECT OF THIS SHOT IS AN OBJECT, NOT A PERSON. NO people at all — no child, no
adult, not even a hand or a shoulder entering the frame. If you are about to draw a person,
you are drawing the wrong shot.

FRAMING BY NUMBERS (follow exactly):
· The {prop} stands UPRIGHT in the middle of the picture and is LARGE: its body fills about
  40-55% of the picture height.
· 🔴 THE TOP {HEADTOP}% OF THE PICTURE IS EMPTY BACKGROUND ONLY — plain wall, shelf face or open
  room. NOTHING enters that strip. Anything drawn inside it is destroyed later.
· The object's face (eyes and mouth) sits between the 32% and 60% height lines.
· The bottom 25% of the frame holds no face — fill it with the surface it stands on and the
  room, drawn like any other part of the scene.
· 🔴 The object is NEVER cut by the left or right edge. It stands whole, with room on both sides.
· No text, letters, numbers, UI, arrows or logos anywhere in the picture.
· 🔴 THE WORDS OF THIS BRIEF ARE INSTRUCTIONS, NOT CONTENT. Never draw, print, caption or
  letter any part of this text — especially not the Korean sentences — inside the picture.

🔴 THE OBJECT IS AN ACTOR, drawn in two layers that must NOT be blended:
· ITS BODY is the real thing, rendered photoreally in the 3D technique above — real material
  (metal, plastic, paper, glass), real weight, real contact shadow on the surface. It keeps
  its actual shape: do not turn it into a mascot, a plush toy or a rounded cartoon blob.
· ITS FACE is a FLAT 2D CARTOON drawing sitting ON the body's front surface — large glossy
  ROUND eyes with a white highlight, drawn eyebrows, a drawn mouth, two round cheek blushes. The
  face is painted on, not modelled: it has no depth of its own.
· 🔴 The face is painted DIRECTLY onto the body's own surface. There is NO oval patch, NO
  lighter face-plate, NO mask and NO sticker behind it — the body's own colour and material
  show between and around the eyes and the mouth. If you have drawn a skin-coloured shape
  behind the features, delete it and paint the features straight onto the body.
· TWO SHORT ARMS in the same flat drawn style come out of the body's sides. No legs.
· 🔴 That contrast — photoreal body, drawn face — IS the look. A fully cartoon object is
  wrong, and a photoreal object with a photoreal face is wrong.""".replace(
    "{HEADTOP}", HEAD_TOP_PCT)

# 🔴 **의상 잠금** (2026-08-26 · 같은 편에서 **세 번** 났다).
#    실측: 밀리가 «분홍 티 + 청바지»(1차) → «노란 원피스»(2차) → «흰 티 + 청 멜빵바지»(3차)로
#    나왔다. 참조 시트에도 노란 우비가 있고 `CAST` 블록에도 적혀 있는데 안 잡혔다 —
#    `CAST` 는 프롬프트 **맨 끝**이라 긴 브리프에서 묻힌다(LESSONS 「뒤쪽 지시가 앞쪽에 묻힌다」).
#    그래서 `FACE_LOCK` 과 **같은 자리**(FRAME 바로 뒤)에 둔다. 얼굴을 잠그듯 옷을 잠근다.
#    🔴 실내·잠자리 컷에서 특히 샌다 — 모델이 «집에서는 우비를 안 입지»로 «고쳐» 준다.
#    그래서 이유까지 적는다: 이건 옷이 아니라 **배우의 서명**이다.
COSTUME_LOCK = (
    "\u00b7 \U0001F534 COSTUME LOCK — Milli wears the SAME clothes in every cut of every episode: "
    "a YELLOW RAINCOAT, RED RAIN BOOTS, and BARE LEGS between the coat hem and the boots. "
    "This is not weather-appropriate dressing, it is her SIGNATURE — she wears it indoors, at "
    "the table, in bed, at night. Never swap it for a t-shirt, a dress, dungarees, pyjamas or a "
    "jumper, not even when the scene is inside the house. If only her upper body is in frame, "
    "the yellow raincoat is still what we see."
)

# 🔴 **의상 잠금은 조건이 없다** (2026-09-04 · ADR-0273).
#    옛 `COSTUME_SCENE`(「비가 없으니 우비를 벗어라」)은 지웠다. 두 상수를 남기고 조건으로
#    고르면 ADR-0145 가 푼 「프롬프트가 자기와 싸운다」가 그대로 재발한다 — 한 쪽만 둔다.


# 🔴 **엄마는 얼굴만 고정이고 옷은 편마다 다르다** (2026-09-22 사장님 지시 · ADR-0474).
#    「여기서 엄마가 나오는 편은 **외모는 다 동일**한데 **옷은 다 다르게** 할거야. 엄마
#     스타일이지만 3040 화려할 때도 있고 상황에 따라 잠옷 입을 때도 있고 세련되고 잘 꾸미고
#     집에서도 항상 옷이 다양하게 **모든 편 다**」
#
# 🔴 왜 지시가 필요한가: 참조 시트(`mom.png`)가 화풍을 지배하므로(gen-scenes.sh §73)
#    모델이 **시트의 옷까지 베낀다.** 재고 편들이 전부 「연보라 긴팔 상의」인 이유가 그거다.
#    `FACE_LOCK` 은 「Clothes … may change」라고 적어 두지만 그건 **밀리 시트**에 대고 하는
#    말이고, 엄마에게는 «바꿔도 된다»가 아니라 **«바꿔라»**가 필요하다.
# 🔴 밀리의 `COSTUME_LOCK` 과 **정반대 방향**이다 — 밀리는 옷이 서명이고, 엄마는 옷이
#    상황이다. 두 사람에게 같은 규칙을 걸면 한쪽이 반드시 틀린다.
# 🔴 «무엇을 입나»는 편이 정한다(`meta.props`). 여기서는 «시트의 옷을 베끼지 마라»와
#    «그 사람이 어떤 사람인가»만 말한다 — 옷 목록을 여기 박으면 편마다 같은 옷이 돌아온다.
MOM_STYLE = (
    "· \U0001F534 MOM COSTUME LOCK — the mother wears the SAME thing in every cut of every "
    "episode, exactly like Milli: her signature RASPBERRY-PINK POLKA-DOT APRON (cream dots, "
    "ruffled hem, big sash bow at the back, stuffed front pocket) over a plain neutral "
    "long-sleeve tee and dark slim trousers. She wears it indoors, outdoors, at the table and "
    "in the middle of the night — it is a cartoon signature, not weather-appropriate dressing. "
    "🔴 Never swap it for a cardigan, a dress, a knit or pyjamas, not even in a night scene. "
    "🔴 NOTHING she wears is yellow — that colour belongs to Milli's raincoat and the two must "
    "never share it. Take her face, hair AND this costume from the attached sheet."
)

FACE_LOCK = """· 🔴 FACE LOCK — the attached character sheet fixes WHO this child is. Copy from it the
  face itself: the same face shape and jawline, the same eye size and the same spacing
  between the eyes, the same eyebrow shape, the same nose, the same round cheek blush in
  the same place, and hair with the same curl size, the same length and the same volume.
  Clothes, room, lighting, expression and head angle may all change — the FACE may not.
  A viewer must recognise the same child in every cut of the episode."""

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
LIST_PANEL = """· 🔴 HEAD HIGH (F3 only) — THE SINGLE HARD RULE: {POS} whole head and face, chin included,
  sit ABOVE the 35% height line. Achieve this by bringing the CAMERA CLOSER (waist-up or
  knee-up shot), never by shrinking her or leaving empty space — she stays LARGE.
  Left-right position is FREE — center or either side, whichever frames the action best.
  The middle of the picture below her face should hold only the room itself — her body,
  furniture, floor — drawn like any other part of the scene."""

# 🔴 호명 컷 전용 (2026-08-26 사용자 확정 «2번 — 호명 컷만 인물을 멀리»).
#    위 LIST_PANEL 은 「카메라를 당겨라 · 줄이지 마라 · she stays LARGE」라서 판만 피하고
#    **띠는 안 본다** — 띠가 399(20.8%)로 커진 뒤로는 그 지시를 따르면 정수리가 띠에 깎인다
#    (실측 2026-08-26: 호명 컷 3개가 크라운 230~249 로 띠 안에 들어갔다).
#    그래서 호명 컷에는 **두 경계를 같이** 말한다 — 위(띠)와 아래(판) 사이 좁은 띠 안에
#    머리가 통째로 들어와야 하고, 그러려면 크기를 줄이는 수밖에 없다.
# 🔴 **두 경계도 481 로 다시 잰다** (2026-09-01 · ADR-0153). 옛 값(띠 21% · 정수리 23%)은
#    띠 399 시절 산수라, 481 위에서는 정수리 23%(y442)가 **띠 안쪽 39px** 이다 — 이 문단만
#    남겨 두면 호명 컷은 그리는 족족 R11-13 에 걸린다. 두 값을 위 상수에서 끼워 넣는다.
#    🔴 대가를 적어 둔다: 머리가 들어갈 띠가 y442~710(268px)에서 **y541~710(169px)** 로
#    좁아졌다 — 호명 컷의 머리는 더 작아져야 한다(그게 이 문단이 원래 시키던 방향이다).
LIST_PANEL_WIDE = """· 🔴 HER HEAD FITS BETWEEN TWO BARS (F3 list cut) — THE SINGLE HARD RULE.
  Two opaque bars are printed over this picture afterwards: a TITLE BAR covering the top {BANDPCT}%,
  and a LIST PANEL covering the middle from the 38% line downward.
  {POS} ENTIRE head — the top of the hair AND the chin — must fit in the narrow strip BETWEEN
  them: the hair starts below the {HEADTOP}% height line and the chin ends above the 37% height line.
  That strip is short, so the head must be SMALL — stand {OBJ} FURTHER BACK in the room and
  show the whole figure. Do NOT bring the camera closer, and do NOT enlarge the head.
  The body below the chin may be hidden by the panel; the face may not.""".replace(
    "{BANDPCT}", TTL_BAND_PCT).replace("{HEADTOP}", HEAD_TOP_PCT)

# 🔴 시작 그림이 **전부 2D 로 나왔다** (2026-08-24 실측 · 8/8). 끝 그림은 3D 인데
#    시작만 2D 였고, 원인이 이 문장의 「same style」이다 — 참조를 가리키긴 하는데
#    **무엇을 가져올지 말하지 않는다.** 같은 날 캐스팅·장면에서 배운 것과 같다:
#    참조는 «붙어 있는» 것만으로 안 듣고 «렌더 기법을 가져와라»까지 말해야 듣는다.
SAME = """🔴 MATCH THE RENDERING STYLE OF THE ATTACHED REFERENCE IMAGE EXACTLY. Take from it
BOTH the identity AND the rendering technique — {style}
Same picture as the reference in every way: same room, same camera distance, same head
size, same clothes, same background, same lighting, same style.
🔴 WARDROBE LOCK — every person wears EXACTLY the same garments, the same colours and
the same footwear (or bare feet) as in the reference. Do not add, remove or swap a single
clothing item — no coat appearing, no shoes vanishing, no change of top. Only a few seconds
separate these two frames, so nobody can have changed clothes.
{frame}

{stage}
THE ONLY DIFFERENCE: {diff}
{hold}"""

# 🔴 **꼬리 한 줄이 위의 지시를 덮고 있었다** (2026-09-01 실측 · 2026-08-27 진단의 재발).
#    옛 `SAME` 은 마지막 줄이 무조건 「same pose, same shoulders」였다. 그런데 바로 위
#    `{diff}` 는 `_undo`(=`cuts[].motion`)가 있으면 「POSITIONS must visibly differ」라고
#    말한다 — **한 문단 안에서 앞줄이 «자세를 되감아라», 뒷줄이 «같은 자세»** 였고
#    모델은 마지막 줄을 따랐다.
#    👉 이게 1229행 주석(2026-08-27 「여섯 쌍 중 넷이 눈으로 구분이 안 됐다」)이
#       **고쳐졌다고 적힌 뒤에도 안 고쳐진 이유**다. 지시는 심었는데 그 지시를 취소하는
#       줄을 안 지웠다. 터지지 않고 조용히 틀린 자리다 (CLAUDE.md §9).
#    🔴 값이 얼마인가: 시작·끝이 쌍둥이면 Kling 은 보간할 게 없다. 실측
#       (`data/trends/2026-09-01-motion-measured.md`) — 같은 그림으로 켄번즈가 0.35 인데
#       Kling 클립이 **0.07** 이었다. 컷당 7.5크레딧을 «안 움직이는 5초»에 쓰고 있었다.
#    강제는 `scene-prompt.test.sh` 가 한다 — `motion` 이 있는 컷의 시작 프롬프트에
#    「same pose」가 있으면 실패다.
HOLD_STILL = ("Nothing else changes — same pose, same shoulders, same background, "
              "same framing.")
# 🔴 **되감기는 «대본이 이름을 부른 사람»에게만 건다** (2026-09-02 실측 · K78).
#    초판은 「the bodies(복수)를 되감아라 · **Their** POSITIONS must visibly differ」라 프레임의
#    **모든 인물**에게 걸렸다. 그런데 `cuts[].motion` 은 대개 한 사람만 말한다.
#    실측: 미워 컷3 의 motion 은 「**밀리가** 한 걸음 크게 내딛는다」인데, 시작 그림에서 모델이
#    **엄마의 고개까지 되감아** 「원래는 돌아보고 있었다」를 지어냈다. 끝 그림은 엄마가 등을
#    보이므로 클립으로 구우면 **「엄마가 아이를 보다가 외면한다」**가 된다 — 바로 다음 컷이
#    「엄마가 고개를 돌렸어」인데 그 사건이 **거꾸로, 미리** 일어나는 것이다.
#    🔴 파일럿 1(깜깜한방)에서는 안 드러났다: 컷마다 인물이 하나였거나 둘 다 움직였다.
#    K73(너무 닮음)·K75(너무 다름)에 이은 **세 번째 축**이다 — «누가» 달라야 하는가.
HOLD_MOVED = ("Nothing else changes — same room, same camera distance, same head size, "
              "same background, same lighting, same clothes.\n"
              "\U0001F534 The POSE is the one thing that DOES change. This is the instant "
              "before the action, so arrange the body differently from the reference — "
              "shoulders, arms, lean and head angle all sit where they were BEFORE the "
              "movement. Do not copy the reference pose.\n"
              "\U0001F534 ONLY the person the director's note names has moved. Everyone else in "
              "the frame keeps EXACTLY the pose, head angle, facing and gaze of the reference — "
              "if the note does not name them, they did not move, so do not turn them, do not "
              "make them look somewhere else, and do not invent an earlier position for them. "
              "Someone shown from behind in the reference is shown from behind here too.")

# 🔴 **시작 그림의 «무대»** (2026-08-31 · ADR-0145). 여태 시작 프롬프트에는 장면이 한 줄도
#    없었다(실측 123/123). 그래서 CAST·FRAME 의 **무조건문**(「어른은 앞쪽 조각으로 넣어라」·
#    「밀리는 언제나 노란 우비다」)에 **반대할 것이 아무것도 없었고** 모델이 곧이곧대로 그렸다.
#    끝 그림은 같은 무조건문을 SCENE·CONTINUITY·LIGHT 세 줄이 눌러 대개 이겼다 —
#    즉 시작 그림은 «지시가 약한» 게 아니라 **반대편이 통째로 없는** 프롬프트였다.
#    🔴 그렇다고 장면을 그냥 붙이면 안 된다. 장면은 «사건이 끝난 뒤»를 쓴 글이라 붙이는
#    순간 시작 그림이 사건을 이미 그린다 — 그게 `THE ONLY DIFFERENCE` 가 생긴 이유다.
#    그래서 장면을 **«무대»로 낮춰서** 준다: 누가 있고 · 무엇을 입었고 · 어디인가만 읽고,
#    **동작은 읽지 마라.** 동작은 바로 아래 `THE ONLY DIFFERENCE` 가 되감는다.
STAGE = (
    "STAGE — the SAME room, the SAME people, one moment earlier. Everything in this block is\n"
    "ALREADY TRUE in the reference image: it is here so you KEEP it, not so you change it.\n"
    "\U0001F534 Read it for WHO is in the picture, WHAT they are wearing and WHERE they are.\n"
    "\U0001F534 Do NOT read it for the ACTION — the action has not happened yet, and THE ONLY\n"
    "DIFFERENCE below says how far back to wind it.\n"
)

# 🔴 시작 그림의 «기법» 문장은 **화풍마다 다르다** (2026-08-28 · ADR-0129). 위 SAME 이
#    8/24(전부 3D 시절)에 «Pixar 3D»를 하드코딩했고, 화풍 4종(ADR-0118)이 생길 때
#    끝 그림 갈래(_anchor 분기)만 고쳐졌다 — 그래서 flat 편의 시작 프레임이 **체계적으로**
#    3D 로 나왔다(안가면안돼 실측: 재생성 3/3 이 또 3D). 끝↔시작이 같은 분기를 타야 한다.
START_STYLE = {
    "3d": ("the volumetric 3D geometry, the skin shading, the fabric thickness, the lighting "
           "and the floor shadow. This is a Pixar-quality 3D animation render with NO outlines "
           "and NO cel-shading — never a flat vector illustration."),
    "flat": ("the FLAT colour shapes, the soft two-value cel shadows, the tone-on-tone edges "
             "with NO dark contour lines. This is a soft FLAT 2D cartoon illustration — never "
             "a 3D render, never CGI, never painterly."),
    "paint": ("the painterly storybook brushwork, the soft watercolor-like edges and textured "
              "fills. This is a hand-painted picture-book illustration — never a 3D render, "
              "never flat vector art."),
    "2d": ("the flat 2D cartoon drawing with clean outlines. This is a flat 2D illustration — "
           "never a 3D render."),
}



# 🔴 캐스팅 서명 — **시트가 정본**이다 (brand/assets/character/README.md · 커밋 9c66bc1).
#    카드뉴스는 규칙 36 이 imgPrompt 에 서명이 들어 있는지 기계로 보는데,
#    릴스 장면 프롬프트에는 그 배선이 없었다 — 2026-08-18 컷2 에서 밀리가 **갈색 머리 다른 아이**로
#    나왔다(참조 두 장을 섞었다). 그래서 여기서 프롬프트에 서명을 직접 붙인다.
SHEET = os.path.join(ROOT, "brand", "assets", "character", "README.md")

# 프롬프트 본문이 영어라 배우도 영어로 부른다. 시트 서명과 같은 사람을 가리켜야 한다.
# 🔴 시트콤 신규 배우(ADR-0037): 토리·오냐(할머니). 시트의 서명 머리글과 같은 낱말이어야 한다.
# 🔴 2026-09-06 정정 — 개명(토리→호두)이 여기 안 왔었다. 「호두」가 없어서 그 배우가
#    `signatures()` 에서 통째로 빠졌고(아래 SIGN_NAMES 참고), 이름 없는 아이로 그려질 판이었다.
#    🔴 「토리」는 이제 **다섯 살 남동생**이라 시트가 없다 — 이름은 두되 시트는 아직 없다.
# 🔴 **엄마 편 배우 셋** (2026-09-23 · 사장님 승인). 속마음 극장의 둘째 형식이
#    쓰는 배우다 — 시간 점프가 있는 편에서만 선다. 젊은 외할머니는 **부모**라
#    얼굴을 그리지 않는다(뒷모습·손만) — 그건 편의 `scene` 이 매 컷 말한다.
EN = {"밀리": "Milli", "엄마": "the MOTHER", "아빠": "the FATHER",
      "큰밀리": "Teen Milli", "어린엄마": "Little Mom",
      "외할머니": "Young Grandma",
      "토리": "Tori", "호두": "Hodu", "오냐": "Grandma Onya",
      # 🔴 형제 편의 동생 — 편 단위 배역이지만 낱말이 일반명사라 여기 둔다
      #    (ADR-0230). 시트가 생기면 `CHILD_NAMES` 로 올린다.
      "동생": "her LITTLE BROTHER"}


# 🔴 **README 서명 블록에 실제로 있는 이름**과 같아야 한다 (2026-09-06 신설).
#    실측 사고: 개명 뒤 이 목록만 「토리」로 남아 있어서 블록의 「호두」 줄이 **머리 낱말로
#    안 잡히고 앞 배우의 서명에 이어 붙었다.** 터지지 않고 조용히 틀렸다 —
#    `check-harness.py` 가 이제 이 목록 ↔ README 블록을 대조한다(목록 계약).
# 🔴 **어른이 누구인가 — 여기가 정본이다** (2026-09-23 신설).
#    이 목록은 원래 `check-prompts.py` 안에 `ACTORS_EN` 이라는 이름으로 숨어 있었고,
#    이름이 «배우»라서 어른 목록인 줄 아무도 몰랐다. 쓰는 곳은 P8 ② 하나다 —
#    「장면에 어른이 없는데 프롬프트가 «어른은 앞쪽 조각으로»를 허가하나」.
#    🔴 아이·청소년은 **안 넣는다.** 넣으면 아이 혼자 있는 장면이 «어른이 있는 장면»이
#    되어 그 가드가 통째로 헛돈다(2026-09-23 에 실제로 그렇게 죽였다가 되돌렸다).
#    큰밀리(15)는 어른이 아니고, 어린엄마(6)도 아니다.
ADULTS = ("엄마", "아빠", "오냐", "외할머니")

SIGN_NAMES = ("밀리", "엄마", "아빠", "호두", "오냐",
              "큰밀리", "어린엄마", "외할머니")

# 🔴 «이 편에서 …를 입고» — 편이 그 배우의 옷을 직접 정했나 (2026-09-22)
def _ep_dressed_names(props):
    """편이 «이 편에서 …를 입고» 로 옷을 직접 정한 배우 이름들.

    🔴 findall 에 그룹이 둘이면 **튜플 목록**이 돌아온다 — 2026-09-22 에 그걸로
       한 번 헛돌았다(이름이 안 잡혀 시트 옷이 그대로 나갔다). 그래서 이름별로 따로 센다.
    """
    t = str(props or "")
    out = []
    for nm in SIGN_NAMES:
        if __import__("re").search(nm + r"\([^)]*\)[^.]{0,80}?이 편에서", t):
            out.append(nm)
    return out
# 시트 서명에서 «옷» 절만 도려낸다 — 얼굴·머리는 남는다
_re_wearing = __import__("re").compile(r"wearing .*?(?= — an adult| — never|$)", __import__("re").S)


# 🔴 «이 편에서 …를 입고» — 편이 그 배우의 옷을 직접 정했나 (2026-09-22)
def _ep_dressed_names(props):
    """편이 «이 편에서 …를 입고» 로 옷을 직접 정한 배우 이름들.

    🔴 findall 에 그룹이 둘이면 **튜플 목록**이 돌아온다 — 2026-09-22 에 그걸로
       한 번 헛돌았다(이름이 안 잡혀 시트 옷이 그대로 나갔다). 그래서 이름별로 따로 센다.
    """
    t = str(props or "")
    out = []
    for nm in SIGN_NAMES:
        if __import__("re").search(nm + r"\([^)]*\)[^.]{0,80}?이 편에서", t):
            out.append(nm)
    return out
# 시트 서명에서 «옷» 절만 도려낸다 — 얼굴·머리는 남는다
_re_wearing = __import__("re").compile(r"wearing .*?(?= — an adult| — never|$)", __import__("re").S)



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
        if head in SIGN_NAMES:
            who = head
            out[who] = line[len(head):].strip()
        elif who:
            out[who] += " " + line.strip()
    return out


# 🔴 **화풍·배우 색 앵커** (2026-08-19 · 사용자 판정 「밀리 머리·화풍이 계속 바뀐다」).
#    파이프라인이 재해석을 세 번 통과한다(시트→장면 · 장면→장면 체인 · 그림→클립) —
#    텍스트로 잠그지 않은 것은 매번 새로 주사위다. 색은 **실측**한 HEX 다.
# 🔴 **화풍마다 다르다** (2026-09-03 · ADR-0226). 2026-08-19~09-03 은 밀리 머리를
#    `#E07850`(pale orange-apricot) **하나**로 네 화풍에 다 걸었는데, 그 값은
#    은퇴한 **2D 시트**(`character/milli-cut.png` = #E37F55)에서 잰 것이었다.
#    화풍 정본을 픽셀로 재니 전부 그보다 **붉고 어둡다**:
#      flat #C15E39 · 3d #A27655 · paint #854627 · 2d #DD7A50  (각 앵커 중앙값)
#      🔴 2d 는 2026-09-04 에 다시 쟀다 — 옛 #A1543D 는 은퇴 전 에셋 값이라
#         지금 시트(#DD7A50)와 싸웠다. 아래 STYLE_ANCHOR_2D 주석 참조.
#    실측 사고: 2026-09-02-자라고하면 컷0 이 **#DB914F(금빛)** 로 나왔다 — 모델이
#    스펙을 어긴 게 아니라 **스펙이 정본과 달랐다.** 앵커 이미지가 글보다 우선이라고
#    프롬프트가 스스로 말하는데, 그 둘이 싸우면 사람이 매번 판정을 다시 한다.
#    🔴 부정어도 바꿨다 — 「NEVER dark brown」이 드리프트 **방향과 반대**였다.
#      실제 실패는 언제나 «더 밝게»였다. 이제 「NEVER blonde/golden/pale apricot ·
#      헷갈리면 더 붉고 어둡게」다.
#    토리 머리 #603830 은 그대로다 (brand/assets/character/*-cut.png 상단 표본).
# 🔴 **2D → 3D** (2026-08-24 · ADR-0050). 캐스팅을 3D 로 옮기면서 참조 시트는
#    바꿨는데(`gen-scenes.sh`) **이 앵커가 2D 를 명령하고 있었다** — 「flat cartoon,
#    UNIFORM THIN dark outlines」. 참조와 프롬프트가 정면으로 싸우는 상태였다.
#    ADR-0050 이 「장면 생성이 2D 시트를 붙이면 3D 가 무의미하다」를 위험으로 적었는데
#    **참조만 보고 이 상수는 못 봤다** — 딸린 상수를 또 놓쳤다(오늘 네 번째).
#    🔴 3D 는 외곽선이 없다. 「UNIFORM THIN outlines」를 그대로 두면 3D 위에 선을
#    덧그린 «셀셰이딩»이 나온다 — 그건 3D 도 2D 도 아니다.
#    색 잠금(HEX)은 그대로 둔다 — 화풍이 바뀌어도 배우는 같은 사람이어야 한다.
# 🔴 **편 단위 화풍 스위치** (2026-08-25). ADR-0050 이 캐스팅을 3D 로 옮겼지만(그 레인
#    사용자 승인), 그 전에 2D 로 승인·확정된 편이 있다 — 잘크는신호는 다섯 장면이 2D 로
#    게이트를 통과한 상태에서 두 장만 다시 굽자 «배우가 딴 사람»이 됐다(층2 실측).
#    편이 meta.cast:"2d" 를 들면 옛 앵커로 굽는다. 기본은 3D — ADR-0050 을 존중한다.
# 🔴 **세 번째 화풍 — 그림책 채색(`cast: "paint"`)** (2026-08-26 사용자 지시:
#    「2d 이미지컷은 «못하면어떡해» 영상의 화풍을 따라」).
#    그 편(`output/approved/2026-08-25-못하면어떡해` · `brand/assets/dream-*.png`)의 실물을
#    **열어 보고** 적은 것이다 — 프롬프트에는 화풍 문장이 없었고 참조 시트와 팔레트만으로
#    나온 그림이라, 말로 옮기려면 그림을 봐야 했다.
#    🔴 `STYLE_ANCHOR_2D`(플랫 카툰 · 얇은 검정 외곽선)와 **다른 물건이다.** 저 그림에는
#    외곽선이 아예 없다 — 형태가 선이 아니라 명암과 색으로 서 있다. 그래서 2d 를
#    재활용하지 않고 값을 새로 만든다(거짓말·잘크는신호가 2d 로 굳어 있다).
# 🔴 **샷 축 (`cuts[].shot`)** — 2026-08-26 사용자 지적 「너무 비슷해. 드라마 같지 않고
#    재미가 없잖아」에서 났다.
#
#    실측: 첫 편 6컷이 **6컷 다 투샷**이었고 크기는 미디엄/와이드 두 종뿐 —
#    클로즈업 0 · 인서트 0 · 오버숄더 0. 둘째 편은 12컷이 **전부 «밀리 혼자 앉아서
#    책 보는 미디엄»** 이었다. 편 하나의 결함이 아니라 **재고 전체의 특징**이다.
#
#    원인: 파이프라인에 샷 크기 축이 **없었다.** 레버가 「장면 설명에 «클로즈업»이라는
#    낱말이 있나」 하나뿐이었고(아래 `close`), 게다가 `FRAME` 이 「머리 폭 30~45%」를
#    **항상** 요구해서 «손과 책만 나오는 인서트»는 원리적으로 만들 수 없었다.
#
#    그래서 축을 만든다. 값은 넷이고, `insert` 만 머리 폭 규칙에서 **빠진다**.
SHOTS = {
    "close":  ("55-65%", "🔴 CLOSE-UP. One face fills the frame — from just above the head to "
                         "roughly mid-chest. The background is a soft blur of the room; no full "
                         "furniture, no second person competing for width."),
    "two":    ("30-45%", "🔴 TWO-SHOT. Both people from about the waist up, close enough that "
                         "both faces read clearly. No ceiling, no empty wall above them."),
    # 🔴 2026-09-03 — 「faces do not have to read」가 **정체성까지 풀어 줬다** (ADR-0241).
    #   실측(자라고하면 컷1): 색 자물쇠(#C15E39 · NEVER blonde)가 프롬프트에 **분명히**
    #   있었는데 머리가 앞뒤 컷보다 밝게 나왔다. 세 컷의 프롬프트는 글자 그대로 같았고
    #   갈린 것은 `shot` 하나였다. 모델은 이 줄을 「얼굴이 안 읽혀도 된다」가 아니라
    #   **「대충 그려도 된다」**로 읽는다 — 그리고 제일 먼저 버리는 게 색이다.
    #   🔴 거꾸로다: 얼굴이 작을수록 **색이 유일하게 남는 정체성 단서**다. 이목구비가
    #   안 읽히는 자리에서 머리색까지 흔들리면 «다른 아이»가 된다.
    "wide":   ("12-20%", "🔴 WIDE. The whole room and the time of day are the subject — we see "
                         "where this happens. People are small in the frame. Use this to show "
                         "that the place or the hour has changed.\n"
                         "· 🔴 SMALL DOES NOT MEAN LOOSE. Fine facial FEATURES (iris, lashes, the "
                         "line of the mouth) may simplify at this size — that is expected. HAIR "
                         "COLOUR, hair silhouette and garment colours may NOT. At this distance "
                         "colour is the ONLY thing left that says who she is, so it is held "
                         "EXACTLY as locked above: the same red-brown, the same volume of curls, "
                         "never lighter, never flatter, never simplified toward blonde. Paint the "
                         "hair at the locked hex even when the head is 30 pixels wide."),
    "insert": (None,     "🔴 INSERT — NO FACE IN THIS SHOT. Hands and one object fill the frame: "
                         "fingers, the page, the worksheet, the edge of a sleeve. Heads are OUT of "
                         "frame entirely, or only a chin/hair edge grazes the border. **Do not apply "
                         "any head-size rule here** — there is no head to size. The object is the "
                         "subject and it fills at least half the picture."),
}


STYLE_ANCHOR_PAINT = (
    "🔴 PAINTED PICTURE-BOOK ILLUSTRATION — this is a painting, not a vector drawing.\n"
    "STYLE LOCK (identical in every cut of every episode): soft gouache / digital-painting "
    "children's book art. **NO outlines at all** — never a dark contour line around a person, "
    "a prop or a garment; every form is separated by VALUE and COLOUR, the way paint does it. "
    "Visible soft brush texture in hair, fabric, foliage and floor. Airbrushed shading with "
    "gentle gradients, a warm rim light, and round rosy blush patches on the cheeks. "
    "Eyes are large and glossy with a clear white catch-light. Palette is rich but muted — "
    "deep saturated backgrounds with the characters warmer and lighter than the ground behind "
    "them. Everything reads storybook-warm, never flat, never sticker-like, never 3D-rendered. "
    "COLOUR LOCK: Milli's short curly bob is AUBURN #854627 (deep red-brown) — "
    "NEVER blonde, NEVER golden, NEVER pale apricot — if in doubt go REDDER and DARKER, not lighter.\n"
    # 🔴 참조 시트는 **플랫 카툰**이다 (paint 도 2D 시트를 쓴다 — gen-scenes.sh §55).
    #    3D 앵커는 「시트에서 정체성과 화풍을 **둘 다** 가져와라」라고 말하는데, 이 앵커는
    #    시트를 어떻게 다루라는 말이 **한 줄도 없었다.** 그래서 모델이 시트 쪽 화풍(외곽선
    #    있는 플랫)으로 돌아가는 일이 생긴다 — 2026-08-27 CTA 그림에서 실측했다.
    #    가져올 것과 버릴 것을 나눠서 못박는다.
    "🔴 The attached character sheets are FLAT CARTOON drawings with outlines. Take ONLY the "
    "IDENTITY from them — face shape, hair colour and cut, garment colours. Do NOT copy their "
    "rendering: repaint every one of them in the gouache style above, with no outlines.")


# 🔴 **2d 색 잠금을 다시 쟀다 — #A1543D → #DD7A50** (2026-09-04 · ADR-0273 이 2d 를
#    되살리며 · 방법은 ADR-0226 «색 잠금은 화풍별로 실측한다»).
#    옛 값은 **은퇴 전 2d 에셋**에서 잰 것이라 지금 시트보다 훨씬 어둡고 탁했다.
#    실측 2026-09-04: 턴어라운드 시트 `sheets/2d/milli.png` **#DD7A50** ·
#    옛 컷시트 `milli-cut.png` #E47F55 · 새 앵커 `style-anchors/2d.png` #D1764A.
#    그 사이 잠금이 #A1543D 를 시키니 **프롬프트가 참조 시트와 정면으로 싸웠다** —
#    생성본 머리색이 #A75639 · #B15637 · #613A33 으로 잠금 쪽에 붙었고,
#    사용자가 「아이 머리도 갈색으로 바뀌었다」로 잡았다(4장).
#    🔴 잠금은 **시트를 따라간다.** 시트가 정체성의 원본이고 잠금은 그걸 지키는 장치다.
STYLE_ANCHOR_2D = (
    "STYLE LOCK (identical in every cut of every episode): flat cartoon, UNIFORM THIN dark "
    "outlines everywhere (same stroke weight on every character and prop — never thick chunky "
    "outlines), soft pastel palette. COLOUR LOCK: Milli's curly bob is AUBURN #DD7A50 "
    "(red-brown) — NEVER blonde, NEVER golden, NEVER pale apricot — if in doubt go REDDER and DARKER, not lighter; Tori's spiky hair is DARK BROWN #603830. "
    "The two children's hair colours must stay clearly different.")
# 🔴 **플랫 v2 (`cast: "flat"`)** — 2026-08-27 사용자 판정 «플랫은 너무 플랫해서 (선이
#    너무 강하고 edge 선이) flat 하되 좀 더 이쁘게». STYLE_ANCHOR_2D(검정 외곽선)는
#    재고 편 재생성 전용으로 **은퇴**하고(잘크는신호류가 그 값으로 굳어 있다 — 건드리면
#    배우가 딴 사람이 된다), 새 편의 플랫은 이 값이다: 외곽선을 죽이고 형태·명암을 부드럽게.
STYLE_ANCHOR_FLAT = (
    "🔴 SOFT FLAT ILLUSTRATION — flat colour shapes, but gentle, never harsh.\n"
    "STYLE LOCK (identical in every cut of every episode): modern soft flat cartoon. "
    "**NO dark contour lines** — if an edge needs separating, use a slightly darker tone of the "
    "same colour, never black, never a heavy stroke. Rounded, chunky, friendly geometry. "
    "Exactly TWO values per surface: the base colour plus one soft cel-shadow a step darker, "
    "with soft (not razor-sharp) shadow edges. Warm pastel palette, a hint of warm ambient "
    "light, very subtle grain. Never sticker-like hard vector edges, never 3D-rendered, "
    "never painterly brush texture. "
    "COLOUR LOCK: Milli's curly bob is AUBURN #C15E39 (red-brown, burnt sienna) — NEVER blonde, NEVER golden, NEVER pale apricot — if in doubt go REDDER and DARKER, not lighter; "
    "Tori's spiky hair is DARK BROWN #603830.\n"
    "🔴 The attached character sheets are FLAT CARTOON drawings WITH dark outlines. Take ONLY "
    "the IDENTITY from them — face shape, hair colour and cut, garment colours. Do NOT copy "
    "their outlines: redraw every one of them in the soft no-outline flat style above.")


# 🔴 상시 배경 잠금 (2026-08-28 사용자 «상단에 배경 없이 잘려 있어 — 항상 발생하지
#    않도록 구조적 개선» · ADR-0120). 오솔길·거실 컷 상단에 빈 흰/회색 띠가 반복됐다.
BG_LOCK = (
    "🔴 THE BACKGROUND FILLS THE FRAME TO ALL FOUR EDGES. Never leave a blank white or "
    "grey band — especially across the TOP of the frame. Outdoors, foliage or textured "
    "sky continues to the very top edge; indoors, the wall or ceiling continues. A flat "
    "empty strip reads as a broken render, not as air.\n")
# 🔴 앵커 이미지 우선권 (ADR-0120 — gen-scenes.sh 가 화풍 정본·편 앵커를 자동 부착한다)
ANCHOR_NOTE = (
    "🔴 Among the attached references there may be a FINISHED FRAME of this episode or "
    "of this art style (a 'style anchor'). Match its rendering technique, line treatment, "
    "palette, and the actors' exact faces and outfits. The anchor IMAGE outranks any "
    "written style description below.\n")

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
    "COLOUR LOCK: Milli's curly bob is AUBURN #A27655 (muted red-brown) — NEVER blonde, NEVER golden, NEVER pale apricot — if in doubt go REDDER and DARKER, not lighter; "
    "Tori's spiky hair is DARK BROWN #603830. "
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
        # 🔴 **그레이드는 상대값이다 — 절대 밝기가 아니다** (2026-09-01 실측 · K74).
        #    표의 문장이 「light beginning to return」·「flat even light」처럼 **절대 밝기**로
        #    쓰여 있어서, 무대 자체가 어두운 편(밤에 불 끈 방)에서 광원을 이겨 버렸다.
        #    실측: 깜깜한방 컷0(궁금·그레이드 없음)만 밤이고 컷1·2·3·7 이 전부 대낮처럼
        #    나왔다 — 컷2(전개=「flat even light」)가 제일 밝았다. **감정 곡선이 밤을
        #    낮으로 만들었다.** 게이트는 아무것도 안 잡는다(색은 아무도 안 잰다).
        #    👉 표를 다시 쓰지 않고 **종속 한 줄**을 붙인다 — 표는 ADR-0129 의 권위고,
        #       고쳐야 할 것은 「무엇에 대한 상대인가」가 안 적힌 것이다.
        out += ("🔴 That grade is a RELATIVE shift inside the episode's own light, never an "
                "absolute brightness. It may not add or imply a light source that the LIGHT "
                "SOURCE line does not name, may not raise the room above the brightness that "
                "line allows, and may never turn night into day or a dark room into a lit one. "
                "If the light source says the ceiling light is off, the room stays dark in "
                "THIS cut too — the grade only tilts the warmth and saturation of that "
                "darkness.\n")
    return out


# 🔴 **깊이 층** — 인물이 배경에 붙어 있으면 그림이 납작하다. Pixar 는 프레임을 층으로 쌓아
#    «중경의 인물이 흐린 배경 앞에 선다». 우리 프롬프트에는 이 지시가 **0건**이었다(실측).
# 🔴 **보색** — 한 프레임 안에서 색이 부딪혀야 눈이 붙는다. 밀리의 노란 우비가 기준색이라
#    그 반대편(청록·남색)을 그림자·배경에 놓으면 인물이 저절로 떠오른다.
# 🔴 **공간 블록 — 물건이 «놓여» 있게 한다** (2026-08-26 사용자 반려 「그림 자체가 이상해」).
#    실측: 컷0 의 학습지가 식탁 «위»가 아니라 화면 아래에 **따로 붙은 판**처럼 떴고,
#    컷3 의 손은 페이지에 **닿지 않고** 위에 얹혀만 있었다. 원근이 하나로 안 잡혔다.
#    `DEPTH_BLOCK` 은 «앞·중간·뒤»를 말하지만 **«무엇이 무엇 위에 놓였나»는 아무도 안 말했다.**
#    그래서 모델이 물건을 «배치»하지 않고 «붙였다». (ADR-0084)
# 🔴 **해부·중복 블록** (2026-08-27 실측 · 둘째 편 13컷에서 셋이 났다).
#    ① 컷10 — 밀리에게 **빨간 장화가 셋**이었다(왼쪽 하나 · 오른쪽 둘)
#    ② 컷1  — **얼굴이 둘**. 위에 얼굴만 떠 있고 아래에 전신이 있었다
#    ③ 컷0  — 화면 위쪽을 가로지르는 **반투명 가로 띠 두 개**
#    셋 다 «기계가 원리상 못 잡는» 자리다(`check-render.py` 는 치수·순백·안전영역만 본다).
#    🔴 LESSONS 가 이미 처방을 적어 뒀다: 「exactly two arms」로는 부족하고
#    **「세라 · 제3의 것이 없어야 한다 · 보이는 것은 전부 보이는 몸에 붙어 있어야 한다」**
#    까지 써야 잡혔다. 팔에 대해 배운 것을 **다리·얼굴**에 그대로 옮긴다.
ANATOMY_BLOCK = (
    "\U0001F534 COUNT THE BODY PARTS BEFORE YOU FINISH:\n"
    "\u00b7 Each person has EXACTLY TWO legs and EXACTLY TWO feet. Count the shoes in the "
    "picture — if Milli wears red boots, there are exactly TWO red boots and they belong to "
    "her two legs. No third boot, no spare leg lying beside her, not even behind or under "
    "something.\n"
    "\u00b7 Each person has EXACTLY TWO arms and TWO hands. Every visible hand is attached to "
    "a visible arm, and every visible arm to a visible shoulder.\n"
    "\u00b7 \U0001F534 EACH PERSON APPEARS EXACTLY ONCE, AND HAS EXACTLY ONE HEAD. Never a "
    "second face floating above, beside or behind the body — no extra head, no reflection of a "
    "face, no smaller duplicate of the same child anywhere in the frame.\n"
    "\u00b7 \U0001F534 NO BANDS ACROSS THE PICTURE. No translucent stripe, bar, banner, letterbox "
    "or panel laid over the scene — the room fills the frame edge to edge with nothing on top of it.\n"
)


SPACE_BLOCK = (
    "\U0001F534 EVERYTHING RESTS ON SOMETHING — this is one real room, not a collage:\n"
    "· Every object sits ON a named surface (table top, floor, lap, bed, shelf) and touches it. "
    "Draw the CONTACT: a soft contact shadow where the object meets the surface, and the "
    "surface continuing behind and around the object.\n"
    "· \U0001F534 NOTHING FLOATS. No sheet of paper, book, cup or toy hovering in front of the "
    "scene as if pasted on. If a thing is near the camera it is still lying on a surface that "
    "we can see continuing past it.\n"
    "· A hand that touches something is really touching it — fingertips press slightly into the "
    "page or the paper, not hovering a centimetre above it.\n"
    "· ONE perspective for the whole picture: one eye height, one vanishing direction. The table, "
    "the floor, the paper and the people are all seen from the SAME camera. A surface seen "
    "from above cannot hold an object drawn from the front.\n"
    "· People sit or stand IN the room, at a believable distance from each other — not lined up "
    "flat against the back wall.\n"
)


DEPTH_BLOCK = (
    "DEPTH — build the frame in three layers so it does not read flat:\n"
    # 🔴 **예시를 지웠다** (2026-09-01 실측 · K74). 옛 문장이 「a shelf corner, a cart rail,
    #    a doorframe」였다 — «카트 난간»은 마트 편 소품인데 이 블록이 **전 편에** 붙는다.
    #    실측: 밤 아이 방 편(깜깜한방 컷2)에 **병원 침대식 금속 난간 두 개**가 화면 아래
    #    25%를 가로질러 나왔다. 자막이 앉는 자리다. 「It must not cover any face」만 있고
    #    «자막 자리»는 아무도 안 지켰다.
    #    👉 예시 대신 **그 편의 무대에서 고르라**고 말한다. 프롬프트의 예시는 지시보다
    #       세다 — 모델은 고르라는 말보다 예로 든 물건을 그린다.
    "· FOREGROUND: something of THIS room closest to us, cropped by the frame edge and drawn "
    "slightly softer and darker. 🔴 Choose it from the furniture the SCENE and CONTINUITY lines "
    "actually name for this place — never invent a fixture that this room would not have. "
    "It must not cover any face, and it must stay out of the bottom 30% of the frame.\n"
    "· \U0001F534 NOBODY IS DRAWN TWICE. Each person named below appears EXACTLY ONCE in the "
    "picture. If a person stands in the foreground, that is their only appearance — do not also "
    "place them in the midground, and never draw a second, darker copy of someone to fill the "
    "foreground layer. When in doubt, make the foreground an OBJECT, not a person.\n"
    "· MIDGROUND: the people. This is the sharpest, most saturated layer — the eye lands here.\n"
    "· BACKGROUND: the rest of the room, lighter and lower in contrast so the people separate "
    "from it.\n"
    "COLOUR CONTRAST: the brightest thing Milli wears in this cut is the anchor colour. Put its opposite "
    "(teal, deep blue-green) in the shadows or the background nearest her so she lifts off the "
    "picture. Never let a large area sit at the same colour and brightness as her coat.\n")

# 🔴 **말하는 물건 컷의 깊이 블록** (2026-08-26 · ADR-0082 ⑥). 위 블록은 «사람»과 «밀리의
#    옷»으로 쓰여 있어서, 사람이 없어야 할 컷에 사람을 부르고 없는 코트를 기준색으로 삼는다.
DEPTH_BLOCK_PROP = (
    "DEPTH — build the frame in three layers so it does not read flat:\n"
    "· FOREGROUND: something of the room closest to us, cropped by the frame edge and drawn "
    "slightly softer and darker — a shelf corner, a doorframe, another object. It must not "
    "cover the face.\n"
    "· MIDGROUND: the talking object. This is the sharpest, most saturated layer — the eye "
    "lands here.\n"
    "· BACKGROUND: the rest of the room, lighter and lower in contrast so the object separates "
    "from it.\n"
    "· \U0001F534 THE OBJECT APPEARS EXACTLY ONCE. No second copy, no reflection of it holding "
    "a different pose, no row of identical objects.\n"
    "COLOUR CONTRAST: the object's own body colour is the anchor. Put its opposite in the "
    "shadows or the background nearest it so it lifts off the picture. Never let a large area "
    "sit at the same colour and brightness as the object.\n")


# 🔴 「호두」 추가 (2026-09-06 정정 — 개명이 이 목록에 안 왔었다).
CAST_NAMES = ("밀리", "엄마", "아빠", "토리", "호두", "오냐", "선생님",
              "큰밀리", "어린엄마", "외할머니")
# 🔴 **등록 캐스트 중 «아이»** (2026-09-03 · ADR-0230). 표가 정본이다
#    (`brand/assets/character/README.md` — 밀리 6세 · 토리 7세). 나머지는 어른이다.
#    편에만 나오는 아이(형제 편의 동생 등)는 `meta.kidCast` 로 선언한다.
CHILD_NAMES = ("밀리", "토리")


def faces_of(d, cut):
    """이 컷에 실제로 나오는 배우 — `acting-direction.faces()` 가 권위다."""
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "ad", os.path.join(ROOT, "scripts", "acting-direction.py"))
    ad = importlib.util.module_from_spec(spec); spec.loader.exec_module(ad)
    vmap = ad.load_map_for(d)  # 🔴 대본의 언어로 고른다 (T11)
    return list((ad.faces(vmap, d, cut) or {}).keys())


_CAST_JSON = None


def _cast_override(props):
    """편의 `meta.props` 에서 «이름(…)» 꼴 배우 묘사를 걷고 `brand/cast.json` 것으로 바꾼다."""
    global _CAST_JSON
    import json as _json, re as _re
    if _CAST_JSON is None:
        # 🔴 `ROOT` 는 **문자열**이다 — `Path` 로 착각해 `/` 를 쓰면 TypeError 가 나고
        #    아래 except 가 그걸 삼켜 **조용히 아무 일도 안 한다**(2026-10-01 실측).
        import os as _os
        _p = _os.path.join(str(ROOT), "brand", "cast.json")
        try:
            with open(_p, encoding="utf-8") as _f:
                _CAST_JSON = _json.load(_f)
        except FileNotFoundError:
            _CAST_JSON = {}
        except Exception as _e:
            # 🔴 **읽다 깨진 것과 «없는 것»은 다른 칸이다.** 조용히 비우면 배우 묘사가
            #    통째로 사라진 프롬프트가 나가고, 아무것도 실패하지 않는다.
            print(f"  🔺 brand/cast.json 을 못 읽었다({_e}) — 편의 묘사를 그대로 쓴다",
                  file=sys.stderr)
            _CAST_JSON = {}
    actors = (_CAST_JSON or {}).get("actors") or {}
    if not actors:
        return props                       # 원장이 없으면 옛 동작 그대로 — 조용히 비우지 않는다
    seen, out = [], props
    for name in actors:
        # 「밀리(…)」 한 덩어리를 통째로 걷는다. 뒤따르는 «— 편 내내 같다(…)» 꼬리까지.
        pat = _re.compile(_re.escape(name) + r"\([^)]*\)(\s*[—-][^.]*)?\.?[\s·]*")
        if pat.search(out):
            seen.append(name)
            out = pat.sub("", out)
    if not seen:
        return props                       # 편이 배우를 안 적었다 — 그대로 둔다
    lines = [f"{n}({actors[n]})" for n in seen]
    tail = out.strip(" ·.\n")
    return " · ".join(lines) + ((". " + tail) if tail else ".")


def props_block(d, cut=None):
    """편 전체를 관통하는 **연속 소품·상태** (`meta.props`).

    🔴 왜 컷 대본이 아니라 여기인가 (2026-08-19 실측):
      「밀리는 한 짝만 신었다」는 편 전체 상태인데 컷마다 따로 적혀 있어서 모델이 매번 새로
      해석했다 — 한 컷은 장화가 **세 개**(신은 두 짝 + 손에 든 하나), 다음 컷은 **양쪽 다** 신었다.
      캐스팅 서명(CAST)을 컷마다 붙이는 것과 같은 이유다: 편을 관통하는 것은 편 단위로 준다.
      작가는 `meta.props` 에 한 번만 쓰고, 여기가 모든 컷에 넣는다.
    """
    props = str((d.get("meta") or {}).get("props") or "").strip()
    # 🔴 **배우 묘사는 편이 아니라 `brand/cast.json` 에서 온다** (2026-10-01 신설).
    #    왜: 같은 배우를 편마다 손으로 다시 적어서 **묘사가 갈렸다.** 전수 실측 —
    #    엄마가 4가지(노란가디건 52편 · 베이지니트 5 · 옷 없음 7), 밀리가 4가지(80·12·12·7).
    #    그리고 두 묘사가 한 프롬프트에 같이 들어가면 모델이 흘린다 — 2026-10-01 에
    #    「베이지 니트」라고 적힌 편에서 **시트에 없는 분홍 앞치마**가 나왔다.
    #    👉 편이 적어 둔 **배우 묘사 문장만 걷어 내고** 그 자리에 이 파일 것을 넣는다.
    #    소품(물컵·가방 같은 것)은 편의 것이므로 **안 걷는다** — 걷는 건 «이름(…)» 꼴뿐이다.
    #    🔴 이러면 52편을 한 줄도 안 고치고 전부 한 묘사로 모인다.
    props = _cast_override(props)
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


def stage_block(d):
    """편이 서는 **무대** (`meta.stage`) — 모든 컷에 같은 글자로 들어간다.

    🔴 왜 생겼나 (2026-09-24 · 사장님 「영상 클립별로 배경 등이 잘 연결이 안 돼」).
      실측 EP.14: 네 컷이 **같은 방**인데 `cuts[].scene` 이 412·367·336·447자로 각각
      **처음부터** 그 방을 다시 묘사했다. 창이 어디고 침대가 어느 쪽인지가 매번 다른
      문장으로 들어가니 모델이 매번 다르게 해석한다 — 컷마다 새 방이 지어졌다.
      🔴 **배우는 안 바뀌었다.** `meta.props` 가 한 곳에 한 번 적혀 모든 컷에 같은
      글자로 들어가기 때문이다. 장치는 이미 있었고 **배경에만 안 걸려 있었다.**

    🔴 같은 회사에 답이 있다 — `wonder-words-ai` 의 동화책 배경은 산문이 아니라
      **축의 곱**이다(`배경 = theme × seed × goal × act`). 배경이 «글»이 아니라
      «주소»라 흔들릴 수가 없다. 릴스만 산문으로 가고 있었다.

    👉 작가는 `meta.stage` 에 **방을 한 번** 쓴다(벽·창·가구 배치·바닥·색).
       `cuts[].scene` 은 그 무대에서 **카메라 자리와 인물 동작만** 쓴다.
    🔴 소급 없음 — 안 적은 편은 빈 문자열이라 전과 한 글자도 안 바뀐다.
    """
    stage = str(((d or {}).get("meta") or {}).get("stage") or "").strip()
    if not stage:
        return ""
    # 🔴 **이름이 겹치지 않게 «STANDING SET» 이다** — 이 파일엔 이미 `STAGE` 상수가 있고
    #    그건 **시작 그림**의 「같은 방, 한 순간 전」이라는 다른 뜻이다(376줄). 같은
    #    프롬프트에 「STAGE」가 두 뜻으로 들어가면 모델이 어느 쪽을 읽을지 우리가 모른다.
    #    대본의 칸 이름은 `meta.stage`(무대) 그대로 두고, **모델에게 가는 말만** 가른다.
    return ("🔴 STANDING SET (the ONE room this episode stands in — identical in every cut, "
            "never re-invented; the SCENE line only says where the camera stands in it): "
            + stage + "\n")


# 🔴 2026-08-25 신설 — 서명이 «정체»와 «옷»을 한 덩어리로 묶고 있었다.
#    ① 나이: 서명이 «a 6-year-old girl» 로 못박혀서 같은 아이의 «다섯 살 ↔ 일곱 살»을
#       그릴 수 없었다. 대비형(ADR-0059) 편이 처음 그걸 요구했다.
#    ② 옷: 노란 우비 + 빨간 장화가 모든 컷에 강제돼서 식탁·침대맡·학교 정문에서도
#       우비를 입었다. 사용자 확정 2026-08-25 「우비는 장면에 맞는 옷으로 하자」.
#    잠그는 것은 **머리·얼굴·화풍**이다 — 그게 «같은 배우»를 만드는 것이고 옷은 아니다.
_AGE_KO = {"세": None, "네": 4, "다섯": 5, "여섯": 6, "일곱": 7, "여덟": 8, "아홉": 9, "열": 10}


def _fit_milli(sig, scene):
    """밀리 서명을 이 컷에 맞춘다 — **나이만** 장면에서 온다.

    🔴 옷은 장면에서 안 온다 (2026-09-04 · ADR-0273). 우비는 날씨가 아니라 서명이라
       모든 컷에 있다. 의상의 유일한 권위는 `COSTUME_LOCK` 이다 — 여기서 서명을
       건드리면 그 둘이 다시 반대말을 한다(ADR-0145 가 푼 바로 그 사고).
    """
    m = re.search(r"(네|다섯|여섯|일곱|여덟|아홉|열)\s*살", scene)
    age = _AGE_KO.get(m.group(1)) if m else None
    if age:
        sig = re.sub(r"a \d+-year-old girl", "a %d-year-old girl" % age, sig)
        sig += (" \U0001F534 SHE IS %d IN THIS CUT — take the age from this line only. Age shows "
                "ONLY in height and body proportion: a %d-year-old stands taller and is less "
                "top-heavy than a five-year-old. Face shape, hair colour, hair length and drawing "
                "style stay IDENTICAL — it must read as the SAME child, older." % (age, age))
    return sig

# 🔴 **명단은 «있다»가 아니라 «이게 전부다»로 준다** (2026-08-31 · ADR-0145).
#    CAST 는 서명만 나열해서 «이 사람들을 이렇게 그려라»만 말했고 «다른 사람은 없다»는
#    아무 데도 없었다. 그 빈칸을 FRAME 의 「어른은 앞쪽 조각으로」가 채웠다 —
#    부부싸움 편 시작 그림 7장 중 5장에 대본에 없는 어른이 섰다(여럿은 화면 끝에 잘린 채).
#    그래서 **양수(陽數) 명단**을 서명 바로 위에 박는다: 세어서 맞지 않으면 틀린 그림이다.
# 🔴 **명단은 «누가»만 말하고 «몇 번»을 안 말했다** (2026-09-20 신설 · 사장님 「가끔 이런
#    실수 반복하던데 다시는 반복 안 하도록 강화하라」).
#    실측: 오분만 컷1 에 **엄마가 두 명** 나왔다 — 화면 앞 오버숄더로 걸린 «엄마의 어깨»를
#    모델이 사람으로 세지 않고, 소파에 엄마를 **한 번 더 통째로** 그렸다. 옛 문구는
#    「명단에 없는 사람을 그리지 마라」라서 **명단에 있는 사람을 두 번 그리는 것**을 안 막는다.
#    2026-09-17 에 같은 병이 «밀리가 두 명»으로 났고 사람이 손으로 프롬프트를 고쳐 넘겼다 —
#    그때 배운 문장(「이 화면에 사람은 둘뿐, 밀리는 어깨만」)을 여기 박아 다시 안 나게 한다.
#    👉 셋을 말한다: ①머릿수 ②각자 **정확히 한 번** ③앞쪽에 잘린 조각은 «그 사람»이다.
ROSTER = ("\U0001F534 THE PEOPLE IN THIS PICTURE ARE EXACTLY: {names} — that is {count} "
          "in total, and NOBODY ELSE.\n"
          "\U0001F534 EACH OF THEM IS DRAWN EXACTLY ONCE. If a shoulder, back, arm, knee or "
          "lap of one of them is cut by the frame edge in the foreground, that fragment IS "
          "that person — do NOT draw the same person a second time, whole or seated, anywhere "
          "else in the room. An over-the-shoulder foreground and the person it belongs to are "
          "ONE person, not two.\n"
          "\U0001F534 BEFORE YOU FINISH, COUNT THE HEADS IN THE PICTURE: there must be exactly "
          "{count_n} — no more, not even blurred, not even far away, not even a reflection.\n"
          "No extra adult, {nokid}and no hand, arm, shoulder, knee or lap belonging to "
          "anyone who is not on that list: not in the foreground, not sliced by the frame edge, "
          "not blurred in the background.\n"
          # 🔴 **대두 방지** (2026-09-20 사장님 반려 「밀리가 대두로 나왔잖아」).
          #    참조 시트가 «가슴께 흉상»이라, 모델이 전신을 그릴 때 **머리 크기를 시트에서
          #    가져오고 몸만 줄인다** — 머리카락 덩어리가 몸통보다 넓고 다리가 그루터기가 된다
          #    (한번만더 컷4 실물). 화풍 문구로는 안 잡힌다: 3D 스타일 아이는 원래 머리가 크고,
          #    「귀엽게」가 그 방향을 더 민다. 👉 **잴 수 있는 말**로 막는다 — 비율은 판정이
          #    가능해야 모델이 따른다(「대두로 그리지 마라」는 판정 불가라 안 먹는다).
          "\U0001F534 BODY PROPORTIONS (stylised 3D child, NOT a bobblehead): the head "
          "INCLUDING the hair is **never wider than the torso**, and the legs are at least "
          "as long as the torso. A full-body or knee-up shot shows a child who can actually "
          "stand — not a large head on stumpy legs. Keep the same proportions as the reference "
          "sheet even when the body is far from the camera.\n")


def cast_here(cut, who=None, kids=()):
    """이 컷에서 **화면에 서는** 배우 — `scene`·`motion` 이 정본이다.

    🔴 `cast_block` 안에 있던 판정을 밖으로 뺀다 (2026-08-31 · ADR-0145). 서명은 이 판정으로
      걸렀는데 **프레임 지시(어른 조각·단독 컷)는 `faces()` 를 그대로 읽어서** 두 자리가
      갈려 있었다 — 「서명엔 없는데 프레임은 허락하는」 유령 어른이 그 틈이다.
      명단을 쓰는 곳이 늘면 여기를 부른다(CLAUDE.md §9 «판정을 옮길 땐 쓰는 곳을 전부 센다»).
    """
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
    _on = [n for n in who if n == "밀리" or n in _text]
    # 🔴 **편이 선언한 아이(`meta.kidCast`)도 명단에 올린다** (2026-09-08).
    #    실측: 「동생만좋아하잖아」는 동생이 공동 주연인데 서명이 매 컷 «Milli, the MOTHER
    #    — and NOBODY ELSE. No … second child» 였다. 장면 산문은 동생을 일곱 번 부르는데
    #    명단이 금지하니 모델이 컷마다 다르게 풀었다 — 컷0 은 그렸고 **컷3(되감기)은 지웠다.**
    #    되감기는 컷0 과 «똑같은 프레임»이어야 하는 컷이라 공동 주연이 사라지면 포맷이 깨진다.
    #    🔴 원인은 두 규칙이 맞물린 것이다: `S30` 이 kidCast 를 `cuts[].face` 에 못 쓰게 하고
    #    (등록 배우가 아니다) 이 함수는 `face` 파생과 하드코딩 명단에서만 이름을 받았다 —
    #    그래서 선언된 아이가 명단에 닿을 길이 **한 줄도 없었다**. `EN` 에는 이미
    #    「동생 → her LITTLE BROTHER」가 ADR-0230 으로 들어와 있다(그쪽만 준비돼 있었다).
    for _k in kids:
        _k = str(_k).strip()
        if _k and _k in _text and _k not in _on:
            _on.append(_k)
    return _on or ["밀리"]


# 🔴 **«화면에 있나»와 «얼굴이 보이나»는 다른 질문이다** (2026-08-31 · ADR-0149).
#    장면은 사람을 «프레임에 두되 얼굴은 빼는» 구도를 일부러 짠다 — 벽 저쪽 문틈으로 들어온
#    다리와 그림자, 앞쪽에 걸친 어깨 하나, 카메라 위로 나간 머리. 그런 컷에서 그 사람은
#    `cast_here` 명단에 **남아야 한다**(다리가 그림의 요점이다). 빼면 프롬프트가 바로
#    「MILLI IS THE ONLY PERSON … no hand, arm, shoulder, knee or lap belonging to anyone
#    else」로 그 다리를 금지한다. 사라져야 하는 것은 **얼굴 주문**뿐이다.
#    🔴 실측(`output/drafts/2026-08-29-부부싸움` 컷4): 장면이 「카메라가 카펫 바닥에 있어서 …
#    두 사람의 얼굴과 몸통은 그보다 위, 벽 저쪽에 있다」라고 쓰는데 같은 브리프가
#    「🔴 FACES — Draw EVERY face on this list … · the MOTHER: 말문이 막힌 얼굴」을 주문했다.
#    모델은 그 모순을 **얼굴을 그리는 쪽으로** 풀었다 — 두 롤 다 어른이 아이 방 안에 섰다.
#    `cuts[].face` 를 지워도 안 없어진다. 저 줄은 파생이라 다시 생긴다.
#
#    🔴 `clip-prompt.py` 의 판정을 그대로 옮기지 않았다. 거기는 「장면에 «얼굴»과
#    («없다»|«밖이다»)가 같이 있나」인데 ① **컷 단위**라 누구의 얼굴인지 못 가르고
#    ② 부부싸움 컷4 에서는 「말풍선·글자는 화면에 없다」때문에 **우연히** 맞는다.
#    그림 프롬프트는 사람마다 줄이 따로 나가므로 판정도 사람마다 해야 한다.
_FACE_OFF_RE = re.compile(
    r"(?:얼굴|머리)[^.\n]{0,30}?"
    r"(?:보이지 않|안 보인|프레임 밖|화면 밖|밖으로 나|밖이다|벽 저쪽|너머에 있)")
# 사람이 통째로 프레임 밖 — 「밀리는 프레임 밖이다」. **서술어(«밖이-»)까지** 봐야 한다:
# 「화면 밖 엄마 쪽을 본다」·「놀란 눈이 프레임 밖 아래를 향한다」는 시선이지 부재가 아니다.
_GONE_RE = r"[는은이가]?[^.\n]{0,10}?(?:프레임|화면)\s*밖이"
# 얼굴이 «보인다»고 말하는 낱말. 이름을 안 부른 부재 문장을 누구에게 물릴지 가를 때만 쓴다.
# «입»·«머리»는 뺐다 — 「잠옷을 입고」·「곱슬머리」가 의상 서명에 늘 있어서 전부 걸린다.
_FACE_SEEN = ("얼굴", "표정", "시선", "눈", "고개", "눈썹", "입술", "뺨", "턱")


def face_here(cut, who):
    """이 컷에서 **얼굴이 보이는** 배우 — `cast_here` 의 짝이다 (ADR-0149).

    🔴 ADR-0145 가 「이 컷 화면에 누가 있나」를 네 자리에서 모아 `cast_here` 로 만들었다.
      이건 **다섯 번째 자리**고 질문이 다르다 — 「누구의 얼굴이 보이나」. 그래서 함수를
      나눈다: 명단(CAST·ROSTER)은 `cast_here`, 표정표(FACES·EARLIER face·클립 전환)는 여기.

    판정은 **장면 글**이 한다(`cast_here` 와 같은 정본):
      ① 「…얼굴/머리 … 보이지 않는다 / 프레임 밖이다 / 벽 저쪽에 있다」 — 그 **문장이 부른
         이름**이 얼굴을 잃는다. 「엄마의 어깨와 팔 한쪽만 걸쳐 들어와 있다 — 얼굴은 보이지
         않는다」처럼 한 문장 안에 주인과 부재가 같이 있는 게 이 대본들의 표준 표기다.
      ② 「밀리는 프레임 밖이다」 — 사람이 통째로 밖이면 얼굴도 밖이다.
      ③ 이름을 안 부른 부재 문장(「**두 사람의** 얼굴과 몸통은 벽 저쪽에 있다」)은
         **얼굴이 따로 그려진 사람만 빼고** 이 컷 전원에게 문다. 부부싸움 컷4 에서
         밀리는 「오른쪽을 향한 옆얼굴이고 두 눈은 문틈 안쪽을 향해」로 살고,
         엄마·아빠는 다리·신발·바짓단으로만 적혀 있어 떨어진다.
    """
    text = str(cut.get("scene", "")) + " " + str(cut.get("motion", ""))
    sents = [s for s in re.split(r"[.\n]", text) if s.strip()]
    hidden, floating = set(), False
    for s in sents:
        if not _FACE_OFF_RE.search(s):
            continue
        named = [n for n in who if n in s]
        if named:
            hidden.update(named)
        else:
            floating = True
    for n in who:
        if re.search(re.escape(n) + _GONE_RE, text):
            hidden.add(n)
    if floating:
        for n in who:
            if any(n in s and not _FACE_OFF_RE.search(s)
                   and any(w in s for w in _FACE_SEEN) for s in sents):
                continue
            hidden.add(n)
    return [n for n in who if n not in hidden]


# 🔴 **없앤 자리에 «없다»를 적는다** (ADR-0149 · ADR-0145 ③ 과 같은 논지).
#    표정 줄만 지우면 프롬프트는 그 얼굴에 대해 **침묵**하는데, 바로 위 명단(ROSTER)은
#    그 사람이 그림 안에 있다고 말하고 FRAME 은 어른을 앞쪽 조각으로 그리라고 말한다 —
#    침묵은 «얼굴을 그려도 된다»로 읽힌다. 그래서 부재를 양수로 적는다.
FACE_OFF = ("· \U0001F534 {names}: THE FACE IS OUT OF FRAME in this shot — the SCENE line puts "
            "the head where this camera cannot see it. Draw NO face and NO head for them: not "
            "small, not blurred, not grazing the edge — and never widen, pull back or tilt the "
            "camera to fit one in. Only the part the SCENE actually names (a leg, a foot, a "
            "hand, a shoulder, a shadow) is drawn, and it still has to read as a real person "
            "standing there.\n")


def cast_block(d, cut, who=None):
    """이 컷에 나오는 배우의 서명만 붙인다.

    🔴 `who` 는 `acting-direction.people()` 이 준다 — 표정 목록과 **같은 판정**이어야 한다.
      각자 텍스트를 훑으면 언젠가 어긋나고, 어긋나면 «서명은 붙었는데 얼굴엔 지시가 없는
      배우»가 화면에 남는다. 그게 이번에 고친 병이다.
    """
    sig = signatures()
    _text = str(cut.get("scene", "")) + str(cut.get("motion", ""))
    _kids = [str(x).strip() for x in ((d.get("meta") or {}).get("kidCast") or [])]
    _who = cast_here(cut, who, _kids)
    # 🔴 **편이 옷을 정했으면 시트의 옷 문구를 «내보내지 않는다»** (2026-09-22 실측).
    #    엄마 서명에는 「wearing a YELLOW CARDIGAN over a MINT DRESS」가 박혀 있는데,
    #    CONTINUITY 는 「이 편에서 짙은 남색 파자마」라고 한다 — **두 줄이 정면으로 싸운다.**
    #    모델은 싸우는 두 지시 중 하나를 고르고, 실측에서는 **시트 쪽이 이겼다**(엄마가
    #    밤 방에 노란 가디건을 입고 나왔다). 글로 「시트에서 베끼지 마라」라고 덧붙여도
    #    소용없었다 — 덧붙이는 게 아니라 **한쪽을 지워야** 한다(ADR-0145 ④).
    #    👉 얼굴·머리는 남기고 옷 절만 «CONTINUITY 를 보라»로 갈음한다.
    _ep_dressed = _ep_dressed_names(((d.get("meta") or {}).get("props")) or "")
    def _sigline(n):
        _t = _fit_milli(sig[n], _text) if n == "밀리" else sig[n]
        if n in _ep_dressed:
            _t = _re_wearing.sub(
                "— for CLOTHES read the CONTINUITY line of THIS episode and dress "
                "%s from that, NOT from the sheet —" % ("her" if n == "엄마" else "them"), _t, count=1)
        return _t
    lines = "\n".join("· " + _sigline(n)
                      for n in _who if n in sig)
    # 🔴 명단에 아이가 둘 이상이면 «no second child» 는 자기 명단과 싸운다 — 그때만 뺀다.
    _child_names = set(CHILD_NAMES) | set(_kids)
    _nokid = "" if any(n in _child_names and n != "밀리" for n in _who) else "no second child, "
    return ("\n\nCAST (fixed actors — draw them EXACTLY like this, never swap hair colour,\n"
            "hair length or clothing, and never blend two people into one):\n"
            + ROSTER.format(names=", ".join(EN.get(n, n) for n in _who), nokid=_nokid,
                            count=("1 person" if len(_who) == 1 else f"{len(_who)} people"),
                            count_n=len(_who))
            + lines)

def mod(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def _is_call_cut(d, c):
    """판이 뜨는 컷인가 — 항목의 **첫 컷** + 훅·약속 컷 (2026-08-26).

    🔴 `brand/templates/reel-frame.html` 의 `_callCuts` 와 **같은 산식**이다. 한쪽만 고치면
       판이 뜨는 컷과 «멀리 세운» 컷이 어긋나서, 판이 없는 컷만 작게 그려진다.
       판을 아예 안 그리는 편(`meta.listPanel: "off"`)에는 해당 없다.
    """
    m = d.get("meta") or {}
    if m.get("format") != "F3" or str(m.get("listPanel") or "") == "off":
        return False
    if c.get("rcard"):
        return False
    if not c.get("rank"):
        return True                      # 훅·약속 — 빈 판 또는 hookBoard 판이 뜬다
    for x in d.get("cuts", []):          # 같은 rank 의 첫 컷만 호명 컷이다
        if x.get("rank") == c.get("rank"):
            return x.get("n") == c.get("n")
    return False


# 🔴 **대사 컷의 «시작 그림»은 입을 다문 중립 얼굴이다** (2026-10-02 사장님 피드백).
#    왜 — 대사 컷은 `wan2_7` 이 **우리 오디오를 받아** 입을 만든다(ADR-0534). 그런데 시작
#    그림에 입이 **이미 벌어져** 있으면 모델은 그 입에서 출발해야 하므로, 소리가 시작되기 전
#    0.3초 동안도 벌어진 입이 떠 있고 첫 음절의 모양이 그 입에 눌린다. 실측(2026-10-02):
#    **대사 컷 14개 전부** 시작 그림에서 입이 벌어져 있었다.
#    그리고 얼굴이 작으면 입이 몇 픽셀이라 어떤 모델도 음절을 못 만든다 — 실측 **20~37%** 였다.
#    👉 입은 **닫고**, 얼굴은 **화면 가로의 40% 이상**으로. 그 둘이 립싱크의 전제다.
#    🔺 이건 «그림» 쪽 규칙이라 **다시 뽑는 편부터** 적용된다(재고는 그대로다).
SAY_START = (
    "\n\U0001F534 THIS IS A SPEAKING SHOT, AND THIS IS THE FRAME BEFORE THE FIRST SOUND.\n"
    "· {who}'s mouth is CLOSED — the lips are together and relaxed, teeth not visible, "
    "jaw at rest. Not pursed, not smiling, not about to speak. A neutral resting mouth.\n"
    "· {who}'s head fills the frame: the face measures at least 40% of the image WIDTH "
    "from cheek to cheek. Come closer rather than wider — the eyes, brows and mouth must "
    "each be large enough to read.\n"
    "· Everyone else in the frame also keeps their mouth closed."
)


# 🔴 **마지막 컷은 자막이 설 자리를 남긴다** (2026-10-02 · ADR-0609).
#    훅 박스 v2 는 위에서 490px 을 가져가고 인스타 UI 가 아래 320px 을 덮는다 — 그림이
#    실제로 보이는 칸은 **y490~1600** 이고, 자막(두 줄)은 그 중 **y1387~1600** 을 쓴다.
#    그래서 얼굴에 남는 칸은 **897px**, 원본 높이(1933)의 **46%** 다.
#    🔴 실측(2026-10-02 · 마지막 컷 3개): EP.25 c4 · EP.27 c5 의 머리가 **1250px(65%)** 라
#       보이는 칸을 통째로 넘었다 — 자막을 안전선 끝까지 내려도 **입 위**였다.
#       사장님 지적 「마지막 클립이 속마음이라서 얼굴이 줌인되잖아」가 정확히 이 자리다.
#    🔴 **자리로는 못 푼다.** 자막을 더 내리면 좋아요·캡션 버튼이 먹고, 영상을 더 올리면
#       정수리가 띠에 깎인다. 고칠 수 있는 자리는 **샷 크기** 하나다.
#    🔺 「속마음은 얼굴로 다가간다」(ADR-0345)와 부딪히지 않는다 — «다가감»은 넓은 컷
#       대비의 말이고, 가슴 위 샷도 충분히 다가간 것이다. 꽉 찬 얼굴만 금지다.
#    🔺 그림 쪽 규칙이라 **다시 뽑는 편부터** 적용된다(재고는 그대로다).
LAST_ROOM = (
    "\n\U0001F534 THIS IS THE FINAL SHOT, AND A CAPTION WILL SIT OVER ITS LOWER THIRD.\n"
    "· Frame this as a CHEST-UP shot, not a face-filling close-up. From the top of the "
    "head to the chin must take up NO MORE THAN 45% of the image height — the shoulders "
    "and upper chest stay in frame below.\n"
    "· Leave the bottom third of the image free of the face: the caption lands there and "
    "must not cover the mouth.\n"
    "· Keep the head in the UPPER half of the frame, just below the top edge."
)


def _say_start_block(c):
    """대사 컷이면 위 SAY_START 를 붙인다. 아니면 빈 문자열."""
    who = [w for w in (c.get("voWho") or []) if w]
    if not who:
        return ""
    nm = {"child": "Milli", "parent": "the MOTHER", "dad": "the FATHER",
          "teacher": "the RESEARCHER"}.get(who[0], who[0])
    return SAY_START.format(who=nm)


def build(folder, only=None):
    vd = mod("vd", os.path.join(ROOT, "scripts", "acting-direction.py"))
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    vmap = vd.load_map_for(d)  # 🔴 대본의 언어로 고른다 (T11)
    _kidcast = [str(x).strip() for x in ((d.get("meta") or {}).get("kidCast") or [])]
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
        # 🔴 `cuts[].shot` 이 있으면 그게 이긴다 (2026-08-26 · 위 SHOTS).
        #    없으면 옛 판정(장면에 «클로즈업»이 들어 있나)을 그대로 쓴다 — 기존 편이 안 바뀐다.
        _shot = str(c.get("shot") or "").strip()
        close = "클로즈업" in str(c.get("scene", ""))
        # 🔴 **호명 컷은 인물을 멀리 세운다** (2026-08-26 사용자 확정 · 띠 399 후속).
        #    🔴 지금 띠 아랫변은 **481** 이라 그 사이가 341px → **259px** 로 더 좁다
        #    (2026-09-01 · ADR-0153). 아래 판정은 그대로 참이고, 더 세게 참이 됐다.
        #    띠 아랫변 399 와 리스트 판 윗변 740 사이가 341px 뿐인데 머리 폭 30~45% 면
        #    얼굴 세로가 450~550px 이라 **어느 쪽이든 반드시 걸린다** — 위로 올리면 띠가
        #    정수리를 깎고(R11-13) 아래로 내리면 판이 입을 덮는다(R11-9). 실측: 거짓말 편
        #    호명 컷 4개 중 2개에서 입이 판 뒤로 들어갔다.
        #    손잡이 셋(판 내리기·머리 줄이기·띠 낮추기) 중 **머리 줄이기**를 골랐다 —
        #    띠도 판도 안 건드리고, 호명 컷은 «무슨 상황인지»를 보여주는 자리라 넓은 그림이
        #    어울린다. 표정은 바로 다음 대사 컷(클로즈업)이 맡는다.
        #    🔴 판정 기준은 템플릿 `_callCuts`(reel-frame.html)와 **같아야** 한다 —
        #    갈리면 판이 뜨는 컷과 멀리 세운 컷이 어긋난다.
        # 🔴 **말하는 물건 컷** (2026-08-26 · ADR-0082 ⑥). `cuts[].face` 가 딕셔너리이고 그 키가
        #    전부 `meta.propCast` 면 이 컷의 주인공은 사람이 아니라 **물건**이다.
        #    왜 이 갈래가 필요한가: 아래 FRAME·FACE_LOCK·CAST 는 전부 «밀리가 주인공»으로
        #    쓰여 있다. 물건 컷에 그대로 붙이면 장면이 「사람은 화면에 없다」인데 프롬프트가
        #    「MILLI is the subject / FACE LOCK to the attached sheet / CAST: Milli, a
        #    6-year-old girl」을 요구한다 — **밀리가 스프레이를 든 그림**이 나온다.
        #    실측으로 잡았다: 위험한물건 편 컷2 프롬프트를 굽기 전에 읽어서 발견했다.
        _propcast = tuple(str(x).strip() for x in ((d.get("meta") or {}).get("propCast") or []))
        _fov = c.get("face")
        _prop_cut = (isinstance(_fov, dict) and bool(_fov) and bool(_propcast)
                     and all(k in _propcast for k in _fov))
        if _prop_cut:
            _pnames = list(_fov)
            frame = PROP_FRAME.format(prop=_pnames[0])
        elif _shot in SHOTS:
            # 🔴 샷 축(ADR-0080) — 물건 컷이 아닐 때만 탄다. 물건 컷엔 지킬 머리가 없다
            _hw, _shot_line = SHOTS[_shot]
            if _hw is None:
                frame = _shot_line          # 인서트 — 머리 폭 규칙 자체를 뺀다
            else:
                frame = FRAME.format(hw=_hw) + "\n\u00b7 " + _shot_line
        else:
            frame = FRAME.format(hw="55-65%" if close else
                                 ("18-24%" if _is_call_cut(d, c) else "30-45%"))
        # 🔴 얼굴 잠금은 **모든 컷·모든 편**에 붙는다 (2026-08-26 · 위 FACE_LOCK 주석).
        #    조건을 달지 않는다 — 「이 편은 안 붙여도 되겠지」가 드리프트가 새는 자리다.
        #    🔴 예외는 **둘**이다 — 둘 다 «잠글 얼굴이 없는 컷»이라는 같은 이유다.
        #    ① 물건 컷 — 물건에는 시트가 없고, 얼굴을 시트에 맞추면 물건이 아이가 된다(ADR-0082 ⑥).
        #    ② `shot: "insert"` — 얼굴이 프레임 밖인데 「시트에서 베껴라」를 붙이면 얼굴을 넣으려 한다(ADR-0080).
        # 🔴 **의상 잠금은 조건 없이 붙는다** (2026-09-04 · ADR-0273). 옛 판정(«비 오는
        #    편에만»)은 `_fit_milli` 와 여기 두 자리에 있었고, 갈리면 한 프롬프트가
        #    자기와 싸웠다. 이제 조건이 없어서 갈릴 자리 자체가 없다.
        if not _prop_cut and _shot != "insert":
            frame += "\n" + FACE_LOCK + "\n" + COSTUME_LOCK
            # 🔴 엄마가 그 컷에 서 있을 때만 붙인다 (2026-09-22 · ADR-0474). 없는 사람의
            #    옷 지시를 깔면 모델이 «그럼 엄마를 넣어야겠네»로 읽는다 — P1 이 잡는 그 병이다.
            try:
                _here = set(faces_of(d, c))
            except Exception:
                _here = set()
            if "엄마" in _here:
                frame += "\n" + MOM_STYLE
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
        # 🔴 **프레임 주인공을 화자에서 뗀다** (2026-08-25 사용자 지시 「엄마 말고 밀리가
        #    일관성 있어야 해」 · `meta.frameSubject`). 화자(`speaker`)는 **목소리**를 정하고,
        #    프레임 주인공은 **누구를 크게 그리나**를 정한다. 여태 둘이 한 필드에 묶여 있었다.
        #    묶여 있으면 «부모 목소리로 아이를 보여주는 편»이 표현 불가능하다 — 이번 편이 그거다:
        #    자막은 부모의 속말인데 화면에서 볼 것은 아이의 행동이다.
        #    🔴 그리고 아이를 주인공으로 두는 게 **캐스팅 일관성에도 맞다** — 밀리는 편을
        #    가로질러 같은 배우여야 하고(참조 시트가 그걸 잡는다), 얼굴이 커야 그게 보인다.
        _frame_subject = str((d.get("meta") or {}).get("frameSubject") or "").strip()
        # 🔴 **`cuts[].who` 가 있으면 프레임 주인공도 그 첫 사람이다** (2026-09-02 · ADR-0188).
        #    `meta.frameSubject` 는 **편 단위** 손잡이라 «부엌엔 엄마만, 교실엔 아이들만»인
        #    편을 못 쓴다 — 어느 쪽으로 놓아도 반이 틀린다. `who` 는 컷 단위 명단이고
        #    첫 번째가 감정의 주인이라, 프레임 주인공과 같은 사람이다. 안 적으면 전과 같다.
        _who_cut = c.get("who")
        if isinstance(_who_cut, list) and _who_cut:
            _frame_subject = "child" if str(_who_cut[0]).strip() == "밀리" else "adult"
        if _prop_cut:
            pass                # 물건 컷 — 주인공은 물건이고 PROP_FRAME 이 이미 다 말했다
        # 🔴 **이 컷에 어른이 있나** — `face` 파생이 준 출연진으로 판정한다 (2026-08-26).
        #    실측: 둘째 편 13컷 중 **여덟 컷에 어른이 들어왔다.** 대본엔 밀리 혼자인데
        #    아래 «어른은 앞쪽 조각으로» 문구가 **어른을 불러들이고** 있었다 —
        #    「어떻게 그릴지」를 말하려던 줄이 「그려도 된다」로 읽힌 것이다.
        #    한 컷은 어른 손이 **책까지 들고** 있었다(밀리가 드는 컷인데).
        #    출연진에 어른이 없으면 «조각»도 없다. 안 그리는 게 기본이다.
        # 🔴 **«어른이 있나»는 대본이 정한다** (2026-08-31 · ADR-0145). 여기가 `faces()` 를
        #    그대로 읽어서, `speaker`·`face.other` 파생이 넣은 엄마가 **장면에 안 적힌 컷에도**
        #    아래 «어른은 앞쪽 조각으로» 허가를 켰다. 서명(`cast_block`)은 2026-08-24 에
        #    이미 장면으로 걸렀는데 프레임 지시만 안 걸러져, «서명엔 없는데 프레임은
        #    허락하는» 유령 어른이 남았다 — 부부싸움 편 시작 그림 7장 중 5장(여럿은 화면
        #    끝에 잘린 채). 두 자리가 **같은 명단**(`cast_here`)을 봐야 한다.
        _derived = vd.faces(vmap, d, c) or {}
        _here = cast_here(c, list(_derived), _kidcast)
        # 🔴 **«밀리가 아니면 어른»이 아니다** (2026-09-03 · ADR-0230). 이 줄은 오래
        #    「아이는 밀리 하나」를 전제했는데, 등록 캐스트에 이미 **토리**(7세)가 있고
        #    형제 편에는 **동생**이 선다. 그러면 세 살짜리가 «어른»으로 분류돼 FRAME 이
        #    「어른은 화면 끝 앞쪽 조각으로 넣어라」를 지시한다 — 아이를 잘린 어깨로 그리게
        #    시키는 셈이다. 실측: 2026-09-02-동생한테양보해 컷1·4 가 `check-prompts` P8 에
        #    걸려 굽기 전에 잡혔다(그 게이트가 없었으면 그림 두 장을 버렸다).
        #    🔴 등록 캐스트의 아이는 표(`brand/assets/character/README.md`)가 정하고,
        #    편에만 나오는 아이는 `meta.kidCast` 로 선언한다(`meta.propCast` 와 같은 결).
        _kids = set(CHILD_NAMES) | {str(x).strip()
                                    for x in ((d.get("meta") or {}).get("kidCast") or [])}
        _adults = [w for w in _here if w not in _kids]
        # 🔴 **«있다»와 «얼굴이 보인다»를 여기서 가른다** (2026-08-31 · ADR-0149 · 위 `face_here`).
        #    명단(`_here`)은 그대로 두고 얼굴만 뗀다 — 벽 저쪽 다리·앞쪽 어깨는 그림의 요점이라
        #    사람은 남아야 하고, 그 얼굴만 프롬프트에서 사라져야 한다.
        _seen = face_here(c, _here)
        # 🔴 **얼굴이 하나도 안 남으면 아무것도 안 한다.** 표정표가 비면 「이 컷의 요점은
        #    얼굴이다」가 빈 목록을 들고 나가고, 그 자리의 정본은 `cuts[].shot: "insert"`
        #    (「NO FACES IN THIS SHOT」)다 — ADR-0080. 판정을 **한 줄에서** 끄므로
        #    아래 셋(표정표 거르기 · FACE_OFF · 어른 꼬리)이 같이 꺼진다. 갈리면 그게 병이다.
        _hidden = [w for w in _here if w not in _seen] if _seen else []
        if _frame_subject == "child" and not _adults:
            # 🔴 아이만 있는 컷 — **이름을 세어서** 박는다 (ADR-0230). 예전엔 「밀리가
            #    유일한 사람」으로 하드코딩돼 있어서, 아이 둘인 컷에 쓰면 프롬프트가 제
            #    장면과 싸웠다(동생을 그리라면서 「밀리 말고 아무도 없다」고 한다).
            _kid_en = " and ".join(EN.get(w, w) for w in _here) or "MILLI"
            _one = len(_here) <= 1
            frame += (
                "\n· \U0001F534 THE ONLY PEOPLE IN THIS PICTURE ARE %s — and NOBODY ELSE. "
                "No adult: no hand, arm, shoulder, knee or lap belonging to a grown-up, not in "
                "the foreground, not at the edge, not blurred in the back.%s"
                % (_kid_en, " Every hand we see is HERS." if _one else ""))
        elif _frame_subject == "child":
            # 밀리가 주인공 — FRAME 기본값(밀리 기준)을 그대로 쓰고, 어른은 앞쪽 조각으로 넣는다
            frame += (
                "\n· \U0001F534 MILLI is the subject of this shot and is never cut at a side edge.\n"
                "· \U0001F534 An adult in this scene appears as a FOREGROUND FRAGMENT — a shoulder, "
                "an upper arm, a hand or a knee entering from the frame edge, closest to us, drawn "
                "slightly softer and darker than Milli. That fragment IS allowed to be cropped by the "
                "edge: it is deliberate framing, not a slicing error. Never draw the adult's whole "
                "body competing with Milli for width, and never place the adult's face as the large "
                "one."
                # 🔴 얼굴이 프레임 밖인 어른뿐이면 이 꼬리를 **떼고 나간다** (ADR-0149).
                #    「필요하면 작게 보여줘라」는 「얼굴을 넣어도 된다」로 읽힌다 — 아래
                #    FACE_OFF 와 정면으로 싸운다. 모순은 «한 쪽만 내보낸다»(ADR-0145 ④).
                + (" If the scene needs the adult's face, show it small and further back."
                   if [w for w in _adults if w not in _hidden] else ""))
        # 🔴 **«편의 화자»가 아니라 «이 컷의 주인공»으로 가른다** (2026-09-22 실측).
        #    옛 조건은 `speaker == "parent"`(편 단위)뿐이라, 아이가 화자인 편에서 엄마가
        #    말하는 컷은 **아무 갈래도 안 탔다** — 프레임은 「밀리 머리가 55~65%」를
        #    그대로 요구하는데 장면 글은 「엄마 얼굴이 45%」라 둘이 싸웠고, 실측에서
        #    엄마가 전신으로 작게 나왔다. `cuts[].who` 첫 사람이 어른이면 그쪽이 주인공이다.
        elif ((_frame_subject == "adult" or speaker == "parent")
              and str(c.get("shotOf") or "").strip() != "밀리"):
            # 🔴 2026-08-25 — 여기가 «엄마»로 박혀 있었다. `meta.casting` 을 안 읽어서
            #    아빠 편(`2026-08-25-울컥하는순간`)이 «The MOTHER is the subject» 를 받았다.
            #    아빠 편이 이번이 처음이라 여태 안 드러난 자리다. 대명사까지 같이 간다 —
            #    프레임 규격 줄들(머리·다리·턱)이 전부 her 로 쓰여 있어 주어만 바꾸면 어긋난다.
            _cast = str((d.get("meta") or {}).get("casting", ""))
            _dad = "아빠" in _cast
            _WHO, _POS, _SUB = ("the FATHER", "HIS", "HE") if _dad else ("the MOTHER", "HER", "SHE")
            _pos, _sub = ("his", "he") if _dad else ("her", "she")
            _obj = "him" if _dad else "her"
            frame = (frame.replace("· The top of her hair", "· The top of %s hair" % _pos)
                          .replace("Her LEGS and BOOTS", "%s LEGS and SHOES" % _POS.capitalize())
                          .replace("Her chin ends", "%s chin ends" % _pos.capitalize()))
            _hw = "55-65%" if close else "30-45%"
            frame = frame.replace(
                "· Milli's head is LARGE: head width is about {} of the picture width.".format(_hw),
                "· \U0001F534 " + _WHO + " is the subject of this shot. " + _POS +
                " head is the large one: head width about " + _hw + " of the picture width, and " +
                _pos + " whole upper body from the waist up sits INSIDE the frame with at least 8% "
                "of the picture width of empty room between " + _obj + " and the left/right edge. "
                "If both people cannot fit at this size, keep " + _WHO + " at this size and let "
                "MILLI be the smaller one — never solve it by cutting " + _WHO + " at a side edge "
                "or by pulling the camera back.")
        # 🔴 **얼굴이 없는 자리를 «없다»로 적는다** (2026-08-31 · ADR-0149).
        #    프레임 블록에 둔다 — 이건 연기가 아니라 **프레이밍 사실**이고, 여기 두면
        #    끝·시작 두 브리프가 `frame` 을 같이 쓰므로 한 번 쓰고 둘 다 잠근다.
        #    · 인서트 컷은 이미 「NO FACES IN THIS SHOT」을 받는다 — 두 번 말하지 않는다.
        #    · 얼굴이 하나도 안 남는 컷은 위에서 `_hidden` 이 비므로 여기도 안 걸린다.
        if _hidden and not _prop_cut and _shot != "insert":
            frame += "\n" + FACE_OFF.format(
                names=", ".join(EN.get(w, w) for w in _hidden)).rstrip("\n")
        # 🔴 장화는 상시다 (2026-09-04 · ADR-0273). 옛 코드는 비가 없으면 FRAME 의
        #    「Her LEGS and BOOTS」를 「LEGS and FEET」로 바꿨다 — 이제 그 치환은
        #    **장화를 지운다.** 부모 갈래의 «SHOES» 치환은 위에 그대로 있다(어른 얘기다).
        if _prop_cut:
            pass                # 물건 컷 — 머리 크기·리스트 판 규칙은 사람 몫이다
        elif (str((d.get("meta") or {}).get("format", "")).upper() == "F3"
              and str((d.get("meta") or {}).get("listPanel") or "").strip() != "off"):
            # 🔴 **판을 안 그리는 편은 머리를 줄이지 않는다** (2026-08-26 · ADR-0082 ③ 후속).
            #    아래 블록이 머리 폭을 30-45% → 20-28% 로 줄이는 근거는 오직 「리스트 판
            #    윗변(38.5%)과의 긴장」이다. `listPanel: "off"` 편에는 그 판이 없으므로
            #    긴장도 없는데, 규칙만 살아서 **얼굴을 이유 없이 작게 만든다.**
            #    실측: 위험한물건 컷0 을 두 번 구웠는데 두 번 다 전신이 나오고 턱이 43%
            #    지점이었다(HEAD HIGH 는 35%). 「카메라를 물리지 마라」고 쓴 프롬프트가
            #    바로 아래 크기 지시에 지고 있었던 것이다 — 삽질방지 ⑰ 그 자리다.
            #    S24-c·S26-b 와 **같은 판정**이고 같은 열쇠를 쓴다.
            # 🔴 F3 는 머리 크기부터 줄인다 (2026-08-21 · 거짓말 cut8 5롤 실측으로 확정).
            #    기본 hw 30-45% 면 정수리 22% 라인에서 시작해도 머리 아랫변이 산술적으로
            #    화면 42~52% — 판 윗변(38.5%)을 **원리적으로** 못 넘는다. HEAD HIGH 를
            #    (🔴 2026-08-25 정수리가 26% 로 내려가 이 산술도 4% 내려갔다 — F3 판과의
            #    긴장이 더 세졌다. 실제 겹침은 R11-9 가 컷마다 픽셀로 본다.)
            #    (🔴 2026-09-01 정수리 창이 **28.2%** 로 다시 내려갔다 — ADR-0153.
            #     위 «22% 라인» 은 옛 값이고, 결론은 같은 방향으로 더 세게 참이다.)
            #    아무리 강조해도 크기 지시가 이긴다. 판과 같이 사는 크기는 20-28% 다.
            #    (말안듣 cut6·7 통과는 달리는 자세로 머리가 위로 쏠린 운이었다 — 여유 10~14px)
            frame = frame.replace("head width is about 30-45% of",
                                  "head width is about 20-28% of")
            _lp_pos = "his" if "아빠" in str((d.get("meta") or {}).get("casting", "")) \
                      else ("her" if speaker == "parent" else "her")
            if _is_call_cut(d, c):
                # 판이 실제로 뜨는 컷만 «두 경계 사이» 규칙을 받는다. 나머지 컷은 판이 없으니
                # 얼굴을 크게 잡는 게 맞다 — 표정은 거기서 읽힌다.
                frame += "\n" + (LIST_PANEL_WIDE.replace("{POS}", _lp_pos.capitalize())
                                 .replace("{OBJ}", "him" if _lp_pos == "his" else "her"))
            else:
                frame += "\n" + LIST_PANEL.replace("{POS}", _lp_pos)

        # 🔴 **화면에 선 사람은 전부 얼굴을 받는다** (2026-08-19 사용자 지시 「엄마 아빠 표정도
        #    카드뉴스·릴스 상황을 잘 반영하게 — 표정연기가 제일 중요하다, 일순위로」).
        #    바로 앞 판은 감정의 주인만 표정을 받고 상대역은 「plain face, not a big smile」
        #    이었다. 그건 «흐뭇하게 웃는 엄마»를 급히 막은 것이지 연기가 아니다 — 빈칸을 다른
        #    빈칸으로 바꾼 셈이고, 재고 5편 33컷 중 22컷이 그 상태였다.
        #    이제 상대역도 3단(시작·전환·끝)을 `acting-map.json` 의 `face.other` 에서 받는다.
        fs = vd.faces(vmap, d, c)
        # 🔴 **물건 컷은 파생이 모른다** (2026-08-26 · ADR-0082 ⑥). `faces()` 는 고정 배우만
        #    아는데, 물건 컷의 출연진은 `cuts[].face` 딕셔너리 그 자체다. 안 갈아주면
        #    파생이 준 «밀리» 얼굴이 물건 컷 프롬프트에 들어간다 — `make-actscript.py` 에서
        #    같은 버그를 같은 날 잡았다(그쪽은 연기 스크립트, 여기는 그림 프롬프트).
        #    시작·전환은 물건에 파생값이 없으므로 «말하기 전 / 말하기 시작»으로 채운다.
        #    네 번째 원소는 **클립 전환**(shift)이다 — 물건 컷의 전환이 이 포맷의 핵심이라
        #    여기서 「입이 열닫힌다」를 명시한다. 벤치마크가 실제로 하는 그것이다.
        if _prop_cut:
            fs = {k: ("입을 다물고 아직 말하지 않은 얼굴 — 눈은 뜬 채",
                      "입이 벌어지기 시작하는 중간 얼굴",
                      str(_fov[k] or "").strip(),
                      "입이 말하듯 벌어지고 닫히기를 여러 번 반복하고, 중간에 한 번 눈을 감았다 뜬다")
                  for k in _fov}
        if not fs:
            sys.exit(f"❌ 컷{n}: 상대역 표정(face.other)이 비었다 — "
                     f"brand/acting-map.json 을 먼저 고쳐라 "
                     f"(python3 scripts/acting-direction.py {folder} --check)")
        who = list(fs)
        # 🔴 **표정 목록도 장면으로 거른다** (2026-08-31 · ADR-0145). 2026-08-24 에 같은
        #    판정을 세 곳(CAST 서명 · `gen-scenes.sh` 참조 시트 · 클립 표정)에서 고치면서
        #    **여기만 빠졌다.** 그래서 「어른은 화면에 없다」고 쓴 컷의 프롬프트가 바로
        #    아래에서 「Draw EVERY face on this list … the MOTHER: …」 로 어른을 **주문**했다.
        #    명단(CAST)이 «밀리뿐»이라고 말하는데 표정표가 엄마를 부르면 프롬프트가 또
        #    자기와 싸우고, 그 싸움은 참조 이미지가 없는 시작 그림에서 어른 쪽이 이긴다.
        #    네 번째 자리다 — CLAUDE.md §9 「판정을 옮길 땐 쓰는 곳을 전부 센다」.
        #    물건 컷은 거르지 않는다 — 거기 키는 사람이 아니라 `meta.propCast` 다.
        if not _prop_cut:
            _on = cast_here(c, who, _kidcast)
            fs = {k: v for k, v in fs.items() if k in _on} or fs
            who = list(fs)          # ← CAST·ROSTER 명단. 여기까지가 «누가 화면에 있나»
            # 🔴 **표정표만 한 번 더 거른다** (2026-08-31 · ADR-0149). `who` 는 손대지
            #    않는다 — 얼굴이 프레임 밖인 사람도 **그림 안에는 있다**(다리·그림자·어깨).
            #    명단에서 빼면 「MILLI IS THE ONLY PERSON … no knee belonging to anyone
            #    else」가 켜져서 그 다리를 금지한다. 없어져야 하는 건 얼굴 주문뿐이다.
            #    `or fs` — 얼굴이 하나도 안 남으면 거르지 않는다(위 FACE_OFF 와 같은 조건).
            fs = {k: v for k, v in fs.items() if k not in _hidden} or fs
        subj = list(fs)[0]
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
        #    🔴 2026-08-31 — 거르기가 위 `fs` 로 올라갔다(ADR-0145). 여기서만 걸러서
        #    «클립엔 없는데 그림엔 있는» 어른이 남았다. 한 명단으로 셋(끝·시작·클립)이 산다.
        shift = "\n".join(f"{EN.get(k, k)}: {v[3]}" for k, v in fs.items())

        # 🔴 **화풍을 맨 앞으로** (2026-08-24 실측). STYLE_ANCHOR 가 50줄 프롬프트의
        #    38번째 줄에 묻혀 있었고, 3D 로 바꿔도 결과가 3D·2D 로 **섞여 나왔다**
        #    (컷2 는 3롤 중 2롤이 2D). 성공한 캐스팅 시트 프롬프트는 **첫 문장이 화풍**이었다.
        #    길고 구조적인 프롬프트에서는 뒤쪽 지시가 앞쪽 구성 지시에 묻힌다.
        _cast_style = str((d.get('meta') or {}).get('cast') or '')
        _anchor = (STYLE_ANCHOR_2D if _cast_style == '2d'        # 재고 전용 (ADR-0118 은퇴)
                   else STYLE_ANCHOR_FLAT if _cast_style == 'flat'
                   else STYLE_ANCHOR_PAINT if _cast_style == 'paint'
                   else STYLE_ANCHOR)
        # 🔴 물건 컷은 시트에서 «기법»만 가져온다 — «신원»까지 가져오면 물건이 아이가 된다
        #    (ADR-0082 ⑥). 첨부 시트는 3D 렌더링 기법의 기준으로만 쓴다.
        if _prop_cut:
            _anchor = _anchor.replace(
                'From those sheets take BOTH the identity AND the rendering technique',
                'From those sheets take ONLY the rendering technique — this shot has no '
                'person in it, so take nothing about identity')
            # COLOUR LOCK 은 아이들 머리색 계약이다. 사람이 없는 컷에 남기면 모델이
            # «그럼 아이를 넣으라는 건가»로 읽는다 — 실측 전 예방이지만 값이 0이다.
            _anchor = re.sub(r'COLOUR LOCK:.*$', '', _anchor).strip()
        # 🔴 **스토리라인 블록** (2026-08-28 사용자 «전체 스토리라인 흐름에 알맞게 이야기가
        #    이어지게 프롬프트도 구조적으로»). 컷을 하나씩 그리면 모델은 «독립 삽화»를
        #    그린다 — 앞뒤를 모르니 무대·시간·소품이 컷마다 리셋된다. 그래서 컷마다
        #    ①편의 한 줄 ②직전 장면(이미 일어난 일) ③이 컷의 자리(i/N) ④다음 장면
        #    (곧 일어날 일)을 프롬프트에 박는다 — 연출가가 콘티를 넘기듯. 실측 사례:
        #    의상 고정(«편 내내 같다»)만 믿다가 밤 침대 컷에 노란 우비가 들어갔다 —
        #    연속성은 «같음»이 아니라 **«이야기에 맞게 이어짐»**이다.
        #    물건 컷은 뺀다(ADR-0082 ⑥ — 사람 이야기를 주면 사람을 만든다).
        _live_cuts = [x for x in d["cuts"]
                      if x.get("kind") == "scene" and not x.get("rcard")]
        _pos = next((i for i, x in enumerate(_live_cuts) if x.get("n") == n), 0)
        _prevc = _live_cuts[_pos - 1] if _pos > 0 else None
        _nextc = _live_cuts[_pos + 1] if _pos + 1 < len(_live_cuts) else None
        _story = ("" if _prop_cut else (
            f"STORYLINE — this is ONE continuous film; this shot is scene "
            f"{_pos + 1} of {len(_live_cuts)}.\n"
            # 🔴 **이 한 줄은 «요약»이 아니라 컷마다 서는 지시다 — 되돌리지 마라**
            #    (2026-10-15 실측 · EP.35 컷5 · ADR-0693). `meta.concept` 에
            #    「서운함을 **웃음**으로 바꾼다」가 적혀 있었고, 그 「웃음」은 편을 **보는
            #    부모**의 반응을 가리킨 말이었다. 그런데 이 줄이 **모든 컷 프롬프트 머리**에
            #    박히니 모델은 그걸 **그리는 인물의 얼굴** 지시로 읽었다 — 미안해서 엄마에게
            #    돌아오는 아이가 웃는 얼굴로 나왔다(사장님 지적 「엄마는 내일도 잇으니까
            #    표정이 웃고잇음 안돼지」). 아래 `PUSH EVERY EXPRESSION TO THE TOP OF ITS
            #    RANGE` 가 그걸 증폭한다.
            #    🔴 **왜 여기서 안 거르나** — 낱말을 지우면 편의 뜻이 같이 빠지고, 무엇이
            #    빠졌는지 아무도 못 본다(조용한 변형). 그래서 거르는 손은 여기가 아니라
            #    대본 쪽이다: `check-storyboard.py` **S135** 가 「이 낱말이 얼굴이 된다」고
            #    사람에게 **경고**하고 사람이 고친다.
            #    🔴 ADR-0145 가 같은 병을 적어 뒀다 — **반대편이 통째로 없는 프롬프트**에서는
            #    모델이 무조건문을 곧이곧대로 따른다(시작 그림 7장 중 5장에 대본에 없는
            #    어른이 섰다). 편 전체를 말하는 이 줄은 **모든 컷에 다 걸려** 컷마다
            #    `FACES`·`emotion` 의 반대편과 싸운다.
            f"· The episode in one line: {str((d.get('meta') or {}).get('concept', ''))}\n"
            + (f"· JUST HAPPENED (previous shot): {str(_prevc.get('scene', ''))[:300]}\n"
               if _prevc is not None else
               "· This is the OPENING shot — the event must read in under a second.\n")
            + (f"· ABOUT TO HAPPEN (next shot): {str(_nextc.get('scene', ''))[:300]}\n"
               if _nextc is not None else
               "· This is the LAST live shot — the story lands here.\n")
            # 🔴 **드라마로 굽는다** (2026-09-22 사장님 확정). 「앞 컷 · 다음 컷」을 보여 주는
            #    것만으로는 안 이어졌다 — 실측에서 밀리가 컷1 침대에 앉았다가 컷3 에 서 있고,
            #    방 구조가 컷마다 달라졌다. 모델은 컷을 **따로** 그리므로 「같은 장면이다」를
            #    글로 적어도 매번 새로 짓는다. 그래서 **무엇이 바뀌고 무엇이 안 바뀌는지**를
            #    못 박는다: 바뀌는 건 «그 순간 벌어진 일»뿐이다.
            + ("\U0001F534 THIS IS A DRAMA, NOT FIVE PORTRAITS. The five shots of this episode "
               "are ONE scene playing out in time, in one room, in one unbroken take that we "
               "cut into.\n"
               "\u00b7 WHAT CHANGES between shots: only what the SCENE line says just happened "
               "— a person moves a step, a door closes further, a light narrows, a face turns.\n"
               "\u00b7 \U0001F534 WHAT NEVER CHANGES: the room layout and where the camera thinks "
               "it is — the bed, the door, the lamp and the window stay on the SAME side of the "
               "frame in every shot; every prop stays where the CONTINUITY line put it; each "
               "person stays where the previous shot left them unless THIS scene line says they "
               "moved; clothes, hair and time of day are identical.\n"
               "\u00b7 \U0001F534 If the previous shot had the child sitting on the bed, she is "
               "STILL on the bed here unless THIS scene line says she got up. Never re-stage "
               "the room.\n")
            + "🔴 CONTINUITY: unless the SCENE line below says the place or the time of day "
              "changed, this happens in the SAME home, at the SAME hour, with the SAME props "
              "and clothes as the previous shot. Compose so the previous shot could cut INTO "
              "this one and the next shot could cut OUT of it — one film, not separate "
              "illustrations.\n\n"))
        endp = (_anchor + "\n"
                + ANCHOR_NOTE + BG_LOCK + "\n"
                f"{frame}\n\n"
                + _story + stage_block(d) +
                f"SCENE: {_cast_override(c.get('scene','') or '')}\n"
                # 🔴 물건 컷에는 «편을 관통하는 연속성»을 주지 않는다 (ADR-0082 ⑥).
                #    그 줄은 사람 이야기다 — 실측: 밀리 의상 고정 줄이 스프레이 컷
                #    프롬프트에 CONTINUITY 로 들어갔다(모델이 사람을 부를 이유가 된다).
                + ("" if _prop_cut else props_block(d, c))
                + lighting_block(d, c)
                + (DEPTH_BLOCK_PROP if _prop_cut else DEPTH_BLOCK) + "\n"
                + f"BODY: {c.get('motion','')}\n"
                + ("🔴 NO FACES IN THIS SHOT — the heads are outside the frame. Do not draw a "
                   "face, not even small or blurred at the edge. What carries the feeling here "
                   "is the HANDS: how they hold, push, hesitate or land on the object. "
                   "Give the hands the tension the moment calls for.\n"
                   if _shot == "insert" else "")
                + ("" if _shot == "insert" else
                   f"🔴 FACES — this is the point of the shot. Draw EVERY face on this list, "
                   f"not just the first one. {EN.get(subj, subj)} is the emotional subject, but "
                   f"nobody in this room is furniture:\n{ends}\n")
                + ("" if _shot == "insert" else
                f"Each expression must read clearly at this size — eyebrows and mouth line first. "
                f"🔴 PUSH EVERY EXPRESSION TO THE TOP OF ITS RANGE. This is drama, not a "
                f"documentary — a face that is merely 'a bit' anything reads as nothing on a "
                f"phone. Teeth may show, brows may go all the way, eyes may go wide. "
                f"If you are unsure between a restrained version and a strong one, draw the strong one. "
                f"🔴 NOBODY gets a pleasant default smile. If you are about to draw a warm smile "
                f"that is not written above, you are drawing the wrong shot.")
                # 🔴 물건 컷엔 CAST 블록을 안 붙인다 — 사람이 없어야 할 컷에 사람을 만든다(ADR-0082 ⑥)
                + ("" if _prop_cut else cast_block(d, c, who))
                # 🔴 펼친 책 한 줄 — 이 컷에만, 이 자리에만 (2026-08-26)
                + _page_block(c.get('overlay')))
        # 🔴 **시작 그림이 «표정만» 다르면 클립이 정지처럼 보인다** (2026-08-27 실측).
        #    `SAME` 이 「모든 게 같고 THE ONLY DIFFERENCE 는 얼굴」이라 구조적으로 그렇게 나온다 —
        #    여섯 쌍 중 넷이 눈으로 구분이 안 됐다. LESSONS 가 이미 적어 뒀다:
        #    **「위치·자세·소품 중 하나가 눈에 보이게 달라야」** 5초가 움직임으로 읽힌다.
        #    대본에 그 «움직임»이 이미 있다 — `cuts[].motion` 이다. 시작은 **그게 아직 안 일어난**
        #    순간이다. 얼굴과 함께 몸도 되돌린다.
        _undo = str(c.get("motion") or "").strip()
        # 🔴 **시작 프롬프트에도 무대를 준다** (2026-08-31 · ADR-0145 · 위 STAGE 주석).
        #    끝 프롬프트와 **같은 세 줄**(SCENE · CONTINUITY · LIGHT)을 준다 — 그래야
        #    「누가·무엇을 입고·어디에」가 양쪽에서 똑같이 잠긴다.
        #    🔴 일부러 **안** 주는 것 둘:
        #      · `BODY`(motion) — 시작은 그게 **안 일어난** 순간이다. 아래 diff 가 인용한다.
        #      · `STORYLINE` — 「직전 컷 / 다음 컷」은 이 컷의 «끝»을 기준으로 쓴 글이라,
        #        한 프레임 앞을 그리는 자리에 주면 시점이 하나 밀린다.
        _stage = (STAGE + stage_block(d)
                  + f"SCENE: {_cast_override(c.get('scene','') or '')}\n"
                  + ("" if _prop_cut else props_block(d, c))
                  + lighting_block(d, c))
        # 🔴 인서트 컷은 **얼굴 이야기를 안 한다** (2026-08-31 · ADR-0145). 끝 프롬프트는
        #    「NO FACES IN THIS SHOT」이라고 못 박는데 시작 프롬프트만 「각자 이 얼굴을
        #    하고 있어라」로 얼굴 목록을 줬다 — 프레임 밖에 있어야 할 머리를 불러들이는 줄이다.
        #    되감을 것은 손이지 표정이 아니다.
        startp = SAME.format(frame=frame, stage=_stage,
                             hold=(HOLD_MOVED if _undo else HOLD_STILL),
                             style=START_STYLE.get(_cast_style, START_STYLE["3d"]), diff=(
            ("\U0001F534 The heads stay OUT of frame here, exactly as in the reference — do "
             "not bring a face in. What changes is the HANDS.\n" if _shot == "insert" else
             f"NO face has arrived yet. Each person wears the EARLIER face below, and the "
             f"expressions of the finished shot are NOT here yet:\n{starts}\n")
            + (f"\U0001F534 AND THE MOVEMENT HAS NOT HAPPENED YET. In the reference this action "
               f"is already done: «{_undo}» — here it is about to begin. Wind the bodies and the "
               f"objects back to the instant BEFORE it: the hand has not yet arrived, the page is "
               f"not yet turned, the body has not yet leaned. Their POSITIONS must visibly differ "
               f"from the reference, not just their faces.\n" if _undo else "")
            + f"This is the moment BEFORE the event of the shot.")) \
            + ("" if _prop_cut else cast_block(d, c, who)) \
            + _say_start_block(c) \
            + ("" if (_prop_cut or _nextc is not None) else LAST_ROOM) \
            + _page_block(c.get('overlay'))
        # 🔴 v2 직접 말하기 — 이 컷만 카메라를 본다 (ADR-0629). **조립 끝에서** 한 번
        #    지나간다(`apply_geom` 과 같은 자리·같은 이유): 금지문이 모듈 로드 때 큰
        #    문자열에 박히므로, 컷마다 바꾸려면 로드 시점이 아니라 쓰는 시점이어야 한다.
        # 🔴 `main()` 이 아니라 `build()` 에 둔 이유 — `--show`(사람이 읽는 화면)와
        #    파일로 굽는 쪽이 **같은 글**이어야 한다. `main()` 에 두면 `--show` 는 옛
        #    금지문을 보여 주고 실제로는 허가문이 구워진다 = 승인자가 못 본 것이 나간다.
        endp = apply_gaze(endp, c)
        startp = apply_gaze(startp, c)
        out.append((n, tone, endp, startp, shift))
    return out


def _all_cuts(folder):
    """대본의 **모든** 컷. `--cut` 필터와 무관하게 「살아 있는 컷」을 세는 자리에 쓴다."""
    with open(os.path.join(folder, "storyboard.json"), encoding="utf-8") as fh:
        return json.load(fh).get("cuts", [])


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
    # 🔴 코너 버그 갈래 판정용 meta — 기하가 편마다 다르다 (ADR-0314 §A-2)
    try:
        _meta = (json.load(open(os.path.join(a.folder, "storyboard.json"),
                                encoding="utf-8")).get("meta") or {})
    except (OSError, ValueError):
        _meta = {}
    os.makedirs(sc, exist_ok=True)
    d0 = json.load(open(os.path.join(a.folder, "storyboard.json"), encoding="utf-8"))
    # 🔴 **컷 하나에 그림 하나** (2026-09-02 사용자 확정 · ADR-0199). 시작 그림은
    #    `cuts[].startImg` 로 **부를 때만** 나온다. 왜인지는 그 ADR 에 있다 — 요약하면
    #    「짝이 버는 게 값보다 적었다」.
    _want_start = {c.get("n") for c in (d0.get("cuts") or []) if c.get("startImg")}
    for n, tone, endp, startp, shift in rows:
        # 🔴 코너 버그 편은 기하가 다르다 — 쓰기 직전에 한 번 지나간다 (ADR-0314 §A-2)
        endp = apply_geom(endp, _meta)
        shift = apply_geom(shift, _meta)
        open(os.path.join(sc, f"cut{n}.prompt.txt"), "w", encoding="utf-8").write(endp + "\n")
        open(os.path.join(sc, f"cut{n}.shift.txt"), "w", encoding="utf-8").write(shift + "\n")
        _ap = os.path.join(sc, f"cut{n}-a.prompt.txt")
        if n in _want_start:
            open(_ap, "w", encoding="utf-8").write(apply_geom(startp, _meta) + "\n")
            print(f"  ✓ 컷{n} ({tone}) — cut{n}.prompt.txt · cut{n}-a.prompt.txt "
                  f"(cuts[].startImg) · cut{n}.shift.txt")
        else:
            # 🔴 남은 옛 시작 프롬프트를 **지운다.** `gen-scenes.sh` 는 대본이 아니라
            #    **프롬프트 파일**을 보고 굽는다(아래 고아 삭제와 같은 이유) — 안 지우면
            #    「이제 안 쓰는 그림」을 계속 굽는다. 2026-08-26 에 그 형태로 $X 을 태웠다.
            if os.path.exists(_ap):
                os.remove(_ap)
                print(f"   \U0001F534 컷{n} 옛 시작 프롬프트 삭제 — 이제 컷 하나에 그림 "
                      f"하나다 (되살리려면 `cuts[{n}].startImg: true`)")
            print(f"  ✓ 컷{n} ({tone}) — cut{n}.prompt.txt · cut{n}.shift.txt")
    # 🔴 **고아 프롬프트를 지운다** (2026-08-26 실측 · 크레딧 $X 을 태웠다).
    #    컷을 빼면 번호가 당겨지는데 옛 `cutN.prompt.txt` 는 그대로 남는다. 그리고
    #    `gen-scenes.sh` 는 대본이 아니라 **프롬프트 파일**을 보고 굽는다 — 그래서
    #    연구 컷이 된 자리(그림이 없어야 하는 자리)의 옛 프롬프트로 두 장을 구웠다.
    #    「A 를 고쳤는데 A 에서 파생된 B 가 옛것」 — 이 레포가 제일 자주 겪는 형태다(§9).
    # 🔴 **표적 실행(`--cut N`)에서는 이 청소를 하면 안 된다** (2026-09-03 · ADR-0241 후속).
    #    `rows` 는 `--cut` 이 걸면 **그 컷 하나만** 담는다. 그런데 아래 청소는 `rows` 를
    #    「대본에 있는 컷 전부」로 읽는다 — 그래서 `--cut 1` 한 번에 **컷0·컷2 의
    #    프롬프트와 shift 파일이 «고아»로 지워졌다.** 실측으로 잡았다(git status 에
    #    `D` 넷). 되살릴 수 있었던 건 그것들이 커밋돼 있었기 때문이고, 안 그랬으면
    #    그 편의 프롬프트 기록이 사라졌다.
    #    🔴 청소 자체는 옳다 — 고치는 건 «무엇이 살아 있나»를 어디서 읽느냐다.
    #    필터가 걸린 `rows` 가 아니라 **대본 전체**에서 읽는다.
    _live = {int(c["n"]) for c in _all_cuts(a.folder)}
    for _f in sorted(glob.glob(os.path.join(sc, "cut*.prompt.txt"))
                     + glob.glob(os.path.join(sc, "cut*.shift.txt"))):
        _m = re.match(r"cut(\d+)(?:-a)?\.(?:prompt|shift)\.txt$", os.path.basename(_f))
        if _m and int(_m.group(1)) not in _live:
            os.remove(_f)
            print(f"   \U0001F534 고아 프롬프트 삭제: {os.path.basename(_f)} — 이 컷은 대본에 없다")
    print(f"✅ {sc}/ · 컷 {len(rows)}개")
    print("   👤 클립 프롬프트에는 BODY 와 **다른 줄**로 cut{n}.shift.txt 를 넣는다 (ADR-0019)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
