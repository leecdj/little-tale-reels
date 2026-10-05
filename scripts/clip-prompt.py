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
import re
import argparse
import json
import os
import sys

# 🔴 **자세 고정** — 이 편에서 실제로 표류한 셋을 «첫 프레임 유지»로 묶는다.
#
# 🔴 **2026-09-01 · 갈랐다 (K73 후속).** 여기가 통째로 무조건문이라 **대본의 `motion` 과
#    정면으로 싸우고 있었다.** 조립 순서가 `POSE_LOCK` → `body` → 「Director's note: <motion>」
#    인데, 앞의 둘이 「첫 프레임 그대로 · 몸은 몇 픽셀만」이라고 못박고 마지막 한 줄이
#    「상체를 일으켜 앉고 두 손이 올라온다」를 부탁했다. 모델은 앞의 금지를 따랐다.
#    🔴 `gen-clips.sh` 는 `--start-image` **와** `--end-image` 를 둘 다 넘긴다 — Kling 은
#    두 프레임을 보간하는데 프롬프트가 **끝 프레임을 무시하라고** 말하고 있었던 셈이다.
#    실측 결과가 그 값이다(`data/trends/2026-09-01-motion-measured.md`): 같은 그림에서
#    켄번즈 0.35 · Kling **0.07**.
#    👉 그래서 «표류를 막는 것»과 «움직이지 말라는 것»을 가른다. 앞은 전부 남는다
#    (카메라 · 프레임 출입 · 시선이 카메라로 오는 것 · 글자). 뒤는 `motion` 이 있으면
#    **여정**으로 바뀐다. `motion` 이 없는 컷은 옛 문장 그대로다 — 거기선 그게 맞다.
# ── 촬영 문법 필드 (2026-09-06 · ADR-0344 · docs/CINEMATOGRAPHY.md) ──────────────
# 🔴 기본은 잠금 그대로다. `cuts[].cam.move` 가 있고 static 이 아닐 때만 아래 첫 문장이
#    바뀐다 — 나머지 잠금 조항(시선·프레임 출입·글자)은 그대로 붙는다. 어휘는 문서 §2 와
#    같아야 하고 K84 가 대본 쪽에서 같은 표로 검사한다(갈리면 «켰는데 안 움직이는» 컷이 난다).
CAM_EN = {
    "static":    "The camera is locked off: no pan, no zoom, no dolly, no drift, no shake. ",
    "dolly-in":  "CAMERA: one slow, steady dolly in — the camera physically moves closer to the subject in one continuous motion, no zoom, no shake. ",
    "dolly-out": "CAMERA: one slow, steady dolly out — the camera physically pulls back from the subject in one continuous motion, no zoom, no shake. ",
    "zoom-in":   "CAMERA: one slow optical zoom in; the camera itself stays put, no drift, no shake. ",
    "zoom-out":  "CAMERA: one slow optical zoom out; the camera itself stays put, no drift, no shake. ",
    "pan-left":  "CAMERA: one slow pan to the left, the camera pivoting on its base, no drift. ",
    "pan-right": "CAMERA: one slow pan to the right, the camera pivoting on its base, no drift. ",
    "tilt-up":   "CAMERA: one slow tilt up, the camera pivoting on its base, no drift. ",
    "tilt-down": "CAMERA: one slow tilt down, the camera pivoting on its base, no drift. ",
    "track":     "CAMERA: a smooth tracking shot that follows the subject at a constant distance, no shake. ",
    "crane-up":  "CAMERA: one slow crane up, rising smoothly, no shake. ",
    "crane-down":"CAMERA: one slow crane down, descending smoothly, no shake. ",
    "handheld":  "CAMERA: subtle handheld sway only — a breathing camera, never drifting off the subject, never shaking. ",
}
ANGLE_EN = {"eye": "", "low": "Low angle — the camera sits below the subject\'s eye line, looking slightly up. ",
            "high": "High angle — the camera sits above the subject\'s eye line, looking slightly down. "}


# ── 연출 파생 (2026-09-06 · ADR-0345 · docs/PRODUCTION.md §연출 문법) ──────────────
# 🔴 사용자 지시: 「속마음은 실제로 드라마에서 주인공이 속마음 말할 때는 주인공 얼굴에
#    줌인하는 연출을 하잖아 — 대사와 속마음을 구분할 수 있게」. 그래서 **속마음 컷**은 카메라
#    필드가 없으면 «얼굴로 천천히 다가간다»가 기본이 된다. 대사 컷은 그대로 잠금이다.
# 🔴 소급 안 한다 — 폴더 날짜가 DIRECT_SINCE 이전이면 옛 문장과 바이트 단위로 같다
#    (재고를 다시 구우면 그림이 바뀌는 것보다 «안 바뀌는 것»이 낫다 · S54·S93 과 같은 장치).
# 🔴 회상(`cuts[].flashback: true`)은 «그때» 표지를 프롬프트에 얹는다 — 합성 쪽 처리(색·비네트)는
#    ADR-0345 D3 미결이라 여기서는 그림·클립의 «톤»만 바꾼다.
import re as _re
DIRECT_SINCE = "2026-09-07"
INNER_CAM = {"move": "dolly-in", "angle": "eye",
             "note": "속마음 컷 — 카메라가 그 사람 얼굴로 천천히 다가간다. 입은 닫혀 있다(K3). 얼굴이 끝 프레임에서 화면 위쪽 1/3을 채운다"}
FLASHBACK_EN = ("MEMORY / FLASHBACK look: the same characters, the same place, but rendered as a "
                "remembered moment — slightly softer focus at the edges, gently lowered saturation, "
                "a faint warm vignette. No text, no date stamp, no black-and-white. ")


def _folder_date(folder):
    m = _re.match(r"(\d{4}-\d{2}-\d{2})", os.path.basename(str(folder or "").rstrip("/")))
    return m.group(1) if m else None


def derived_cam(cut, folder):
    """대본에 `cam` 이 없을 때 연출 규칙으로 파생한다. 있으면 대본이 이긴다 (ADR-0018 ②)."""
    if isinstance(cut.get("cam"), dict) and cut["cam"]:
        return cut["cam"]
    fd = _folder_date(folder)
    if fd and fd >= DIRECT_SINCE and is_inner_voice(cut) and str(cut.get("shot") or "") != "insert" \
            and not any(k in str(cut.get("motion") or "") for k in ("화면 정지", "정지 +", "정지+")):
        return dict(INNER_CAM)
    return {}


def cam_sentence(cut, folder=None):
    """`cam.move`·`cam.angle`·`cam.note` → 잠금 첫 문장을 대신할 카메라 문장. 없으면 잠금 그대로."""
    cam = derived_cam(cut, folder) if folder is not None else (cut.get("cam") if isinstance(cut.get("cam"), dict) else {})
    move = str(cam.get("move") or "static").strip()
    head = CAM_EN.get(move, CAM_EN["static"])
    ang = ANGLE_EN.get(str(cam.get("angle") or "eye").strip(), "")
    note = str(cam.get("note") or "").strip()
    if move != "static" and note:
        head += f"Camera note (Korean, follow it): {note} "
    return ang + head


# ── 시선 — 기본은 «카메라로 돌지 않는다», v2 편의 그 컷만 뒤집는다 (2026-10-05 · ADR-0629)
#
# 🔴 두 문장이 **한 자리를 다툰다.** 깃발(`cuts[].gazeCamera`)이 선 컷에서 금지문이 그대로
#    남으면, 그림은 카메라를 보는데(scene-prompt 가 허가문을 줬다) 클립이 「카메라로 돌지
#    마라」를 받아 **첫 프레임의 시선을 깨고** 고개를 돌린다. 그림과 클립이 정면으로 싸우는
#    꼴이고(이 파일 머리 주석 §32 가 적은 그 병) 크레딧을 태운 뒤에 보인다.
# 🔴 그래서 금지문을 상수로 떼어 **바꿔 끼울 자리**를 만든다. `POSE_HOLD` 의 「시선은
#    첫 프레임이 둔 자리에 그대로」는 **안 건드린다** — 깃발이 선 컷의 첫 프레임은 이미
#    카메라를 보고 있으니, 그 줄은 거기서도 맞는 말이다.
CLIP_GAZE_BAN = ("If someone is looking down or to the side, they keep looking there and "
                 "NEVER turn toward the camera. ")
