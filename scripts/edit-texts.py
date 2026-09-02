#!/usr/bin/env python3
"""릴스 텍스트 시트 — storyboard.json ↔ texts.edit.txt 왕복.

왜 생겼나 (2026-08-18 · 사용자 요청):
  F1 1호를 다 만든 뒤 사용자가 **자막 여섯 줄 전부**를 손으로 고쳤다. 그때는 내가 텍스트를
  긁어 모아 붙여주고, 받아서 손으로 storyboard.json 에 되박았다. 이 왕복이 매 편 생긴다면
  스크립트가 아니라 사람이 하는 순간 오타·누락이 생긴다.

  🔴 **이 왕복은 비싸지 않다.** 클립(Kling 크레딧)은 그대로 두고 자막 프레임만 다시 굽는다:
     프레임 렌더 0원 · 합성 0원 · 바뀐 줄의 TTS 만 소액. 그래서 «먼저 만들고 나서 고치기»가
     성립한다 — 게이트 ① 에서 글자만 보고 판정하는 것보다 **영상을 보고 고치는 게 정확하다.**

무엇이 시트에 들어가나: **화면에 나가는 글자 전부** + 첫 댓글 질문.
  · meta.title            고정 제목(본문 컷 전부 상단)
  · cuts[n].vo[i]         자막  (키: `cut{n}` = 한 줄일 때 · `cut{n}.{i}` = 여러 줄일 때)
  · cuts[n].label         F3 리스트 판 항목 (키: `label{n}`)
  · meta.insight/takeaway 착지 카드 두 덩어리
  · cta.*                 엔드카드 네 덩어리 (follow·soft 는 계약이 토씨를 고정한다)
  · meta.ask              첫 댓글 질문 (화면 밖)
캡션(caption.txt)은 넣지 않는다 — insight·takeaway·cta 로 make-caption.py 가 조립한다.

사용법:
  python3 scripts/edit-texts.py --export output/drafts/{슬러그}   # 시트를 뽑는다
  python3 scripts/edit-texts.py --apply  output/drafts/{슬러그}   # 고친 시트를 되박는다
  python3 scripts/edit-texts.py --diff   output/drafts/{슬러그}   # 되박지 않고 차이만 본다
되박은 뒤 계약 검사·재렌더·재합성은 `scripts/recompose-reel.sh` 가 이어서 한다.
"""
import argparse
import json
import os
import re
import sys

SHEET = "texts.edit.txt"

# 🔴 «이 칸을 통째로 없애 달라» — 카드뉴스 시트(`edit-slides.py`)가 먼저 받은 요구를
#   릴스로 이식한 것이다 (2026-08-18). 값을 비우면 오타와 구분이 안 되므로 명시적 토큰으로 받는다.
#
#   🔴 **그런데 카드뉴스와 지울 수 있는 범위가 다르다.** 릴스 계약(`check-storyboard.py`)은
#      이름 있는 칸을 거의 전부 «있어야 한다»로 못박는다:
#        · meta.title(S20) · meta.insight(S19) · meta.ask(S23) — 필수
#        · meta.takeaway(S18) — 닫힌 착지에선 필수, **열린 착지에선 있으면 안 된다**(S31)
#        · meta.landQ·landChoices(S31) — 열린 착지에선 필수
#        · cta.follow·soft(S16) — 토씨까지 고정, 지우기는커녕 바꾸지도 못한다
#        · cut{n}.label(S22) — F3 리스트 컷에선 필수
#      그래서 카드뉴스처럼 «없어도 되는 칸» 목록을 만들면 **지우자마자 계약이 실패한다.**
#      지워도 되는 건 하나뿐이다 — **여러 줄짜리 자막에서 한 줄 빼기**(두 줄 → 한 줄).
#      나머지는 지우는 게 아니라 «착지 종류를 바꾸는 일»이라 시트가 아니라 대본이 할 일이다.
DELETE = "(없음)"
CUT_KEY = re.compile(r"^cut(\d+)\.(\d+)$")   # 여러 줄 자막의 한 줄만 이 형태를 갖는다
ONE_CUT = re.compile(r"^cut(\d+)$")          # 자막이 한 줄뿐인 컷 — 지우면 컷이 빈다

# 값에 `#` 을 쓰지 않는다 — 뒤쪽 주석과 구분할 방법이 없다 (시트에 그렇게 적어둔다).
LINE = re.compile(r"^([A-Za-z0-9_.]+)\s*=\s*(.*)$")


