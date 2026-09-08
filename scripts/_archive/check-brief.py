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

# 🔴 `saying` = 인용 전면 (2026-09-04 · ADR-0300). 실존 인물 얼굴을 못 쓰는 자리를
#   «말»로 채우는 장이다. 새 유형은 **다섯 곳**을 같이 고친다 —
#   렌더·컴파일러·추출기·되박기·여기(계약).
TYPES = {"cover", "alarm", "paper", "swap", "bridge", "today", "tool", "cta",
         "beats", "saying", "editor"}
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

# ── 강조 3갈래 — `cardnews.html` 의 `fmt()` 와 **같은 정규식**이다 ─────────────
# 🔴 사본이 아니라 «같은 표기를 재는 다른 자»다. 저쪽은 `.` 이 줄바꿈을 안 먹는 JS
#    정규식이고, 파이썬도 기본이 그렇다 — 그래서 여기서 DOTALL 을 안 켠다.
EM_MARKS = (
    ("==형광==", re.compile(r"==(.+?)==")),
    ("[[코랄]]", re.compile(r"\[\[(.+?)\]\]")),
    ("__물결__", re.compile(r"__(.+?)__")),
)
EM_PER_SLIDE_MAX = 2    # 제목에 하나 + 본문에 하나까지 (E19)
# 🔴 의견 장만 셋 (2026-09-05 사용자 확정 · 세 번 반려된 뒤).
#    2 라는 값은 2026-09-04 사용자 지적(「너무 복잡하다」)에서 나왔는데, 그때 잡은 것은
#    형광 넷 + 코랄 둘이 **아무 구조 없이** 흩어진 다리 장이었다. 의견 장은 다르다 —
#    제목이 「A보다 B」 **대비 한 쌍**이라 두 표시가 한 생각이고, 거기에 본문의 핵심
#    구절 하나가 붙는다. 사용자가 같은 요청을 세 번 했고 세 번 다 이 줄이 막았다.
#    🔴 게이트가 사용자 확정본을 세 번 떨어뜨리면 틀린 건 게이트다 (ADR-0061).
#    그렇다고 상한을 없애지 않는다 — «대비 한 쌍 + 하나»가 셋의 정체이고, 넷부터는
#    구조가 없어져 2026-09-04 의 그 모양으로 돌아간다.
EM_PER_SLIDE_MAX_BY_TYPE = {"editor": 3}
HL_MAX = 12             # 형광 안쪽 글자 수 상한 (E20)

# 「1,000곳」의 쉼표는 **자릿점**이다 — 값이 둘인 게 아니다 (파일럿 4장이 그 꼴이다)
THOUSANDS = re.compile(r"(?<=\d),(?=\d{3}(?!\d))")
# 🔴 붙여 쓴 가운뎃점은 **합성어**다(「호기심·평생학습」·「AI·빅데이터」 — 원장 역량 이름이
#    그 꼴이다). 값을 잇는 건 **띄어 쓴** ` · ` 다 (2026-09-04 원고의 「1위 · 69%」).
CELL_SEP = re.compile(r"\s+·\s+|,")
# 원장이 «순증»만 말하는데 화면이 «증가량»이라고 읽히게 만드는 낱말들 (E22)
CHANGE_WORDS = re.compile(r"오르는 폭|상승폭|증가폭|늘어난|줄어든")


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


def table_texts(sl):
    """표(beats)에서 화면에 뜨는데 `visible_texts` 가 아직 안 걷는 자리.

    🔴 `visible_texts` 는 2026-09-03 스키마(`rows[].tx/from/to`)에 맞춰져 있다. 표가
       2026-09-04 에 `label·old·new` 세 칸으로 다시 짜이면서(`cardnews.html` «beats»)
       콜럼명(`colL`·`colR`)·각주(`foot`)·행 값이 **화면에 뜨는데도 안 걷힌다.**
       같은 병을 `extract-manuscript.py` 가 먼저 앓았다 — 브리프 표 본문이 통째로
       빠진 원고를 심판이 읽고 판정했다 (LESSONS K88).
    🔴 그런데 `visible_texts` 를 **넓히지 않고 더한다.** 넓히면 E6·E8·E11·E16 의 판정이
       같이 움직이는데, 그건 이 자리에서 받은 일이 아니다. E19~E22 만 이 넓은 판을 쓴다.
    """
    out = []
    for k in ("colL", "colR", "foot"):
        v = sl.get(k)
        if isinstance(v, str) and v.strip():
            out.append((k, v))
    for j, r in enumerate(sl.get("rows") or []):
        for k in ("label", "old", "new"):
            v = r.get(k) if isinstance(r, dict) else None
            if isinstance(v, str) and v.strip():
                out.append((f"rows[{j}].{k}", v))
    return out


