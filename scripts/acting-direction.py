#!/usr/bin/env python3
"""자막 한 줄 → 연기 지시 — **목소리(톤·속도·스타일) + 표정(시작·전환·끝)**.

🔴 표정은 **화면에 선 사람 전부**가 받는다 (2026-08-19 사용자 지시 「엄마 아빠 표정도
  상황을 잘 반영하게 — 표정연기가 제일 중요하다, 일순위로」). 전에는 표정 지시가 한 사람
  몫이라 부모 얼굴에 대한 말이 프롬프트에 **한 글자도** 없었고, 지시가 없는 자리에 모델은
  기본값을 그린다 — **흐뭇하게 웃는 부모**. 재고 5편 33컷 중 22컷이 그 상태였다.
  규칙의 `face` 는 «감정의 주인», `face.other` 는 «같은 화면의 다른 배우»다.

왜 생겼나 (2026-08-18 · 사용자 지적):
  «TTS 가 대본 감정을 잘 안 받아들이면서 읽는다.» 원인은 분명했다 — `gen-voice.sh` 가
  **전 컷에 같은 스타일 프롬프트 하나**를 넣고 있었다. 감정(`emotion`)·구간(`seg`)·
  폭로(`reveal`)·거울(`mirror`)·순위(`rank`)는 대본에 **이미 있었는데 음성이 안 봤다.**

🔴 설계 원칙: **사람이 컷마다 톤을 새로 적지 않는다.** 적게 만들면 안 적는다 —
  대본에 이미 있는 필드에서 기계적으로 파생한다. 규칙은 `brand/acting-map.json` 에 있고
  **위에서부터 처음 맞는 것 하나**를 쓴다(겹칠 때 무엇이 이기는지가 파일 순서로 보인다).

🔴 **맵은 대본의 언어를 따른다** (2026-08-31 · 계획 T11). `meta.lang="en"` 이면
  `brand/acting-map.en.json` 이다 — 한국어 스타일 프롬프트를 영어 TTS 에 주면 톤이 안
  붙기 때문이다. 영문 맵은 **언어에 달린 키만**(base·personas·voices·speeds·pitches)
  들고 나머지는 `_extends` 로 한국어 맵에서 상속한다(사본을 만들면 갈린다 · §5).
  갈림길은 `load_map_for()` 하나이고, 언어 판정은 `_locale_loader` 하나다.

조건 어휘:
  format  대본 형식 (F1·F2·F3)      seg     구간 (H·P·B)
  emotion 컷 감정 (문자열 또는 배열)  reveal  폭로 컷
  mirror  거울 컷                    rank    F3 순위 항목 컷
  line    컷 안 자막 번호(0부터)      last    대본 마지막 컷
  ends    문장 끝 문자 ("?")          quoted  «…» 인용 줄

사용법:
  python3 scripts/acting-direction.py <폴더>              # 전체 표 (사람이 읽는 용)
  python3 scripts/acting-direction.py <폴더> --tsv        # id⇥톤⇥속도⇥스타일 (음성용)
  python3 scripts/acting-direction.py <폴더> --face       # cutN⇥톤⇥배우⇥시작⇥전환⇥끝⇥전환문장 (그림·클립용)
  python3 scripts/acting-direction.py <폴더> --check      # 규칙이 안 걸리는 줄이 있으면 실패
"""
import argparse
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# 🔴 이름이 `_locale` 이 아니라 `_locale_loader` 인 이유는 그 파일 머리 주석에 있다
#    (CPython 빌트인 C 모듈과 이름이 겹치면 sys.path 를 앞에 꽂아도 절대 안 실린다).
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _locale_loader as _locale  # noqa: E402

BRAND = os.path.join(ROOT, "brand")
# 🔴 **언어별 연기맵** (계획 T11 · 2026-08-31). 한국어 스타일 프롬프트를 영어 TTS 에
#    주면 톤이 안 붙는다 — 연기 지시는 «말하는 언어»로 써야 한다. 언어 판정은
#    `_locale_loader` 하나다(`meta.lang`). 여기서 두 번째 판정 축을 만들지 않는다.
MAPS = {"ko": "acting-map.json", "en": "acting-map.en.json"}
MAP = os.path.join(BRAND, MAPS["ko"])
CARD_MAP = os.path.join(ROOT, "brand", "card-map.json")

# 🔴 고정 캐스팅 — 배우는 이 셋뿐이다 (brand/assets/character/README.md 가 정본).
# 🔴 2026-09-06 정정 — 개명(토리→호두)과 새 배역(동생 토리·담임)이 이 목록에 안 왔었다.
#    「호두」가 빠져 있어서 그 배우가 나오는 컷은 **표정 지시를 하나도 못 받았고**,
#    「선생님」이 빠져 있어서 2화 작가가 담임에게 `face` 를 붙였다가 반려됐다
#    (CLAUDE.md 「화면에 선 사람은 **전부** 표정을 연기한다」 · ADR-0035 위반).
#    🔴 「토리」는 이제 **다섯 살 남동생**이다(옛 뜻은 일곱 살 친구 = 지금의 「호두」).
CAST = ("밀리", "엄마", "아빠", "토리", "호두", "오냐", "선생님",
              "큰밀리", "어린엄마", "외할머니")


def subject(d):
    """이 편에서 **감정의 주인** — 표정을 이끄는 배우 한 명.

    화자 축(ADR-0033)을 그대로 쓴다: `meta.speaker=parent` 면 부모가 감정의 주인이고
    (`meta.casting` 이 엄마인지 아빠인지 정한다), 아니면 밀리다.
    규칙의 `face` 가 이 사람 얼굴이고, `face.other` 가 나머지다.
    """
    m = d.get("meta") or {}
    if (m.get("speaker") or "child") != "parent":
        return "밀리"
    cast = str(m.get("casting") or "").strip()
    return cast if cast in ("엄마", "아빠") else "엄마"