def load(folder):
    p = os.path.join(folder, "storyboard.json")
    if not os.path.isfile(p):
        sys.exit(f"❌ storyboard.json 없음: {p}")
    return p, json.load(open(p, encoding="utf-8"))


def cap_lines(cut):
    vo = cut.get("vo")
    return vo if isinstance(vo, list) else ([vo] if vo else [])


def fields(d):
    """키 → (현재값, 넣는 함수). 대본에 실제로 있는 필드만 낸다."""
    meta, cta, cuts = d.setdefault("meta", {}), d.setdefault("cta", {}), d.get("cuts", [])
    out = {}

    def meta_key(k):
        if k in meta:
            out[k] = (meta[k], lambda v, k=k: meta.__setitem__(k, v))

    meta_key("title")
    # 커버(훅) 제목은 상단 띠와 **다른 글**이다 — 없으면 title 을 쓴다(재고 편 호환)
    meta_key("coverTitle")
    for c in cuts:
        # 옛 대본은 vo 가 문자열일 수 있다 — 문자열은 갈아 끼울 수 없으니 먼저 배열로 만든다
        if isinstance(c.get("vo"), str):
            c["vo"] = [c["vo"]]
        n, ls = c.get("n"), cap_lines(c)
        for i in range(len(ls)):
            key = f"cut{n}" if len(ls) == 1 else f"cut{n}.{i}"
            out[key] = (ls[i], lambda v, c=c, i=i: c["vo"].__setitem__(i, v))
        if c.get("label"):
            out[f"label{n}"] = (c["label"], lambda v, c=c: c.__setitem__("label", v))
    meta_key("insight")
    meta_key("takeaway")
    # 열린 착지(`landing: open`) — takeaway 자리를 질문 + 선택 두 칸이 대신한다.
    # 선택지는 배열이라 칸마다 키를 준다: choice0 · choice1
    meta_key("landQ")
    for i in range(len(meta.get("landChoices") or [])):
        out[f"choice{i}"] = (meta["landChoices"][i],
                             lambda v, i=i: meta["landChoices"].__setitem__(i, v))
    for k in ("title", "promise", "follow", "soft"):
        if k in cta:
            out[f"cta.{k}"] = (cta[k], lambda v, k=k: cta.__setitem__(k, v))
    meta_key("ask")
    return out


# ── 뽑기 ────────────────────────────────────────────────────────────
def pending(folder):
    """이미 있는 시트에 **아직 안 되박은 수정**이 있나. 판정 못 하면 빈 목록."""
    if not os.path.isfile(os.path.join(folder, SHEET)):
        return []
    try:
        _, _, changed = diff(folder)
        return [k for k, _, _ in changed]
    except SystemExit:
        return []          # 키가 어긋난 낡은 시트 — 덮어써도 잃을 게 없다


