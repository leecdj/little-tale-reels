#!/usr/bin/env python3
"""클립 프롬프트가 «자기와 싸우나» — 크레딧 태우기 **전**에 본다 (ADR-0196).

    python3 scripts/check-clip-prompts.py output/drafts/{슬러그} [--cut N]

🔴 왜 생겼나 (2026-09-02 · 두 세션 실측)

`check-prompts.py` 의 P8 은 **장면 프롬프트**만 본다. 클립 프롬프트는 `clip-prompt.py` 가
`gen-clips.sh` 안에서 즉석 조립해 바로 Kling 에 보내므로 **아무도 안 읽는다.**
그런데 그 프롬프트는 «잠금 문장(고정 규격)» + «감독 노트(대본 motion)» 두 층이라
서로 부정하는 조합이 나온다. 그러면 Kling 이 **사유 없이 `failed`** 를 준다:

  · 5c 세션 — 같은 컷이 **4연속 실패.** 사유가 안 오고 크레딧도 안 빠진다. 같은 배치의
    다른 컷 넷은 전부 성공했으므로 서비스 문제가 아니라 **그 프롬프트 특정**이었다.
  · ce 세션 — **2연속 실패.** 원인을 찾았다: `_frag`(어른은 조각) 판정이 문서 전체에서
    «얼굴»과 «없다»를 찾아, 서로 다른 문장에 있던 둘을 합쳐 그 절을 켰다. 그 절이
    감독 노트(「엄마가 고개를 돌린다」)와 정면 충돌했다. 판정을 같은 문장으로 좁히니
    **한 번에 통과**했다(평균 움직임 6.26).

👉 로그로는 절대 안 나온다. **사람이 프롬프트를 눈으로 읽어야** 보이는 자리라 기계를 둔다.

🔴 «못 찾았다»와 «검사가 죽었다»를 구분한다 (ce 실측 · 2026-09-02)
   ce 가 커버 검사를 두 번 잘못 짰다: 1차는 검사가 죽으면서 «커버 없다»로 **거짓 반려**,
   2차는 스텝이 통째로 죽었는데 ship-check 가 **통과**. 여기서 같은 실패를 안 하려고
   ① 프롬프트를 못 만들면 **실패**(조용히 통과 금지) ② 예외는 삼키지 않고 그대로 낸다.
"""
import argparse
import importlib.util
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(ROOT, path))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


# ── 모순 사전 ────────────────────────────────────────────────────────────────
# 각 항목: (이름, 잠금 문장 표지, 감독 노트에서 그 잠금을 깨는 표지, 설명)
# 🔴 **실측이 있는 것만 넣는다.** 「있을 법한 모순」을 넣으면 오탐이 늘고, 오탐이 늘면
#    사람이 관문을 끄고 돈다 — 이 레포가 `check-scene.py` 에서 이미 겪었다.
CONTRADICTIONS = (
    (
        "C1 어른은 조각",
        ("stays a FRAGMENT", "whatever part of them the first frame shows"),
        ("엄마가", "아빠가", "선생님이", "엄마는", "아빠는"),
        "«어른은 조각으로만 보인다» 잠금이 켜졌는데 감독 노트가 그 어른의 몸 동작을 시킨다. "
        "모델이 둘을 동시에 만족시킬 수 없다 (ce 세션 2연속 실패의 원인)",
    ),
    (
        "C2 들고남 금지",
        ("NOBODY AND NOTHING ENTERS OR LEAVES",),
        ("들어온다", "들어와", "나간다", "나가고", "나가며", "빠져나", "사라진다", "등장"),
        "«아무도 들어오거나 나가지 않는다» 잠금이 켜졌는데 감독 노트가 등장·퇴장을 시킨다",
    ),
    (
        "C3 카메라 고정",
        ("camera is locked off",),
        ("카메라가 따라", "카메라가 이동", "줌인", "줌아웃", "확대되며", "멀어지며"),
        "«카메라 고정» 잠금이 켜졌는데 감독 노트가 카메라를 움직인다",
    ),
)