# 🔴 «없다»를 «있다»로 읽던 자리 (2026-09-02 신설 · 2026-09-02-비교당할때 실측).
#    `people()` 은 `scene`+`motion` 에서 배우 **이름이 나오나**만 봤다. 그런데 장면 지시에는
#    **배제**를 쓰는 자리가 있다 — 「🔴 이 컷에는 밀리 혼자만 있다 — **엄마도** … 화면
#    어디에도 **없다**」. 이름이 있으므로 «엄마 있음»으로 세어졌고, 그 결과
#      ① `props_block` 의 «그 컷에 안 나오는 배우 문장 빼기» 필터가 **엄마를 안 뺐다**
#      ② CAST 블록이 엄마 서명을 붙였다
#    → 컷4 를 두 번 구웠는데 **두 번 다 엄마가 들어왔다.** 대본에 「엄마 없음」을 더 세게
#    쓸수록 더 확실히 들어오는 **자기부정** 구조였다.
#    👉 같은 절(clause) 안에 부정 표지가 있으면 그 등장은 «없음»으로 읽는다.
#    🔴 애매하면 **넣는다**(옛 동작). 안 나오는 배우를 넣는 건 그림 한 장 값이지만,
#    나오는 배우를 빼면 그 얼굴에 연기 지시가 **하나도 안 간다**(ADR-0035 가 막는 자리).
#    🔴 `cuts[].who` 를 적었으면 여기까지 안 온다 — 이건 파생의 안전망이다 (ADR-0188).
#    🔴 표지는 **실측으로 늘린다.** 「안 보인다」를 빠뜨려 컷0 이 한 번 더 새어 나왔다
#    (2026-09-02 · 대본 원문 「🔴 엄마는 이 컷에 안 보인다」).
_ABSENT = ("없다", "없고", "없이", "없으", "안 나온다", "안 나오", "안 보", "보이지 않",
           "그리지 않", "안 그린", "제외", "빼고", "한 컷도", "혼자만")
# 🔴 **`·`(가운뎃점)로 쪼개면 안 된다** — 그건 절 경계가 아니라 «목록 안의 구분»이다.
#    실측: 「엄마도, 다른 사람의 손·팔·옷자락도 화면 어디에도 없다」가 셋으로 갈려
#    「엄마도, 다른 사람의 손」이 **부정어를 잃고 긍정 절**이 됐다(컷4 가 그래서 또 샜다).
_CLAUSE_SPLIT = __import__("re").compile(r"[.!?。\n]|—")


def _named_present(name, text):
    """이름이 «있다»로 읽히는 절이 하나라도 있나 — 배제 절만 있으면 False."""
    if name not in text:
        return False
    seen_positive = False
    for clause in _CLAUSE_SPLIT.split(text):
        if name not in clause:
            continue
        if any(w in clause for w in _ABSENT):
            continue          # 이 절은 «없다»고 말한다
        seen_positive = True
    return seen_positive


def people(d, cut):
    """이 컷 **화면에 서 있는 배우** 목록. 감정의 주인이 언제나 첫 번째다.

    판정 근거는 `scene`·`motion`·`meta.casting` 의 이름 등장이다 — `scene-prompt.py` 의
    CAST 블록이 쓰는 것과 **같은 근거**여야 한다. 서명은 붙었는데 표정은 안 붙는(또는 그 반대)
    어긋남이 생기면 화면에 지시 없는 얼굴이 남는다.
    """
    # 🔴 **`cuts[].who` 가 있으면 그게 정본이다** (2026-09-02 · 「친구가 나 때렸어」 편).
    #    파생은 편 단위 값(`meta.casting`·`meta.frameSubject`)에서 «화면에 선 배우»를 짐작한다.
    #    그래서 **한 편 안에서 등장 인물이 갈리는 편**을 못 다룬다: 이 편은 부엌 컷에 엄마만
    #    있고 교실 컷에 밀리·토리만 있다. `frameSubject` 를 어느 쪽으로 놓아도 반이 틀린다 —
    #    `casting` 쪽이면 교실에 엄마가 들어오고, `child` 쪽이면 부엌에 밀리가 들어온다.
    #    실측: `check-prompts` P8 이 컷4·5 에서 «장면에 없는 배우: 엄마»로 막았다. 구웠으면 4장이었다.
    #    👉 ADR-0018 ② 와 같은 모양이다 — **파생이 기본, 대본 필드가 덮어쓰기.**
    #    첫 번째가 «감정의 주인»이다. 안 적으면 아래 파생이 전과 똑같이 돈다.
    who_override = cut.get("who")
    if isinstance(who_override, list) and who_override:
        return [str(n).strip() for n in who_override if str(n or "").strip()]
    subj = subject(d)
    # 🔴 **`meta.frameSubject: "child"` 면 화면의 주인은 밀리다** (2026-08-26 실측).
    #    `subject(d)` 는 «감정의 주인»(목소리)이고, 부모 화자 편에서는 엄마다. 그런데 이
    #    함수는 «화면에 선 배우»를 말한다 — 둘을 같은 값으로 쓰면 **부모가 안 나오는 편에서도
    #    엄마가 전 컷에 서 있다**고 파생된다. 실제로 그렇게 됐다: 둘째 편 13컷 중 여덟 컷에
    #    어른이 그려졌고, 한 컷은 어른 손이 밀리가 들어야 할 책을 들고 있었다.
    #    `frameSubject` 는 바로 그 둘을 가르려고 만든 필드다(scene-prompt.py 주석 참고).
    #    🔴 그래도 «이름이 적히면» 들어온다 — 아래 `text` 검사가 그대로 산다.
    if str((d.get("meta") or {}).get("frameSubject") or "") == "child":
        subj = "밀리"
    # 🔴 **`meta.casting` 은 «어느 부모인가»이지 «이 컷에 있다»가 아니다** (2026-09-02 실측).
    #    전에는 casting 을 판정 텍스트에 그냥 붙였다. 그래서 `casting:"엄마"` 인 편은
    #    **엄마가 안 나오는 컷에서도 엄마가 있다**고 파생됐다 — 위 `_named_present` 로
    #    장면의 「엄마는 없다」를 걸러도, casting 한 낱말이 그걸 도로 켰다.
    #    실측(2026-09-02-비교당할때 컷4): 장면에 「엄마도 화면 어디에도 없다」라고 썼는데
    #    엄마 서명과 props 가 붙었고 **두 번 구워 두 번 다 엄마가 들어왔다.**
    #    👉 `frameSubject:"child"` — 작가가 «화면은 아이 것»이라고 **명시한 편**에서는
    #    부모가 그 컷 장면에 **직접 이름이 적혀야** 들어온다. 아니면 종전대로 casting 도 본다
    #    (안 나오는 배우를 넣는 건 그림 한 장 값이고, 나오는 배우를 빼면 얼굴에 지시가 안 간다).
    text = str(cut.get("scene", "")) + str(cut.get("motion", ""))
    if str((d.get("meta") or {}).get("frameSubject") or "") != "child":
        text += str((d.get("meta") or {}).get("casting", ""))
    who = [subj] + [n for n in CAST if n != subj and _named_present(n, text)]
    # 🔴 밀리는 «주인공»이라 이름이 안 적혀도 화면에 있다 (CAST 블록과 같은 가정).
    if "밀리" not in who:
        who.append("밀리")
    return who


