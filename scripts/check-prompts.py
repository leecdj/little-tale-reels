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
# 비가 와야만 허용되는 의상 (CAST 블록이 그렇게 쓰여 있다)
RAIN_ONLY = ("우비", "장화", "레인코트")
# 🔴 «비» 를 그냥 찾으면 안 된다 — **「우비」 안에 「비」가 있다.** 첫 테스트에서 이 검사가
#    항상 통과했다(한글 부분문자열 함정). 그래서 ① 의상 낱말을 먼저 지우고 ② 남은 글에서
#    찾는다. 「눈」도 단독으로 쓰지 않는다 — 눈썹·눈물·눈빛에 걸린다.
RAIN_WORDS = ("비가", "비를", "비 오", "비에", "빗물", "빗방울", "소나기", "우산",
              "젖", "눈이 오", "눈이 내", "눈길", "눈밭", "폭우")
# 라벨이 박히기 쉬운 «상품» 낱말 — 실물엔 상표가 있으니 모델이 글자를 쓴다
# 🔴 «담는 것»(캔·통·병·봉지)은 세지 않는다 — 「스프레이 캔」이 두 개로 세어져 물건 컷
#    전부에 경고가 울었다(첫 실행 실측). 이 검사가 잡으려는 건 **서로 다른 상품이 한 화면에
#    여럿 모인** 자리다(컷10 의 「상자 안에 스프레이·튜브·캡슐」). 문턱을 3으로 둔다.
PRODUCT = ("세제", "스프레이", "튜브", "캡슐", "음료", "접착제", "배터리", "약", "젤리")
PLAIN = ("민무늬", "라벨이 없", "라벨 없", "글자", "상표", "무지")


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
    propcast = {str(x).strip() for x in (meta.get("propCast") or [])}
    props_txt = str(meta.get("props") or "")

    # ── P5. 프롬프트 신선도 ──────────────────────────────────────────────
    # 🔴 대본을 고치고 scene-prompt.py 를 안 돌리면 **낡은 프롬프트로 굽는다.**
    #    CLAUDE.md §9 의 그 병이다 — 「A 를 고쳤는데 A 에서 파생된 B 가 옛것」.
    #    파일은 멀쩡히 있고 스크립트도 성공으로 끝나서 사람 눈에 안 보인다.
    sb_m = os.path.getmtime(sb_path)
    stale = []
    for c in cuts:
        pf = os.path.join(folder, "scenes", f"cut{c.get('n')}.prompt.txt")
        if not os.path.exists(pf):
            err.append(f"P5 컷{c.get('n')} 프롬프트가 없다 — "
                       f"`python3 scripts/scene-prompt.py {folder}` 를 먼저 돌려라")
        elif os.path.getmtime(pf) < sb_m - 1:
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
    missing = [w for w in multi if w not in props_txt]
    if missing:
        err.append(f"P3 {missing} 가 2컷 이상 나오는데 `meta.props` 에 없다 — "
                   f"의상·머리·소품 상태를 **편 단위로** 박아라(그 필드가 모든 컷 "
                   f"프롬프트에 CONTINUITY 로 들어간다). 안 박으면 컷마다 옷이 갈린다 "
                   f"— 위험한물건 편에서 세 컷 세 벌로 실측됐다. 지금 값: {props_txt[:60]!r}")

    # ── 컷별 ────────────────────────────────────────────────────────────
    for c in cuts:
        n = c.get("n")
        scene = str(c.get("scene") or "")
        pf = os.path.join(folder, "scenes", f"cut{n}.prompt.txt")
        prompt = open(pf, encoding="utf-8").read() if os.path.exists(pf) else ""

        # ── P1. «사람 없음» 장면에 사람 지시 ────────────────────────────
        # 🔴 이게 위험한물건 편에서 7장을 살린 그 모순이다. 장면은 「사람은 화면에 없다」인데
        #    프롬프트가 「MILLI is the subject / CAST: Milli, a 6-year-old girl」 를 요구했다.
        #    그대로 구우면 **밀리가 스프레이를 든 그림**이 나온다.
        if any(k in scene for k in NO_PERSON):
            hit = [m for m in HUMAN_MARKERS if m in prompt]
            if hit:
                err.append(f"P1 컷{n} 장면은 «사람 없음»인데 프롬프트가 사람을 요구한다: "
                           f"{hit} — 이대로 구우면 사람이 그려진다. 물건 컷이면 "
                           f"`cuts[].face` 를 딕셔너리로 두고 키를 `meta.propCast` 에 "
                           f"등록해라 (ADR-0082 ⑥)")

        # ── P2. 비 없는 장면의 우비·장화 ────────────────────────────────
        # 🔴 CAST 블록이 「NO raincoat and NO rain boots unless the scene actually has
        #    rain」 이다. scene 에 우비를 쓰면 **프롬프트가 자기와 싸운다.**
        #    실측: 위험한물건 컷0 을 두 번 버렸다. 서명은 얼굴·머리지 옷이 아니다.
        wear = [w for w in RAIN_ONLY if w in scene]
        _dry = scene
        for w in RAIN_ONLY:                  # 의상 낱말을 지운 뒤에 비를 찾는다
            _dry = _dry.replace(w, "")
        if wear and not any(r in _dry for r in RAIN_WORDS):
            err.append(f"P2 컷{n} 장면에 {wear} 가 있는데 비·눈이 없다 — 같은 프롬프트의 "
                       f"CAST 블록이 「비가 올 때만」이라고 금지한다. 캐스팅 서명은 "
                       f"**얼굴·머리**다(brand/assets/character/README.md). 평상복으로 써라")

        # ── P4. 라벨이 박힐 자리 ────────────────────────────────────────
        # 🔴 실물 제품엔 상표가 있으니 모델이 글자를 쓴다. FRAME 이 「글자·로고 금지」를
        #    말하는데도 뚫렸다(위험한물건 컷10 의 「hesive」). 상품이 여럿 모인 컷이 그 자리다.
        prods = [p for p in PRODUCT if p in scene]
        if len(prods) >= 3 and not any(p in scene for p in PLAIN):
            warn.append(f"P4 컷{n} 장면에 상품이 여럿이다({prods}) — 실물엔 상표가 있어 "
                        f"모델이 **글자를 그린다**. 「라벨이 없는 민무늬」를 장면에 "
                        f"적어라(FRAME 의 글자 금지만으로는 뚫렸다 · 컷10 실측)")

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