DIRECTOR = "Director's note (Korean, follow it):"


_CP_MOD = None


def _cp():
    """`clip-prompt.py` 를 한 번만 읽어 들고 있는다 — 판정의 유일한 출처다 (ADR-0353)."""
    global _CP_MOD
    if _CP_MOD is None:
        _CP_MOD = _load("cp", "scripts/clip-prompt.py")
    return _CP_MOD


def note_of(prompt):
    """감독 노트 부분만 — 잠금 문장과 섞어서 보면 잠금 자기 자신이 걸린다."""
    i = prompt.find(DIRECTOR)
    return prompt[i + len(DIRECTOR):] if i >= 0 else ""


def check_one(n, prompt, motion=None):
    """모순 목록. `motion` 을 주면 «노트가 없어야 정상인 컷»을 가른다.

    🔴 «지시가 없다»와 «조립이 깨졌다»는 다르다 (2026-09-02 · 짝 시험이 잡았다).
       `cuts[].motion` 이 비면 `clip-prompt.py` 는 감독 노트를 **원래 안 붙인다** —
       모순할 대상이 없으므로 조용한 게 맞다. 그런데 첫 판은 그것도 «판정 불가»로
       실패시켜서 `gen-clips.test.sh` 를 깼다.
       반대로 **motion 이 있는데 노트가 없으면** 조립이 깨진 것이다 — 그때는 실패다
       (조용히 통과하면 이 관문이 헛도는 걸 아무도 모른다).
    """
    errs = []
    note = note_of(prompt)
    if not note.strip():
        if not str(motion or "").strip():
            return []                    # 시킨 동작이 없다 — 모순할 대상이 없다
        return [f"컷{n}: 감독 노트를 못 찾았다 — 대본에 motion 이 있는데 프롬프트에 안 실렸다. "
                f"조립이 깨졌거나 프롬프트 구조가 바뀌었다 "
                f"(«못 찾았다»와 «없다»는 다르므로 통과시키지 않는다)"]
    for name, locks, breaks, why in CONTRADICTIONS:
        if not any(l in prompt for l in locks):
            continue
        hit = [b for b in breaks if b in note]
        if hit:
            errs.append(f"컷{n}: {name} — 잠금과 감독 노트가 싸운다 (노트의 «{hit[0]}»). {why}")
    return errs


# ── K3. 속마음 컷은 아무도 입을 안 움직인다 ── (2026-09-05 신설 · ADR-0320)
#
# 🔴 사용자 지시: 「엄마 속마음 얘기할 때는 영상 구울 때 엄마가 입 안 움직여야 해 —
#    대사가 없는 거야, 속마음이니까」 (2026-09-05).
#
# 🔴 왜 기계가 보나. `clip-prompt.mouth_owner()` 는 **항상 누군가를 고른다** — 「아무도
#    말하지 않는다」 갈래가 아예 없었다. 그래서 부모 화자 편의 내레이션 컷이 전부
#    「입이 말하듯 열리고 닫힌다 — this is the whole point of the shot」으로 구워졌고,
#    화면에서 엄마가 **속마음을 입으로 말하고** 있었다. `clip-prompt` 에 갈래를 넣었지만,
#    다음 세션이 템플릿을 손보다 조용히 되돌려도 **아무것도 안 터진다**(CLAUDE.md §9).
#    그래서 굽기 «전» 프롬프트를 읽어 확인한다 — 그림 쪽 `P5` 와 같은 자리다.
K3_MARK = "NOBODY SPEAKS"


def is_inner(cut):
    """🔴 **판정을 여기서 다시 쓰지 않는다** (2026-09-08 · ADR-0353).

    `clip-prompt.is_inner_voice` 가 이 판정의 유일한 자리다. 전에는 여기 사본이 있었고,
    ADR-0325 가 「서술 옆의 인용은 생각이다」로 고칠 때 **사본만 고쳐졌다.** 두 판정이
    갈렸는데도 아무것도 안 터졌다 — 그 컷이 `still` 이라 이 관문이 통째로 건너뛰고
    있었기 때문이다. 굽는 쪽과 보는 쪽이 다른 규칙을 쓰면 이 관문은 **자기 자신을
    검사하는 셈**이 된다.
    """
    return _cp().is_inner_voice(cut)

