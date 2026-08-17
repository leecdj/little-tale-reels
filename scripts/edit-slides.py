#!/usr/bin/env python3
"""카드뉴스 텍스트 시트 — slides.json ↔ texts.edit.txt 왕복.

왜 생겼나 (2026-08-18 · 사용자 요청 · ADR-0022 조항 7):
  릴스는 이미 이 왕복을 쓴다(`edit-texts.py` ↔ `recompose-reel.sh`). 카드뉴스만 사람이
  글자를 고치려면 8장짜리 JSON 을 직접 열어야 했다 — 마크업(`[[ ]]`·`==`)과 그림 프롬프트가
  같은 파일에 섞여 있어서, 글자만 보고 싶은 사람에게 스키마를 읽히는 꼴이었다.

  🔴 **카드뉴스는 재렌더가 0원이다.** 브라우저 스크린샷이라 클립도 TTS 도 없다.
     그래서 «먼저 만들고 나서 고치기»가 릴스보다 더 싸다 — 렌더된 PNG 를 보고 고치는 게
     JSON 을 보고 고치는 것보다 언제나 정확하다.

무엇이 시트에 들어가나: **화면에 나가는 글자 전부** + 캡션 질문 + 첫 댓글 답.
  · 슬라이드 산문 필드 전부  (키: `s{장}.{필드}` — 예 `s1.headline`)
  · items·lines 는 칸마다   (키: `s7.items.0` · `s6.lines.0`)
  · caption.txt 의 질문 한 줄 (키: `caption`) — 성역 두 블록은 안 뽑는다(ADR-0009 토씨 고정)
  · comment.txt 의 답        (키: `comment`) — 해시태그 줄은 안 뽑는다(권위는 reach.json)
  🔴 `imgPrompt`·`img`·`bg`·`hook_type` 은 글자가 아니다 — 안 뽑는다.

무엇이 검사 대상과 같은가: 뽑는 필드 목록을 `check-slides.py` 의 `PROSE_KEYS` 에서 그대로
가져온다. 두 곳에 적으면 어긋나는 순간 «검사는 보는데 시트엔 없는 필드»가 생긴다.

사용법:
  python3 scripts/edit-slides.py --export output/drafts/{슬러그}   # 시트를 뽑는다
  python3 scripts/edit-slides.py --diff   output/drafts/{슬러그}   # 되박지 않고 차이만 본다
  python3 scripts/edit-slides.py --apply  output/drafts/{슬러그}   # 고친 시트를 되박는다
되박은 뒤 검사·재렌더는 `scripts/rerender-cardnews.sh` 가 이어서 한다.
"""
import argparse
import importlib.util
import json
import os
import re
import sys

SHEET = "texts.edit.txt"
NL = " // "        # 시트는 한 줄이므로 줄바꿈을 이 토큰으로 접는다 (릴스 CTA 시트와 같은 규약)
SEP = "\n—\n"      # caption.txt 성역 구분선

# 🔴 «이 줄을 통째로 없애 달라»는 요구가 실제로 왔다 (2026-08-18 · 6장 sub).
#   시트는 값을 비우는 걸 거부하므로(오타와 구분이 안 된다) **지움을 명시적 토큰으로** 받는다.
#   지울 수 있는 건 **없어도 렌더가 성립하는 칸**뿐이다 — title·headline 처럼 장의 뼈대인
#   필드를 지우면 빈 장이 나가므로 여기서 막는다.
DELETE = "(없음)"
DELETABLE = {"kicker", "sub", "punch", "after", "mind", "proof", "foot",
             "badge", "label", "caption", "hint", "sign", "art"}

# 🔴 «화면에 나가는 글자 전부»가 이 시트의 계약인데, 안 나가는 걸 뽑고 있었다 (2026-08-18 지적).
#   `hook` 의 `punch`·`sub` 는 2026-08-15 훅 2슬롯 계약으로 **폐지**됐다 — 데이터는 기존 편에
#   남아 있지만 1장에서 렌더되지 않는다(`brand/templates/cardnews.html` hook 스키마 주석).
#   시트에 뜨면 사용자가 «화면에 나가는 줄»로 알고 고치게 되고, 고쳐도 아무 데도 안 보인다.
#   그게 이 왕복에서 제일 나쁜 종류의 거짓말이다.
NOT_RENDERED = {"hook": {"punch", "sub"}}

