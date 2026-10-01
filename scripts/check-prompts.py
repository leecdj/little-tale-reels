#!/usr/bin/env python3
"""장면 프롬프트 관문 — **그림을 굽기 전에** 대본과 프롬프트의 모순을 잡는다.

🔴 왜 생겼나 (2026-08-27 · 위험한물건 편 실측). 그 편은 최종 7장에 **15장**을 구웠다
   (배수 2.1 · $X). 그중 **4장이 «프롬프트를 읽었으면 0원에 막혔을 것»** 이었다:

   · 컷0 재굽기 2장 — `scene` 에 「노란 우비를 입고 빨간 장화를 신은 채」라고 썼는데
     **같은 프롬프트의 CAST 블록이 「NO raincoat and NO rain boots unless the scene
     actually has rain」이라고 명시적으로 반대**하고 있었다. 프롬프트가 자기와 싸웠다.
   · 컷1·컷10 재굽기 2장 — 밀리 옷이 컷마다 달랐다(크림 긴팔/분홍 반팔/파스텔 베스트).
     `meta.props`(편을 관통하는 연속 소품·상태)가 정확히 그 용도인데 안 채워져 있었다.

   같은 편에서 «읽어서 막은» 것도 있다 — 컷2 프롬프트가 「사람은 화면에 없다」인 장면에
   `MILLI is the subject` · `CAST: Milli, a 6-year-old girl` 를 요구하고 있었다.
   그건 굽기 전에 눈으로 잡아 7장을 전부 버리는 사고를 막았다.

🔴 그래서 «읽는다»를 지시로 두지 않는다. **읽어서 찾을 것을 기계가 찾게** 한다 —
   이 레포가 규칙 ⑨·⑯에서 이미 두 번 배운 처방이다(지시로 적으면 안 지켜진다).
   `gen-scenes.sh` 가 시작할 때 이걸 돌리고, 실패하면 **굽지 않는다.**
   한 명령으로 안 묶이면 건너뛴다(삽질방지 ④ 각주와 같은 논지).

사용법:
    python3 scripts/check-prompts.py output/drafts/{슬러그}
    python3 scripts/check-prompts.py output/drafts/{슬러그} --cut 4
"""
import argparse
import importlib.util
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _sibling(name):
    """옆 스크립트를 모듈로 불러온다 (파일명에 `-` 가 있어 import 문을 못 쓴다)."""
    path = os.path.join(ROOT, "scripts", name)
    spec = importlib.util.spec_from_file_location(name[:-3].replace("-", "_"), path)
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


# 프롬프트가 «사람이 주인공»이라고 말하는 표지들 — 사람 없는 장면에 오면 모순이다
HUMAN_MARKERS = ("MILLI is the subject", "CAST (fixed actors", "FACE LOCK",
                 "the MOTHER is the subject", "the FATHER is the subject")
# 장면이 «사람 없음»을 선언하는 말
NO_PERSON = ("사람은 화면에 없다", "사람이 화면에 없다", "사람은 없다", "인물은 없다")
# 라벨이 박히기 쉬운 «상품» 낱말 — 실물엔 상표가 있으니 모델이 글자를 쓴다
# 🔴 «담는 것»(캔·통·병·봉지)은 세지 않는다 — 「스프레이 캔」이 두 개로 세어져 물건 컷
#    전부에 경고가 울었다(첫 실행 실측). 이 검사가 잡으려는 건 **서로 다른 상품이 한 화면에
#    여럿 모인** 자리다(컷10 의 「상자 안에 스프레이·튜브·캡슐」). 문턱을 3으로 둔다.
PRODUCT = ("세제", "스프레이", "튜브", "캡슐", "음료", "접착제", "배터리", "약", "젤리")
PLAIN = ("민무늬", "라벨이 없", "라벨 없", "글자", "상표", "무지")
# 🔴 P8 용 — 프롬프트는 영어라 배우를 영문 이름으로 부른다(`scene-prompt.EN`).
#    「대본에 없는 배우를 프롬프트가 부르나」를 보려면 두 이름을 이어야 한다.
# 🔴 **사본을 두지 않는다 — 정본(`scene-prompt`)에서 읽는다** (2026-09-23).
#    여기 손으로 박아 둔 목록이 조용히 낡았다: 엄마 편 배우 셋을 정본에 등록했는데 이
#    목록만 옛 넷이라, `외할머니`가 선 컷을 **«어른이 없는 장면»**으로 읽고 「없던 어른이
#    화면 끝에 잘린 채 선다」로 반려했다. 배우가 늘 때마다 새는 자리라(하루에 네 번째다 —
#    README·scene-prompt·gen-scenes·acting-direction) 목록을 이어 붙이지 않고 출처를 하나로 만든다.
#    🔴 이름이 «ACTORS_EN» 이라 전 배우처럼 보이지만 **어른 목록**이다 — P8 ② 가 쓰는 자를
#    뜻대로 부른다(`_ADULTS`). 아이를 넣으면 아이 혼자 있는 장면이 «어른이 있는 장면»이 되어
#    그 가드가 헛돈다. 못 읽으면 옛 넷으로 떨어진다(fail-safe).
def _adults_en():
    _en, _names = {}, ("엄마", "아빠", "오냐")
    try:
        _p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "scene-prompt.py")
        _sp = importlib.util.spec_from_file_location("_scene_prompt_canon", _p)
        _m = importlib.util.module_from_spec(_sp)
        _sp.loader.exec_module(_m)
        _en = dict(getattr(_m, "EN", {}) or {})
        _names = tuple(getattr(_m, "ADULTS", ()) or _names)
    except Exception:
        pass
    _out = {n: _en[n] for n in _names if n in _en}
    return _out or {"엄마": "the MOTHER", "아빠": "the FATHER", "오냐": "Grandma Onya"}