# 🔴 **묶음 프롬프트에는 «말하는 구간»이 정상으로 들어 있다** (2026-09-17).
#    K3 는 «한 컷 = 한 템플릿»이던 시절의 자다. 묶음(`cuts[].clip`)이 생기면서 한 테이크
#    안에 속마음 컷과 대사 컷이 같이 들어가고, `clip-prompt.INNER_WINDOW` 가 입 잠금을
#    «클립 전체»에서 «그 구간»으로 바꾼다 — 그게 옳은 동작이다(2026-09-16 신설).
#    그런데 K3 는 머리 컷(속마음)만 보고 「말하는 입을 시킨다」로 반려한다.
#    👉 INNER_WINDOW 의 표지(«THE ONE EXCEPTION»)가 있으면 이 자는 해당 없다.
#    🔴 이 자리는 관문이 묶음으로 재기 시작하면서 드러났다 — 그 전엔 한 컷으로만 재서
#    영영 안 걸렸다(각자 초록 ≠ 합집합 초록 · CLAUDE.md §11).
K3_WINDOW_MARK = "THE ONE EXCEPTION"


def check_inner(n, prompt, cut):
    if not is_inner(cut) or K3_MARK in prompt or K3_WINDOW_MARK in prompt:
        return []
    return [f"컷{n}: K3 — 속마음인데 프롬프트가 «말하는 입»을 시킨다. 자막에 따옴표도 "
            f"`voWho` 도 없으면 내레이션이다 (clip-prompt.py 의 INNER 템플릿이 걸려야 한다)"]


# ── K84. 촬영 문법 필드 — cam·light 는 어휘 안에서, 움직이면 «어디로»가 있어야 한다 ── (2026-09-06 신설 · ADR-0344)
#
# 🔴 사용자 지시: 「줌인 줌아웃 빛 연출 카메라 비추는 정도 등 구조적으로 진짜 영화 촬영처럼
#    한 컷 한 컷 신중히」. 카메라 잠금은 2026-09-01 실측(드리프트·프레임 출입·카메라 응시)에서
#    났으므로 «삭제»가 아니라 **컷마다 켜는 필드**(`cuts[].cam`)로 연다 — docs/CINEMATOGRAPHY.md.
#
# 🔴 어휘 표를 여기 «다시 적지 않는다» — `clip-prompt.CAM_EN` 의 키를 그대로 읽는다.
#    두 표가 갈리면 «켰는데 안 움직이는» 컷이 조용히 난다(check-harness ②·C2b 가 막는 그 병).
#    그래서 이 검사는 `cp`(로드된 clip-prompt 모듈)를 받는다.
K84_ANGLES = ("eye", "low", "high")
K84_LIGHT_MAX = 20
K84_SC_BANNED = ("zoom-in", "zoom-out", "dolly-in", "dolly-out")   # S96 · ADR-0337: 코미디는 멀리서
# 🔴 **목록이 좁아서 헛돌았다** (2026-09-16 · 연출 감독이 굽기 직전에 잡았다).
#    밥먹다일어나 컷3 의 motion 이 「**정지. 사람도 카메라도 움직이지 않는다.**」였는데
#    K84 가 **한 줄도 안 잡았다** — 정지 표지는 「화면 정지」 꼴만 알고, 고정 낱말은
#    「카메라는/가 움직이지」만 알아서 «카메라**도**»를 비껴갔다. 그 컷은 `still` 이
#    걷히고 dolly-in 으로 바뀐 상태라, 프롬프트 맨 뒤 «최종 권위» 노트가 앞의 카메라
#    문장과 정면으로 싸우는 채 굽기로 갈 뻔했다(Kling 이 사유 없이 failed 를 주는 그 자리).
#    👉 «정지»로 **시작하는** 노트와 «무엇도 움직이지»를 같이 본다. 규칙이 틀린 게
#    아니라 **아는 낱말이 모자랐다** — 게이트가 실패하지 않고 조용히 통과하던 자리다.
K84_FREEZE = ("화면 정지", "정지 +", "정지+")                          # 되감기 «정지» 컷의 표지
K84_FREEZE_RE = re.compile(r"^\s*정지\s*[.,·]")                       # 「정지. …」 로 여는 노트
K84_FIXED_WORDS = ("카메라는 고정", "카메라 고정", "카메라는 움직이지", "카메라가 움직이지",
                   "카메라는 안 움직", "카메라도 움직이지", "아무도 움직이지",
                   "사람도 카메라도")