def overrides(cut, key, subj):
    """`cuts[].face` · `cuts[].faceStart` · `faceTurn` · `faceShift` 를 {배우: 표정} 으로 읽는다.

    · 문자열 → **감정의 주인** 한 명 몫 (옛 대본 호환 · ADR-0018 ② 덮어쓰기 자리)
    · 딕셔너리 → 배우별. 부모 표정을 컷에서 콕 집는 자리다 (2026-08-19 신설)
      예: `"face": {"밀리": "울음을 참는 얼굴", "엄마": "말문이 막힌 얼굴"}`
    """
    v = cut.get(key)
    if isinstance(v, dict):
        return {k: str(t).strip() for k, t in v.items() if str(t or "").strip()}
    t = str(v or "").strip()
    return {subj: t} if t else {}



# 🔴 **언어에 달린 최상위 키** — 영문 맵이 이 다섯을 **전부** 덮어써야 한다.
#    안 덮으면 한국어 값이 조용히 물려 내려온다: 페르소나는 한국어 지시문이고
#    보이스는 한국어 청음으로 고른 배우이며, 속도·피치는 한국어 TTS 로 잰 수치다.
#    «없으면 부모 것을 쓴다»가 기본이면 그 누락은 **실패가 아니라 침묵**이 된다
#    (CLAUDE.md §9 — 안 터지고 조용히 틀리는 자리).
LANG_KEYS = ("base", "personas", "voices", "speeds", "pitches")


def load_map(path=MAP):
    """연기맵 하나. `_extends` 가 있으면 그 맵 **위에** 얹는다.

    🔴 얹는 단위는 **최상위 키 통째**다. 깊은 병합을 안 하는 이유: 하위 키 하나가 안
       적혀 있을 때 그게 «다른 언어 값»으로 조용히 채워진다. 통째 교체면 어느 값이
       어디서 왔는지 파일만 보고 안다.
    🔴 사본을 안 두는 이유(CLAUDE.md §5): 규칙 32종·표정 문구는 언어와 무관한데,
       그걸 두 파일에 적으면 **하나만 옛것이 되는 날이 온다.**
    """
    m = json.load(open(path, encoding="utf-8"))
    ext = m.pop("_extends", None)
    if ext:
        miss = [k for k in LANG_KEYS if k not in m]
        if miss:
            raise SystemExit(
                f"❌ {os.path.relpath(path, ROOT)} 가 언어 의존 키를 안 덮었다: {', '.join(miss)}\n"
                f"   그대로 두면 «{ext}» 의 한국어 값이 조용히 물려 내려온다 — "
                f"안 잰 값이면 null 로라도 **적어라**(소비자가 큰 소리로 죽는다).")
        parent = load_map(os.path.join(os.path.dirname(os.path.abspath(path)), ext))
        parent.update(m)
        m = parent
    m["_src"] = os.path.relpath(path, ROOT)
    return m


def load_map_for(sb, lang=None):
    """대본 하나 → **그 언어의** 연기맵. 언어 판정은 `_locale_loader` 하나다.

    🔴 여기가 유일한 갈림길이다 — 스크립트마다 `--lang` 을 손으로 넘기면 언젠가 하나가
       어긋나고, 어긋나도 안 터진다(영문 대본을 한국어 지시로 굽는다 · 계획 §5-3).
    """
    lang = _locale.resolve((sb or {}).get("meta"), lang)
    return load_map(os.path.join(BRAND, MAPS[lang]))


# 🔴 «안 잰 값»은 null 이고, 여기가 **큰 소리로** 죽는다 (절대룰 7 ·
#    `check-storyboard.speech_ab()` 가 `SPEECH_CAL` 로 하는 것과 같은 방식).
_UNMEASURED = (
    "❌ {what} 이(가) 없다 — {src} 가 null 로 비워 뒀다. **안 잰 값이다.**\n"
    "   한국어 1.25 는 «한국어 TTS 로 잰» 값이라 영어에 그대로 못 쓴다 — 그럴듯한 기본값으로\n"
    "   조용히 통과하면 소리는 나고 아무도 못 잡는다 (절대룰 7 · CLAUDE.md §9).\n"
    "   푸는 곳: 계획 T12 — 첫 영문 편을 굽고 ① brand/acting-map.en.json 의 base.speed·speeds·pitches\n"
    "   ② scripts/_locale_en.py 의 VOICE_SPEED·SPEECH_CAL 을 **실측으로** 채운다.\n"
    "   🔴 T12 가 같이 볼 것: gen-voice-onetake.py 의 지시문(note)이 아직 한국어다 —\n"
    "      영문 페르소나 뒤에 한국어 연출 지시가 붙는다(그 문자열은 take 해시라 한국어 편과 함께 움직인다)."
)