# 값에 `#` 을 쓰지 않는다 — 뒤쪽 주석과 구분할 방법이 없다 (시트에 그렇게 적어둔다).
LINE = re.compile(r"^([A-Za-z0-9_.]+)\s*=\s*(.*)$")

HERE = os.path.dirname(os.path.abspath(__file__))


def load_checker():
    """검사기를 그대로 불러온다 — 필드 목록·상한의 권위는 check-slides.py 하나다."""
    spec = importlib.util.spec_from_file_location("cs", os.path.join(HERE, "check-slides.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def enc(s):
    return str(s).replace("\n", NL)


def dec(s):
    return "\n".join(p.strip() for p in re.split(r"\s*//\s*", str(s)))


def load(folder):
    p = os.path.join(folder, "slides.json")
    if not os.path.isfile(p):
        sys.exit(f"❌ slides.json 없음: {p}")
    return p, json.load(open(p, encoding="utf-8"))


def split_caption(folder):
    """(질문 본문, 성역 이하) 로 가른다. 성역은 시트에 안 뽑고 그대로 되붙인다."""
    p = os.path.join(folder, "caption.txt")
    if not os.path.isfile(p):
        return None, None, None
    raw = open(p, encoding="utf-8").read()
    if SEP not in raw:
        return p, raw.strip(), ""
    body, rest = raw.split(SEP, 1)
    return p, body.strip(), SEP + rest


def split_comment(folder):
    """(답 본문, 해시태그 줄들) 로 가른다. 해시태그의 권위는 reach.json 이다(ADR-0014)."""
    p = os.path.join(folder, "comment.txt")
    if not os.path.isfile(p):
        return None, None, None
    lines = open(p, encoding="utf-8").read().splitlines()
    answer = [ln for ln in lines if ln.strip() and not ln.strip().startswith("#")]
    tags = [ln for ln in lines if ln.strip().startswith("#")]
    return p, "\n".join(answer).strip(), "\n".join(tags).strip()


def fields(folder, slides, cs):
    """키 → (현재값, 넣는 함수, 힌트). 실제로 있는 필드만 낸다. 순서 = 시트 순서."""
    out = {}
    for i, s in enumerate(slides):
        n = i + 1
        skip = NOT_RENDERED.get(s.get("type"), set())
        for k, v in s.items():
            if k in skip:
                continue          # 렌더 안 되는 칸은 시트에 안 올린다 (NOT_RENDERED 주석 참고)
            if k in cs.PROSE_KEYS and isinstance(v, str):
                out[f"s{n}.{k}"] = (v, lambda x, s=s, k=k: s.__setitem__(k, x), hint(k, v, cs))
            elif k == "items" and isinstance(v, list):
                for j, item in enumerate(v):
                    out[f"s{n}.items.{j}"] = (
                        item, lambda x, arr=v, j=j: arr.__setitem__(j, x), hint("items", item, cs))
            elif k == "lines" and isinstance(v, list):
                for j, ln in enumerate(v):
                    who = ln.get("name") or ln.get("who", "")
                    out[f"s{n}.lines.{j}"] = (
                        ln.get("text", ""), lambda x, ln=ln: ln.__setitem__("text", x),
                        f"{who} 대사")

    _, cap, _ = split_caption(folder)
    if cap is not None:
        out["caption"] = (cap, None, f"({len(cap)}/{cs.CAPTION_MAX}자) 물음표 하나로 끝난다")
    _, ans, _ = split_comment(folder)
    if ans is not None:
        out["comment"] = (ans, None, f"({len(ans)}자, 20자 이상) 우리 답 — 한쪽을 고른다")
    return out


def hint(k, v, cs):
    ln = str(v).count("\n") + 1
    if k in cs.TITLE_KEYS:
        return f"제목 {ln}/2줄"
    if k in cs.BODY_KEYS:
        return f"본문 {ln}/3줄"
    if k in ("a", "b"):
        return f"갈래 {len(str(v).replace(chr(10), ''))}/{cs.FORK_MAX}자 · 두 갈래 차 {cs.FORK_DIFF}자 이내"
    if k in ("aTag", "bTag"):
        return f"라벨 {len(str(v))}/{cs.FORK_TAG_MAX}자"
    if k == "badge":
        return "번호 배지 1~2자"
    return f"{len(str(v).replace(chr(10), ''))}자"


# ── 뽑기 ────────────────────────────────────────────────────────────
def pending(folder):
    """이미 있는 시트에 **아직 안 되박은 수정**이 있나. 판정 못 하면 빈 목록."""
    if not os.path.isfile(os.path.join(folder, SHEET)):
        return []
    try:
        _, _, _, _, changed = compare(folder)
        return changed
    except SystemExit:
        return []          # 키가 어긋난 낡은 시트 — 덮어써도 잃을 게 없다


def export(folder, quiet=False, force=False):
    # 🔴 2026-08-18: `--export` 로 **남의 세션이 고치던 시트를 덮었다.** 그날은 값이 같아
    #    아무 일도 없었지만, 고친 값이 있었으면 경고 없이 사라졌다. 시트는 사람이 손으로
    #    쓰는 유일한 파일이라 되돌릴 방법도 없다 — 되박지 않은 수정이 있으면 멈춘다.
    if not force:
        p = pending(folder)
        if p:
            sys.exit(f"❌ {SHEET} 에 아직 안 되박은 수정이 {len(p)}개 있다: {', '.join(p)}\n"
                     f"   먼저 되박아라: python3 scripts/edit-slides.py --apply {folder}\n"
                     f"   버리고 다시 뽑으려면 --force")
    cs = load_checker()
    _, slides = load(folder)
    f = fields(folder, slides, cs)

    L = ["# 카드뉴스에 나가는 글자 전부 — 오른쪽 값만 바꾼다.",
         "# 왼쪽 KEY 를 바꾸거나 줄을 지우면 되박기가 거부한다.",
         f"# 줄바꿈은 «{NL.strip()}» 로 접었다. 두 줄로 만들고 싶으면 그 자리에 «{NL.strip()}» 를 넣는다.",
         f"# 이 칸이 통째로 없어야 하면 값을 «{DELETE}» 로 쓴다 (줄은 지우지 않는다).",
         "# 🔴 값에 `#` 을 쓰지 않는다 — 뒤쪽 주석과 구분할 방법이 없다.",
         "# 강조 마크업은 그대로 둔다: ==형광== · [[코랄]] · **파랑**",
         f"# 고친 뒤: ./scripts/rerender-cardnews.sh {folder}",
         "#   → 되박기 → check-slides.py → PNG 전장 재렌더 → check-render.py (렌더 0원)",
         ""]

    for i, s in enumerate(slides):
        n, t = i + 1, s.get("type", "?")
        keys = [k for k in f if k.startswith(f"s{n}.")]
        if not keys:
            continue
        L.append(f"## {n}장 · {t}")
        for k in keys:
            v, _set, h = f[k]
            L.append(f"{k:16} = {enc(v)}    # {h}")
        L.append("")

    if "caption" in f:
        L.append("## 캡션 — 첫 줄만 보이고 나머지는 접힌다. 질문 하나로 끝낸다")
        L.append("##   성역 두 블록(정기성 약속·런칭 예고)은 여기서 안 고친다 (ADR-0009 토씨 고정)")
        L.append(f"{'caption':16} = {enc(f['caption'][0])}    # {f['caption'][2]}")
        L.append("")
    if "comment" in f:
        L.append("## 첫 댓글 — 토론형(R7)의 우리 답. 화면에 안 나간다 (ADR-0022 조항 4)")
        L.append("##   해시태그 줄은 여기 없다 — 권위는 reach.json 하나다")
        L.append(f"{'comment':16} = {enc(f['comment'][0])}    # {f['comment'][2]}")
        L.append("")

    p = os.path.join(folder, SHEET)
    open(p, "w", encoding="utf-8").write("\n".join(L))
    if not quiet:
        print(f"✅ {p} · 항목 {len(f)}개")
        print(f"   👤 이 파일만 고친 뒤: ./scripts/rerender-cardnews.sh {folder}")
    return p


# ── 되박기 ──────────────────────────────────────────────────────────
def parse(folder):
    p = os.path.join(folder, SHEET)
    if not os.path.isfile(p):
        sys.exit(f"❌ {SHEET} 없음 — 먼저 뽑아라: python3 scripts/edit-slides.py --export {folder}")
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
            sys.exit(f"❌ {SHEET}:{ln} `{key}` 값이 비었다 — 지우려면 줄째로 지우지 말고 카피를 고쳐라")
        vals[key] = val
    return vals


def compare(folder):
    """(필드표, 시트값, 바뀐 키 목록). 키가 어긋나면 여기서 멈춘다."""
    cs = load_checker()
    p, slides = load(folder)
    f = fields(folder, slides, cs)
    vals = parse(folder)

    unknown = [k for k in vals if k not in f]
    if unknown:
        sys.exit(f"❌ 모르는 KEY: {', '.join(unknown)}\n   시트의 KEY 를 바꾸지 않는다.")
    missing = [k for k in f if k not in vals]
    if missing:
        sys.exit(f"❌ 빠진 KEY: {', '.join(missing)}\n   줄을 지우지 않는다 — 다시 뽑으려면 --export.")

    changed = [k for k in f if dec(vals[k]) != f[k][0]]
    return p, slides, f, vals, changed


def diff(folder):
    _, _, f, vals, changed = compare(folder)
    if not changed:
        print("변경 없음")
        return 0
    print(f"바뀐 항목 {len(changed)}개")
    for k in changed:
        print(f"  {k}")
        print(f"    - {enc(f[k][0])}")
        print(f"    + {vals[k]}")
    return 0


def apply(folder, quiet=False):
    p, slides, f, vals, changed = compare(folder)
    if not changed:
        print("변경 없음 — 되박을 게 없다")
        return 0

    for k in changed:
        # 지움 — `(없음)` 은 «이 칸을 통째로 없애라»다. 값 바꾸기와 다른 동작이라 먼저 가른다.
        if vals[k].strip() == DELETE:
            m = re.match(r"^s(\d+)\.([A-Za-z]+)$", k)
            if not m:
                sys.exit(f"❌ `{k}` 는 지울 수 없다 — 슬라이드 칸만 지운다 "
                         f"(캡션·첫 댓글·대사·항목은 내용을 고쳐라)")
            field = m.group(2)
            if field not in DELETABLE:
                sys.exit(f"❌ `{k}` 는 지울 수 없다 — `{field}` 는 장의 뼈대다. "
                         f"지울 수 있는 칸: {', '.join(sorted(DELETABLE))}")
            slides[int(m.group(1)) - 1].pop(field, None)
            continue
        new = dec(vals[k])
        setter = f[k][1]
        if setter is not None:
            setter(new)
        elif k == "caption":
            cp, _body, rest = split_caption(folder)
            open(cp, "w", encoding="utf-8").write(new + (rest or ""))
        elif k == "comment":
            mp, _ans, tags = split_comment(folder)
            open(mp, "w", encoding="utf-8").write(new + ("\n\n" + tags + "\n" if tags else "\n"))

    json.dump(slides, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    open(p, "a", encoding="utf-8").write("\n")
    if not quiet:
        print(f"✅ 되박음 {len(changed)}개 → {p}")
        for k in changed:
            print(f"   · {k}")
    return 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--export", action="store_true", help="시트를 뽑는다")
    g.add_argument("--apply", action="store_true", help="고친 시트를 되박는다")
    g.add_argument("--diff", action="store_true", help="되박지 않고 차이만 본다")
    ap.add_argument("--quiet", action="store_true")
    ap.add_argument("--force", action="store_true",
                    help="시트에 안 되박은 수정이 있어도 버리고 다시 뽑는다")
    a = ap.parse_args()

    if not os.path.isdir(a.folder):
        sys.exit(f"❌ 폴더 없음: {a.folder}")
    if a.export:
        export(a.folder, a.quiet, a.force)
        return 0
    if a.diff:
        return diff(a.folder)
    return apply(a.folder, a.quiet)


if __name__ == "__main__":
    sys.exit(main())