def brief_texts(sl):
    """한 장에서 사람이 화면에서 읽는 글 **전부** — visible_texts + 표의 칸·콜럼명·각주."""
    return visible_texts(sl) + table_texts(sl)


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
    # 🔴 `saying`(인용 전면)도 **근거 장**이다 (2026-09-05 · ADR-0300). 1차 출처의 말을
    #   출처를 달고 싣는 장이라, «근거를 보여 준다»는 일은 `paper` 와 같다. 안 세면
    #   인용을 쓴 편이 근거 장을 억지로 하나 더 만들어야 하고, 그러면 **같은 얘기를 두 번
    #   하는 장**이 생긴다 — 2026-09-04 에 실제로 그렇게 생긴 장을 심판이 잡았다.
    n_ev = kinds.count("paper") + kinds.count("saying")
    if n_ev < 2:
        F(f"E5 근거 장이 {n_ev}장 — 2장 이상이다 (paper {kinds.count('paper')} · "
          f"saying {kinds.count('saying')})")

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
    # 🔴 `saying` **사진 판**도 시각 요소다 (2026-09-05 · ADR-0300). 지면 전체를 채우는
    #   인물 사진이라 이 덱에서 제일 센 그림인데, 목록이 낡아서 「시각 요소가 하나도
    #   없다」로 반려했다 — 검사기가 «실패»가 아니라 **틀린 눈**으로 본 자리다(K89).
    #   🔴 표지 사진은 안 센다 — E18 이 하드로 요구하므로 세면 이 규칙이 늘 통과한다.
    visual = sum(1 for sl in slides if sl.get("fig") or sl.get("evidence")
                 or sl.get("t") in ("beats", "tool")
                 or (sl.get("t") == "saying" and sl.get("photo")))
    if visual == 0:
        F("E17 이 편에 시각 요소가 하나도 없다 — 근거 장의 fig(다시 그린 도표)나 "
          "evidence(원문 실물), 또는 beats(아이콘 목록) 장이 최소 하나 있어야 한다")
    # 🔴 **notes 만 본다** (2026-09-04 에 좁혔다 · ADR-0289). 원래는 「주석도 사진도 없으면」
    #    이었는데, **E18 이 표지 사진을 하드로 요구**하면서 photo 쪽 조건이 **죽은 검사**가
    #    됐다 — 통과한 편은 photo 가 반드시 있으므로 `and not photo` 는 영영 참이 안 된다.
    #    🔴 그렇다고 E17 을 지우지 않는다. 규칙을 폐지하면서 그 규칙을 강제하던 기계를 같이
    #    안 걷으면 유령 게이트가 남고(LESSONS K82), 반대로 기계를 통째로 걷으면 «표지에
    #    후킹 장치가 있나»를 보는 자가 하나도 안 남는다. 그래서 조건만 좁힌다.
    # 🔴 대가를 적어 둔다: **재고 2편이 둘 다 이 🔺 를 받는다**(둘 다 핀이 없는 사진 표지).
    #    사진 판에도 핀은 얹힌다(`cardnews.html` 사진 갈래가 `notePins` 를 그린다) — 그래서
    #    «못 지킬 경고»는 아니지만, 화풍상 안 얹는 게 맞다면 이건 **늘 켜져 있는 등**이 된다.
    #    늘 켜진 등은 사람이 전부 무시하게 만든다. 두 편을 더 만들어 보고도 아무도 핀을 안
    #    얹으면, 이 절은 «좁힐 자리»가 아니라 «걷을 자리»다 — 그때 다시 판단한다.
    # 🔴 `hookline` 도 후킹 장치다 (2026-09-04 저녁 · ADR-0300). 위 주석이 「두 편을 더
    #    만들어 보고도 아무도 핀을 안 얹으면 걷을 자리」라고 적어 뒀는데, 실제로 일어난
    #    일은 **다른 장치가 생긴 것**이었다 — 표지가 릴스처럼 인용 한 줄로 열게 되면서
    #    「저기 뭔데?」를 그 줄이 만든다. 핀은 여러 후킹 장치 중 하나였을 뿐이다.
    #    👉 규칙이 재는 것은 «핀이 있나»가 아니라 **«후킹 장치가 있나»**다.
    if kinds[0] == "cover" and not slides[0].get("notes") \
            and not slides[0].get("hookline"):
        W("🔺 E17 표지에 후킹 장치가 없다 — 훅 인용(hookline)이나 손글씨 주석(notes) 중 "
          "하나는 있어야 한다. 제목은 «무엇인가»를 말하고, 그 둘이 «저기 뭔데?»를 만든다")

    # ── E18. 표지에는 사진이 있어야 하고, 밀리는 못 선다 ── (2026-09-04 · ADR-0289)
    # 🔴 실측 2026-09-04: 표지에 밀리(brief-guide)를 세우자 **제목을 통째로 덮었다.**
    #    그런데 **픽셀 게이트는 통과했다** — 사람이 하나 늘면 고유색이 «오히려 는다».
    #    렌더가 깨진 게 아니라 «잘 그려진 틀린 지면»이라, 기계가 볼 자리가 하나도 없었다.
    #    사용자 확정(2026-09-04): 「첫 훅 썸네일은 밀리 없애고 이미지 생성해서 넣어야 한다」.
    #    파일럿(2026-09-06-질문중심)도 이미 사진 판이었다 — 규격은 사진 쪽이었고 기계만 없었다.
    # 🔴 반려하면서 **만드는 명령**을 같이 준다. 막기만 하면 사람은 생짜로 돌아간다.
    if kinds[0] == "cover":
        c0 = slides[0]
        if not ((c0.get("photo") or {}).get("img") or "").strip():
            F("E18 표지에 photo 가 없다 — 브리프 표지는 사진 판이다. "
              "`./scripts/gen-evidence-photo.sh` 로 만들고 photo.img · photo.rights 를 적는다")
        if isinstance(c0.get("guide"), str):
            F(f"E18 표지에 guide 가 {c0['guide']!r} 로 적혔다 — 표지엔 밀리를 안 세운다. "
              f"제목을 통째로 덮는데 픽셀 게이트가 못 본다(2026-09-04 실측). guide 는 false 로 둔다")

    # ── E19. 한 장에 강조는 하나 ── (2026-09-04 · ADR-0289)
    # 🔴 실측 2026-09-04: 다리 장이 형광 4 + 코랄 2 로 뒤덮여 **강조가 강조를 지웠다.**
    #    전부 굵으면 아무것도 안 굵다. 🔴 더 나쁜 건 **템플릿 주석이 이미 그렇게 적혀
    #    있었다는 것**이다 — `cardnews.html` 「셋뿐이고, 한 장에 하나만 쓴다」. 규칙은
    #    문서에 있었고 **기계가 한 줄도 없었다.** 상한은 2다(제목에 하나 + 본문에 하나).
    for i, sl in enumerate(slides):
        found = []
        for name, rx in EM_MARKS:
            for _, txt in brief_texts(sl):
                found += [name] * len(rx.findall(txt))
        cap = EM_PER_SLIDE_MAX_BY_TYPE.get(sl.get("t"), EM_PER_SLIDE_MAX)
        if len(found) > cap:
            F(f"E19 {i+1}장({sl['t']}) 에 강조가 {len(found)}개 — 한 장에 "
              f"{cap}개까지다({' · '.join(sorted(set(found)))}). "
              f"셋부터는 강조가 강조를 지운다")

    # ── E20. 형광은 12자를 넘지 않는다 ── (2026-09-04 · ADR-0289)
    # 🔴 형광(`mark.hl`)은 `white-space: nowrap` 이다(2026-09-04). nowrap 을 넣은 이유는
    #    `box-decoration-break: clone` 이 줄이 넘어갈 때 상자를 **둘로 쪼개** 「바로 그」와
    #    「힘」이 아래윗줄에 따로 뜬 사고였다. 통째로 내리는 게 옳은데, 그러면 **길면 판
    #    밖으로 넘친다** — 약을 바꾸면 병이 옮겨 간다. 실측 상한이 12자다.
    for i, sl in enumerate(slides):
        for key, txt in brief_texts(sl):
            for m in EM_MARKS[0][1].finditer(txt):
                inner = m.group(1)
                if len(inner) > HL_MAX:
                    F(f"E20 {i+1}장({sl['t']}) {key} 형광 «{inner}» 가 {len(inner)}자 — "
                      f"{HL_MAX}자까지다. 형광은 nowrap 이라 줄을 안 넘고, 길면 판 밖으로 "
                      f"넘친다. 코랄([[…]])로 바꾸거나 더 짧게 잡는다")

    # ── E21. 표의 한 칸에 값을 두 개 넣지 않는다 ── (2026-09-04 · ADR-0289)
    # 🔴 사용자 지적 2026-09-04 「너무 복잡하다」. 한 칸에 순위와 비율을 겹쳐 넣으니
    #    (「1위 · 69%」) 표가 안 읽혔고, 그걸 해명하느라 **각주가 세 줄**이 됐다.
    #    같은 자리를 LESSONS K88 ③ 이 다른 쪽에서 봤다 — 「1위 · 69%」와 「55」를 이으면
    #    무엇을 잰 값인지 모른다.
    # 🔴 «두 값»의 자는 **구분자**다. 자릿점(1,000)과 합성어(호기심·평생학습)는 값 하나라
    #    THOUSANDS 로 빼고, 가운뎃점은 **띄어 쓴 것만** 구분자로 본다.
    for i, sl in enumerate(slides):
        for j, r in enumerate(sl.get("rows") or []):
            if not isinstance(r, dict):
                continue
            for k in ("old", "new"):
                v = r.get(k)
                if not isinstance(v, str) or not v.strip():
                    continue
                parts = [p for p in CELL_SEP.split(THOUSANDS.sub("", v)) if p.strip()]
                if len(parts) > 1:
                    F(f"E21 {i+1}장({sl['t']}) rows[{j}].{k} 에 값이 둘이다 «{v}» — "
                      f"한 칸엔 값 하나다. 순위와 비율을 겹쳐 넣으면 표가 안 읽히고, "
                      f"해명하느라 각주가 길어진다. 칸을 나누거나 하나만 남긴다")

    # ── E22. 원장에 없는 «변화»를 말하지 않는다 ── (2026-09-04 · ADR-0289)
    # 🔴 심판 4차 지적 2026-09-04. 원장 F-0002(WEF Figure 3.4)의 값은 「더 중요해진다」가
    #    「덜 중요해진다」를 **앞선 정도(순증)**다. 그걸 화면에서 「오르는 폭」이라고 부르면
    #    독자는 **증가량**으로 읽고, 그 뜻은 원장 어디에도 없다. 사용자가 파일럿에서 잡은
    #    `34→68시간`(중점학교 대비인데 시간 변화로 읽혔다)과 같은 계열의 사고다.
    # 🔴 `beats` 의 «전·후» 축은 예외다 — 거기선 진짜 전과 후라 「늘어난」이 참이다.
    #    템플릿 기본값이 `change`(화살표를 그린다)이므로 **안 적힌 것도 change 로 본다**
    #    (`cardnews.html`: `cmpAxis = s.axis === "compare"`).
    for i, sl in enumerate(slides):
        if sl.get("t") == "beats" and (sl.get("axis") or "change") == "change":
            continue
        for key, txt in brief_texts(sl):
            m = CHANGE_WORDS.search(txt)
            if m:
                F(f"E22 {i+1}장({sl['t']}) {key} 에 «{m.group(0)}» — 원장에 없는 뜻이 된다. "
                  f"순증(「더 중요해진다」가 「덜 중요해진다」를 앞선 정도)을 «증가량»으로 "
                  f"읽히게 한다. 대신 이렇게 쓴다: 「더 중요해진다는 답」: {txt[:34]!r}")

    # ── E23. 에디터의 생각은 이름을 달고 온다 ── (2026-09-05 · ADR-0298)
    # 🔴 이 지면은 «근거를 보여주는 판»이라 독자가 기본값으로 «사실»을 기대한다. 러닝헤더가
    #    「Little Tale · AI 시대 교육」이라 더 그렇다. 전망·의견을 **이름 없이** 실으면
    #    그게 근거로 읽히고, 그러면 절대룰 7(팩트 추측 금지)이 막으려던 자리를 새 장
    #    유형이 옆문으로 여는 셈이 된다. 이름이 붙어야 «한 사람의 견해»가 화면에서 선다.
    # 🔴 `fact` 를 막는 것도 같은 이유다. 근거를 달 수 있게 두면 다음 사람이 전망에
    #    원장 id 를 붙여 «근거 있는 예측»으로 만든다 — 원장은 일어난 일만 말한다.
    #    (수치·기관명은 E6 이 fact 를 요구하므로, 결국 이 장엔 수치를 못 쓴다. 맞는 결과다.)
    for i, sl in enumerate(slides):
        if sl.get("t") != "editor":
            continue
        if not str(sl.get("sign") or d.get("byline") or "").strip():
            F(f"E23 {i+1}장 에디터 장에 서명이 없다 — `sign` 이나 편의 `byline` 중 하나는 "
              f"있어야 한다. 이름 없는 의견은 이 지면에서 «근거»로 읽힌다")
        if sl.get("fact"):
            F(f"E23 {i+1}장 에디터 장에 `fact` 가 붙었다 — 의견 장은 근거를 달지 않는다. "
              f"근거로 말할 것이면 `paper` 장으로 옮긴다")

    # ── E26. 사용자가 확정한 문장은 심판이 못 고친다 ── (2026-09-05 · ADR-0322)
    # 🔴 사용자 2026-09-05: 「심판이 글을 수정하는 일은 절대 없도록 해. 내가 주는 것이
    #    맞는 거야.」 심판(brief-referee·brief-page-referee)은 **보고서**다.
    # 🔴 위험한 건 심판이 아니라 **판정문을 읽는 에이전트**다. 심판은 도구가 Read·Write
    #    (판정문)뿐이라 애초에 못 고친다. 그런데 반려를 받으면 «고쳐서 통과시키자»가
    #    자연스러워지고, 그 손이 닿는 자리가 하필 사용자가 직접 써 준 문장이다.
    #    2026-09-05 에 원고 심판이 ④로 반려하며 3장 제목(사용자 원고)을 근거로 들었다.
    # 🔴 사람 앞은 안 막는다 — `edit-brief.py --apply`(사람이 시트로 되박는 행위)가
    #    자물쇠를 **새로 채운다.** 막는 건 그 밖의 모든 손이다.
    # 👉 규율이 문서에만 있으면 안 걸린다. 그래서 여기 있다 (CLAUDE.md §9).
    try:
        import importlib.util as _ilu
        _sp = _ilu.spec_from_file_location("lock_brief", os.path.join(ROOT, "scripts/lock-brief.py"))
        _lb = _ilu.module_from_spec(_sp)
        _sp.loader.exec_module(_lb)
        for addr, was, now in _lb.diff(os.path.dirname(os.path.abspath(path)), d):
            F(f"E26 {addr} 이 사용자 확정과 다르다 — 확정 「{was}」 / 지금 「{now}」. "
              f"심판 판정은 보고지 지시가 아니다. 사람이 고친 것이면 "
              f"`edit-brief.py --apply` 로 되박고(자물쇠가 새로 채워진다), "
              f"사람이 그러라고 한 것이면 `lock-brief.py <폴더> --relock` 한다")
    except FileNotFoundError:
        pass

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