# ── K99. 전환문장이 속마음 컷에서 **입을 벌린다** ── (2026-10-01 신설 · ADR-0583)
#
# 🔴 **왜 생겼나** — 2026-10-01 실측. 속마음 컷의 프롬프트에 두 문장이 같이 들어갔다:
#      · 잠금 — "Every person keeps their lips CLOSED and TOUCHING for the entire clip"
#      · 전환 — "다문 입에서 **털어놓는 입으로 벌어지고**, 눈이 아래에서 앞으로 올라온다"
#    전환문장은 `acting-map.json` 이 감정(훅-털어놓기)에서 파생한 것이고, 그 감정의
#    끝 얼굴이 원래 «입을 벌린 얼굴»이라 이렇게 나온다. 둘은 **정면으로 싸운다.**
#
# 🔴 모순된 프롬프트는 Kling 이 **사유 없이 failed** 를 준다 — 로그를 봐도 원인이
#    안 나온다(CLAUDE.md 가 K84 자리에 적어 둔 그 함정). 운 좋게 구워져도 둘 중
#    하나가 이기므로 **어느 쪽이 이길지 컷마다 다르다.**
#
# 🔴 **읽는 자리는 `scenes/cutN.shift.txt` 다.** 클립 프롬프트가 실제로 쓰는 칸이
#    끝 얼굴(`cuts[].face`)이 아니라 이 전환문장이기 때문이다 — `cuts[].face` 만
#    고치면 그림은 바뀌고 **클립은 안 바뀐다**(2026-10-01 에 그렇게 헛손질했다).
#    👉 고치는 길은 `cuts[].faceShift` 로 덮어쓰는 것이다.
# 🔴 조사를 좁게 잡으면 못 잡는다 — 실제 파생 문장이 「다문 입**에서** 털어놓는
#    입**으로** 벌어지고」다. 「입」과 「벌어」 사이에 조사·수식이 몇 자 끼므로
#    사이를 열어 둔다(문장 부호는 안 넘는다 — 다른 절의 «벌어»를 끌어오면 안 된다).
K99_OPEN = __import__("re").compile(r"입[^.·,\n]{0,8}?(?:벌어|벌려|열리|열어|떼[어고])")


def check_shift(n, cut, folder):
    """속마음 컷인데 전환문장이 입을 벌리나."""
    if not is_inner(cut):
        return []
    import os as _os
    p = _os.path.join(folder, "scenes", f"cut{n}.shift.txt")
    try:
        txt = open(p, encoding="utf-8").read()
    except Exception:
        # 🔴 없으면 판정하지 않는다 — scene-prompt 를 안 돌린 상태이고, 그건 P5 가 본다.
        return []
    bad = [ln.strip() for ln in txt.splitlines()
           if ln.strip() and K99_OPEN.search(ln)]
    if not bad:
        return []
    return [f"컷{n}: K99 속마음 컷인데 전환문장이 **입을 벌린다** — 「{bad[0][:52]}」. "
            f"같은 프롬프트에 «입을 다문 채로 끝까지»가 같이 들어가 **정면으로 싸운다** "
            f"— 모순된 프롬프트는 Kling 이 사유 없이 failed 를 준다. "
            f"`cuts[].faceShift` 로 그 배우의 전환을 덮어써라(끝 얼굴 `face` 를 고쳐도 "
            f"**클립은 안 바뀐다** — 클립이 읽는 칸은 scenes/cutN.shift.txt 다)"]