def export(folder, quiet=False, force=False):
    # 🔴 2026-08-18: `--export` 로 **다른 세션이 고치던 시트를 덮었다.** 그날은 값이 같아
    #    아무 일도 없었지만, 고친 값이 있었으면 경고 없이 사라졌다. 시트는 사람이 손으로
    #    쓰는 유일한 파일이라 되돌릴 방법도 없다 — 되박지 않은 수정이 있으면 멈춘다.
    if not force:
        p = pending(folder)
        if p:
            sys.exit(f"❌ {SHEET} 에 아직 안 되박은 수정이 {len(p)}개 있다: {', '.join(p)}\n"
                     f"   먼저 되박아라: python3 scripts/edit-texts.py --apply {folder}\n"
                     f"   버리고 다시 뽑으려면 --force")
    _, d = load(folder)
    meta, cuts = d.get("meta", {}), d.get("cuts", [])
    f = fields(d)
    # 폭·글자수는 계약과 **같은 함수**로 잰다 — 여기서 새로 계산하면 두 기준이 갈린다
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import importlib.util
    spec = importlib.util.spec_from_file_location(
        "cs", os.path.join(os.path.dirname(os.path.abspath(__file__)), "check-storyboard.py"))
    cs = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cs)

    L = []
    L.append(f"# {meta.get('title','')} ({meta.get('format','?')}) — 영상에 나가는 글자 전부")
    L.append("# 오른쪽 값만 바꾼다. 왼쪽 KEY 를 바꾸거나 지우면 되박기가 거부한다.")
    L.append("# 🔴 값에 `#` 을 쓰지 않는다 — 뒤쪽 주석과 구분할 방법이 없다.")
    L.append(f"# 여러 줄 자막에서 한 줄을 빼려면 그 줄의 값을 «{DELETE}» 로 쓴다"
             " (다른 칸은 계약이 요구해서 못 지운다).")
    L.append("# 고친 뒤: ./scripts/recompose-reel.sh " + folder)
    L.append("#   → 되박기 → 계약 검사 → 프레임 재렌더 → **바뀐 줄만** 음성 재생성 → 재합성")
    L.append("#   클립은 손대지 않는다(크레딧 0). 괄호 안이 현재/한계.")
    L.append("")
    L.append("## ① 고정 제목 — 본문 컷 전부 상단 띠 + 커버(썸네일)")
    # 🔴 제목은 **줄마다** 잰다 (2026-08-24 · ADR-0049 S20). `//` 로 가른 앞줄(상황)과
    #    뒷줄(약속)은 글자 크기가 달라 상한도 다르다 — 합계로 재면 「12자//4자」처럼 뒷줄이
    #    터지는 배분을 통과시킨다. `==강조==` 표시는 화면에 안 찍히므로 글자수에서 뺀다.
    def _tnote(v):
        _ls = [re.sub(r"==([^=]+)==", r"\1", x).strip() for x in str(v).split("//")]
        _ls = [x for x in _ls if x]
        if len(_ls) <= 1:
            return f"({len(_ls[0]) if _ls else 0}/{cs.TITLE_SOLO_MAX}자)"
        return (f"(앞줄 {len(_ls[0])}/{cs.TITLE_LEAD_MAX}자 · "
                f"뒷줄 {len(_ls[1])}/{cs.TITLE_MAIN_MAX}자)")
    if "title" in f:
        L.append(f"title = {f['title'][0]}"
                 f"    # {_tnote(f['title'][0])} 본문 컷 상단 띠 · `//` 로 줄을 나눈다")
    if "coverTitle" in f:
        L.append(f"coverTitle = {f['coverTitle'][0]}"
                 f"    # {_tnote(f['coverTitle'][0])} 훅 커버·썸네일 — 없으면 title")
    L.append("")
    L.append("## ② 자막 — 화면에서 «읽히는» 유일한 글. 한계는 글자수가 아니라 폭이다:")
    # 🔴 목소리를 얹는 편은 상한이 다르다 — 3초 자리에 «읽히는» 폭이 아니라 «말해지는» 폭이다
    lim = getattr(cs, "CAP_WIDTH_VOICED", cs.CAP_WIDTH_MAX) if (meta.get("voiced")
          or os.path.isdir(os.path.join(folder, "voice"))) else cs.CAP_WIDTH_MAX
    L.append(f"##    한글 1.0 · 공백 {cs.CAP_W_SPACE} · 라틴·숫자 {cs.CAP_W_LATIN} → 합 {lim} 이하"
             + ("  (🔴 목소리 편이라 상한이 낮다)" if lim != cs.CAP_WIDTH_MAX else ""))
    for c in cuts:
        n, ls = c.get("n"), cap_lines(c)
        for i, t in enumerate(ls):
            key = f"cut{n}" if len(ls) == 1 else f"cut{n}.{i}"
            note = f"{c.get('sec')}초 · 폭 {cs.cap_width(t):.1f}/{lim}"
            # 🔴 고치는 사람이 **여기서** 보게 한다 (S71 · ADR-0137). 숫자는 두 가지로
            #    읽혀서(3살 = 세 살 · 3세 = 삼 세) 자막↔음성 검사가 못 가른다 —
            #    되박은 뒤 계약에서 터지는 것보다 칸 옆에서 알려주는 게 싸다.
            for _raw, _sug in cs.native_num_hits(t):
                note += f" · 🔴 «{_raw}» → 「{_sug}」 로 풀어 쓴다 (S71)"
            L.append(f"{key:9} = {t}    # {note}")
        if c.get("label"):
            L.append(f"{'label'+str(n):9} = {c['label']}"
                     f"    # 리스트 판 {c.get('rank')}위 "
                     f"(폭 {cs.cap_width(c['label']):.1f}/{cs.LABEL_WIDTH_MAX})")
    if "insight" in f or "takeaway" in f or "landQ" in f:
        L.append("")
        open_land = (meta.get("landing") or "resolved") == "open"
        if open_land:
            L.append("## ③ 착지 카드 (열린 착지) — 관찰 한 줄 + 질문 + 선택 두 칸.")
            L.append('##    눈썹글자("아이는 이때")는 템플릿 고정이라 못 고친다.')
            L.append("##    🔴 처방을 쓰지 않는다. 판정은 부모가 댓글에서 한다.")
            L.append("##    🔴 그림도 «사건 전»(-a)으로 바뀐다 — 끝난 얼굴은 답을 미리 준다.")
        else:
            L.append("## ③ 착지 카드 — 마지막 컷 그림 위 두 덩어리.")
            L.append('##    눈썹글자("아이는 이때"/"그래서 오늘 밤")는 템플릿 고정이라 못 고친다.')
        if "insight" in f:
            L.append(f"insight  = {f['insight'][0]}"
                     f"    # ({len(f['insight'][0])}/{cs.INSIGHT_MAX}자) 아이 속마음 — 관찰이다")
        if "takeaway" in f:
            L.append(f"takeaway = {f['takeaway'][0]}"
                     f"    # ({len(f['takeaway'][0])}/{cs.TAKE_MAX}자) 오늘 밤 할 **행동**")
        if "landQ" in f:
            L.append(f"landQ    = {f['landQ'][0]}"
                     f"    # ({len(f['landQ'][0])}/{cs.LANDQ_MAX}자) 🔴 «?» 로 끝나고 한 줄이다")
        for i in range(cs.CHOICES_N):
            k = f"choice{i}"
            if k in f:
                L.append(f"{k:8} = {f[k][0]}"
                         f"    # ({len(f[k][0])}/{cs.CHOICE_MAX}자) 끝 글자를 서로 맞춘다")
    L.append("")
    L.append("## ④ CTA 엔드카드 — [[ ]] 강조 · // 줄바꿈")
    for k in ("title", "promise", "follow", "soft"):
        kk = f"cta.{k}"
        if kk in f:
            fix = "    # 🔴 계약이 토씨를 고정한다(S16) — 바꾸면 반려된다" if k in ("follow", "soft") else ""
            L.append(f"{kk:12} = {f[kk][0]}{fix}")
    if "ask" in f:
        L.append("")
        L.append("## ⑤ 화면 밖 — 영상에 안 나간다")
        L.append(f"ask = {f['ask'][0]}    # ({len(f['ask'][0])}/{cs.ASK_MAX}자) 게시 직후 첫 댓글")
        L.append("# caption.txt 는 여기서 안 고친다 — ③④ 로 make-caption.py 가 다시 만든다.")
    L.append("")

    p = os.path.join(folder, SHEET)
    open(p, "w", encoding="utf-8").write("\n".join(L))
    if not quiet:
        print(f"✅ {p} · 항목 {len(f)}개")
        print("   👤 이 파일만 고친 뒤: ./scripts/recompose-reel.sh " + folder)
    return p