CLIP_GAZE_CAMERA = ("She is looking straight into the camera lens in the first frame and she "
                    "KEEPS looking into it for the whole shot — the camera is the parent she is "
                    "talking to. She never turns her face away from it. ")

POSE_COMMON = (
    "The camera is locked off: no pan, no zoom, no dolly, no drift, no shake. "
    + CLIP_GAZE_BAN +
    "🔴 NOBODY AND NOTHING ENTERS OR LEAVES the frame — no new person, no new object, and "
    "nothing that is out of frame in the first frame comes into it. "
    "Do not add text, captions, subtitles, logos or watermarks anywhere."
)

# `motion` 이 없는 컷 — 붙잡을 것이 첫 프레임뿐이다 (2026-08-27 원안 그대로)
POSE_HOLD = (
    " 🔴 POSE LOCK — the very first frame is the blocking for all 5 seconds. Every hand, arm, "
    "head angle and gaze direction stays exactly where the first frame put it. If a hand is "
    "pointing, it keeps pointing to the same spot the whole time; it never lowers, relaxes or "
    "moves to the body."
)

# `motion` 이 있는 컷 — 첫 프레임에서 **끝 프레임으로 간다**. 그 여정이 이 클립이다.
# 🔴 «한 번만 · 되돌아오지 않는다» 는 실측된 실패다 (make-reel 「클립 방향이 뒤집히면」 ·
#    마트편 컷5 가 누움→일어남→**다시 누움**으로 나왔다). 허용을 열면 금지를 같이 쓴다.
POSE_TRAVEL = (
    " 🔴 POSE TRAVEL — the first frame and the LAST frame are two moments of ONE continuous "
    "movement, and this clip is that movement. Begin exactly at the first frame's blocking and "
    "arrive exactly at the last frame's blocking. The hands, arms, torso lean and head angle "
    "all travel between them — that travel IS the shot, so do not hold the opening pose. "
    "🔴 Move ONCE, smoothly, in one direction: never perform the action twice, never reverse it, "
    "and never return to the opening pose at the end. Everything the two frames share — the room, "
    "the framing, the camera distance, the clothes and the light — stays identical throughout."
)

# 🔴 **K3 — 속마음 컷** (2026-09-05 신설 · 사용자 「속마음이니까 대사가 없는 거야」).
#    부모 화자 편의 자막 대부분은 **내레이션**이지 화면에서 하는 말이 아니다. 그런데
#    `PERSON` 은 「{who} 의 입이 말하듯 열리고 닫힌다 — this is the whole point of the shot」
#    으로 시작한다. 그 템플릿이 내레이션 컷에도 갔고, 그래서 **속마음을 입으로 말하는**
#    그림이 나왔다. 여기는 그 반대를 못 박는다.
INNER = (
    "ONLY the following moves. 🔴 NOBODY SPEAKS in this shot. Every person in the frame keeps "
    "their lips CLOSED and TOUCHING for the entire clip — not one syllable, not one parting of "
    "the lips, not even a small murmur. This is an inner thought, not dialogue: the voice the "
    "audience hears is in the character's head. {shift} {body_rule} "
    "What moves instead is everything AROUND the mouth — the eyes, the eyelids, the brow, the "
    "angle of the head, the shoulders, the breath. Let the feeling travel through those. "
    "🔴 NOBODY gets a pleasant default smile. If the director's note below does not say someone "
    "smiles, their mouth stays as the note describes it. "
)

# 🔴 **한 테이크 안에 «말하는 구간»이 하나 있는 경우** (2026-09-16 신설).
#    2026-09-15 부터 여러 컷이 한 클립을 나눠 쓴다(PRODUCTION §2-b). 그러면 한 묶음이
#    속마음 컷과 대사 컷을 **같이** 담는다 — 4묶음 상한 때문에 떼어낼 수가 없다.
#    그런데 INNER 는 「for the entire clip」, PERSON 은 「for the entire 5 seconds」라
#    둘 다 **클립 전체**를 잠근다. 실측(몰라만해 road1 = 컷1 속마음 + 컷2 엄마 대사 +
#    컷3 속마음): 첫 컷이 속마음이라 INNER 가 걸려 **엄마 입이 7초 내내 안 움직인다** —
#    ADR-0335 의 「대사는 입」이 묶음 안에서 조용히 뒤집힌다.
#    👉 잠금을 «전체»에서 «구간»으로 바꾼다. 모순 관문(check-clip-prompts)에 걸리지 않게
#    **두 문장이 싸우지 않도록** 아예 다른 본문을 쓴다 — INNER 에 예외를 덧붙이지 않는다.
INNER_WINDOW = (
    "ONLY the following moves. 🔴 This is ONE CONTINUOUS TAKE covering several beats, so the "
    "mouth rule changes partway through. For most of the clip NOBODY speaks: every person keeps "
    "their lips CLOSED and TOUCHING — the voice the audience hears is inside the character's "
    "head. 🔴 THE ONE EXCEPTION: between about {win_a} and about {win_b} into the clip, "
    "{speaker} says one short line — only in that window do {speaker}'s lips part and move in "
    "small natural shapes. {say}Everyone else keeps their lips closed even then, and before "
    "{win_a} and after {win_b} NOBODY's lips part, not one syllable. {shift} {body_rule} "
    "What moves instead is everything AROUND the mouth — the eyes, the eyelids, the brow, the "
    "angle of the head, the shoulders, the breath. Let the feeling travel through those. "
    "🔴 NOBODY gets a pleasant default smile. If the director's note below does not say someone "
    "smiles, their mouth stays as the note describes it. "
)

import re as _re2
_VOWHO_QUOTED = _re2.compile(r'^\s*["\u201c\u300c].*["\u201d\u300d"]\s*$')

