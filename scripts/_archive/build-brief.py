#!/usr/bin/env python3
"""brief.json → slides.json (렌더 입력)

왜 컴파일인가 (2026-09-03 · ADR-0255):
    `brief.json` 은 **사람이 쓰는 계약**이다 — 근거 id 가 붙고, 장 유형이 뜻으로 적힌다.
    `slides.json` 은 **렌더러가 읽는 입력**이다. 둘을 하나로 두면 둘 중 하나가 진다:
    근거를 못 달거나(렌더 스키마엔 자리가 없다), 렌더러가 근거를 알아야 하거나.
    `build-note-slides.py` 가 2026-08-25 에 같은 이유로 생겼다 — 「두 판이 갈렸다」.

    🔴 그래서 렌더·픽셀 게이트·캡션·R2·버퍼를 **한 줄도 안 고친다.**

🔴 계약을 통과 못 하면 **굽지 않는다.** 컴파일러가 잘못된 입력을 받아 그럴듯한 출력을
   내면, 그 뒤 게이트는 전부 «맞는 모양의 틀린 것»을 검사하게 된다.

사용법:
    python3 scripts/build-brief.py output/drafts/{슬러그}
    python3 scripts/build-brief.py output/drafts/{슬러그} --print
"""
import argparse
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "scripts"))

import importlib.util

_spec = importlib.util.spec_from_file_location(
    "check_brief", os.path.join(ROOT, "scripts", "check-brief.py"))
CB = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(CB)

RUNHEAD = "Little Tale · [[AI 시대]] 교육"   # 🔴 색 강조 (2026-09-04 사용자 지시)


# 🔴 CTA 고정 문안. 여기 한 곳에서만 온다 — 편마다 적으면 흐르고, 두 곳에 적으면 갈린다.
CTA_TITLE = "[[AI 시대]]에 살아갈 우리 아이,\n집에서 할 수 있는 교육을 정리해요"
CTA_SAVE = "📌 저장해 두고 오늘 저녁에 한 번 써 보세요"


