#!/usr/bin/env python3
"""브리프(AI 시대 교육 카드뉴스) 계약 검사 — brief.json 을 렌더 전에 본다.

설계: docs/superpowers/specs/2026-09-03-cardnews-brief-track-design.md
결정: ADR-0254(트랙 재개) · 0255(지면) · 0258(화면의 사실은 원장 id 로만)

🔴 이 검사기는 `check-slides.py` 와 **다른 트랙**이다. 저쪽은 밀리 지면(훅 3극·R1~R8)을
   보고, 여기는 브리프 지면을 본다. 규칙 번호도 갈라져 있다 — 저쪽 S/R, 여기 E.

🔴 기계가 «안» 보는 것: 「이 다리가 진짜 4~8세인가」·「근거가 주장을 지탱하나」는
   못 본다. `brief-referee` 와 사람이 본다 (ADR-0211 이 S81 에서 그은 것과 같은 선).

사용법:
    python3 scripts/check-brief.py output/drafts/{슬러그}/brief.json
    python3 scripts/check-brief.py <파일> --facts data/facts-index.json --today 2026-09-03
"""
import argparse
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FACTS = os.path.join(ROOT, "data/facts-index.json")
EDTECH = os.path.join(ROOT, "data/edtech.jsonl")

TYPES = {"cover", "alarm", "paper", "swap", "bridge", "today", "tool", "cta", "beats"}
HOOKS = {"N", "Q", "G"}          # 뉴스형 · 질문형 · 격차형 (설계 §3-2)

MIN_SLIDES, MAX_SLIDES = 8, 10   # 🔴 상한은 취향이 아니다 — 인스타 캐러셀이 10칸이다
MAX_SLIDES_WITH_VIDEO = 9        # 영상 칸이 한 칸을 먹는다

# ── 화면에 보이는 글자만 모은다 (우리 메모는 안 본다) ──────────────────────
VISIBLE = ("title", "sub", "badge", "kicker", "limit", "line", "name", "caption")
VISIBLE_LISTS = ("lead", "how", "lines", "items")

DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")
# 수치 — 「4~8세」 같은 우리 타겟 표기는 뺀다(사실이 아니라 대상이다)
AGE_RANGE = re.compile(r"\d+\s*~\s*\d+\s*세")
NUMERIC = re.compile(r"\d+\s*(%|퍼센트|명|개교|곳|건|시간|배|위|년|세|시)")
ORGS = re.compile(r"WEF|세계경제포럼|OECD|교육부|Microsoft|마이크로소프트|카네기멜런|"
                  r"Anthropic|앤스로픽|구글|딥마인드|DeepMind|하버드|MIT|스탠퍼드")
HAPNIDA = re.compile(r"(습니다|합니다|입니다|됩니다|십니다|랍니다|답니다)")
PROMO = re.compile(r"9,?900\s*원|할인|특가|프로모|쿠폰|최저가")
OURS = re.compile(r"리틀테일|Little\s*Tale")
FEAR = re.compile(r"늦어요|늦었|뒤처|도태|낙오|큰일|망해|끝장|위험해요|불안해")
# 🔴 강조는 마크업으로만 한다 — 괄호는 강조가 아니라 소음이다 (사용자 지적 2026-09-03).
#    `[[코랄]]` · `==형광==` · `__물결__` 셋이 있는데 원고가 «» 를 쓰면 화면엔 회색 괄호만 남는다.
BRACKET_EM = re.compile(r"«[^»]{1,40}»|<[^<>]{1,40}>")
LEAD_KEYS = ("lead", "how")
LEAD_ITEM_MAX = 60      # 항목 한 줄 — 레퍼런스 ③ 실측이 20~40자다
LEAD_SLIDE_MAX = 150    # 장당 본문 총합


def visible_texts(sl):
    """한 장에서 «사람이 화면에서 읽는» 문자열만 뽑는다."""
    out = []
    for k in VISIBLE:
        v = sl.get(k)
        if isinstance(v, str) and v.strip():
            out.append((k, v))
    for k in VISIBLE_LISTS:
        for i, v in enumerate(sl.get(k) or []):
            if isinstance(v, str) and v.strip():
                out.append((f"{k}[{i}]", v))
    for j, r in enumerate(sl.get("rows") or []):
        for k in ("tx", "from", "to"):
            if isinstance(r.get(k), str) and r[k].strip():
                out.append((f"rows[{j}].{k}", r[k]))
    for j, n in enumerate(sl.get("notes") or []):
        if isinstance(n.get("text"), str) and n["text"].strip():
            out.append((f"notes[{j}]", n["text"]))
    q = sl.get("quote") or {}
    for k in ("ko", "en", "src"):
        if isinstance(q.get(k), str) and q[k].strip():
            out.append((f"quote.{k}", q[k]))
    for side in ("then", "now"):
        d = sl.get(side) or {}
        for k in ("label", "text"):
            if isinstance(d.get(k), str) and d[k].strip():
                out.append((f"{side}.{k}", d[k]))
    return out


