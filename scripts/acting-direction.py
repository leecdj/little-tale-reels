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
MAP = os.path.join(ROOT, "brand", "acting-map.json")
CARD_MAP = os.path.join(ROOT, "brand", "card-map.json")

# 🔴 고정 캐스팅 — 배우는 이 셋뿐이다 (brand/assets/character/README.md 가 정본).
CAST = ("밀리", "엄마", "아빠", "토리", "오냐")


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
    text = (str(cut.get("scene", "")) + str(cut.get("motion", ""))
            + str((d.get("meta") or {}).get("casting", "")))
    who = [subj] + [n for n in CAST if n != subj and n in text]
    # 🔴 밀리는 «주인공»이라 이름이 안 적혀도 화면에 있다 (CAST 블록과 같은 가정).
    if "밀리" not in who:
        who.append("밀리")
    return who


def overrides(cut, key, subj):
    """`cuts[].face` · `cuts[].faceStart` 를 {배우: 표정} 으로 읽는다.

    · 문자열 → **감정의 주인** 한 명 몫 (옛 대본 호환 · ADR-0018 ② 덮어쓰기 자리)
    · 딕셔너리 → 배우별. 부모 표정을 컷에서 콕 집는 자리다 (2026-08-19 신설)
      예: `"face": {"밀리": "울음을 참는 얼굴", "엄마": "말문이 막힌 얼굴"}`
    """
    v = cut.get(key)
    if isinstance(v, dict):
        return {k: str(t).strip() for k, t in v.items() if str(t or "").strip()}
    t = str(v or "").strip()
    return {subj: t} if t else {}



def load_map(path=MAP):
    return json.load(open(path, encoding="utf-8"))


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
SPEED_FLOOR = 1.10


def direct(vmap, d, cut, i, text):
    """(톤, 스타일 프롬프트, 속도) — 목소리 쪽. gen-voice.sh 가 쓴다."""
    r = rule_for(vmap, d, cut, i, text)
    if not r:
        return None
    base = vmap.get("base") or {}
    v = r.get("voice") or {}
    speed = round(float(base.get("speed", 1.25)) + float(v.get("speed", 0)), 3)
    if speed < SPEED_FLOOR:
        raise SystemExit(
            f"❌ 읽기 속도가 {speed} 다 (하한 {SPEED_FLOOR}). 톤 «{r.get('tone')}» 에서 나왔다.\n"
            f"   고칠 곳: brand/acting-map.json 의 base.speed({base.get('speed')}) 또는 "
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
    vmap = vmap or load_map()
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

    if a.face:
        import json as _json
        d = _json.load(open(os.path.join(a.folder, "storyboard.json"), encoding="utf-8"))
        vmap = load_map()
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

    got = rows(a.folder)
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
        holes = other_holes(load_map())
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