def compile_slides(d, edtech):
    """brief.json 의 장 → slides.json 의 장. 자리(pg)와 배경은 여기서 채운다."""
    runhead = d.get("runhead") or RUNHEAD
    slides = d.get("slides") or []
    total = len(slides)
    out = []

    for i, s in enumerate(slides):
        t = s["t"]
        pg = f"{i+1:02d} / {total:02d}"
        base = {"bg": "paper"}

        if t == "cover":
            out.append({**base, "type": "brief-cover",
                        "runhead": s.get("runhead", "[[AI 시대]], 아이를 위한 새로운 교육"),
                        "pg": "",
                        "title": s["title"],
                        **({"sub": s["sub"]} if s.get("sub") else {}),
                        # 🔴 배지를 뺐다 (2026-09-04 사용자 지시). 「근거 N편」이 실제
                        #    보이는 «근거» 라벨(3장)·「증거」 라벨(1장) 수와 안 맞아
                        #    보인다는 지적을 받았다 — 표지에서 숫자를 약속하지 않는다.
                        #    `s.badge` 를 직접 준 편만 예외로 켤 수 있다(기본은 없음).
                        **({"badge": s["badge"]} if s.get("badge") else {}),
                        **({"notes": s["notes"]} if s.get("notes") else {}),
                        # 🔴 사진 판 — 있으면 지면 전체가 사진이 된다 (2026-09-04)
                        **({"photo": s["photo"]} if s.get("photo") else {}),
                        # 🔴 훅 인용 줄 — 릴스와 카드뉴스를 한 브랜드로 잇는 자리 (ADR-0300)
                        **({"hookline": s["hookline"]} if s.get("hookline") else {}),
                        **({"guide": s["guide"]} if "guide" in s else {}),
                        "byline": d.get("byline", "")})
        elif t == "editor":
            # 🔴 작가의 생각 — 근거가 «밖의 사실»이라면 여기는 «그게 우리 아이에게
            #   무슨 뜻인가»다. 화자가 지는 자리라 서명이 붙는다 (ADR-0300)
            out.append({**base, "type": "editor", "pg": pg,
                        "runhead": s.get("runhead", runhead),
                        **({"title": s["title"]} if s.get("title") else {}),
                        "lead": s.get("lead") or [],
                        "sign": s.get("sign", d.get("byline", ""))})
        elif t == "saying":
            # 🔴 인용 전면 — 실존 인물 «얼굴»을 못 쓰는 자리를 «말»로 채운다 (ADR-0300)
            out.append({**base, "type": "saying", "pg": pg,
                        "runhead": s.get("runhead", runhead),
                        **({"who": s["who"]} if s.get("who") else {}),
                        "line": s["line"],
                        **({"name": s["name"]} if s.get("name") else {}),
                        **({"src": s["src"]} if s.get("src") else {}),
                        # 🔴 사진은 라이선스 표기(`credit`)와 **한 몸**으로 간다
                        **({"photo": s["photo"]} if s.get("photo") else {})})
        elif t == "beats":
            ax = s.get("axis", "change")
            if ax not in ("change", "compare"):
                raise SystemExit(
                    f"❌ {i+1}장 beats 의 axis 가 «{ax}» 예요 — change(전·후, 화살표 있음) "
                    f"또는 compare(서로 다른 자, 화살표 없음) 중 하나여야 합니다.\n"
                    f"   오타를 조용히 기본값으로 떨어뜨리면 화살표가 다시 서고, "
                    f"그러면 없는 변화를 지어냅니다.")
            out.append({**base, "type": "beats", "pg": pg,
                        "runhead": s.get("runhead", runhead),
                        **({"kicker": s["kicker"]} if s.get("kicker") else {}),
                        "title": s["title"], "rows": s.get("rows") or [],
                        # 표 머리 — 기본은 «지금 → 앞으로». 과거 대조를 쓰는 편은 직접 준다
                        **{k: s[k] for k in ("colL", "colR") if s.get(k)},
                        # 🔴 두 칸을 잰 «자»가 같은가 (2026-09-04). 기본 change 는 전·후라
                        #   화살표가 서고, compare 는 서로 다른 자라 화살표를 뺀다 —
                        #   자가 다른데 화살표를 세우면 원장에 없는 변화를 지어낸다.
                        **({"axis": s["axis"]} if s.get("axis") else {}),
                        **({"foot": s["foot"]} if s.get("foot") else {})})
        elif t in ("alarm", "bridge"):
            # 🔴 `sign` 은 **다리에서만** 뜻이 있다 (2026-09-05 사용자 지시). 의견 장과
            #    다리를 «한 사람의 생각» 두 장으로 붙이려면 다리도 이름을 머리에 세워야
            #    한다 — 안 적은 편은 그대로 없이 나간다(옛 편이 안 바뀐다).
            out.append({**base, "type": t, "pg": pg,
                        "runhead": s.get("runhead", runhead),
                        **({"kicker": s["kicker"]} if s.get("kicker") else {}),
                        "title": s["title"],
                        **({"lead": s["lead"]} if s.get("lead") else {}),
                        **({"sign": s["sign"]} if s.get("sign") else {}),
                        **({"guide": s["guide"]} if "guide" in s else {})})
        elif t == "editor":
            # ── 에디터의 생각 (2026-09-05 · ADR-0298) ──────────────────────
            # 🔴 «의견»이 지면에 서는 유일한 자리다. 그래서 `fact` 를 **안 받는다** —
            #    받는 자리를 만들어 두면 다음 사람이 근거를 붙여 전망을 «사실»로 만든다.
            #    (check-brief E23 이 그걸 반려한다.)
            # 🔴 서명은 편이 안 적으면 byline 이 대신 선다. 이름 없는 의견은 이 지면에서
            #    «근거»로 읽힌다 — 러닝헤더가 「Little Tale · AI 시대 교육」이라 더 그렇다.
            out.append({**base, "type": "editor", "pg": pg,
                        "runhead": s.get("runhead", runhead),
                        **({"kicker": s["kicker"]} if s.get("kicker") else {}),
                        "title": s["title"],
                        **({"lead": s["lead"]} if s.get("lead") else {}),
                        "sign": s.get("sign") or d.get("byline", "")})
        elif t == "paper":
            out.append({**base, "type": "paper",
                        "runhead": s.get("runhead", runhead),
                        "no": pg,  # 🔴 항상 절대 위치다 (2026-09-04) — 편에서 직접 준 「01」 값이 있어도 안 쓴다. 덮어쓸 수 있게 두면 그 카드부터 다시 안 맞기 시작한다
                        **{k: s[k] for k in
                           ("kicker", "title", "lead", "quote", "fig", "evidence", "limit", "foot")
                           if s.get(k)}})
        elif t == "swap":
            # 예전/지금 대조는 `paper` 의 swapbox 를 그대로 쓴다 — 새 판을 안 만든다
            out.append({**base, "type": "paper",
                        "runhead": s.get("runhead", runhead),
                        "no": pg,  # 🔴 항상 절대 위치다 (2026-09-04) — 편에서 직접 준 「01」 값이 있어도 안 쓴다. 덮어쓸 수 있게 두면 그 카드부터 다시 안 맞기 시작한다
                        "title": s.get("title", ""),
                        **({"lead": s["lead"]} if s.get("lead") else {}),
                        "swapL": (s.get("then") or {}).get("label", "예전 정답"),
                        "swapR": (s.get("now") or {}).get("label", "지금 정답"),
                        "swap": [{"said": (s.get("then") or {}).get("text", ""),
                                  "alt": (s.get("now") or {}).get("text", "")}]})
        elif t == "today":
            out.append({**base, "type": "today", "pg": pg,
                        "runhead": s.get("runhead", runhead),
                        **({"kicker": s["kicker"]} if s.get("kicker") else {}),
                        **({"title": s["title"]} if s.get("title") else {}),
                        "line": s["line"],
                        **({"how": s["how"]} if s.get("how") else {}),
                        # 🔴 «뺄 것» 은 `how` 와 다른 자리다 (2026-09-04 · ADR-0289).
                        #   목록에 섞으면 번호 배지가 붙어 «할 일 셋째»로 읽힌다.
                        **({"skip": s["skip"]} if s.get("skip") else {}),
                        **({"guide": s["guide"]} if "guide" in s else {})})
        elif t == "tool":
            row = edtech.get(s.get("edtech")) or {}
            chips = [c for c in (row.get("ages"), row.get("price"), row.get("privacy")) if c]
            out.append({**base, "type": "tool", "pg": pg,
                        "runhead": s.get("runhead", runhead),
                        "name": s.get("name") or row.get("name", ""),
                        # 🔴 «소개»가 기본값이다. 「권함」은 우리가 써봤을 때만 쓴다 —
                        #    화면에서 둘을 가르지 않으면 읽는 사람은 전부 추천으로 읽는다.
                        "stance": s.get("stance", "소개"),
                        "chips": chips,
                        **({"shot": s["shot"]} if s.get("shot") else {}),
                        **({"lead": s["lead"]} if s.get("lead") else {}),
                        "src": s.get("src") or (f"출처 · {row.get('src','')}"
                                                if row.get("src") else "")})
        elif t == "cta":
            out.append({**base, "type": "brief-cta", "pg": pg,
                        "runhead": s.get("runhead", runhead),
                        **({"kicker": s["kicker"]} if s.get("kicker") else {}),
                        # 🔴 CTA 는 **고정 문안**이다 — 편이 안 적으면 컴파일러가 채운다
                        #   (2026-09-05 · 사용자 지적 「1편과 2편 CTA 가 다르다」).
                        #   실측: 두 편이 제목·「살아갈/자랄」·📌 이모지 **셋 다** 달랐다.
                        #   편마다 손으로 적게 두면 반드시 흐른다 — 흐른 걸 사람이 알아채는
                        #   자리는 **두 편을 나란히 놓았을 때**뿐이고, 그건 늦다.
                        #   🔴 그래도 덮어쓰진 않는다. 편이 적으면 그게 이긴다(사용자 리라이트).
                        "title": s.get("title") or CTA_TITLE,
                        "follow": s.get("follow", "팔로우하고 다음 편 보기"),
                        "sign": s.get("sign", d.get("byline", "")),
                        "save_note": s.get("save_note", CTA_SAVE),
                        **{k: s[k] for k in ("hint",) if s.get(k)},
                        **({"guide": s["guide"]} if "guide" in s else {})})
        else:
            raise SystemExit(f"❌ 모르는 장 유형: {t!r} — check-brief.py 가 먼저 잡았어야 한다")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder", help="output/drafts/{슬러그}")
    ap.add_argument("--print", dest="to_stdout", action="store_true")
    ap.add_argument("--facts", default=CB.FACTS)
    ap.add_argument("--edtech", default=CB.EDTECH)
    ap.add_argument("--today", default=None)
    a = ap.parse_args()

    import datetime
    today = a.today or datetime.date.today().isoformat()

    folder = a.folder.rstrip("/")
    brief_p = folder if folder.endswith(".json") else os.path.join(folder, "brief.json")
    if not os.path.exists(brief_p):
        print(f"❌ brief.json 이 없다: {brief_p}"); return 2

    edtech = CB.load_edtech(a.edtech)
    fails, warns = CB.check(brief_p, CB.load_facts(a.facts), edtech, today)
    for w in warns:
        print(w)
    if fails:
        print(f"\n❌ 계약을 통과 못 해서 **굽지 않는다** ({len(fails)}건) — {brief_p}")
        for f in fails:
            print(f"  · {f}")
        return 1

    d = json.load(open(brief_p, encoding="utf-8"))
    slides = compile_slides(d, edtech)
    text = json.dumps(slides, ensure_ascii=False, indent=2) + "\n"

    if a.to_stdout:
        sys.stdout.write(text)
        return 0
    dest = os.path.join(os.path.dirname(brief_p), "slides.json")
    open(dest, "w", encoding="utf-8").write(text)
    print(f"✅ {len(slides)}장 구웠다 → {os.path.relpath(dest, ROOT)}")
    print("   다음: ./scripts/rerender-cardnews.sh "
          f"{os.path.relpath(os.path.dirname(brief_p), ROOT)} --no-apply")
    return 0


if __name__ == "__main__":
    sys.exit(main())