def unmeasured(vmap, what):
    return SystemExit(_UNMEASURED.format(what=what, src=(vmap or {}).get("_src", "연기맵")))


def base_speed(vmap):
    """기준 낭독 속도(atempo 배수). 안 잰 언어면 큰 소리로 실패한다.

    🔴 기본값을 안 두는 이유: 전에는 `base.get("speed", 1.25)` 였다. 그러면 영문 맵이
       속도를 안 들고 있을 때 **한국어 수치 1.25 를 조용히 물려받는다.**
    """
    v = (vmap.get("base") or {}).get("speed")
    if v is None:
        raise unmeasured(vmap, "낭독 기준 속도(base.speed)")
    return float(v)


def role_speeds(vmap):
    """역할별 속도 배수 (ADR-0056). 안 잰 언어면 큰 소리로 실패한다."""
    v = (vmap or {}).get("speeds")
    if v is None:
        raise unmeasured(vmap, "역할별 속도 배수(speeds)")
    return v


def engine_of(vmap, speaker):
    """(엔진 이름, 설정) — `engine.default` 또는 환경변수 VOICE_ENGINE. typecast 면 설정에
    voice_id·name·tempo·model·emotion 이 들어 있다. 화자에게 voice_id 가 없으면 gemini 로 떨어지되 **말한다**."""
    eng = (vmap or {}).get("engine") or {}
    per = (eng.get("speakers") or {}).get(speaker)          # 화자별 덮어쓰기 (2026-09-13)
    name = os.environ.get("VOICE_ENGINE") or per or eng.get("default") or "gemini"
    if name != "typecast":
        return "gemini", None
    tc = eng.get("typecast") or {}
    vid = (tc.get("voices") or {}).get(speaker)
    if not vid:
        sys.stderr.write(f"⚠️ typecast 엔진인데 화자 {speaker!r} 의 voice_id 가 없다 — 이 화자는 gemini 로 굽는다\n")
        return "gemini", None
    tempo = (tc.get("tempo") or {})
    return "typecast", {"voice_id": vid, "name": (tc.get("names") or {}).get(speaker, vid),
                        "model": tc.get("model") or "ssfm-v30",
                        "tempo": float(tempo.get(speaker, tempo.get("_default", 1.0))),
                        "emotion": tc.get("emotion") or "smart",
                        "mode": tc.get("mode") or "lines",
                        "preset": (tc.get("preset") or {}).get(speaker) or (tc.get("preset") or {}).get("_default"),   # {preset, intensity} · 없으면 smart
                        "pitch": int((tc.get("pitch") or {}).get(speaker, (tc.get("pitch") or {}).get("_default", 0)) or 0),   # 반음 · 2026-09-13
                        "context": str((tc.get("context") or {}).get(speaker) or ""),   # smart 모드 previous_text · 2026-09-13
                        "endFade": (tc.get("endFade") or {}).get(speaker),   # {db, from} · 문장 끝 음절 디크레센도 · 2026-09-13
                        "gap": float((tc.get("gap") or {}).get(speaker, (tc.get("gap") or {}).get("_default", 0.3))),   # 문장별 굽기의 문장 사이 쉼(초) · 2026-09-13
                        "autoTempo": bool(tc.get("autoTempo", False))}


def pace(vmap):
    """화자별 «말 빠르기» 표 (ADR-0376) — 없으면 None (옛 경로: base.speed × speeds)."""
    return (vmap or {}).get("pace")


def pace_of(vmap, speaker):
    """{say, target, tol, atempo} 또는 None. `_default` 가 있으면 모든 화자가 pace 경로다."""
    p = pace(vmap)
    if not p:
        return None
    if speaker in p and p[speaker] in (False, None, "off"):
        return None          # 🔴 명시적으로 끈 화자 — _default 로 안 떨어진다 (2026-09-13 아이 · 자라고하면 방식 = 지시 없이 atempo)
    e = p.get(speaker) or p.get("_default")
    if not isinstance(e, dict) or not e.get("say") or e.get("target") is None:
        return None
    lo, hi = (p.get("atempo") or [0.9, 1.1])
    return {"say": str(e["say"]), "target": float(e["target"]),
            "tol": float(p.get("tol", 0.18)), "atempo": (float(lo), float(hi))}


def voice_label(vmap, speaker):
    """원장·회귀표가 쓰는 보이스 이름 — Typecast 면 «tc:배우», 아니면 Gemini 보이스."""
    _eng, _ecfg = engine_of(vmap, speaker)
    if _eng == "typecast":
        return f"tc:{_ecfg['name']}"
    return (vmap.get("voices") or {}).get(speaker)


def nominal_speed(vmap, speaker, rate=1.0):
    """계약·계획이 회귀표(`speech-rate.py`)의 키로 쓰는 속도.

    🔴 pace 화자는 **1.0** 이다 — 속도를 만드는 건 지시이고 atempo 는 ±10% 미세 보정뿐이라,
       회귀표는 «지시로 빠르게 읽은 테이크»를 1.0 키 하나로 모은다(`speech-rate.key_speed`).
       pace 가 없는 화자·언어만 옛 식(base.speed × speeds)이다."""
    r = float(rate or 1.0)
    # 🔴 Typecast 화자(ADR-0380)의 키는 **tempo** 다 — 네이티브 속도라 원장에도 그 값이 적힌다
    _eng, _ecfg = engine_of(vmap, speaker)
    if _eng == "typecast":
        return round(float(_ecfg["tempo"]) * r, 4)
    if pace_of(vmap, speaker):
        return round(1.0 * r, 4)
    sp = role_speeds(vmap)
    return round(base_speed(vmap) * float(sp.get(speaker, sp.get("_default", 1.0))) * r, 4)