# 🔴 **대사 컷에는 «그 줄»을 프롬프트에 적는다** (2026-09-16 · 사용자 「대사랑 영상 입모양
#    맞추기」). 옛 프롬프트는 「입이 말하듯 열리고 닫힌다」까지만 말했다 — 그러면 모델이
#    **아무 입 모양이나** 벌린다. 실측(EXTERNAL-FACTS 2026-09-05 ②): 실제 대사를 적으면
#    그 음절다운 입이 나온다. 값은 0원이다(프롬프트만 길어진다).
#    🔴 이것은 **동기가 아니다** — 우리 TTS 와 초 단위로 맞지는 않는다. 그건 네이티브 오디오
#    (`--sound on`)의 몫인데 2026-09-16 실측에서 그 기능이 **최소 프롬프트로도 failed** 였다.
#    🔴 **마디가 여럿이면 전부 싣는다** (2026-09-21 · 스크립터 검수가 잡았다).
#    옛 판은 `_spoken_line()` 이 **첫 인용에서 return** 해서 한 마디만 실었고, 그 뒤의
#    `then stop` 이 **둘째 마디 내내 입을 닫아** 버렸다. 실측으로 두 편이 같은 자리를
#    앓았다 — 이 편 컷1(두 마디)과 **원장 1위 `물먹고싶어` 컷1(두 마디)**. CLAUDE.md 가
#    「대사 컷 클립 프롬프트에는 대사 원문을 따옴표로 넣는다 — 그래야 입이 그 음절로
#    움직인다」라고 적는데 그 «원문»이 절반만 가 있었다. 🔴 한 마디짜리 컷은 아래 분기에서
#    **바이트가 그대로**라 재고 프롬프트가 안 흔들린다.
# 🔴 **얼마나 빨리 말하는지도 적는다** (2026-09-23 사장님 「클링 구울 때부터 해결해서
#    항상 0.00초 립싱크」). 실측(EP.14~21 대사 컷 16개): Kling 이 우리 TTS 보다 **1.2~4.4배
#    느리게** 말한다 — 클립을 3초(모델 최소)로 사니 모델이 그 3초를 채우려고 느긋하게 읽는다.
#    합성이 뒤에서 맞추긴 하지만(`lipsync-align --retime`), **맞출 폭이 작을수록 결이 안 변한다.**
#    그래서 «몇 초 안에 끝내라»를 프롬프트에 넣어 애초에 가깝게 굽는다.
#    🔴 초는 **대본이 잰 값**이다(`voSec` 합 = 우리 TTS 실측) — 지어내지 않는다.
#    🔴 값이 없으면 한 글자도 안 붙는다 — 재고 프롬프트는 바이트가 그대로다.
# 🔴 **음절 분해를 프롬프트에 적는다** (2026-09-23 · 근거 `docs/EXTERNAL-FACTS.md` 의
#    2026-09-05 대조 실험). 결론이 둘이었다:
#      ① `audio_references` 는 **입을 몰지 않는다** — 오디오를 «말 0.7초 + 무음 1.3초»로
#         만들어 보니 **말할 때 다물고 무음에서 벌렸다.** 오디오 구동 립싱크는 없다.
#      ② 되는 것은 **프롬프트의 음절 분해**다 — 「짧은 문장을 외친다」로만 쓰면 아무 입이나
#         벌리는데, 음절과 입 모양을 적으면 음절다운 입이 나온다(실측 대조). **비용 0원.**
#    🔴 그 결론이 **프롬프트에 한 번도 안 들어가 있었다** — 기록은 있는데 기계가 없던 자리다.
_JUNG_SHAPE = (
    "open", "spread", "open", "spread", "open", "spread", "open", "spread",
    "round", "open", "spread", "round", "round", "round", "round", "spread",
    "round", "round", "flat", "flat", "spread",
)
# 🔴 짧게 쓴다 — 긴 판(150자)은 컷1 프롬프트를 상한 2480자 위로 25자 밀어냈다.
#    모델은 open/round/spread/flat 네 낱말로 충분히 알아듣는다(뜻은 음절이 진다).
_SHAPE_EN = {"open": "open", "round": "round", "spread": "spread", "flat": "flat"}