# ── 되박기 ──────────────────────────────────────────────────────────
def parse(folder):
    p = os.path.join(folder, SHEET)
    if not os.path.isfile(p):
        sys.exit(f"❌ {SHEET} 없음 — 먼저 뽑아라: python3 scripts/edit-texts.py --export {folder}")
    vals = {}
    for ln, raw in enumerate(open(p, encoding="utf-8"), 1):
        s = raw.strip()
        if not s or s.startswith("#"):
            continue
        m = LINE.match(s)
        if not m:
            sys.exit(f"❌ {SHEET}:{ln} 해석 불가: {s!r} — `KEY = 값` 형식이다")
        key, val = m.group(1), m.group(2)
        val = val.split(" #", 1)[0].split("\t#", 1)[0].strip()
        if not val:
            sys.exit(f"❌ {SHEET}:{ln} `{key}` 값이 비었다 — 지우려면 줄째로 지우지 말고 대본을 고쳐라")
        vals[key] = val
    return vals


def diff(folder):
    _, d = load(folder)
    f = fields(d)
    vals = parse(folder)
    unknown = [k for k in vals if k not in f]
    if unknown:
        sys.exit(f"❌ 모르는 KEY: {', '.join(unknown)}\n"
                 f"   시트의 KEY 를 바꾸지 않는다. 아는 KEY: {', '.join(f)}")
    missing = [k for k in f if k not in vals]
    if missing:
        sys.exit(f"❌ 빠진 KEY: {', '.join(missing)} — 줄을 지우면 그 글자가 화면에서 사라진다. "
                 f"값만 바꿔라")
    return d, f, [(k, f[k][0], vals[k]) for k in f if f[k][0] != vals[k]]