def pitches(vmap):
    """화자별 피치 배수 (ADR-0129). 안 잰 언어면 큰 소리로 실패한다."""
    v = (vmap or {}).get("pitches")
    if v is None:
        raise unmeasured(vmap, "화자별 피치 배수(pitches)")
    return v


def usable_emotions():
    """대본이 실제로 쓸 수 있는 감정 — `brand/card-map.json` 의 아홉.

    🔴 연기맵 규칙은 열한 값을 부르는데(«궁금»·«안심» 이 더 있다) 그 둘은 **어디서도
       끝까지 못 간다**: `pick-card.py` 가 「알 수 없는 감정」으로 죽고, `gen-voice.py` 의
       EMOTION 표가 못 찾아 `normal` 로 **조용히** 떨어지며, `scene-prompt.GRADE` 에는
       «궁금» 이 아예 없어 컷 그레이드 줄이 통째로 빠진다. 규칙이 «있다»는 게 «쓸 수
       있다»가 아니다.
    """
    return set(json.load(open(CARD_MAP, encoding="utf-8"))["emotions"])


def bad_emotions(d):
    """대본에서 «쓸 수 없는» 감정을 쓴 컷 목록 — [(컷번호, 감정)…]."""
    ok = usable_emotions()
    out = []
    for c in d.get("cuts", []):
        e = c.get("emotion")
        for one in (e if isinstance(e, list) else ([e] if e else [])):
            if one not in ok:
                out.append((c.get("n"), one))
    return out


def lines_of(cut):
    vo = cut.get("vo")
    if isinstance(vo, list):
        return [t if isinstance(t, str) else (t or {}).get("text", "") for t in vo]
    return [vo] if vo else []


def facts(d, cut, i, text):
    """이 한 줄에 대한 사실 묶음. 규칙이 여기에만 기댄다 — 조건을 늘리려면 여기부터 늘린다."""
    cuts = d.get("cuts", [])
    return {
        "format": (d.get("meta") or {}).get("format"),
        # 🔴 화자 (ADR-0033) — 한 편 안에서는 하나다. 규칙이 `when.speaker` 로 가른다.
        #    옛 편에는 이 필드가 없으므로 **기본값 child** 로 읽는다 — 그래야 안 깨진다.
        "speaker": (d.get("meta") or {}).get("speaker") or "child",
        "seg": cut.get("seg"),
        # 🔴 SC 비트 (ADR-0037 · 2026-08-19) — 시트콤은 톤이 seg 가 아니라 **비트**를 따른다.
        #    사용자 판정 「목소리가 드라마틱하지 않다」: 본문 전줄이 거울-관찰(평탄)로 떨어졌었다.
        "beat": cut.get("beat"),
        "emotion": cut.get("emotion"),
        "reveal": bool(cut.get("reveal")),
        "mirror": bool(cut.get("mirror")),
        "rank": bool(cut.get("rank")),
        "line": i,
        # 🔴 마지막 «컷»의 마지막 줄만 착지다 — 컷이 마지막이라고 다 여운을 주면
        #    F3 처럼 컷 하나에 세 줄인 형식에서 앞 두 줄까지 늘어진다.
        "last": bool(cuts and cut is cuts[-1] and i == len(lines_of(cut)) - 1),
        "ends": (text or "").strip()[-1:],
        "quoted": "«" in (text or "") or "»" in (text or ""),
    }


def matches(when, f):
    for k, want in (when or {}).items():
        got = f.get(k)
        if isinstance(want, list):
            if got not in want:
                return False
        elif isinstance(want, bool):
            if bool(got) is not want:
                return False
        else:
            if got != want:
                return False
    return True


def rule_for(vmap, d, cut, i, text):
    """이 줄에 맞는 규칙 하나. 안 맞으면 None — 호출부가 하드 실패시킨다."""
    f = facts(d, cut, i, text)
    for r in vmap.get("rules", []):
        if matches(r.get("when"), f):
            return r
    return None


STYLE_MAX = 110

