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
def export(folder, quiet=False):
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
    L.append("# 고친 뒤: ./scripts/recompose-reel.sh " + folder)
    L.append("#   → 되박기 → 계약 검사 → 프레임 재렌더 → **바뀐 줄만** 음성 재생성 → 재합성")
    L.append("#   클립은 손대지 않는다(크레딧 0). 괄호 안이 현재/한계.")
    L.append("")
    L.append("## ① 고정 제목 — 본문 컷 전부 상단 띠 + 커버(썸네일)")
    if "title" in f:
        L.append(f"title = {f['title'][0]}"
                 f"    # ({len(f['title'][0])}/{cs.TITLE_MAX}자)")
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
            L.append(f"{key:9} = {t}    # {note}")
        if c.get("label"):
            L.append(f"{'label'+str(n):9} = {c['label']}"
                     f"    # 리스트 판 {c.get('rank')}위 ({len(c['label'])}/{cs.LABEL_MAX}자)")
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
    for k, _, new in changed:
        f[k][1](new)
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
    a = ap.parse_args()
    if a.export:
        export(a.export, a.quiet)
    elif a.diff:
        apply(a.diff, dry=True)
    else:
        apply(a.apply)
    return 0


if __name__ == "__main__":
    sys.exit(main())