def check_cam(n, cut, meta, cp=None):
    """대본 필드 `cam`·`light` 를 본다. 프롬프트가 아니라 **대본**을 보는 K 규칙이다."""
    errs = []
    vocab = tuple(getattr(cp, "CAM_EN", {}).keys()) if cp is not None else ()
    cam = cut.get("cam")
    if cam is not None and not isinstance(cam, dict):
        return [f"컷{n}: K84 `cam` 은 객체다({{move, angle, note}}) — {type(cam).__name__} 가 왔다"]
    cam = cam or {}
    move = str(cam.get("move") or "static").strip()
    angle = str(cam.get("angle") or "eye").strip()
    note = str(cam.get("note") or "").strip()
    fmt = str((meta or {}).get("format") or "").strip().upper()
    motion = str(cut.get("motion") or "")
    if vocab and move not in vocab:
        errs.append(f"컷{n}: K84 cam.move={move!r} — 어휘 밖이다. {'·'.join(vocab)} 중 하나 "
                    f"(CINEMATOGRAPHY §2). 조립기가 모르는 값은 잠금으로 떨어져 «켰는데 안 움직인다»")
    if angle not in K84_ANGLES:
        errs.append(f"컷{n}: K84 cam.angle={angle!r} — {'·'.join(K84_ANGLES)} 중 하나")
    if move != "static" and not note:
        errs.append(f"컷{n}: K84 cam.move={move} 인데 `cam.note`(어디서 어디로)가 없다 — 「어디로」가 "
                    f"없으면 모델이 표류한다. 잠금이 생긴 그 사고다(2026-09-01)")
    if fmt == "SC" and move in K84_SC_BANNED:
        errs.append(f"컷{n}: K84 SC(시트콤)에서 cam.move={move} — 코미디는 멀리서 찍는다(S96 · ADR-0337). "
                    f"pan·tilt·track·crane 은 된다")
    if move != "static" and (any(k in motion for k in K84_FREEZE)
                             or K84_FREEZE_RE.search(motion)):
        errs.append(f"컷{n}: K84 되감기 «정지» 컷인데 cam.move={move} — 정지 + 자막 교체가 장치다. "
                    f"움직이면 되감기가 아니다(ADR-0343 D1). static 으로")
    # 🔴 짝 규칙 (2026-09-06 · 촬영 감독이 첫 편에서 잡았다): cam.move 를 켜면 잠금 첫 문장이
    #    카메라 문장으로 바뀌므로, 옛 C3(«camera is locked off» + 노트의 카메라 이동)는 **그 순간
    #    눈을 감는다.** 그런데 작가의 motion 끝에 상투구 「카메라는 고정이다」가 남아 있으면 프롬프트
    #    맨 뒤 감독 노트가 «최종 권위»로 앞의 dolly 문장과 싸운다 — 실측: 그말이안나와 컷4·6.
    #    그래서 반대 방향을 여기서 본다: 움직이는 컷의 노트에 «카메라 고정» 류가 있으면 반려.
    if move != "static" and any(k in motion for k in K84_FIXED_WORDS):
        _w = next(k for k in K84_FIXED_WORDS if k in motion)
        errs.append(f"컷{n}: K84 cam.move={move} 인데 motion 에 «{_w}» — 감독 노트가 프롬프트 맨 뒤에 "
                    f"«최종 권위»로 붙어 앞의 카메라 문장과 싸운다(옛 C3 는 이 자리를 못 본다). "
                    f"motion 에서 그 문장을 빼거나 cam.move 를 static 으로")
    light = str(cut.get("light") or "").strip()
    if len(light) > K84_LIGHT_MAX:
        errs.append(f"컷{n}: K84 light 가 {len(light)}자 — {K84_LIGHT_MAX}자 안이다. 광원은 "
                    f"`meta.lighting` 이 진다; 여기는 이 컷의 «수식» 한 줄이다(CINEMATOGRAPHY §3)")
    return errs