# 🔴 **읽기 속도 하한 — 1.10 아래로 안 내려간다** (2026-08-19 사용자 지시:
#    「음성 읽기 TTS 는 항상 빠르게 해야 돼. 1.1 로 항상 해야 돼. 1.0 말고」).
# ⚠️ **하한이지 목표가 아니다.** 지금 파생값은 1.10~1.35(base 1.25 + 톤 가감)라 이미
#    부합한다 — 여기서 전부를 1.10 «으로 맞추면» 오히려 느려진다. 사용자가 고친 병은
#    «느리다»였다.
# 왜 파생 지점에서 막나: 속도는 acting-map 의 `base.speed` + 톤 `voice.speed` 델타로
#    합쳐진다. 어느 한쪽만 건드려도 합이 조용히 1.0 아래로 내려가고, **소리는 나므로**
#    렌더도 게이트도 통과한다. 사람이 들어야만 잡히는 병은 기계가 앞에서 잡는다.
# 🔴 **하한은 «절대값»이 아니라 base 에 매달린다** (2026-09-20 · 전제가 바뀌었다).
#    바로 위 문단이 자기 전제를 적어 뒀다 — 「지금 파생값은 1.10~1.35(**base 1.25** +
#    톤 가감)」. 그 base 가 2026-09-20 에 사용자 지시로 **1.11 로 내려갔다**
#    (「기존 속도의 퀄리티는 동일하게 유지하되 속도만 낮추는 거야」 · 말 빠르기
#    6.76 → 6.00 글자/초 · 벤치마크 5.96). 그러자 「훅-털어놓기」(−0.1)가 **1.01** 이 되어
#    이 하한에 걸렸고, **그림 생성이 통째로 막혔다** — 사용자가 내린 결정을 그 결정 전에
#    만든 가드가 막아선 것이다.
#    🔴 make-reel 삽질방지 ⑰ 이 적어 둔 그 자리다: 「규칙을 만든 전제가 바뀌면 그 규칙을
#       같이 본다.」 (그때 사례도 «자리가 고정일 때» 나온 자막 폭 13 이 자리가 음성을
#       따라가게 된 뒤에도 살아남아 사용자가 쓰려던 훅을 막은 것이었다.)
#    👉 하한이 지키려던 것은 «base 아래로 톤이 얼마나 끌어내릴 수 있나»지 «오디오의
#       절대 속도»가 아니다. 1.10 / 1.25 = 0.88 — 그 **비율**을 지킨다. base 가 1.25 로
#       돌아가면 하한도 정확히 1.10 으로 돌아온다.
#    🔴 이미 구운 음성은 안 바뀐다 — `gen-voice-onetake.py` 는 `base × 역할 배수`라는
#       **다른 식**을 쓴다(이 파생은 연기 지시·그림 프롬프트 쪽이다).
#    🔴 **그리고 톤 델타도 같이 줄여야 한다** — 이게 09-20 변경이 놓친 자리다.
#       그 변경 노트는 곱셈 표(`speeds` 의 역할 배수 1.12·1.19)를 「전역만 내리면 그
#       결정이 전부 살아남는다」로 **옳게** 지켰는데, `rules[].voice.speed` 는
#       **덧셈**이라 같이 안 줄었다. base 1.25 → 1.11 (×0.888)인데 델타 −0.15 는 그대로라
#       그 톤만 혼자 13.5% 를 더 깎아 0.96 이 됐다 — «착지 여운을 조금 늦춘다»가
#       «혼자 1.0 아래로 떨어진다»로 바뀐 것이다.
#       👉 델타를 **정해질 당시의 base(1.25) 기준 비율**로 읽는다. base 1.25 에서는
#          옛 값과 **글자까지 같고**(1.25−0.15 = 1.10 = 1.25×0.88), base 가 움직이면
#          톤 사이의 «상대 관계»가 그대로 따라온다. 곱셈 표에 쓴 논리와 같다.
SPEED_DELTA_REF = 1.25            # 톤 델타가 정해진 시점의 base
SPEED_FLOOR_RATIO = 1.10 / 1.25   # = 0.88 — 톤이 base 아래로 끌어내릴 수 있는 한계


def speed_floor(vmap):
    return round(base_speed(vmap) * SPEED_FLOOR_RATIO, 3)


def tone_speed(vmap, delta):
    """base + 톤 델타 — 델타는 `SPEED_DELTA_REF` 기준 «비율»로 읽는다."""
    return round(base_speed(vmap) * (1 + float(delta) / SPEED_DELTA_REF), 3)


def direct(vmap, d, cut, i, text):
    """(톤, 스타일 프롬프트, 속도) — 목소리 쪽. gen-voice.sh 가 쓴다."""
    r = rule_for(vmap, d, cut, i, text)
    if not r:
        return None
    base = vmap.get("base") or {}
    v = r.get("voice") or {}
    # 🔴 «안 잰 언어»는 여기서 죽는다 — 옛 코드의 `base.get("speed", 1.25)` 는 한국어
    #    수치를 조용히 물려주는 자리였다 (위 `base_speed`).
    speed = tone_speed(vmap, v.get("speed", 0))
    _floor = speed_floor(vmap)
    if speed < _floor - 1e-6:      # 제일 깊은 델타는 하한과 **같다** — 부동소수로 떨어뜨리지 않는다
        raise SystemExit(
            f"❌ 읽기 속도가 {speed} 다 (하한 {_floor} = base {base_speed(vmap)} × {SPEED_FLOOR_RATIO:.2f}). "
            f"톤 «{r.get('tone')}» 에서 나왔다.\n"
            f"   고칠 곳: {vmap.get('_src', '연기맵')} 의 base.speed({base.get('speed')}) 또는 "
            f"그 톤의 voice.speed({v.get('speed', 0)}).\n"
            f"   1.0 은 사용자 청음에서 «너무 느리다»로 기각됐다 (2026-08-19).")
    # 🔴 페르소나는 **화자**가 정한다 (ADR-0033 · 2026-08-19).
    #    전에는 «보이스 이름이 Leda 인가»로 갈랐는데, 그건 나레이터 분리(2026-08-18 폐기)의
    #    잔재다. 이제 갈리는 축은 목소리가 아니라 **시점**이고, 목소리는 그 결과다.
    # 🔴 parent 편은 «나레이터»가 아니라 **부모의 속마음**이다 — 알려주는 게 아니라 겪는 것이다.
    #    나레이터 페르소나를 쓰면 ADR-0033 이 세운 부모 시점이 다시 «해설»로 돌아간다.
    speaker = (d.get("meta") or {}).get("speaker") or "child"
    head = (vmap.get("personas") or {}).get(speaker) or base.get("persona", "")
    # 🔴 **보이스는 화자가 정한다. 규칙의 `voice.name` 은 무시한다.**
    #    규칙 23종에 `"name": "Leda"` 가 박혀 있는데 그건 나레이터 분리 시절의 잔재다.
    #    그걸 우선하면 parent 편이 아이 규칙에 하나라도 걸리는 순간 **조용히 아이 목소리로**
    #    나간다 — 소리는 났으니 아무도 못 잡는다. 그래서 규칙보다 화자를 위에 둔다.
    #    (규칙은 «어떻게 읽나»(톤·스타일·속도)를 정하고, 화자는 «누가 읽나»를 정한다.)
    name = (vmap.get("voices") or {}).get(speaker) or base.get("voice") or "Zephyr"
    style = f"{head}. {v.get('style','')}:"
    # 🔴 **긴 지시문은 TTS 를 조용히 죽인다** (2026-08-19 실측).
    #    같은 문장(「나만 급해졌어…」)·같은 보이스(Kore)로 지시문만 바꿔 재봤다:
    #      · 125자 → **0/7**   · 100자 → 3/3   · 87자 → 4/4
    #    실패는 「오디오 없음(finishReason=OTHER)」이라 이유를 안 준다 — 사람 눈에는
    #    «API 가 불안정하다»로 보이고, 테이크 3번을 다 태우고서야 그 줄이 빠진다.
    #    실제로 한 줄이 12번 연속 실패했고 원인을 찾는 데 굴린 횟수가 그보다 많았다.
    # 🔴 **상한도 원인도 «확정»이 아니다.** 잰 것은 세 점뿐이고 100~125 사이는 안 재봤다.
    #    길이가 기전이라는 것도 확인 못 했다 — 끝 절만 따로 붙인 87자는 3/3 이었고
    #    페르소나만 쓴 것도 2/3 이라, 어느 한 문장이 범인은 아니었다. **길이가 측정된
    #    사례들을 가르는 유일한 축**이라 거기에 건다. 110 은 «성공 확인선(100) 바로 위»다.
    #    더 정확한 문턱이 필요해지면 그때 105·110·115·120 을 각 5회씩 재라.
    if len(style) > STYLE_MAX:
        raise SystemExit(
            f"❌ 연기 지시문이 {len(style)}자다 (상한 {STYLE_MAX}). 이 길이에서 TTS 가 오디오를 안 낸다.\n"
            f"   고칠 곳: brand/acting-map.json 의 personas 또는 그 톤의 style.\n"
            f"   페르소나는 «누가 말하나»만 적는다 — «어떻게»는 톤 쪽이고, 두 곳에 쓰면 길이만 는다.\n"
            f"   문제의 지시문: {style}")
    return r["tone"], style, speed, name