def _syllable_clause(lines):
    """대사의 음절마다 입 모양 — 같은 모양끼리 묶어 짧게. 한글이 없으면 빈 문자열."""
    buckets = {}
    for t in (lines or []):
        for ch in str(t):
            if not ("가" <= ch <= "힣"):
                continue
            buckets.setdefault(_JUNG_SHAPE[(ord(ch) - 0xAC00) % 588 // 28], []).append(ch)
    if not buckets:
        return ""
    parts = []
    for shape in ("open", "round", "spread", "flat"):
        got = buckets.get(shape)
        if got:
            parts.append(_SHAPE_EN[shape] + " on " + "·".join(dict.fromkeys(got)))
    return "Mouth shape per syllable — " + " / ".join(parts) + ". "

def _pace_clause(sec):
    if not sec or float(sec) <= 0:
        return ""
    # 🔴 «briskly» 만 주면 모델이 **세게** 읽는 쪽으로 간다 (2026-09-23 사장님 「찢어지는 고함」).
    #    빠른 것과 큰 것은 다른 축인데 지시가 하나뿐이라 둘이 붙어 버렸다 — 갈라 준다.
    return f"Briskly but softly — the line lands within {float(sec):.1f} seconds. "


def _voice_clause(who):
    """그 화자의 «목소리» 지시 — `brand/acting-map.json` `personas.voiceEn` 이 정본.

    🔴 **여태 목소리 지시가 한 줄도 없었다** (2026-09-23 사장님 지적). `--sound on` 으로
       구우면 Kling 이 제 음성을 만드는데, 프롬프트는 **입 모양만** 말하고 있었다.
       그러면 대사에 「!」가 붙고 장면이 감정적일 때 모델이 **비명 쪽으로** 간다 —
       사장님 말 그대로 「쪼금 찢어지는 고함」이다.
    🔴 컷마다 손으로 적게 하지 않는다 — 화자에서 파생한다(삽질방지 ⑬ · ADR-0018).
    """
    try:
        _am = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
                           "brand", "acting-map.json")
        with open(_am, encoding="utf-8") as _f:
            _m = json.load(_f)
        v = ((_m.get("personas") or {}).get("voiceEn") or {}).get(str(who or "").strip())
    except Exception:
        v = None
    return (str(v).strip() + " ") if v else ""


def _calm_line(t):
    """Kling 에 주는 줄에서 **느낌표를 뺀다** (2026-09-23 사장님 택1).

    🔴 「!」가 모델을 **고함 쪽으로 민다** — 사장님 「쪼금 찢어지는 고함처럼 들린다」의
       한 원인이다. 자막·TTS 는 그대로 「!」를 쓴다(화면에서는 그 세기가 맞다). 여기서만
       뺀다 — 모델은 문장부호를 **연기 지시로** 읽기 때문이다.
    """
    t = str(t or "").replace("!", "")
    t = _re2.sub(r"\s+([\"\u201d\u2019])", r"\1", t).strip()
    if t and t[-1] not in ".?\"\u201d\u2019":
        t += "."
    return t


def _say_clause(lines, sec=None, who=None):
    """대사 줄 → 프롬프트 조각. 없으면 빈 문자열이라 옛 프롬프트와 바이트가 같다."""
    if isinstance(lines, str):
        lines = [lines] if lines else []
    lines = [_calm_line(l) for l in (lines or []) if l]
    lines = [l for l in lines if l]
    if not lines:
        return ""
    _pace = _pace_clause(sec) + _voice_clause(who)
    _syl = _syllable_clause(lines)
    if len(lines) == 1:
        return f'Korean line: "{lines[0]}" — mouth those syllables, then stop. {_syl}{_pace}'
    _body = ", then a one-beat pause with the lips together, then ".join(
        f'"{l}"' for l in lines)
    return (f"Korean lines in this order: {_body} — mouth those syllables in that order, then "
            "stop. The mouth keeps moving through every one of those lines; it does not stay "
            f"closed after the first. {_syl}{_pace}")


def _spoken_line(c):
    """그 컷에서 **소리 내어 말하는** 줄 전부 — 온전한 인용이고 `voWho` 가 화자를 적은 줄만.

    🔴 이름은 단수로 뒀다 — 부르는 쪽이 둘이고 돌려준 값을 읽는 건 `_say_clause` 뿐이다.
       돌려주는 것은 **목록**이다. 빈 목록이면 대사 컷이 아니다.
    """
    _ls = [str(x).strip() if isinstance(x, str) else str((x or {}).get("text", "")).strip()
           for x in (c.get("vo") or [])]
    _who = c.get("voWho") if isinstance(c.get("voWho"), list) else []
    return [_t.strip('"\u201c\u201d\u300c\u300d')
            for _i, _t in enumerate(_ls)
            if _i < len(_who) and str(_who[_i] or "").strip() and _VOWHO_QUOTED.match(_t)]


PERSON = (
    # 🔴 **여기서 33자를 줄였다** (2026-09-23) — 목소리 지시(`_voice_clause`)를 넣을 자리를
    #    만들려고 같은 뜻의 군더더기를 걷었다. 「이 샷의 요점」은 바로 다음 문장이 이미 말한다.
    "ONLY the following moves. {who}'s mouth opens and closes with the syllables, in small "
    "natural shapes. {say}{shift} {body_rule} "
    # 🔴 «다른 입은 닫는다»를 명시한다 (2026-08-28 사용자 실측 「아이가 말하는 장면에서
    #    엄마 입모양이 움직여 — 아이 입만 움직여야해」). «{who}의 입만»이라고 써도 Kling 은
    #    프레임에 얼굴이 둘이면 둘 다 움직였다 — 허용만 쓰고 금지를 안 쓰면 안 지킨다.
    "🔴 Every OTHER person in the frame keeps their mouth COMPLETELY CLOSED for the entire "
    "5 seconds — they are listening, not speaking; their lips never part, not even once. "
    # 🔴 **«웃지 마라»가 클립 쪽에만 없었다** (2026-09-01 실측 · K76). `scene-prompt.py` 는
    #    끝 그림 프롬프트에 「NOBODY gets a pleasant default smile」을 이미 박아 뒀는데
    #    클립 프롬프트에는 한 줄도 없었다. 파생된 `shift` 는 감정이 «전개»면
    #    「표정은 거의 그대로다」라고만 말하고, 그 빈자리를 Kling 이 **미소로 채웠다** —
    #    ADR-0035 가 「지시가 없는 자리에 모델은 흐뭇하게 웃는다」고 적은 그대로다.
    #    실측: 깜깜한방 컷2 에서 「엄마는 아무것도 없대」가 나가는 동안 밀리가
    #    **눈을 감고 활짝 웃었다.** 이 편의 핵심이 «엄마 말이 안 닿는다»인데 웃으면 닿아 보인다.
    #    🔴 정지 그림으로는 안 보인다 — 시작·끝 두 장은 안 웃는다. 웃음은 **그 사이**에 있다
    #    (make-reel 삽질방지 ⑨: 표정은 정지 그림으로 판정할 수 없다).
    "🔴 NO face gains a smile that is not written above. If a person's expression is not "
    "described as smiling, they must NOT smile, grin, or close their eyes in a happy squint "
    "at ANY point in the clip — not for a single frame, not while the mouth is speaking, and "
    "not at the end. A neutral or worried face stays neutral or worried the whole way through."
)

# 🔴 어른이 «조각»(팔·손만)으로 잡힌 컷에서만 얹는다 — 얼굴이 멀쩡히 보이는 편(3d 정면
#    투샷 등)에 이 절이 가면 «조각이어야 한다»는 전제가 틀려서 모델이 헛돈다.
ADULT_FRAGMENT = (
    " 🔴 Any adult in this frame stays a FRAGMENT — whatever part of them the first frame shows "
    "(an arm, a hand, a shoulder) is all that may ever be visible. Their face, head and torso "
    "must never come into frame, not even partly, not at the end."
)

# 🔴 **화풍 잠금** (2026-08-28 사용자 실측 「영상 화풍이 달라져」· ADR-0129).
#    시작·끝 그림이 같은 화풍이어도 Kling 은 중간에서 질감을 «업그레이드»하려 든다 —
#    특히 flat 을 3D 렌더로. 그림 프롬프트의 화풍 앵커(scene-prompt.py)와 같은 역할을
#    클립 프롬프트에도 둔다. meta.cast 에서 파생한다(ADR-0118 화풍 4종).
STYLE_HOLD = {
    "flat": ("🔴 STYLE LOCK — every frame stays in the exact soft FLAT 2D vector-cartoon "
             "style of the first frame: flat color fills, minimal tone-on-tone shading, no 3D "
             "volume, no CGI render, no realistic lighting or texture. The drawing style must "
             "not change or 'improve' mid-clip."),
    "3d":   ("🔴 STYLE LOCK — every frame stays in the exact soft 3D rendered cartoon style "
             "of the first frame: rounded 3D forms, soft global illumination. It must never "
             "flatten into 2D line art and never become photoreal."),
    "paint": ("🔴 STYLE LOCK — every frame stays in the exact painterly storybook style of "
              "the first frame: soft brush textures, watercolor-like edges. It must never "
              "become a 3D render or flat vector art."),
    "2d":   ("🔴 STYLE LOCK — every frame stays in the exact flat 2D cartoon style of the "
             "first frame. It must never become a 3D render."),
}

# 🔴 **인서트 컷은 입이 없다** (2026-08-28 실측 · ADR-0129). 컷3(`shot:"insert"`,
#    face 없음)은 발 클로즈업인데 PERSON 템플릿이 «입이 열리고 닫힌다»를 요구했다 —
#    프레임에 입이 없으니 Kling 이 **카메라를 넓혀 얼굴을 만들어 넣었다**(아이 상반신이
#    들어와 시작 그림과 다른 컷이 됐다). 화자는 화면 밖이다: 손·사물만 움직인다.
INSERT = (
    "🔴 This is an INSERT shot — a close-up of hands/feet/objects. NOBODY SPEAKS ON SCREEN and "
    "NO FACE is visible: the camera must NOT widen, pull back or tilt up, and no head, face or "
    "torso may enter the frame at any point. ONLY the following happens: {motion_en} "
    "Everything else — the framing, the floor, the background and every other object — stays "
    "perfectly still."
)

# 🔴 PERSON 의 «몸» 규칙도 같이 갈린다 — 위 POSE_HOLD/TRAVEL 과 짝이다.
#    옛 문장(「몇 픽셀 + 눈 한 번」)은 `motion` 이 없는 컷에서만 맞다.
BODY_HOLD = ("Her shoulders may shift by a few pixels and she may blink once; nothing else "
             "about her body changes.")
BODY_TRAVEL = ("Her body carries out the movement in the director's note below, travelling from "
               "the first frame's pose to the last frame's pose; apart from that movement and "
               "one blink, nothing else about her changes.")

PROP = (
    "ONLY the drawn cartoon face on the {who} animates: the painted mouth opens and closes "
    "repeatedly as if speaking, and the eyes blink shut and open once. {shift} "
    "🔴 The object itself does not move — it does not rotate, tilt, slide, sway, grow or "
    "breathe, and it stays on exactly the same spot. Its drawn arms keep the same overall "
    "gesture; only the fingers may flex slightly. The room, the furniture and every other "
    "object behind it stay perfectly still."
)


# ── 🔴 Kling 3.0 프롬프트 상한 (2026-09-14 실측 · 물먹고싶어 편) ─────────────────────
# Higgsfield 가 사유 없이 `status: failed` 만 준 작업 여덟(09-08 넷 · 09-14 셋 + 1)을 프롬프트
# 길이로 줄 세우니 **2484자 이하는 전부 completed, 2517자 이상은 전부 failed** 였다(코드포인트).
# 실패는 환불되지만 각 20분씩 기다렸고, 09-08 의 넷은 아무도 원인을 못 찾은 채 넘어갔다.
# 👉 상한은 2500 으로 두고 여유 20 을 뺀다. 넘으면 «뜻이 같은 것»만 순서대로 뗀다:
#    ① 같은 문장을 가진 배우 줄을 하나로 합친다 (엄마·아빠가 «잠든 채 그대로»인 편)
#    ② 한국어 카메라 노트를 뗀다 — CAM_EN 이 같은 움직임을 이미 영어로 말한다
#    ③ 조명 한 줄을 뗀다 — 시작 그림이 이미 그 빛을 들고 있다
#    그래도 넘으면 **굽기 전에** 죽는다 — 어느 컷의 어느 칸이 긴지 찍어 준다(0원).
# 🔴 프롬프트 «본문»(자세 잠금·입 규칙·웃지 마라)은 절대 안 줄인다 — 실측으로 얻은 금지들이다.
KLING_PROMPT_MAX = 2500
KLING_PROMPT_MARGIN = 20


def merge_same_shift(lines):
    """`name: text` 줄 중 text 가 같은 것을 «A and B: text» 로 합친다 — 뜻은 그대로, 길이만 준다."""
    out, seen = [], {}
    for l in lines:
        m = _re.match(r"^(.+?):\s*(.+)$", l)
        if not m:
            out.append(l); continue
        name, text = m.group(1).strip(), m.group(2).strip()
        if text in seen:
            i = seen[text]
            out[i] = (out[i][0] + [name], text)
        else:
            seen[text] = len(out)
            out.append(([name], text))
    res = []
    for item in out:
        if isinstance(item, tuple):
            names, text = item
            res.append(f"{' and '.join(names)}: {text}")
        else:
            res.append(item)
    return res


# 화자 키(acting-map `voices`) → 화면에 선 배우 이름. `face` 사전의 키와 맞춘다.
SPEAKER_KO = {"parent": "엄마", "dad": "아빠", "child": "밀리", "sibling": "토리",
               "teacher": "선생님"}
# 아이 배우는 브랜드 고정 «밀리»다 — `meta.casting` 은 **상대역 어른**이라
# (실측: 두 편 다 casting="엄마") 거기서 읽으면 인용 컷 입이 어른에게 간다.
KID = "밀리"


def is_inner_voice(cut):
    """이 컷의 자막이 «속마음»인가 — 입이 하나도 안 움직여야 하는 컷.

    🔴 사용자 지시 (2026-09-05): 「엄마 속마음 얘기할 때는 영상 구울 때 **엄마가 입 안
       움직여야 해** — 대사가 없는 거야, 속마음이니까」
    🔴 왜 지금까지 틀렸나: `mouth_owner()` 는 **항상 누군가를 고른다**. 「아무도 말 안 함」
       이라는 갈래가 없어서, 부모 화자 편의 내레이션 컷마다 엄마 입이 움직였다.
       화자 축(ADR-0033)은 «누구 목소리인가»를 정하지 화면의 입까지는 안 정했다.
    판정은 둘뿐이다 — 대본이 이미 들고 있는 사실만 쓴다:
      · `voWho` 가 있으면 그 사람이 **실제로 말한** 것이다 (ADR-0169)
      · 🔴 자막이 **전부 인용일 때만** 실제로 한 말이다 (2026-09-05 · ADR-0325)

    🔴 **이 함수가 이 판정의 유일한 자리다** (2026-09-08 · ADR-0353). ADR-0325 가
       「서술 옆의 인용은 생각이다」로 고칠 때 `check-clip-prompts.py` 의 사본만 고쳤고
       여기는 옛 규칙(따옴표가 하나라도 있으면 대사)으로 남았다. 두 판정이 갈렸는데도
       **아무것도 안 터졌다** — 그 컷이 `still` 이라 클립 프롬프트 관문이 통째로
       건너뛰고 있었기 때문이다(정지 컷은 클립을 안 사므로 볼 이유가 없었다).
       ADR-0352 로 그 컷을 클립으로 돌리자 그제야 관문이 돌았고 어긋남이 드러났다.
       👉 검사기는 이제 이 함수를 **불러 쓴다.** 사본을 만들지 마라.
    """
    if cut.get("voWho"):
        return False
    lines = [l for l in (cut.get("vo") or []) if str(l).strip()]
    if not lines:
        return True                      # 무대사 컷 — 말할 자막이 없다
    return not all('"' in str(l) for l in lines)


def mouth_owner(cut, meta, names):
    """이 컷에서 **입이 움직이는 사람**. `names` 는 `cuts[].face` 의 키(화면에 선 사람).

    🔴 **입의 주인은 «들리는 말»의 주인이다** (2026-08-28 · ADR-0129 §3). 실측 사고:
    밀리가 말하는 컷에서 엄마 입이 움직였다(사용자 「아이 입만 움직여야해」) — `face`
    사전의 첫 키가 어른이면 who 가 어른으로 잡혔다.

    🔴 그 판정이 «따옴표 = 아이»였다. 아이 화자 편에도 **엄마가 실제로 한 말**이 있다
    (「"거실에서 뛰면 안 돼!"」 · 2026-09-02). 거기에 옛 규칙을 대면 **소리는 엄마인데
    화면은 아이 입**이 된다 — ADR-0129 §3 이 잡으려던 그 병의 거울상이다.
    👉 대본이 줄 화자를 적어 뒀으면(`voWho` · ADR-0169) 그게 이긴다. 같은 사실을
    같은 출처에서 읽는다.

    🔴 한 컷에 화자가 둘이면 **먼저 들리는 쪽**이 입을 든다. 클립은 컷당 하나이고
    입도 하나뿐이라 고를 수밖에 없다 — 두 입을 다 움직이면 ADR-0129 §3 의 금지
    («다른 사람 입은 완전히 닫힌다»)가 무너진다. 둘 다 연기시키려면 **컷을 나눈다**
    (ADR-0169 D2 와 같은 처방).

    🔴 **«화면에 선 사람»은 `face` 가 아니라 `who` 다** (2026-09-24 실측 · 아래 사고).
    `voWho` 가 이긴다는 규칙은 맞게 적혀 있었는데, 그 사람이 화면에 있나를 **`face` 의
    키**로 봤다. `face` 는 «감정을 연기하는 사람»이라 **화면에 선 사람의 부분집합**이다 —
    EP.21 컷2 는 `who: ["엄마","밀리"]` 인데 `face` 에 밀리만 있어서, 엄마 대사인
    「"피도 안 나는데?"」에 **밀리 입이 잡혔다.** 사장님이 잡은 두 건(EP.21 컷2 에 없는
    말 「도나」· EP.19 컷2 엄마 입 안 맞음)이 여기서 났다. 규칙이 틀린 게 아니라
    **명단을 엉뚱한 칸에서 읽었다.**
    👉 명단은 `who` 를 먼저 보고, 없으면 종전대로 `names`(=`face`) 로 떨어진다.
       «화면에 없는 사람은 못 든다»(테스트 ④)는 그대로 산다.
    """
    who = names[0] if names else ((meta or {}).get("casting") or KID)
    if '"' in " ".join(cut.get("vo") or []) and KID in names:
        who = KID
    _roster = [str(x).strip() for x in (cut.get("who") or []) if str(x).strip()] or list(names)
    for w in (cut.get("voWho") or []):
        nm = SPEAKER_KO.get(str(w or "").strip())
        if nm and nm in _roster:
            return nm
    return who


def _speaking_window(group_cuts, d, meta, first_n):
    """묶음 안에 «말하는 컷»이 딱 하나 있으면 그 구간을 돌려준다. 아니면 None.

    🔴 **하나일 때만** 창을 연다. 둘 이상이면 한 문장으로 못 적고, 둘 다 열어 주면
       「누구 입이 언제」가 흐려져 ADR-0129 §3(다른 입은 닫는다)이 무너진다.
       그때는 None 을 돌려 옛 갈래로 가고, 묶음을 쪼개는 건 감독이 판단한다.
    🔴 첫 컷이 말하는 컷이면 창을 안 연다 — 그건 PERSON 이 이미 맞게 잠근다.
    """
    ns = [int(x) for x in re.split(r"[,\s]+", str(group_cuts or "").strip()) if x]
    if len(ns) < 2:
        return None
    by = {c.get("n"): c for c in (d.get("cuts") or [])}
    seq = [by[x] for x in ns if x in by]
    if len(seq) != len(ns):
        return None
    talk = [i for i, c in enumerate(seq) if not is_inner_voice(c)]
    if len(talk) != 1 or talk[0] == 0:
        return None
    i = talk[0]
    off = sum(float(seq[j].get("sec") or 0) for j in range(i))
    dur = float(seq[i].get("sec") or 0)
    c = seq[i]
    f = c.get("face")
    names = list(f) if isinstance(f, dict) else []
    return {"speaker": mouth_owner(c, meta, names), "cut": c.get("n"),
            "a": f"{off:.1f}s", "b": f"{off + dur:.1f}s"}


# ── ⛔ Veo 갈래 — 폐기 (2026-09-20 신설 · **같은 날 폐기** · ADR-0008 복원) ──────────
# 🔴 사장님 지시 「항상 폰에서도 kling」. 아래는 **부를 수 없다** — `--veo` 가 거부한다.
#    지우지 않는 이유는 되살릴 때 이 값을 다시 치지 않기 위해서다.
# 🔴 **모델이 바뀌면 프롬프트 «모양»도 바뀐다** (CLAUDE.md). 위 Kling 용 2,900자를 Veo 에
#    그대로 주면 카메라·입 지시가 통째로 무시된다 — Veo 는 ①카메라 ②인물이 자리를 뜨는지
#    ③입이 열리는지를 **맨 앞 세 문장**에서 읽는다. 그래서 그 셋을 앞에 세운다.
# 🔴 **대사 원문을 따옴표로 넣지 않는다** (2026-09-20 실측 · 두 번 데였다):
#    ⓐ 「third-party content」 가드레일이 통째로 거절한다(밥먹다일어나 컷1 · 두 번 재시도해도
#       같았고, 같은 그림에 짧은 프롬프트를 주면 통과했다 — **그림이 아니라 따옴표가 문제였다**)
#    ⓑ 통과해도 **화면에 자막으로 구워 버린다**(오분만 컷1 에 「멁히후에?」 같은 깨진 한글이
#       박혀 나왔다. 프롬프트 맨 끝에 「no text, no subtitles」를 이미 적어 뒀는데도 그랬다).
#    → 음절 수만 준다. 입이 그 박자로 움직이면 된다. 완전 매핑은 어차피 오디오 구동 립싱크뿐이다.
VEO_EN = {"엄마": "the mother", "밀리": "the little girl", "아빠": "the father",
          "선생님": "the teacher"}
VEO_ROLE = {"parent": "엄마", "child": "밀리", "dad": "아빠"}


def _veo_en(name):
    return VEO_EN.get(name, name)


def _veo_cam(cam):
    move = (cam or {}).get("move", "static")
    if move == "static":
        return ("The camera is completely locked off for the whole shot: no pan, no tilt, "
                "no zoom, no dolly, no handheld drift and no shake.")
    if move in ("dolly-in", "push-in", "zoom-in"):
        return ("The camera pushes in slowly and steadily, one single continuous move in one "
                "direction, and it never pulls back, never pans and never shakes.")
    if move in ("dolly-out", "pull-back", "zoom-out"):
        return ("The camera pulls back slowly and steadily, one single continuous move in one "
                "direction, and it never pushes in again, never pans and never shakes.")
    return ("The camera holds a single steady framing for the whole shot with no pan, no zoom "
            "and no shake.")


def _veo_mouth(cut):
    who = cut.get("voWho") or []
    vo = cut.get("vo") or []
    speakers = [VEO_ROLE.get(w, w) for w in who]
    if speakers and vo:
        counts = [sum(1 for ch in v if "\uac00" <= ch <= "\ud7a3") for v in vo]
        counts = [n for n in counts if n]
        beat = ", then a short pause, then ".join(f"{n} short syllables" for n in counts) \
            if len(counts) > 1 else f"{counts[0] if counts else 7} short syllables"
        return (f"Only {_veo_en(speakers[0])} speaks: her mouth opens and closes in small natural "
                f"shapes, mouthing {beat}, and then stopping — and everyone else in the frame keeps "
                f"their lips completely closed the whole time.")
    return ("Nobody in this shot speaks: every mouth in the frame stays completely closed and the "
            "lips never part, not once, for the entire shot — this is an inner thought, not dialogue.")


def veo_prompt(cut):
    parts = [_veo_cam(cut.get("cam")),
             "Nobody and nothing enters or leaves the frame: no new person, no new object, and "
             "nothing that is outside the first frame comes into it.",
             _veo_mouth(cut),
             "The shot starts exactly at the given first frame and moves once, smoothly, in one "
             "direction — never performing the action twice, never reversing it and never returning "
             "to the opening pose.",
             "STYLE LOCK: every frame stays in the exact soft 3D rendered cartoon style of the first "
             "frame — rounded 3D forms, soft global illumination. It never flattens into 2D line art "
             "and never becomes photoreal. The room, framing, camera distance, clothes, hair and "
             "light stay identical throughout.",
             # 🔴 Veo 는 «남는 초»를 정지로 채운다 — trim-clips 이 살릴 창을 못 찾으면 다시 굽는
             #    값이 그대로 나간다. 그래서 «끝까지 움직인다»를 프롬프트에 박는다.
             "The movement runs continuously from the first frame to the very last frame: the shot "
             "never settles, never pauses and never holds still, and it is still moving when the "
             "clip ends.",
             "Nobody looks at the camera. No face gains a smile that is not described below: a "
             "neutral or worried face stays neutral or worried the whole way through."]
    if cut.get("motion"):
        parts.append("Director's note (Korean, follow it exactly): " + cut["motion"])
    shift = cut.get("faceShift") or {}
    for who, note in (cut.get("face") or {}).items():
        line = f"{_veo_en(who)} ({who}) — {note}"
        if who in shift:
            line += f" / 컷이 끝날 때: {shift[who]}"
        parts.append(line)
    if cut.get("light"):
        parts.append("Lighting (Korean, follow it): " + cut["light"])
    parts.append("Do not draw any text, letters, numbers, captions, subtitles, speech bubbles, "
                 "logos or watermarks anywhere in the frame. No cartoon speed lines or sweat drops.")
    return " ".join(parts)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    ap.add_argument("--group-cuts", default="",
                    help="이 컷이 속한 묶음의 컷 번호 전부 (예: \"1 2 3\"). "
                         "묶음 안에 말하는 구간이 있으면 잠금을 «구간»으로 바꾼다")
    ap.add_argument("--reserve", type=int, default=0,
                    help="호출자가 뒤에 더 붙일 글자 수 — 그만큼 상한을 당겨 잰다(탐침의 대사 줄)")
    # 🔴 **상한은 Kling 의 것이다 — 다른 모델로 구우면 그 모델의 값을 말한다**
    #    (2026-09-24 신설). 이름부터 `KLING_PROMPT_MAX` 인데 그 값이 **모든 호출자**에게
    #    걸려 있었다. 대사 컷을 `wan2_7` 로 굽기 시작하자(ADR-0534 · `gen-say-clips.py`)
    #    멀쩡한 컷 둘이 「2556자 > 상한 2480」으로 막혔다 — Wan 은 오늘 3,231자짜리를
    #    여러 번 받아 구웠는데도. 🔺 Wan 의 **문서화된** 상한은 모른다. 실측으로 3,231자가
    #    되는 것만 안다 — 그래서 기본값은 건드리지 않고, 아는 쪽이 말하게 한다.
    ap.add_argument("--prompt-max", type=int, default=KLING_PROMPT_MAX,
                    help=f"이 모델의 프롬프트 상한 (기본 {KLING_PROMPT_MAX} = Kling 3.0). "
                         f"다른 모델로 구우면 그 값을 넘긴다")
    ap.add_argument("--veo", action="store_true",
                    help="⛔ 폐기 — Veo 로는 클립을 굽지 않는다 (2026-09-20 · ADR-0008 복원). "
                         "붙이면 거부한다")
    a = ap.parse_args()
    folder = a.folder.rstrip("/")

    # ⛔ Veo 갈래 폐기 (2026-09-20 사장님 지시 · ADR-0008 복원)
    #    「veo 는 폰으로 할 때도 비싸니까 안 쓰고 항상 폰에서도 kling 을 쓰도록」
    #    클립의 길은 Kling 하나다 — `gen-clips.sh`. 조립 코드는 아래에 남겨 두지만
    #    부를 수 없다(되살리려면 ADR 로 뒤집는다).
    if a.veo:
        sys.stderr.write(
            "⛔ --veo 는 폐기됐습니다 — 클립은 **항상 Kling** 입니다 (2026-09-20 사장님 지시).\n"
            "   ./scripts/gen-clips.sh output/drafts/{슬러그}\n"
            "   원격에서 higgsfield 가 안 열리면 Veo 로 새지 말고 토큰을 받아 오세요"
            " (docs/USER-TASKS.md P3).\n")
        raise SystemExit(1)

    if False:  # ← 위 거부가 먼저 선다. 본문은 기록으로 남긴다
        d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
        planp = os.path.join(folder, "clips", ".clip-plan.json")
        durs = {}
        if os.path.exists(planp):
            durs = {c["n"]: c["dur"] for c in json.load(open(planp, encoding="utf-8"))["cuts"]}
        out = []
        for c in (d.get("cuts") or []):
            n = c.get("n")
            if c.get("kind") != "scene" or c.get("rcard"):
                continue
            if a.cut is not None and n != a.cut:
                continue
            need = durs.get(n, 4)
            # Veo 3.1 은 4·6·8초만 받는다 — 필요한 초를 덮는 제일 짧은 것
            veo_sec = 4 if need <= 4 else (6 if need <= 6 else 8)
            out.append({"n": n, "need": need, "veo": veo_sec, "prompt": veo_prompt(c)})
        if a.cut is None:
            os.makedirs(os.path.join(folder, "clips"), exist_ok=True)
            with open(os.path.join(folder, "clips", ".veo-prompts.json"), "w",
                      encoding="utf-8") as fh:
                json.dump(out, fh, ensure_ascii=False, indent=1)
        for o in out:
            print(f"# 컷{o['n']} · 필요 {o['need']}초 → Veo {o['veo']}초")
            print(o["prompt"])
        return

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
        who = mouth_owner(c, meta, names)
        # 🔴 **K3 — 속마음 컷은 아무도 입을 안 움직인다** (2026-09-05 신설 · ADR-0320)
        _inner = is_inner_voice(c) and not is_prop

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
        # 🔴 **문서 전체 검색이 아니라 «한 문장 안»에서 찾는다** (2026-09-02 실측).
        #    옛 판은 `"얼굴" in _sc and ("없다" in _sc …)` 였다 — 낱말이 **문서 어디든**
        #    있기만 하면 걸린다. 그래서 「**얼굴**이 화면 세로 25~50% 안에 오도록 크게
        #    잡는다」와 「화면에 두 사람 말고 아무도 **없다**」가 각각 다른 문장에 있는 컷이
        #    «어른은 조각» 으로 판정됐고, 프롬프트가 **자기와 싸웠다**:
        #      「Any adult stays a FRAGMENT … face must never come into frame」
        #      ↔ 감독 노트 「엄마가 밀리 쪽으로 고개를 돌린 채 굳는다」
        #    🔴 Kling 이 그 컷에서 **두 번 연속 failed** 로 떨어졌다. 사유를 API 가 안 줘서
        #    프롬프트를 눈으로 읽고서야 찾았다 — `check-prompts` 의 P8 은 **장면** 프롬프트만
        #    보고 **클립** 프롬프트는 아무도 안 본다.
        #    👉 두 낱말이 같은 문장 안에서 가까이 있을 때만 조각으로 본다.
        # 🔴 **대본이 그 어른의 «표정»을 지시했으면 조각이 아니다** (2026-09-08 · ADR-0354).
        #    낱말 인접으로 뜻을 추측하는 이 규칙이 **세 번째로** 뒤집혔다. 이번 자리는
        #    「얼굴 앞에 아무것도 없다」 — 손이 얼굴을 **가리지 않는다**는 뜻인데
        #    「얼굴이 안 보인다」로 읽혔다. Kling 은 사유 없이 failed 를 줬고, 프롬프트를
        #    눈으로 읽고서야 찾았다(7크레딧).
        #    👉 추측을 **구조로 막는다**: `cuts[].face` 에 어른이 있으면 그 어른의 얼굴은
        #    화면에 있어야 한다 — 없는 얼굴로는 표정을 연기할 수 없다. 대본이 스스로
        #    말한 사실이라 문장을 어떻게 쓰든 안 흔들린다.
        #    🔴 원래 뜻은 살아 있다: 아이가 주인공이고 어른이 팔·어깨로만 걸치는 컷은
        #    `face` 에 아이만 적히므로 그대로 조각으로 잠긴다.
        _ADULTS = ("엄마", "아빠", "MOTHER", "FATHER", "mother", "father")
        _face_adult = any(any(a in str(k) for a in _ADULTS)
                          for k in (c.get("face") or {}))
        _frag = (bool(re.search(r"얼굴[^.。\n]{0,20}?(없다|밖이다)", _sc))
                 and not _face_adult)
        if _frag:
            shift = " ".join(l for l in _lines
                             if not any(w in l for w in ("MOTHER", "FATHER", "엄마", "아빠")))

        # ① 같은 문장을 가진 배우 줄은 하나로 (상한 사다리 ① · 항상 · 뜻 불변)
        shift = " ".join(merge_same_shift([l.strip() for l in shift.split("\n") if l.strip()])) \
            if "\n" in shift else " ".join(merge_same_shift(
                [l for l in _lines if not _frag or not any(
                    w in l for w in ("MOTHER", "FATHER", "엄마", "아빠"))]))

        # 🔴 인서트 판정: 대본이 `shot:"insert"` 라고 했고 얼굴이 없다 — 둘 다여야 한다
        #    (얼굴이 있는 인서트는 «손 클로즈업 + 표정»이라 사람 갈래가 맞다).
        _insert = str(c.get("shot") or "") == "insert" and not names
        if _insert:
            # 🔴 얼굴 파생(shift)은 인서트에서 **통째로 버린다** — 「눈동자만 움직인다」가
            #    «얼굴이 없다»와 정면으로 싸운다(모순된 지시는 모델이 얼굴 쪽을 택한다).
            #    움직임의 권위는 대본 `motion` 이고, 그건 아래에서 한 번 더 얹힌다.
            body = INSERT.format(motion_en="the hands and objects complete the small action "
                                           "described in the director's note below")
            _kw_seen = {"say": ""}
        else:
            _win = _speaking_window(a.group_cuts, d, meta, n) if not is_prop else None
            if _win:
                _sc = next((x for x in d["cuts"] if x.get("n") == _win.get("cut")), None)
                _say = _say_clause(_spoken_line(_sc) if _sc else "",
                                   sum(_sc.get("voSec") or []) if _sc else 0,
                                   (_sc.get("voWho") or [None])[0] if _sc else None)
                _kw_seen = {"say": _say}
                body = INNER_WINDOW.format(
                    shift=shift, speaker=_win["speaker"], say=_say,
                    win_a=_win["a"], win_b=_win["b"],
                    body_rule=(BODY_TRAVEL if str(c.get("motion") or "").strip() else BODY_HOLD))
            else:
                _tpl = PROP if is_prop else (INNER if _inner else PERSON)
                _kw = dict(who=who, shift=shift,
                           body_rule=(BODY_TRAVEL if str(c.get("motion") or "").strip() else BODY_HOLD))
                if _tpl is PERSON:
                    _kw["say"] = _say_clause(_spoken_line(c), sum(c.get("voSec") or []),
                                             (c.get("voWho") or [None])[0])
                _kw_seen = {"say": _kw.get("say", "")}
                body = _tpl.format(**_kw)
        if _frag and not is_prop and not _insert:
            body += ADULT_FRAGMENT
        _style = STYLE_HOLD.get(str(meta.get("cast") or ""), "")
        # 대본의 `motion` 을 마지막에 한 번 더 얹는다 — 작가가 쓴 말이 최종 권위다
        motion = str(c.get("motion") or "").strip()
        # 🔴 **마지막 컷은 «표정»으로 끝난다** (2026-09-22 사장님 지시).
        #    「사진을 클립으로 구울 때 표정이 제일 중요하다. 특히 **마지막 사진 클립이
        #    표정으로 줌인되면서 상황을 끝내야 한다**」. 그 전까지는 사건이 화면을 끌지만
        #    마지막 몇 초는 **얼굴 하나**가 편을 닫는다 — 부모가 가져가는 게 사건이 아니라
        #    「아이가 그때 이런 얼굴이었구나」이기 때문이다(ADR-0342 가 시트콤을 되돌린
        #    그 판정과 같은 축이다: 웃음이 아니라 «내 아이를 읽게 되는 자리»가 남는다).
        #    🔴 지시로 두면 샌다 — 편마다 손으로 적게 하지 않고 **마지막 장면 컷에 기계가**
        #    붙인다. 대본이 `cuts[].endOnFace: false` 를 적으면 그 편만 빠진다.
        _scene_cuts = [x for x in (d.get("cuts") or [])
                       if x.get("kind") == "scene" and not x.get("rcard")]
        _is_last = bool(_scene_cuts) and _scene_cuts[-1].get("n") == c.get("n")
        _end_face = ""
        if _is_last and c.get("endOnFace") is not False and not is_prop:
            # 🔴 **짧아야 한다.** 첫 판은 480자였는데 그게 컷5 를 Kling 상한(2480자) 밖으로
            #    밀어내서 **그 컷이 통째로 빠졌다** — 마지막을 얼굴로 닫으라는 줄이 마지막
            #    컷을 없앤 것이다(2026-09-22 실측). 프롬프트는 예산이 있는 칸이라
            #    **한 줄을 넣으면 어딘가 한 줄이 빠진다.**
            _end_face = (
                " \U0001F534 LAST SHOT — it ends on the face: move steadily closer until the "
                "face fills the frame, the expression deepening, and rest the final second on "
                "the eyes. Never pull back or end wide.")
        # 🔴 «표류 금지»는 늘 붙고, «자세»는 `motion` 유무로 갈린다 (2026-09-01 · K73 후속)
        # 🔴 촬영 문법(ADR-0344): `cam.move` 가 있으면 잠금 첫 문장만 카메라 문장으로 바꾼다.
        #    나머지 잠금 조항은 그대로다. 필드가 없으면 이 줄은 옛 문장과 바이트 단위로 같다.
        _light = str(c.get("light") or "").strip()

        def _assemble(with_note, with_light):
            _cs = cam_sentence(c, folder)
            if not with_note:
                _cs = _re.sub(r"Camera note \(Korean, follow it\): .*?(?= $|$)", "", _cs).rstrip() + " "
            _common = POSE_COMMON.replace(CAM_EN["static"], _cs, 1)
            # 🔴 v2 직접 말하기 — 이 컷만 카메라를 본다 (ADR-0629). 그림 쪽
            #    (`scene-prompt.apply_gaze`)과 **한 깃발**을 읽는다.
            if c.get("gazeCamera"):
                if CLIP_GAZE_BAN not in _common:
                    sys.exit(f"❌ 컷{c.get('n')}: gazeCamera 가 켜져 있는데 클립 프롬프트에 "
                             f"시선 금지문이 없다 — 바꿔 끼울 자리가 사라졌다 (ADR-0629)")
                _common = _common.replace(CLIP_GAZE_BAN, CLIP_GAZE_CAMERA, 1)
            if c.get("flashback") is True:
                _common = FLASHBACK_EN + _common
            _pose = _common + (POSE_TRAVEL if motion else POSE_HOLD)
            o = f"{_pose} {_style} {body}" if _style else f"{_pose} {body}"
            if motion:
                o += f" Director's note (Korean, follow it): {motion}"
            # 🔴 편을 닫는 얼굴은 **맨 끝**에 둔다 — 앞에 두면 긴 브리프에서 묻힌다
            #    (LESSONS 「뒤쪽 지시가 앞쪽에 묻힌다」의 뒤집은 쪽이다: 마지막 줄이 제일 세다).
            o += _end_face
            if _light and with_light:
                o += f" Lighting for this shot (Korean, follow it): {_light}"
            return o

        budget = a.prompt_max - KLING_PROMPT_MARGIN - max(0, a.reserve)
        out = _assemble(True, True)
        trimmed = []
        if len(out) > budget:
            out = _assemble(False, True); trimmed.append("카메라 노트")
        if len(out) > budget:
            out = _assemble(False, False); trimmed.append("조명 줄")
        # 🔴 사다리 셋째 칸 — **대사 줄이 있으면 얼굴 전환(`shift`)을 뗀다** (2026-09-16).
        #    대사 원문이 들어오면서 상한이 다시 빠듯해졌다. 뗄 순서는 «뜻이 겹치는 것»부터인데,
        #    이 컷의 값은 «그 음절로 움직이는 입»이고 전환은 그 위의 장식이다. 표정이 통째로
        #    사라지지는 않는다 — 시작·끝 그림이 표정을 이미 들고 있다(ADR-0019).
        if len(out) > budget and "say" in _kw_seen and _kw_seen["say"]:
            body = body.replace(shift, "", 1) if shift and shift in body else body
            out = _assemble(False, False); trimmed.append("얼굴 전환")
        # 🔴 사다리 **넷째 칸** — 깊이 3층 설명을 뗀다 (2026-09-22 신설).
        #    대사 컷에서 어른 조각까지 있으면 셋째 칸으로도 모자랐다(실측 2524·2527자).
        #    뗄 순서는 그대로 «뜻이 겹치는 것»부터다: 깊이는 **시작 그림이 이미 들고 있다** —
        #    앞·중간·뒤가 그 그림에 그려져 있고 클립은 그걸 움직일 뿐이다. 카메라도 안 움직이는
        #    대사 컷이라 깊이가 새로 만들어질 일도 없다.
        #    🔴 그냥 죽이면 **그 컷이 통째로 빠진다** — 오늘 그걸로 두 편이 클립 0개가 됐다.
        if len(out) > budget:
            # 🔴 **어른 조각 설명(239자)을 뗀다.** 뜻이 겹치기 때문이다 — 그 조각은
            #    **시작 그림에 이미 그려져 있고**, 클립은 그걸 움직일 뿐이다. 카메라도
            #    안 움직이는 대사 컷이라 새 조각이 생길 일도 없다.
            if ADULT_FRAGMENT and ADULT_FRAGMENT in body:
                body = body.replace(ADULT_FRAGMENT, "", 1)
                out = _assemble(False, False)
                if len(out) <= budget:
                    trimmed.append("어른 조각 설명")
        if len(out) > budget:
            print(f"❌ 컷{n} 클립 프롬프트 {len(out)}자 > 상한 {budget}자 (Kling 3.0 은 2500자 넘으면 "
                  f"사유 없이 failed · 2026-09-14 실측). 이미 뗀 것: {', '.join(trimmed) or '없음'}. "
                  f"긴 칸 — motion {len(motion)}자 · shift {len(shift)}자. "
                  f"대본의 motion·faceShift 를 줄여라(대사는 아니다).", file=sys.stderr)
            sys.exit(2)
        if trimmed:
            print(f"  ✂︎ 컷{n} 클립 프롬프트 상한(2500자) 때문에 {' · '.join(trimmed)} 을 뗐다 "
                  f"→ {len(out)}자 (뜻은 CAM_EN·시작 그림이 이미 든다)", file=sys.stderr)

        if a.cut is not None:
            print(out)                      # 그대로 CLI 에 파이프한다
        else:
            print(f"── 컷{n} · {'물건' if is_prop else '사람'} · {who} "
                  f"· 그림 {c.get('img')} · {c.get('sec')}초")
            print(out)
            print()


if __name__ == "__main__":
    main()