_ADULTS = _adults_en()
ACTORS_EN = _ADULTS
# 프롬프트가 **어른을 허가**하는 문구
ADULT_OK = "FOREGROUND FRAGMENT"


def _summons(txt, en):
    """프롬프트가 이 배우를 **불러내나** — 이름이 «나오나»가 아니다.

    🔴 첫 판이 `en in txt` 였는데 화풍 앵커의 COLOUR LOCK 이 「Tori's spiky hair is …」로
      머리색 계약을 말한다. 그건 «이 컷에 토리가 있다»가 아니라 «토리를 그리면 이 색»이다 —
      전 컷이 토리 유령으로 걸렸다. 배우를 실제로 세우는 자리는 셋뿐이다:
      CAST 서명 줄(`· Tori, …`) · 표정표 줄(`· the MOTHER: …`) · 프레임 주인공 선언.
    """
    return (bool(re.search(r"(?m)^\u00b7 *" + re.escape(en) + r"[,:]", txt))
            or (en + " is the subject") in txt)


def cap_lines(c):
    vo = c.get("vo")
    return [v if isinstance(v, str) else (v or {}).get("text", "")
            for v in (vo if isinstance(vo, list) else [vo]) if v]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int)
    a = ap.parse_args()
    folder = a.folder.rstrip("/")

    sb_path = os.path.join(folder, "storyboard.json")
    if not os.path.exists(sb_path):
        sys.exit(f"❌ storyboard.json 없음: {folder}")
    d = json.load(open(sb_path, encoding="utf-8"))
    meta = d.get("meta") or {}
    cuts = [c for c in (d.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard")]
    if a.cut is not None:
        cuts = [c for c in cuts if c.get("n") == a.cut]

    err, warn = [], []
    # 🔴 비 판정은 사라졌다 (2026-09-04 · ADR-0273) — 우비는 모든 컷에 있다.
    #    `_SP` 는 P9 가 `EN`·`face_here()` 로 계속 쓴다.
    _SP = _sibling("scene-prompt.py")
    propcast = {str(x).strip() for x in (meta.get("propCast") or [])}
    props_txt = str(meta.get("props") or "")

    # ── P5. 프롬프트 신선도 ──────────────────────────────────────────────
    # 🔴 대본을 고치고 scene-prompt.py 를 안 돌리면 **낡은 프롬프트로 굽는다.**
    #    CLAUDE.md §9 의 그 병이다 — 「A 를 고쳤는데 A 에서 파생된 B 가 옛것」.
    #    파일은 멀쩡히 있고 스크립트도 성공으로 끝나서 사람 눈에 안 보인다.
    # 🔴 **한 컷은 두 장을 굽는다** (2026-08-31 · ADR-0145). `gen-scenes.sh` 는
    #    `cut{n}.prompt.txt`(끝)와 `cut{n}-a.prompt.txt`(시작) **둘 다** 읽어서 굽는데
    #    이 관문은 여태 끝 파일만 봤다 — 굽는 것의 절반이 무검사로 지나갔다.
    #    시작 파일은 **있을 때만** 본다(끝만 다시 굽는 `--end-only` 경로가 정상이다).
    sb_m = os.path.getmtime(sb_path)
    stale = []
    for c in cuts:
        pf = os.path.join(folder, "scenes", f"cut{c.get('n')}.prompt.txt")
        af = os.path.join(folder, "scenes", f"cut{c.get('n')}-a.prompt.txt")
        if not os.path.exists(pf):
            err.append(f"P5 컷{c.get('n')} 프롬프트가 없다 — "
                       f"`python3 scripts/scene-prompt.py {folder}` 를 먼저 돌려라")
        elif os.path.getmtime(pf) < sb_m - 1:
            stale.append(c.get("n"))
        elif os.path.exists(af) and os.path.getmtime(af) < sb_m - 1:
            stale.append(c.get("n"))
    if stale:
        err.append(f"P5 프롬프트가 대본보다 낡았다: 컷 {stale} — 대본을 고친 뒤 "
                   f"`scene-prompt.py` 를 안 돌렸다. 이대로 구우면 **옛 지시로 그려진다** "
                   f"(CLAUDE.md §9 «A 를 고쳤는데 파생된 B 가 옛것»)")

    # ── P3. 편을 관통하는 연속성이 고정됐나 ─────────────────────────────
    # 🔴 2컷 이상 나오는 배우는 «편 단위»로 상태를 줘야 한다. 컷마다 적으면 모델이 매번
    #    새로 해석한다 — 위험한물건 편에서 밀리 옷이 세 컷 세 벌로 나왔다.
    #    `scene-prompt.props_block()` 이 `meta.props` 를 모든 컷에 주입한다. 여기가
    #    그 필드를 «채웠나»를 본다. (물건 배우는 제외 — 편마다 달라 연속 대상이 아니다)
    seen = {}
    for c in (d.get("cuts") or []):
        f = c.get("face")
        for who in (f.keys() if isinstance(f, dict) else []):
            if who not in propcast:
                seen[who] = seen.get(who, 0) + 1
    multi = sorted(w for w, n in seen.items() if n >= 2)
    # 🔴 **`brand/cast.json` 에 있는 배우는 편이 안 적어도 된다** (2026-10-01 신설).
    #    그 원장이 생기면서 `scene-prompt` 가 편의 배우 묘사를 **걷어 내고** 원장 것으로
    #    갈아 끼운다. 그런데 이 관문은 그걸 몰라서 «편에 적어라»고 막았다 —
    #    묘사를 한 곳으로 모으자 **그 모은 것을 쓰지 말라고 막는** 꼴이 됐다.
    #    (CLAUDE.md §9 의 거울상: 규칙을 세우려던 가드가 그 규칙을 막는 자리다)
    _ledger = set()
    try:
        import json as _json, os as _os
        with open(_os.path.join(str(ROOT), "brand", "cast.json"), encoding="utf-8") as _f:
            _ledger = set((_json.load(_f).get("actors") or {}).keys())
    except FileNotFoundError:
        pass
    except Exception as _e:
        print(f"  🔺 brand/cast.json 을 못 읽었다({_e}) — 편에 적혔는지로만 본다", file=sys.stderr)
    missing = [w for w in multi if w not in props_txt and w not in _ledger]
    if missing:
        err.append(f"P3 {missing} 가 2컷 이상 나오는데 `meta.props` 에 없다 — "
                   f"의상·머리·소품 상태를 **편 단위로** 박아라(그 필드가 모든 컷 "
                   f"프롬프트에 CONTINUITY 로 들어간다). 안 박으면 컷마다 옷이 갈린다 "
                   f"— 위험한물건 편에서 세 컷 세 벌로 실측됐다. 지금 값: {props_txt[:60]!r}")

    # ── 컷별 ────────────────────────────────────────────────────────────
    for c in cuts:
        n = c.get("n")
        scene = str(c.get("scene") or "")
        # 🔴 배우 판정은 `scene-prompt.cast_here()` 와 **같은 재료**를 봐야 한다 —
        #    거기가 `scene + motion` 이다. 여기만 scene 만 보면 게이트가 헛돈다.
        scene_motion = scene + str(c.get("motion") or "")
        pf = os.path.join(folder, "scenes", f"cut{n}.prompt.txt")
        af = os.path.join(folder, "scenes", f"cut{n}-a.prompt.txt")
        prompt = open(pf, encoding="utf-8").read() if os.path.exists(pf) else ""
        startp = open(af, encoding="utf-8").read() if os.path.exists(af) else ""
        # 🔴 아래 규칙은 «굽기 전 브리프»에 대한 것이다. 브리프는 컷당 둘이다(ADR-0145).
        briefs = [("끝", prompt)] + ([("시작", startp)] if startp else [])

        # ── P1. «사람 없음» 장면에 사람 지시 ────────────────────────────
        # 🔴 이게 위험한물건 편에서 7장을 살린 그 모순이다. 장면은 「사람은 화면에 없다」인데
        #    프롬프트가 「MILLI is the subject / CAST: Milli, a 6-year-old girl」 를 요구했다.
        #    그대로 구우면 **밀리가 스프레이를 든 그림**이 나온다.
        if any(k in scene for k in NO_PERSON):
            for tag, txt in briefs:          # 🔴 끝·시작 둘 다 (ADR-0145)
                hit = [m for m in HUMAN_MARKERS if m in txt]
                if hit:
                    err.append(f"P1 컷{n} {tag} 그림 — 장면은 «사람 없음»인데 프롬프트가 "
                               f"사람을 요구한다: {hit} — 이대로 구우면 사람이 그려진다. "
                               f"물건 컷이면 `cuts[].face` 를 딕셔너리로 두고 키를 "
                               f"`meta.propCast` 에 등록해라 (ADR-0082 ⑥)")

        # ── P2. (폐지) 비 없는 장면의 우비·장화 ── (2026-09-04 · ADR-0273)
        # 🔴 전제가 죽었다. 우비는 날씨가 아니라 **서명**이고 모든 컷에 있다.
        #    되살리지 마라 — 되살리면 COSTUME_LOCK 과 다시 반대말을 한다.

        # ── P4. 라벨이 박힐 자리 ────────────────────────────────────────
        # 🔴 실물 제품엔 상표가 있으니 모델이 글자를 쓴다. FRAME 이 「글자·로고 금지」를
        #    말하는데도 뚫렸다(위험한물건 컷10 의 「hesive」). 상품이 여럿 모인 컷이 그 자리다.
        prods = [p for p in PRODUCT if p in scene]
        if len(prods) >= 3 and not any(p in scene for p in PLAIN):
            warn.append(f"P4 컷{n} 장면에 상품이 여럿이다({prods}) — 실물엔 상표가 있어 "
                        f"모델이 **글자를 그린다**. 「라벨이 없는 민무늬」를 장면에 "
                        f"적어라(FRAME 의 글자 금지만으로는 뚫렸다 · 컷10 실측)")

        # ── P8. 프롬프트가 «자기 장면»과 싸우나 ─────────────────────────
        # 🔴 왜 새 규칙인가 (2026-08-31 · ADR-0145). 위 P1~P3 은 이 계열을 잡으라고
        #    만들어졌는데 **부부싸움 편 시작 그림 7장 중 6장의 결함을 하나도 못 잡았다.**
        #    이유가 둘이고 둘 다 구조적이다:
        #      · P1·P5 만 프롬프트 파일을 읽는데 **끝 파일만** 읽었다(위에서 고쳤다).
        #      · P2·P3 은 프롬프트를 아예 안 본다 — 대본만 본다. 즉 **«생성기가 만든
        #        브리프»가 «그 브리프가 나온 장면»과 맞는지 보는 규칙이 하나도 없었다.**
        #    그래서 그 자리를 만든다. 셋 다 실제로 그림을 버린 자리다.
        if startp and "SCENE:" not in startp:
            err.append(f"P8 컷{n} 시작 프롬프트에 SCENE 이 없다 — 무대(누가·무엇을 입고·"
                       f"어디에)가 없으면 CAST·FRAME 의 무조건문에 **반대할 것이 없어** "
                       f"모델이 그대로 그린다(부부싸움 편 실측: 유령 어른 5/7 · 의상 2/7). "
                       f"`scene-prompt.py` 를 다시 돌려라 (ADR-0145)")
        for tag, txt in briefs:
            # ① 대본에 없는 배우를 프롬프트가 부른다
            ghost = sorted(ko for ko, en in ACTORS_EN.items()
                           if _summons(txt, en) and ko not in scene_motion)
            if ghost:
                err.append(f"P8 컷{n} {tag} 그림 — 장면에 없는 배우를 프롬프트가 부른다: "
                           f"{ghost}. 서명·표정표·프레임 지시는 **장면이 정본**이다"
                           f"(`scene-prompt.cast_here()`). 그 배우가 나와야 하면 장면에 "
                           f"쓰고, 아니면 `brand/acting-map.json` 파생을 고쳐라")
            # ② 어른이 없는 장면에 «어른은 앞쪽 조각으로» 허가가 붙었다
            if ADULT_OK in txt and not any(k in scene_motion for k in ACTORS_EN):
                err.append(f"P8 컷{n} {tag} 그림 — 장면에 어른이 없는데 프롬프트가 «어른은 "
                           f"앞쪽 조각으로»를 허가한다. 「어떻게 그릴지」가 「그려도 된다」로 "
                           f"읽혀 **없던 어른이 화면 끝에 잘린 채** 선다(실측 5/7)")
            # ③ (폐지) 비 없는 장면에 우비·장화 강제 ── (2026-09-04 · ADR-0273)
            #    P2 와 같이 죽는다 — 우비는 모든 컷에 있으므로 COSTUME LOCK 이 늘 걸린다.

        # ── P9. 프롬프트가 «프레임 밖 얼굴»을 주문하나 ──────────────────
        # 🔴 P8 ① 의 **거울상**이다 (2026-08-31 · ADR-0149). 저기는 「장면에 없는 배우를
        #    프롬프트가 부른다」, 여기는 「장면이 **얼굴을 프레임 밖에 둔** 배우의 얼굴을
        #    프롬프트가 주문한다」. 사람은 화면에 있다 — 벽 저쪽 다리와 그림자로 —
        #    그래서 P8 이 안 운다. 실측(부부싸움 컷4): 장면이 「두 사람의 얼굴과 몸통은
        #    벽 저쪽에 있다」인데 브리프가 「Draw EVERY face … the MOTHER: …」였고,
        #    두 롤 다 어른이 아이 방 안에 섰다.
        # 🔴 명단은 **브리프의 ROSTER 에서 읽는다** — 생성기의 `cast_here` 결과가 거기
        #    그대로 박혀 있다(ADR-0145 ③). 여기서 명단을 다시 파생하면 두 판정이 갈리고,
        #    한 사람만 넘겨 물으면 「그 사람 이름이 없는 부재 문장」이 전부 그에게 물려
        #    **멀쩡한 브리프가 걸린다**(재고에서 실측으로 확인했다). 명단이 없는 브리프는
        #    ADR-0145 이전 판이라 P5·P8 이 이미 잡는다 — 여기서는 건너뛴다.
        for tag, txt in briefs:
            m = re.search(r"ARE EXACTLY: (.+?) — and NOBODY ELSE", txt)
            if not m:
                continue
            _ko = {v: k for k, v in _SP.EN.items()}
            roster = [_ko[x.strip()] for x in m.group(1).split(",") if x.strip() in _ko]
            seen = _SP.face_here(c, roster) if roster else []
            gone = [w for w in roster if w not in seen] if seen else []
            demand = [w for w in gone
                      if re.search(r"(?m)^\u00b7 *" + re.escape(_SP.EN[w]) + r":", txt)]
            if demand:
                err.append(f"P9 컷{n} {tag} 그림 — 장면이 얼굴을 프레임 밖에 둔 배우의 "
                           f"표정을 프롬프트가 주문한다: {demand}. 그 사람은 명단에 "
                           f"남아야 하지만(다리·그림자가 그림의 요점이다) **얼굴 줄은 "
                           f"나가면 안 된다** — 모델은 그 모순을 «얼굴을 그리는» 쪽으로 "
                           f"푼다(부부싸움 컷4 실측 2롤). "
                           f"`python3 scripts/scene-prompt.py {folder}` 로 다시 조립해라 "
                           f"(ADR-0149)")

            # ── P13. 얼굴이 화면 밖인 사람을 **머릿수에 센다** ── (2026-10-01 · ADR-0583)
            #
            # 🔴 **P9 와 이웃이지만 다른 병이다.** P9 는 「명단에 남되 얼굴 줄은 빼라」를
            #    본다. P13 은 **머릿수 자체**를 본다 — ROSTER 가 "that is N people" 로
            #    세는데, 그 N 에 **얼굴이 화면 밖인 사람**이 들어가면 모델은 그를
            #    «한 사람»으로 알고 **통째로 그린다.**
            # 🔴 실측(2026-10-01 · EP.27 놀이터 컷5): 대본은 「밀리 얼굴 클로즈업 55% ·
            #    엄마는 손과 팔만 · 얼굴은 화면 밖」인데 **전신 투샷 + 엄마 머리**가
            #    나왔다. 원인은 `motion` 에 「엄마의 손」이라고 **이름이 적혀** 파생이
            #    그를 화면에 세운 것이었다. `cuts[].who` 로 머릿수를 1명으로 못 박으니
            #    손·팔 조각으로 돌아왔다.
            # 🔴 자동으로 못 고친다 — 누가 조각인지는 사람이 안다. **`who` 를 적으라고**
            #    말한다(파생이 기본, 대본 필드가 덮어쓰기 · ADR-0018 ②).
            if len(roster) > 1 and not c.get("who"):
                _scene_txt = str(c.get("scene") or "")
                if re.search(r"얼굴[은이]?\s*(?:전부\s*)?화면\s*밖", _scene_txt):
                    err.append(
                        f"P13 컷{n} {tag} 그림 — 장면이 「얼굴은 화면 밖」이라고 적어 "
                        f"놓고 머릿수는 **{len(roster)}명**이다({', '.join(roster)}). "
                        f"ROSTER 가 «that is {len(roster)} people» 로 세면 모델은 그 "
                        f"사람을 **통째로 그린다** — 클로즈업 대본이 전신 투샷으로 "
                        f"나온 자리다(2026-10-01 실측). 화면에 **얼굴이 드는 사람만** "
                        f"`cuts[].who` 에 적어라 — 조각(손·팔·어깨)은 scene 글로 "
                        f"남겨 두면 그대로 그려진다")

        # ── P11. 대사 컷에 화자의 입이 화면에 있나 ── (2026-09-17 · ADR 은 스프린트 뒤)
        # 🔴 **네 편 연속으로 같은 자리가 걸렸다** — 밥먹다일어나·안아파·오분만·몰라만해의
        #    「엄마 대사」 컷이 전부 «두 사람이 같이 보이게 물러난 화면»으로 쓰여 있었고,
        #    구워 보니 엄마 얼굴이 손톱만 해서 **입이 안 읽혔다.** 그 컷의 값은 입인데
        #    (ADR-0335 「대사는 입」) 장면 글이 그걸 못 쓰게 써 놨다. 두 편은 돈을 내고
        #    다시 뽑았다. 사람이 매번 같은 지적을 하면 기계가 없는 것이다(LESSONS).
        #    🔴 자는 **두 개**다 — ⓐ`shot:"insert"`(얼굴 없는 상판)이면 대사와 정면으로
        #    싸운다(실측: 그 필드가 남아 있어 두 롤을 날렸다) ⓑ장면 글에 화자 얼굴이
        #    «얼마나 크게» 서는지가 없으면 모델은 방을 통째로 잡는다.
        #    통과하는 꼴: 「엄마의 얼굴에 붙은 오버숄더 화면 … 얼굴이 화면 가로의 40~50%」.
        # 🔴 **화자가 화면 밖인 컷은 이 자가 안 닿는다** (2026-09-23 · 엄마 편 신설).
        #    이 규칙은 「대사는 입」(ADR-0335)에서 왔고, 그 전제는 «화자가 화면에 있다»다.
        #    속마음 극장의 둘째 형식인 **엄마 편**은 그 전제가 깨진다:
        #      · 엄마는 **얼굴이 어느 컷에도 안 나온다**(뒷모습·손만 — 사장님 확정 2026-09-22
        #        「부모는 엄마 한 명, 얼굴 클로즈업 금지」). 그런데 소리 내어 말한다.
        #      · 닫힌 문 뒤에서 나는 목소리처럼 **화자가 아예 프레임 밖**인 컷도 있다.
        #    이 컷들에 얼굴 크기를 적으라고 하면 규칙이 형식과 정면으로 싸운다.
        #    👉 `cuts[].voOffScreen` 에 **이유를 적으면** 건너뛴다 — 빈 값·`true` 로는 안 열린다
        #       (`cuts[].freezeOk`·`meta.overLength` 와 같은 관용구다: 면제는 조용하지 않다).
        #    🔴 화자가 화면에 서는 컷은 한 글자도 안 바뀐다 — 그 컷의 값은 여전히 입이다.
        _spk = [w for w in (c.get("voWho") or []) if str(w or "").strip()]
        _off = c.get("voOffScreen")
        if _spk and isinstance(_off, str) and len(_off.strip()) >= 10:
            warn.append(f"P11 컷{n} 건너뜀 — 화자가 화면 밖이다: {_off.strip()}")
        elif _spk and not c.get("rcard"):
            _sc = str(c.get("scene") or "")
            if str(c.get("shot") or "") == "insert":
                err.append(f"P11 컷{n} 은 «{_spk[0]}» 가 소리 내어 말하는 컷인데 "
                           f"`shot:\"insert\"` 다 — 인서트는 얼굴 없는 상판 화면이라 "
                           f"화자의 입이 화면에 없다. 대사 컷이면 그 필드를 지워라 "
                           f"(ADR-0335 「대사는 입」)")
            # 🔴 **한 문장 안에서** 「얼굴」과 「화면 가로의 NN%」가 같이 있어야 한다.
            #    낱말 인접으로 재면 1편 컷4(「얼굴이 카메라를 향해 열려 있고 화면 가로의
            #    45~55%를 차지하며」)처럼 **맞게 쓴 편을 반려한다** — 이 레포가 S81·P8 에서
            #    이미 두 번 앓은 병이다(CLAUDE.md §9 «헛도는 게이트»).
            elif not any(("얼굴" in _s and re.search(r"화면\s*가로의\s*\d", _s))
                         for _s in re.split(r"[.。\n]", _sc)):
                err.append(f"P11 컷{n} 은 «{_spk[0]}» 가 소리 내어 말하는 컷인데 장면 글에 "
                           f"**화자 얼굴 크기**가 없다 — 없으면 모델이 방을 통째로 잡아 "
                           f"입이 안 읽힌다(네 편 실측 · 두 편은 다시 뽑았다). "
                           f"「{_spk[0]}의 얼굴에 붙은 오버숄더 화면 … 얼굴이 화면 가로의 "
                           f"40~50%를 차지한다」 처럼 적어라")

        # ── P6. 표정이 부위 상태로 쓰였나 ───────────────────────────────
        # 🔴 삽질방지 ⑩ — 감정 이름을 주면 모델이 미소로 그린다. 「pretending to be brave」가
        #    미소로 나와 컷 하나를 세 번 태웠다. 여기선 `cuts[].face` 덮어쓰기만 본다.
        f = c.get("face")
        for who, t in (f.items() if isinstance(f, dict) else []):
            t = str(t or "")
            if not re.search(r"눈|입|눈썹|이마|턱|볼|어깨|팔|손", t):
                warn.append(f"P6 컷{n}.face[{who}] 에 부위가 없다: {t[:34]!r} — 표정은 "
                            f"«감정 이름»이 아니라 «부위 상태»로 쓴다(삽질방지 ⑩)")

    # ── P7. 그림을 구운 뒤로 «자막만» 바뀌었나 ──────────────────────────
    # 🔴 P5(위)는 **시각**을 본다 — 대본을 고치고 `scene-prompt.py` 를 다시 돌리면
    #    «최신»이 되어 통과한다. 낡은 건 파일 시각이 아니라 **뜻**이었다.
    #    그 자리를 `check-scene-sync.py` 가 본다. **경고 전용이라 굽기를 막지 않는다** —
    #    자막을 고쳐도 그림이 그대로 맞는 경우가 훨씬 많다(그 파일 머리말에 실측이 있다).
    #    🔴 파일이 사라지면 여기서 **하드 실패**한다 — 조용히 건너뛰지 않는다(§9).
    sync_warn, sync_note = _sibling("check-scene-sync.py").audit(folder, a.cut)
    warn.extend(sync_warn)

    for w in warn:
        print("   🔺 " + w)
    print("   " + sync_note)
    if err:
        print("❌ 프롬프트 관문 실패:")
        for e in err:
            print("   - " + e)
        print("   🔴 여기서 막는 이유: 이 뒤가 **과금**이다. 그림 1장 $X · "
              "클립 1개 $X (docs/COST.md)")
        sys.exit(1)
    print(f"✓ 프롬프트 관문 통과 · 컷 {len(cuts)}개"
          + (f" · 경고 {len(warn)}건" if warn else ""))


if __name__ == "__main__":
    main()