# ── K85. 속마음 컷은 얼굴로 다가간다 · 회상은 표지가 있어야 한다 ── (2026-09-06 신설 · ADR-0345)
#
# 🔴 사용자 지시: 「속마음은 … 주인공 얼굴에 줌인하는 연출 — 대사와 속마음을 구분할 수 있게」.
#    K3 가 «속마음 컷은 입이 안 움직인다»를 보고, K85 는 «속마음 컷은 카메라가 얼굴로 간다»를 본다.
#    둘이 같이 서야 시청자가 대사(입 움직임·카메라 고정)와 속마음(입 닫힘·카메라 다가감)을 가른다.
# 🔴 파생은 clip-prompt.derived_cam() 이 한다 — 여기서는 «대본이 파생을 꺼 버린 자리»만 본다:
#    속마음 컷에 cam.move=static 을 명시하려면 note 로 이유를 적어야 한다(연출가의 선택은 되지만
#    말없이 끄는 것은 안 된다). 인서트·정지 컷은 원래 안 움직이니 예외다.
# 🔴 소급 안 한다 — DIRECT_SINCE 이전 편은 조용하다 (clip-prompt 와 같은 날짜).
K85_APPROACH = ("dolly-in", "zoom-in")


def check_direct(n, cut, folder, cp=None):
    errs = []
    if cp is None or not hasattr(cp, "is_inner_voice"):
        return errs
    fd = cp._folder_date(folder) if hasattr(cp, "_folder_date") else None
    if not fd or fd < getattr(cp, "DIRECT_SINCE", "2026-09-07"):
        return errs
    cam = cut.get("cam") if isinstance(cut.get("cam"), dict) else {}
    move = str(cam.get("move") or "").strip()
    note = str(cam.get("note") or "").strip()
    inner = cp.is_inner_voice(cut)
    frozen = any(k in str(cut.get("motion") or "") for k in ("화면 정지", "정지 +", "정지+"))
    if inner and move == "static" and not note and str(cut.get("shot") or "") != "insert" and not frozen:
        errs.append(f"컷{n}: K85 속마음 컷에 cam.move=static 을 이유 없이 적었다 — 속마음은 얼굴로 다가간다"
                    f"(대사와 구분하는 연출 · ADR-0345). 꺼야 하면 cam.note 에 왜인지 적어라")
    if (not inner) and move in K85_APPROACH and str(cut.get("shot") or "") == "close" and not note:
        errs.append(f"컷{n}: K85 대사 컷이 close 로 {move} 한다 — 속마음 연출과 겹쳐 시청자가 못 가른다. "
                    f"대사는 카메라를 세우거나, 왜 다가가는지 cam.note 에 적어라")
    fb = cut.get("flashback")
    if fb is not None and fb is not True and fb is not False:
        errs.append(f"컷{n}: K85 flashback 은 true/false 다 — {fb!r} 가 왔다")
    if fb is True and cut.get("voWho"):
        errs.append(f"컷{n}: K85 회상 컷에 voWho 가 있다 — 회상은 «그때»의 그림이지 지금 하는 말이 아니다. "
                    f"그때 한 말이면 자막을 인용(따옴표)으로 두고 voWho 는 뺀다")
    return errs


def _group_cuts_of(plan, n):
    """이 컷이 **묶음의 머리**면 그 묶음의 컷 목록을 «공백으로 이어» 돌려준다.
    계획이 없거나 머리가 아니면 빈 문자열 — 그러면 옛 동작과 바이트가 같다."""
    for g in (plan or {}).get("groups") or []:
        cs = [int(x) for x in (g.get("cuts") or [])]
        if cs and cs[0] == n and len(cs) > 1:
            return " ".join(str(x) for x in cs)
    return ""