def apply(folder, dry=False):
    p, _ = load(folder)
    d, f, changed = diff(folder)
    if not changed:
        print("· 바뀐 글자 없음")
        return []
    print(f"▶ 바뀐 글자 {len(changed)}개")
    for k, old, new in changed:
        print(f"   {k}\n     - {old}\n     + {new}")
    if dry:
        return changed

    # 지움과 값 바꾸기를 가른다. 🔴 순서가 중요하다 — 자막 줄을 먼저 빼면 뒤 줄의 인덱스가
    #    당겨져서, 같은 컷의 다른 줄에 걸린 setter 가 엉뚱한 자리를 덮는다.
    #    ①값을 다 넣고 ②지움을 **인덱스 내림차순**으로 처리한다.
    drops = []
    for k, _, new in changed:
        if new.strip() != DELETE:
            f[k][1](new)
            continue
        m = CUT_KEY.match(k)
        if not m:
            # 🔴 이유를 정확히 말한다. `cut3`(한 줄짜리)를 «계약이 요구한다»고 하면 거짓말이다 —
            #    진짜 이유는 «지우면 그 컷에 자막이 없어진다»이고, 그건 대본이 할 일이다.
            if ONE_CUT.match(k):
                sys.exit(f"❌ 컷{ONE_CUT.match(k).group(1)} 자막이 한 줄뿐이라 지울 수 없다 — "
                         "컷을 없애려면 대본을 고쳐라")
            sys.exit(f"❌ `{k}` 는 지울 수 없다 — 릴스 계약이 이 칸을 요구한다.\n"
                     f"   지울 수 있는 건 **여러 줄 자막의 한 줄**(cut3.1 같은 키)뿐이다.\n"
                     f"   · title·insight·ask 는 필수다 (S20·S19·S23)\n"
                     f"   · takeaway 를 없애려면 착지를 열어야 한다 — meta.landing 을 open 으로\n"
                     f"     바꾸고 landQ·landChoices 를 넣는 일이라, 시트가 아니라 대본이 한다 (S31)\n"
                     f"   · cta.follow·soft 는 토씨가 고정이다 (S16)\n"
                     f"   · label 은 F3 리스트 컷의 필수 항목이다 (S22)")
        drops.append((int(m.group(1)), int(m.group(2))))

    for n, i in sorted(drops, key=lambda x: -x[1]):
        cut = next((c for c in d.get("cuts", []) if c.get("n") == n), None)
        if cut is None or not isinstance(cut.get("vo"), list):
            sys.exit(f"❌ 컷{n} 의 자막을 찾지 못했다")
        if len(cut["vo"]) <= 1:
            sys.exit(f"❌ 컷{n} 자막이 한 줄뿐이라 지울 수 없다 — 컷을 없애려면 대본을 고쳐라")
        removed = cut["vo"].pop(i)
        # 🔴 줄 화자(`voWho` · ADR-0169)는 `vo` 와 **자리로 짝지어진** 배열이다. 줄을 빼면서
        #    여기를 안 빼면 남은 화자들이 한 칸씩 밀려 **다른 줄에 얹힌다** — 계약 S73 이
        #    길이 불일치로 잡아 주긴 하지만, 그건 사람이 「왜 여기서 막지」를 푸는 시간이다.
        #    같은 자리에서 같이 빼는 게 맞다 (copydesk 의 컷 번호 규율과 같은 병).
        if isinstance(cut.get("voWho"), list) and i < len(cut["voWho"]):
            cut["voWho"].pop(i)
        print(f"   🗑 컷{n} 자막 한 줄 지움: {removed!r}")

    with open(p, "w", encoding="utf-8") as fh:
        json.dump(d, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    print(f"✅ {p} 반영")
    return changed


def main():
    ap = argparse.ArgumentParser()
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--export", metavar="폴더")
    g.add_argument("--apply", metavar="폴더")
    g.add_argument("--diff", metavar="폴더")
    ap.add_argument("--quiet", action="store_true")
    ap.add_argument("--force", action="store_true",
                    help="시트에 안 되박은 수정이 있어도 버리고 다시 뽑는다")
    a = ap.parse_args()
    if a.export:
        export(a.export, a.quiet, a.force)
    elif a.diff:
        apply(a.diff, dry=True)
    else:
        apply(a.apply)
    return 0


if __name__ == "__main__":
    sys.exit(main())