def face(vmap, d, cut):
    """(톤, 시작, 전환, 끝, 전환문장) — 그림·클립 쪽. 컷의 **첫 자막**이 톤을 정한다.

    🔴 표정은 **3단**이다 (2026-08-18 사용자 지시 「표정도 상황을 쪼개라」):
      · `start` → `cutN-a.png` (사건 전)     · `end` → `cutN.png` (사건 후)
      · `turn`  → 그 사이 **전환 순간**. 그림으로 굽지 않고 **클립 프롬프트**에 넣는다.
      · `shift` → 「A 에서 B 로 이렇게 변한다」 한 문장. `motion`(몸)과 **다른 줄**로 넣는다.

    왜 2단이 부족했나: 시작·끝 두 장만 주면 모델이 «앞뒤 사진»을 잇고 그 사이를
    최단거리로 보간한다 — 얼굴은 거의 안 움직이고 몸만 움직인다. 사용자 판정이
    「표정 연기를 못한다」였고, 실측에서도 얼굴만 고정된 클로즈업 컷(cut5)의
    얼굴 대역 변화가 6컷 중 **최소**였다(7.16 대 평균 21.3 — 나머지는 이동 때문).
    """
    ls = lines_of(cut) or [""]
    r = rule_for(vmap, d, cut, 0, ls[0])
    if not r:
        return None
    fc = r.get("face") or {}
    return (r["tone"], fc.get("start", ""), fc.get("turn", ""),
            fc.get("end", ""), fc.get("shift", ""))


def face_other(vmap, d, cut):
    """(시작, 전환, 끝, 전환문장) — **같은 화면의 다른 배우**(대개 부모) 표정.

    🔴 왜 감정의 주인과 다른 얼굴인가 (2026-08-19):
      같은 감정을 두 얼굴에 그대로 복사하면 화면이 한 덩어리가 되고 연기가 죽는다.
      `face.other` 는 **대극**이다 — 한 박자 늦게(부모는 딴 데 보다 돌아본다),
      반대편에서(아이가 신나면 부모는 아직 모른다). 그 시차가 연기다.
    """
    ls = lines_of(cut) or [""]
    r = rule_for(vmap, d, cut, 0, ls[0])
    if not r:
        return None
    o = (r.get("face") or {}).get("other") or {}
    if not o:
        return None
    return (o.get("start", ""), o.get("turn", ""), o.get("end", ""), o.get("shift", ""))


def faces(vmap, d, cut):
    """{배우: (시작, 전환, 끝, 전환문장)} — 이 컷 화면에 선 **모든 배우**의 표정.

    그림·클립 프롬프트가 부르는 자리다. 파생이 기본이고 `cuts[].face`·`cuts[].faceStart`
    가 배우별로 덮어쓴다 (ADR-0018 ②). 규칙을 못 찾거나 `face.other` 가 비면 **None** —
    호출부가 하드 실패시킨다. 조용히 빈 얼굴로 넘기면 그게 «웃는 부모»로 돌아온다.
    """
    got = face(vmap, d, cut)
    if not got:
        return None
    _, start, turn, end, shift = got
    subj = subject(d)
    who = people(d, cut)
    out = {subj: [start, turn, end, shift]}
    if len(who) > 1:
        oth = face_other(vmap, d, cut)
        if not oth:
            return None
        for n in who[1:]:
            out[n] = list(oth)
    for n, t in overrides(cut, "face", subj).items():
        out.setdefault(n, ["", "", "", ""])[2] = t
    for n, t in overrides(cut, "faceStart", subj).items():
        out.setdefault(n, ["", "", "", ""])[0] = t
    # 🔴 `faceTurn`·`faceShift` — 전환 순간과 전환 문장도 배우별로 덮어쓴다 (2026-09-13).
    #    실측: 편 내내 **잠든** 엄마·아빠(물먹고싶어 편)에 파생 `face.other` 가 「딴 곳에 있던
    #    고개가 상대에게 돌아오며 눈이 커진다」를 물려 클립 프롬프트가 잠든 사람을 깨웠다.
    #    `face`(끝)·`faceStart`(시작)만 덮을 수 있어 전환 두 칸은 손이 안 닿았다 — 그림은
    #    맞고 클립만 틀리는 자리라 조용히 틀린다(CLAUDE.md §9).
    for n, t in overrides(cut, "faceTurn", subj).items():
        out.setdefault(n, ["", "", "", ""])[1] = t
    for n, t in overrides(cut, "faceShift", subj).items():
        out.setdefault(n, ["", "", "", ""])[3] = t
    return {n: tuple(v) for n, v in out.items() if n in who}