def main():
    ap = argparse.ArgumentParser(description="클립 프롬프트 모순 관문 (크레딧 전)")
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int, default=None)
    a = ap.parse_args()

    sb = os.path.join(a.folder, "storyboard.json")
    if not os.path.exists(sb):
        print(f"❌ storyboard.json 이 없다: {sb}", file=sys.stderr)
        return 1
    d = json.load(open(sb, encoding="utf-8"))
    cp = _load("cp", "scripts/clip-prompt.py")
    # 🔴 계획이 있으면 **묶음으로** 잰다 (위 `_group_cuts_of` 주석). 없으면 옛 동작 그대로 —
    #    `plan-clips.py` 를 아직 안 돌린 편에서 이 관문이 죽으면 안 된다.
    _pf = os.path.join(a.folder, "clips", ".clip-plan.json")
    plan = json.load(open(_pf, encoding="utf-8")) if os.path.exists(_pf) else {}

    errs, seen = [], 0
    for c in d.get("cuts") or []:
        n = c.get("n")
        if a.cut is not None and n != a.cut:
            continue
        if c.get("rcard") or c.get("still"):
            continue                     # 클립을 안 굽는 컷 — 볼 게 없다
        try:
            p = cp.build(d, c) if hasattr(cp, "build") else None
        except Exception as e:            # 🔴 삼키지 않는다 — 죽은 검사가 통과로 보이면 안 된다
            errs.append(f"컷{n}: 프롬프트 조립이 예외로 죽었다 — {type(e).__name__}: {e}")
            continue
        if p is None:
            import subprocess
            # 🔴 **묶음의 머리 컷은 «묶음으로» 재야 한다** (2026-09-17 실측).
            #    옛 판은 `--cut N` 만 넘겨서 **한 컷짜리 프롬프트**를 쟀다. 그런데 실제로
            #    굽는 건 `--group-cuts` 를 넘긴 묶음 프롬프트고, 그쪽은 INNER_WINDOW 템플릿
            #    (더 길다)과 대사 줄이 붙어 **수십 자 더 나간다.** 그래서 잘그렸네·몰라만해가
            #    이 관문을 ✓ 로 통과하고는 `gen-clips.sh` 에서 「2512자 > 상한」으로 멈췄다 —
            #    막는 게이트가 아니라 **헛도는 게이트**였다(CLAUDE.md §11).
            _gc = _group_cuts_of(plan, n)
            _args = [a.folder, "--cut", str(n)] + (["--group-cuts", _gc] if _gc else [])
            r = subprocess.run([sys.executable, os.path.join(ROOT, "scripts/clip-prompt.py"),
                                *_args], capture_output=True, text=True)
            p = r.stdout
            if r.returncode != 0 or not p.strip():
                errs.append(f"컷{n}: 프롬프트가 비었다 (clip-prompt.py rc={r.returncode}) "
                            f"{(r.stderr or '').strip()[:120]}")
                continue
        seen += 1
        errs.extend(check_one(n, p, c.get("motion")))
        errs.extend(check_inner(n, p, c))
        errs.extend(check_cam(n, c, d.get("meta") or {}, cp))   # K84 · 대본 필드
        errs.extend(check_direct(n, c, a.folder, cp))            # K85 · 연출 파생을 껐나
        errs.extend(check_shift(n, c, a.folder))                 # K99 · 전환 ↔ 입 잠금

    if errs:
        print("❌ 클립 프롬프트 관문 실패:")
        for e in errs:
            print(f"   - {e}")
        print("   🔴 여기서 막는 이유: 이 뒤가 **크레딧**이다. 모순된 프롬프트는 Kling 이")
        print("      **사유 없이** failed 를 준다 — 로그를 봐도 원인이 안 나온다.")
        return 1
    print(f"✓ 클립 프롬프트 관문 통과 · 컷 {seen}개")
    return 0


if __name__ == "__main__":
    sys.exit(main())