def load_facts(path):
    if not os.path.exists(path):
        return None
    return (json.load(open(path, encoding="utf-8")) or {}).get("rows") or {}


def load_edtech(path):
    rows = {}
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            line = line.strip()
            if line and not line.startswith("#"):
                r = json.loads(line)
                rows[r.get("id")] = r
    return rows


def recent_hooks(brief_path, limit=2):
    """같은 drafts 폴더의 «앞선» 브리프에서 hook_type 을 최신순으로 읽는다."""
    drafts = os.path.dirname(os.path.dirname(os.path.abspath(brief_path)))
    me = os.path.basename(os.path.dirname(os.path.abspath(brief_path)))
    out = []
    if not os.path.isdir(drafts):
        return out
    for slug in sorted(os.listdir(drafts), reverse=True):
        if slug >= me:
            continue
        p = os.path.join(drafts, slug, "brief.json")
        if not os.path.exists(p):
            continue
        try:
            d = json.load(open(p, encoding="utf-8"))
        except Exception:
            continue
        for sl in d.get("slides") or []:
            if sl.get("t") == "cover" and sl.get("hook_type"):
                out.append(sl["hook_type"])
                break
        if len(out) >= limit:
            break
    return out


def check(path, facts, edtech, today):
    fails, warns = [], []
    def F(msg): fails.append(msg)
    def W(msg): warns.append(msg)

    d = json.load(open(path, encoding="utf-8"))

    # ── E1. 계약 형태 — 있어야 할 칸이 있나 ── (2026-09-03 · ADR-0255)
    for k in ("slug", "track", "byline", "slides"):
        if not d.get(k):
            F(f"E1 {k} 가 없다 — brief.json 의 필수 칸이다")
    if d.get("track") not in (None, "brief"):
        F(f"E1 track 이 {d['track']!r} — 이 검사기는 «brief» 만 본다 "
          f"(밀리 지면은 check-slides.py)")
    slides = d.get("slides") or []
    if not isinstance(slides, list) or not slides:
        F("E1 slides 가 비었다")
        return fails, warns
    for i, sl in enumerate(slides):
        if not isinstance(sl, dict) or not sl.get("t"):
            F(f"E1 {i+1}장에 `t`(장 유형)가 없다")
    if fails:
        return fails, warns

    kinds = [sl.get("t") for sl in slides]
    has_video = any(sl.get("t") == "tool" and sl.get("media") == "video" for sl in slides)

    # ── E2. 장 수 — 인스타 캐러셀이 10칸이다 ── (2026-09-03 · ADR-0255)
    if not (MIN_SLIDES <= len(slides) <= MAX_SLIDES):
        F(f"E2 장이 {len(slides)}개 — {MIN_SLIDES}~{MAX_SLIDES}장이다. "
          f"상한은 취향이 아니라 인스타 캐러셀 칸 수(10)다")

    # ── E3. 자리 — 첫 장은 표지, 마지막은 CTA ── (2026-09-03 · ADR-0255)
    unknown = sorted({k for k in kinds if k not in TYPES})
    if unknown:
        F(f"E3 모르는 장 유형: {', '.join(unknown)} — 아는 것은 {', '.join(sorted(TYPES))}")
    if kinds[0] != "cover":
        F(f"E3 첫 장이 {kinds[0]!r} — 표지(cover)여야 한다")
    if kinds[-1] != "cta":
        F(f"E3 마지막 장이 {kinds[-1]!r} — CTA 여야 한다 (절대룰 3)")

    # ── E4. 불안은 두 장까지 ── (2026-09-03 · ADR-0255)
    n_alarm = kinds.count("alarm")
    if n_alarm > 2:
        F(f"E4 불안 장(alarm)이 {n_alarm}장 — 최대 2장이다. "
          f"FOMO 는 문을 여는 장치지 편의 내용이 아니다")

    # ── E5. 다리와 오늘 — 이 트랙의 존재 이유 ── (2026-09-03 · ADR-0254)
    if kinds.count("bridge") != 1:
        F(f"E5 다리 장(bridge)이 {kinds.count('bridge')}장 — 정확히 1장이다. "
          f"«그래서 4~8세한테는» 이 없으면 이건 어른 커리어 글이다")
    if kinds.count("today") != 1:
        F(f"E5 오늘 장(today)이 {kinds.count('today')}장 — 정확히 1장이다")
    if kinds.count("paper") < 2:
        F(f"E5 근거 장(paper)이 {kinds.count('paper')}장 — 2장 이상이다")

    # ── E6. 화면의 사실은 근거를 달고 온다 ── (2026-09-03 · ADR-0258)
    for i, sl in enumerate(slides):
        if sl.get("fact"):
            continue
        for key, txt in visible_texts(sl):
            if key == "badge":            # «근거 3편» 은 우리가 센 수다
                continue
            probe = AGE_RANGE.sub("", txt)   # 「4~8세」는 대상이지 사실이 아니다
            hit = NUMERIC.search(probe) or ORGS.search(probe)
            if hit:
                F(f"E6 {i+1}장({sl['t']}) {key} 에 «{hit.group(0)}» 가 있는데 "
                  f"`fact` 가 없다 — 화면의 수치·기관명은 원장 행을 가리켜야 한다: {txt[:44]!r}")
                break

    # ── E7. 근거 대조 — 원장에 있고, 안 낡았고, 3급이 아니어야 한다 ── (2026-09-03 · ADR-0258)
    if facts is None:
        F("E7 근거 색인이 없다 — 먼저 `python3 scripts/index-facts.py` 를 돌린다")
    else:
        used = []
        for i, sl in enumerate(slides):
            fid = sl.get("fact")
            if not fid:
                continue
            used.append(fid)
            row = facts.get(fid)
            if row is None:
                F(f"E7 {i+1}장 `fact` 가 {fid!r} — 원장에 없는 id 다. "
                  f"docs/EXTERNAL-FACTS.md 에 적고 index-facts.py 를 돌린다")
                continue
            if row.get("tier") == "3":
                F(f"E7 {i+1}장 {fid} 는 tier 3 이다 — 블로그·집계는 화면에 못 올린다")
            exp = row.get("expires") or ""
            if DATE_RE.match(exp) and exp <= today:
                F(f"E7 {i+1}장 {fid} 는 만료됐다({exp}) — 재확인 전까지 못 쓴다")
        declared = set(d.get("facts") or [])
        if declared and set(used) - declared:
            F(f"E7 장에서 쓴 근거가 `facts` 목록에 없다: "
              f"{', '.join(sorted(set(used) - declared))}")
        if declared - set(used):
            W(f"🔺 E7 `facts` 에 적었는데 어느 장도 안 쓰는 근거: "
              f"{', '.join(sorted(declared - set(used)))}")

    # ── E8. 착지는 안도다 — 불안으로 끝내지 않는다 ── (2026-09-03 · ADR-0255)
    for i, sl in enumerate(slides[-3:], start=len(slides) - 2):
        for key, txt in visible_texts(sl):
            m = FEAR.search(txt)
            if m:
                F(f"E8 {i}장({sl['t']}) {key} 에 불안 어휘 «{m.group(0)}» — "
                  f"마지막 3장은 안도로 착지한다: {txt[:44]!r}")

    # ── E9. 오늘 저녁 한 문장 — 부모가 아이에게 할 말이다 ── (2026-09-03 · ADR-0254)
    for i, sl in enumerate(slides):
        if sl.get("t") != "today":
            continue
        # 🔴 착지가 «질문»일 필요는 없다 (2026-09-04 사용자 확정 · ADR-0287).
        #    ADR-0254 D4 는 따옴표를 **규격**으로 못박았는데, 그건 착지가 늘
        #    «부모가 아이에게 그대로 읽을 말»이라는 전제였다. 편에 따라 그런 말이
        #    없을 수 있다 — 순위표를 보여주는 편의 착지는 «무엇을 알고 가나»지
        #    «무엇을 말하나»가 아니다. 장은 그대로 있고(E5), 꼴만 둘로 연다:
        #      ⓐ 따옴표로 감싼 말  — 부모가 그대로 읽는다
        #      ⓑ 감싸지 않은 한 줄 — 부모가 알고 가는 것
        #    길이(8~40자)는 **둘 다** 지킨다 — 외워서 저녁에 쓸 수 있어야 한다.
        line = (sl.get("line") or "").strip()
        quoted = (line.startswith(("“", '"', "「")) and
                  line.endswith(("”", '"', "」")))
        if not line:
            F(f"E9 {i+1}장 line 이 없다 — 오늘 장의 알맹이다")
        elif not (8 <= len(line) <= 40):
            F(f"E9 {i+1}장 line 이 {len(line)}자 — 8~40자다 "
              f"(따옴표를 쓰든 안 쓰든 외워서 저녁에 쓸 수 있어야 한다)")
        elif quoted and "?" not in line and len(line) < 12:
            # 따옴표를 썼으면 «말»이라는 뜻이다 — 너무 짧으면 말이 아니라 낱말이다
            W(f"🔺 E9 {i+1}장 따옴표 안이 {len(line)}자 — «그대로 읽을 말»로는 짧다")

    # ── E10. 도구 장은 원장을 달고 온다 ── (2026-09-03 · ADR-0255)
    for i, sl in enumerate(slides):
        if sl.get("t") != "tool":
            continue
        tid = sl.get("edtech")
        if not tid:
            F(f"E10 {i+1}장 도구에 `edtech` id 가 없다 — data/edtech.jsonl 행을 가리킨다")
        elif tid not in edtech:
            F(f"E10 {i+1}장 `edtech` 가 {tid!r} — data/edtech.jsonl 에 없는 id 다")
        elif not (edtech[tid].get("src") or "").strip():
            F(f"E10 {tid} 원장 행에 `src` 가 없다 — 연령·가격·기능은 "
              f"공식 출처에서만 옮긴다 (절대룰 7)")
        if sl.get("media") not in (None, "still", "video"):
            F(f"E10 {i+1}장 `media` 가 {sl['media']!r} — «still» 또는 «video»")

    # ── E14. 근거 실물은 권리를 달고 온다 ── (2026-09-03 · ADR-0255)
    # 🔴 여기가 이 트랙에서 «남의 것»을 화면에 올리는 유일한 자리다. 뉴스 화면 캡처 한 장이면
    #    저작권 문제가 되고, 그건 되돌릴 수 없다(P8 — 대외 노출물은 되돌리기 비용이 다르다).
    #    그래서 `rights` 를 «적었나»로 강제한다 — 무엇을 적을지는 사람이 판단하고,
    #    판단한 흔적이 없으면 못 나간다. 넣어도 되는 것 목록은
    #    `brand/assets/evidence/README.md`.
    for i, sl in enumerate(slides):
        ev = sl.get("evidence")
        if not ev:
            continue
        if not (ev.get("img") or "").strip():
            F(f"E14 {i+1}장 evidence 에 img 가 없다")
        if not (ev.get("rights") or "").strip():
            F(f"E14 {i+1}장 evidence 에 rights 가 없다 — 원문 실물은 «권리를 확인했다»는 "
              f"기록 없이 못 나간다 (brand/assets/evidence/README.md)")
        if not (ev.get("cap") or "").strip():
            W(f"🔺 E14 {i+1}장 evidence 에 cap(출처 표기)이 없다 — 공공누리 제1유형도 "
              f"출처 표시가 조건이다")
        if not sl.get("fact"):
            F(f"E14 {i+1}장은 원문 실물이 있는데 fact 가 없다 — 실물은 «어느 주장의» "
              f"근거인지가 붙어야 근거다")

    # ── E15. 문단을 쓰지 않는다 ── (2026-09-03 · 사용자 지적 «글이 너무 많다»)
    # 🔴 이 트랙이 안 읽히는 첫째 이유다. 레퍼런스 넷은 장당 «구(句)» 한둘이고
    #    우리 파일럿은 60~90자 문단이 둘씩이었다. 상한은 취향이 아니라 실측이다.
    for i, sl in enumerate(slides):
        total = 0
        for k in LEAD_KEYS:
            for j, v in enumerate(sl.get(k) or []):
                if not isinstance(v, str):
                    continue
                n = len(v.strip())
                total += n
                if n > LEAD_ITEM_MAX:
                    F(f"E15 {i+1}장 {k}[{j}] 이 {n}자 — {LEAD_ITEM_MAX}자까지다. "
                      f"문단을 쓰지 말고 구로 쪼개라: {v[:34]!r}…")
        if total > LEAD_SLIDE_MAX:
            F(f"E15 {i+1}장 본문 합계가 {total}자 — {LEAD_SLIDE_MAX}자까지다. "
              f"한 장이 한 가지만 말하게 줄여라")

    # ── E16. 강조는 마크업으로 한다 ── (2026-09-03 · 사용자 지적 «색이 아니라 <>로 강조»)
    for i, sl in enumerate(slides):
        for key, txt in visible_texts(sl):
            if key.startswith("quote."):     # 인용 원문의 괄호는 원문 것이다
                continue
            m = BRACKET_EM.search(txt)
            if m:
                F(f"E16 {i+1}장 {key} 이 괄호로 강조했다 «{m.group(0)}» — "
                  f"[[코랄]] · ==형광== · __물결__ 셋 중 하나를 쓴다")

    # ── E17. 편에 시각 요소가 있어야 한다 ── (2026-09-03 · docs/BRIEF-REFS.md)
    # 🔴 레퍼런스 넷의 공통은 «그림이 정보를 나르고 글자는 라벨»이다. 우리 파일럿은
    #    글자가 본체고 그림이 0이었다 — 색·서체를 바꿔도 그건 안 고쳐진다.
    visual = sum(1 for sl in slides if sl.get("fig") or sl.get("evidence")
                 or sl.get("t") in ("beats", "tool"))
    if visual == 0:
        F("E17 이 편에 시각 요소가 하나도 없다 — 근거 장의 fig(다시 그린 도표)나 "
          "evidence(원문 실물), 또는 beats(아이콘 목록) 장이 최소 하나 있어야 한다")
    # 🔴 표지의 후킹 장치는 «둘 중 하나»다 (2026-09-04). 종이 판은 손글씨 주석이,
    #    사진 판은 사진 자체가 그 일을 한다 — 실사 지면에 손메모 핀을 얹으면 화풍이
    #    갈린다. 사진을 깔고도 「후킹이 비었다」고 경고하면 그 경고는 늘 틀리고,
    #    늘 틀리는 경고는 사람이 전부 무시하게 만든다.
    if kinds[0] == "cover" and not slides[0].get("notes") and not slides[0].get("photo"):
        W("🔺 E17 표지에 손글씨 주석(notes)도 사진(photo)도 없다 — 제목은 «무엇인가»를 "
          "말하고 주석·사진이 «저기 뭔데?»를 만든다. 후킹 장치가 비었다")

    # ── E11. 어투와 절대룰 ── (2026-09-03 · ADR-0001·0255)
    for i, sl in enumerate(slides):
        for key, txt in visible_texts(sl):
            m = HAPNIDA.search(txt)
            if m:
                F(f"E11 {i+1}장 {key} 에 합니다체 «{m.group(0)}» — 해요체 하나로 (절대룰 1): {txt[:36]!r}")
            m = PROMO.search(txt)
            if m:
                F(f"E11 {i+1}장 {key} 에 가격·프로모 «{m.group(0)}» — 절대룰 5")
            if sl.get("t") != "cta":
                m = OURS.search(txt)
                if m:
                    F(f"E11 {i+1}장 {key} 에 «{m.group(0)}» — 제품은 마지막 CTA 에서만 (절대룰 2)")

    # ── E12. 표지 훅은 돌린다 ── (2026-09-03 · ADR-0255)
    cover = slides[0] if kinds[0] == "cover" else None
    if cover is not None:
        ht = cover.get("hook_type")
        if ht not in HOOKS:
            F(f"E12 표지 `hook_type` 이 {ht!r} — {' · '.join(sorted(HOOKS))} 중 하나다 "
              f"(N 뉴스형 · Q 질문형 · G 격차형)")
        else:
            prev = recent_hooks(path, 2)
            if len(prev) == 2 and prev[0] == prev[1] == ht:
                F(f"E12 훅이 {ht} 로 3연속 — 최근 2편과 다른 극을 고른다")

    # ── E13. 영상 칸은 지면 한 칸을 먹는다 ── (2026-09-03 · ADR-0259)
    if has_video and len(slides) > MAX_SLIDES_WITH_VIDEO:
        F(f"E13 영상 칸이 있는데 지면이 {len(slides)}장 — 영상까지 "
          f"{len(slides)+0}칸이 되어 캐러셀 상한(10)을 넘는다. 지면은 "
          f"{MAX_SLIDES_WITH_VIDEO}장이다")

    return fails, warns


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("brief")
    ap.add_argument("--facts", default=FACTS)
    ap.add_argument("--edtech", default=EDTECH)
    ap.add_argument("--today", default=None)
    a = ap.parse_args()

    import datetime
    today = a.today or datetime.date.today().isoformat()

    if not os.path.exists(a.brief):
        print(f"❌ 없다: {a.brief}"); return 2
    fails, warns = check(a.brief, load_facts(a.facts), load_edtech(a.edtech), today)

    for w in warns:
        print(w)
    if fails:
        print(f"\n❌ 브리프 계약 {len(fails)}건 실패 — {a.brief}")
        for f in fails:
            print(f"  · {f}")
        return 1
    print(f"✅ 브리프 계약 통과 — {a.brief}")
    print("   🔴 형태만 봤다. «다리가 진짜 4~8세인가»·«근거가 주장을 지탱하나»는 "
          "brief-referee 와 사람이 본다")
    return 0


if __name__ == "__main__":
    sys.exit(main())