def other_holes(vmap):
    """부모 표정(`face.other`)이 빈 규칙 목록. 비면 그 편에서 상대역 얼굴에 지시가 안 간다.

    🔴 지시가 없는 자리에 모델은 기본값을 그린다 — **흐뭇하게 웃는 부모**. 「십 분째 신발을
      안 신어」의 급한 아침에도 웃는다. 그래서 빈칸을 «통과»가 아니라 «실패»로 본다.
    """
    out = []
    for r in vmap.get("rules", []):
        o = (r.get("face") or {}).get("other") or {}
        miss = [k for k in ("start", "turn", "end", "shift") if not str(o.get(k, "")).strip()]
        if miss:
            out.append(f"{r['tone']} ({', '.join(miss)})")
    return out


def rows(folder, vmap=None):
    d = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    # 🔴 맵은 **대본의 언어**를 따른다 (T11). `load_map()` 을 그냥 부르면 영문 편이
    #    한국어 지시로 조용히 굽힌다.
    vmap = vmap or load_map_for(d)
    out = []
    for c in d.get("cuts", []):
        for i, t in enumerate(lines_of(c)):
            got = direct(vmap, d, c, i, t)
            out.append((f"{c.get('n')}-{i}", t, got))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--tsv", action="store_true")
    ap.add_argument("--face", action="store_true", help="컷별 표정 지시 (그림 프롬프트용)")
    ap.add_argument("--check", action="store_true")
    a = ap.parse_args()
    if not os.path.isdir(a.folder):
        sys.exit(2)

    d = json.load(open(os.path.join(a.folder, "storyboard.json"), encoding="utf-8"))
    vmap = load_map_for(d)          # 🔴 대본의 언어로 고른다 (T11)

    # 🔴 **쓸 수 없는 감정을 조용히 넘기지 않는다** (T11 · 9/11 함정).
    #    연기맵 규칙에는 «궁금»·«안심» 도 있는데 `card-map.json` 에는 없다 — 그 둘은
    #    `pick-card.py` 에서 죽거나 `gen-voice.py` 에서 normal 로 **조용히** 눌리고,
    #    `scene-prompt.GRADE` 에는 «궁금» 이 아예 없어 그레이드 줄이 통째로 빠진다.
    #    🔴 **파생보다 먼저 본다.** 뒤에 두면 «속도가 안 잰 값이다»(T12)에 가려 영문
    #    편에서는 **영영 안 돈다** — 검사가 실패도 통과도 아닌 채 헛도는 자리다(§9 ③).
    #    🔴 **영문 편에만 건다.** 한국어 재고에는 이미 «궁금» 을 쓴 편이 있고(규칙
    #    «궁금-묻기» 가 2026-08-21 그 편 때문에 생겼다) 지금 막으면 한국어 회귀다.
    #    언어를 안 가리는 판정 자리는 대본 관문(`check-storyboard.py`)이고 이 태스크의
    #    파일 목록 밖이다.
    if a.check and _locale.resolve(d.get("meta")) != "ko":
        bads = bad_emotions(d)
        if bads:
            print("❌ 대본이 «쓸 수 없는» 감정을 썼다 — card-map.json 의 아홉 밖이라 "
                  "카드 고르기가 죽거나 음성이 조용히 normal 로 눌린다:")
            for cn, e in bads:
                print(f"   - 컷{cn}: {e!r}")
            print(f"   가능: {', '.join(sorted(usable_emotions()))}")
            return 1

    if a.face:
        bad = []
        for c in d.get("cuts", []):
            g = face(vmap, d, c)
            fs = faces(vmap, d, c) if g else None
            if not g or not fs:
                bad.append((c.get("n"), "")); continue
            # 🔴 **배우마다 한 줄**이다 (2026-08-19). 배우 ⇥ 시작 ⇥ 전환 ⇥ 끝 ⇥ 전환문장.
            #    전에는 컷당 한 줄이었고 그 한 줄이 밀리 것이었다 — 부모가 선 컷에서
            #    사람이 표를 봐도 «엄마 얼굴이 빠졌다»가 안 보였다.
            #    덮어쓰기(`cuts[].face`·`faceStart`)는 `faces()` 안에서 이미 적용됐다.
            for who, (st, tn, en, sh) in fs.items():
                print("\t".join([f"cut{c.get('n')}", g[0], who, st, tn, en, sh]))
        return 1 if bad else 0

    got = rows(a.folder, vmap)
    bad = [(i, t) for i, t, g in got if g is None]
    if a.tsv:
        for i, t, g in got:
            if g:
                print(f"{i}\t{g[0]}\t{g[2]}\t{g[3]}\t{g[1]}")
    elif not a.check:
        for i, t, g in got:
            if g:
                print(f"  {i}  {g[0]:14} {g[3]:7} {g[2]:>5}배  {t}")
            else:
                print(f"  {i}  ❌ 규칙 없음        {t}")
    if bad:
        print("❌ 연기 지시를 못 찾은 줄이 있다 — brand/voice-map.json 에 규칙을 넣어라:")
        for i, t in bad:
            print(f"   - {i}: {t!r}")
        return 1
    if a.check:
        holes = other_holes(vmap)
        if holes:
            print("❌ 부모 표정(face.other)이 빈 규칙이 있다 — 그 편에서 부모 얼굴에 "
                  "지시가 안 가고, 지시가 없으면 모델은 «웃는 부모»를 그린다:")
            for h in holes:
                print(f"   - {h}")
            return 1
        tones = sorted({g[0] for _, _, g in got if g})
        print(f"✓ 연기 지시 {len(got)}줄 · 톤 {len(tones)}종 ({' · '.join(tones)})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
