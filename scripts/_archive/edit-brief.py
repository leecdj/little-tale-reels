#!/usr/bin/env python3
"""브리프 텍스트 시트 — brief.json ↔ texts.edit.txt 왕복.

왜 따로 있나 (2026-09-03 · 사용자 요청 「내가 직접 워딩 수정하면 바로 반영되게」):
  `edit-slides.py` 는 **slides.json** 으로 되박는다. 브리프 트랙에서 그러면 다음
  `build-brief.py` 가 **손댄 것을 통째로 덮어쓴다** — 원본이 brief.json 이기 때문이다.
  이 레포가 2026-08-25 에 「두 판이 갈렸다」로 배운 그 병(build-note-slides.py 머리말)을
  새 트랙에서 그대로 재발시키는 셈이다. 그래서 시트는 **원본으로** 돌아간다.

무엇이 시트에 들어가나: **화면에 나가는 글자 전부**.
  🔴 안 뽑는 것 — `fact`·`hook_type`·`evidence.img`·`evidence.rights`·`fig.svg`·`edtech`·
     `media`·`shot`·`no`. 글자가 아니거나(그림·id), 워딩이 아니라 **판단**이라서다.
     권리 표기(`rights`)를 시트에 두면 워딩 고치다가 지워질 수 있다 — 그건 E14 가 막지만
     애초에 손이 닿지 않는 게 낫다.

사용법:
  python3 scripts/edit-brief.py --export output/drafts/{슬러그}
  python3 scripts/edit-brief.py --diff   output/drafts/{슬러그}
  python3 scripts/edit-brief.py --apply  output/drafts/{슬러그}
되박은 뒤 컴파일·검사·재렌더는 `scripts/rerender-cardnews.sh` 가 이어서 한다.
저장할 때마다 자동으로 돌리려면 `./scripts/watch-brief.sh {슬러그}`.
"""
import argparse
import json
import os
import sys

SHEET = "texts.edit.txt"
NL = " // "          # 줄바꿈을 접는 토큰 (edit-slides.py 와 같은 규약)
DELETE = "(없음)"     # 값을 비우는 명시 토큰 — 빈 줄은 오타와 구분이 안 된다

# 장 유형별로 «화면에 나가는» 산문 필드. 목록 필드는 칸마다 뽑는다.
# 🔴 여기 안 적힌 칸은 **시트에 안 나온다 — 그런데 아무 데서도 안 터진다.** 뽑기도 되고
#    되박기도 되고, 사람은 «이 칸은 못 고치는구나»가 아니라 «왜 없지»도 못 묻는다.
#    2026-09-05 실측: `editor` 장이 통째로 빠져 있었고, 그 장은 **사용자가 직접 쓰겠다고
#    한 칸**이었다. `today.title`·`today.skip`·`cta.save_note` 도 화면엔 나가는데 여기
#    없었다 — 렌더·컴파일·추출을 다 고치고도 이 표를 안 고쳐서 생긴 구멍이다.
#    👉 새 장 유형이나 새 칸을 만들면 **다섯 곳**을 같이 고친다:
#       cardnews.html · build-brief.py · check-brief.py · extract-manuscript.py · **여기**
SCALARS = {
    # 🔴 새 필드는 **네 곳**을 같이 고친다 — 렌더·컴파일러·추출기·되박기(여기).
    "cover":  ["hookline", "title", "sub", "badge"],
    "alarm":  ["kicker", "title"],
    "bridge": ["kicker", "title", "sign"],
    "paper":  ["kicker", "title", "limit", "foot"],
    "swap":   ["title"],
    "beats":  ["kicker", "title", "foot"],
    # 🔴 `skip`(«안 해도 되는 것»)을 2026-09-04 에 붙였다. 새 필드를 만들면 **다섯 곳**을
    #   같이 고친다 — 렌더(cardnews.html) · 컴파일러(build-brief) · 계약(check-brief) ·
    #   추출기(extract-manuscript) · **되박기(여기)**. 앞의 넷만 고쳤더니 워딩 책상에 그
    #   칸이 안 떴고, 사용자가 고쳐도 `--apply` 가 못 받는다(조용히 사라진다).
    # 🔴 `title` 이 빠져 있었다 (2026-09-05). 착지 장 제목은 화면에 크게 나가는데 워딩
    #   시트엔 한 줄도 안 떴다 — **아무 데서도 안 터진다.** 뽑기도 되고 되박기도 되고
    #   렌더도 멀쩡한데 그 칸만 없다. 사람은 「못 고치는구나」가 아니라 **「왜 없지」조차
    #   못 묻는다** — 없는 게 안 보이니까.
    "today":  ["kicker", "title", "line", "skip"],
    "saying": ["who", "line", "name", "src"],
    # editor — 의견 장 (2026-09-05 · ADR-0298). 🔴 `sign` 도 워딩이다: 이름이 맨 위에
    #   서서 «이건 견해»를 말하는 장치라(D4), 시트에서 못 고치면 그 장치를 못 만진다.
    "editor": ["title", "sign"],
    "tool":   ["name", "stance", "lead", "src"],
    # `save_note`(📌 저장해 두고…)도 화면에 나가는데 빠져 있었다 — 같은 자리다
    "cta":    ["title", "follow", "hint", "sign", "save_note"],
}
LISTS = {"alarm": ["lead"], "bridge": ["lead"], "paper": ["lead"], "editor": ["lead"],
         "swap": ["lead"], "today": ["how"]}
# 중첩 — (바깥, 안쪽) 짝
NESTED = {
    "paper": [("quote", "en"), ("quote", "ko"), ("quote", "src"),
              ("fig", "cap"), ("evidence", "cap")],
    "swap":  [("then", "label"), ("then", "text"), ("now", "label"), ("now", "text")],
}
# 없어도 렌더가 성립하는 칸만 지울 수 있다 — 제목을 지우면 빈 장이 나간다
DELETABLE = {"kicker", "sub", "badge", "limit", "foot", "hint", "sign", "cap", "lead", "src"}
TOP = ["byline", "runhead"]


def _fold(v):
    return v.replace("\n", NL)


def _unfold(v):
    return v.replace(NL, "\n")


def rows(d):
    """(키, 값, 지울수있나) 목록 — 시트의 순서가 곧 카드 순서다."""
    out = []
    for k in TOP:
        if d.get(k):
            out.append((k, d[k], False))
    for i, sl in enumerate(d.get("slides") or [], 1):
        t = sl.get("t")
        if sl.get("runhead"):
            out.append((f"s{i}.runhead", sl["runhead"], False))
        for f in SCALARS.get(t, []):
            if isinstance(sl.get(f), str) and sl[f].strip():
                out.append((f"s{i}.{f}", sl[f], f in DELETABLE))
        for f in LISTS.get(t, []):
            for j, v in enumerate(sl.get(f) or []):
                if isinstance(v, str):
                    out.append((f"s{i}.{f}.{j}", v, True))
        for outer, inner in NESTED.get(t, []):
            v = (sl.get(outer) or {}).get(inner)
            if isinstance(v, str) and v.strip():
                out.append((f"s{i}.{outer}.{inner}", v, inner in DELETABLE))
    return out


def export(folder, d):
    lines = [
        "# 브리프 워딩 시트 — 이 파일의 «값»만 고치세요.",
        "#   · 키(= 왼쪽)는 건드리지 않습니다. 순서도 그대로 두세요.",
        f"#   · 줄바꿈은 `{NL}` 로 접혀 있습니다. 그 토큰을 그대로 두면 줄이 나뉩니다.",
        f"#   · 그 줄을 통째로 없애려면 값에 `{DELETE}` 만 적으세요 (지울 수 있는 칸만).",
        "#   · 값 안에 `#` 을 쓰지 마세요 — 뒤쪽 주석과 구분할 방법이 없습니다.",
        "#   · 강조는 [[대괄호 두 개]], 작은 글씨는 {{중괄호 두 개}} 입니다.",
        "#",
        "# 되박기: python3 scripts/edit-brief.py --apply <폴더>",
        "# 저장할 때마다 자동: ./scripts/watch-brief.sh <폴더>",
        "",
    ]
    for k, v, delible in rows(d):
        lines.append(f"{k} = {_fold(v)}")
    p = os.path.join(folder, SHEET)
    open(p, "w", encoding="utf-8").write("\n".join(lines) + "\n")
    return p, len(rows(d))


def parse(path):
    got = {}
    for n, raw in enumerate(open(path, encoding="utf-8"), 1):
        line = raw.rstrip("\n")
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if " = " not in line:
            raise SystemExit(f"❌ {path}:{n} 「키 = 값」 꼴이 아니다: {line[:50]!r}")
        k, v = line.split(" = ", 1)
        got[k.strip()] = v
    return got


def put(d, key, val):
    """시트 키 하나를 원본에 되박는다. 지움이면 True 를 돌려준다."""
    if not key.startswith("s"):
        d[key] = val
        return False
    head, rest = key.split(".", 1)
    sl = d["slides"][int(head[1:]) - 1]
    if val == DELETE:
        parts = rest.split(".")
        if len(parts) == 1:
            sl.pop(parts[0], None)
        elif parts[1].isdigit():
            lst = sl.get(parts[0]) or []
            idx = int(parts[1])
            if 0 <= idx < len(lst):
                lst[idx] = None            # 자리를 표시해 두고 아래서 걷는다
        else:
            (sl.get(parts[0]) or {}).pop(parts[1], None)
        return True
    parts = rest.split(".")
    if len(parts) == 1:
        sl[parts[0]] = val
    elif parts[1].isdigit():
        sl.setdefault(parts[0], [])[int(parts[1])] = val
    else:
        sl.setdefault(parts[0], {})[parts[1]] = val
    return False


def main():
    ap = argparse.ArgumentParser()
    g = ap.add_mutually_exclusive_group(required=True)
    g.add_argument("--export", action="store_true")
    g.add_argument("--diff", action="store_true")
    g.add_argument("--apply", action="store_true")
    ap.add_argument("folder")
    a = ap.parse_args()

    folder = a.folder.rstrip("/")
    bp = os.path.join(folder, "brief.json")
    if not os.path.exists(bp):
        print(f"❌ brief.json 이 없다: {bp} — 이 시트는 브리프 트랙 전용이다"); return 2
    d = json.load(open(bp, encoding="utf-8"))

    if a.export:
        p, n = export(folder, d)
        print(f"✅ {n}줄 뽑았다 → {p}")
        print("   고치고 나서: python3 scripts/edit-brief.py --apply " + folder)
        return 0

    sp = os.path.join(folder, SHEET)
    if not os.path.exists(sp):
        print(f"❌ 시트가 없다: {sp} — 먼저 --export"); return 2

    # ── 🔴 시트가 원본보다 낡았으면 되박지 않는다 ── (2026-09-05 신설)
    # 실측으로 **두 번** 당했다: `brief.json` 을 직접 고치고 `rerender-cardnews.sh` 를
    # 돌리면, ①단계가 **옛 시트를 되박아** 방금 고친 것을 통째로 지운다. 안 터지고
    # 조용히 되돌아가서, 렌더된 그림을 눈으로 볼 때까지 모른다. 더 나쁜 건 그 뒤에
    # `--export` 를 하면 **되돌아간 상태가 시트에 굳는다** — 원본이 사라진다.
    # 🔴 «새 칸»만 살아남는 것도 이 병의 신호다(시트에 없는 키는 안 덮으므로).
    #    2026-09-05 에 `hookline` 만 남고 제목·바이라인·다리가 옛 값으로 돌아갔다.
    # 👉 시트가 낡았으면 **멈추고 알린다.** 어느 쪽이 진짜인지는 사람이 안다.
    if a.apply and os.path.getmtime(bp) > os.path.getmtime(sp) + 1:
        print(f"❌ `brief.json` 이 시트보다 새롭다 — 되박으면 방금 고친 것이 사라진다.\n"
              f"   원본: {bp}\n"
              f"   시트: {sp}\n"
              f"   👉 원본이 맞으면  python3 scripts/edit-brief.py --export {folder}\n"
              f"      시트가 맞으면  touch {sp}  로 시트를 새것으로 만들고 다시 부른다")
        return 2
    got = parse(sp)
    known = {k for k, _, _ in rows(d)}
    unknown = sorted(set(got) - known)
    if unknown:
        # 🔴 조용히 무시하지 않는다. 키를 고쳤는데 아무 일도 안 일어나는 게
        #    이 왕복에서 제일 나쁜 실패다 — 사람은 «고쳤다»고 믿는다.
        print(f"❌ 시트에 모르는 키가 {len(unknown)}개 — 키는 고치지 않는다:")
        for k in unknown[:8]:
            print(f"  · {k}")
        return 1
    missing = sorted(known - set(got))

    changed, deleted = [], []
    for k, old, delible in rows(d):
        new = got.get(k)
        if new is None:
            continue
        new = _unfold(new)
        if new == DELETE:
            if not delible:
                print(f"❌ {k} 는 지울 수 없는 칸이다 — 지우면 빈 장이 나간다")
                return 1
            deleted.append(k)
        elif new != old:
            changed.append((k, old, new))

    if a.diff or not (changed or deleted):
        for k, old, new in changed:
            print(f"~ {k}\n  - {old[:70]}\n  + {new[:70]}")
        for k in deleted:
            print(f"- {k} (지움)")
        if missing:
            print(f"🔺 시트에서 빠진 키 {len(missing)}개 — 그 칸은 그대로 둔다")
        if not (changed or deleted):
            print("변경 없음")
        return 0

    for k, _, _ in changed:
        put(d, k, _unfold(got[k]))
    for k in deleted:
        put(d, k, DELETE)
    # 목록에서 지운 자리를 걷는다
    for sl in d.get("slides") or []:
        for f in ("lead", "how"):
            if isinstance(sl.get(f), list):
                sl[f] = [x for x in sl[f] if x is not None]
                if not sl[f]:
                    sl.pop(f)
    json.dump(d, open(bp, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"✅ 되박았다 — 고침 {len(changed)} · 지움 {len(deleted)} → {bp}")

    # ── 🔴 되박기가 곧 «확정»이다 ── (2026-09-05 · ADR-0322)
    # 사람이 시트로 되박은 값은 사용자가 고른 워딩이다. 그 자리에 자물쇠를 새로 채운다 —
    # 그러면 뒤에 오는 손(심판 반려를 «고칠 것»으로 읽는 에이전트)이 E26 에 걸린다.
    # 사람 앞은 안 막는다: 또 고치면 또 갱신된다.
    try:
        import importlib.util as _ilu
        _sp = _ilu.spec_from_file_location(
            "lock_brief", os.path.join(os.path.dirname(os.path.abspath(__file__)), "lock-brief.py"))
        _lb = _ilu.module_from_spec(_sp)
        _sp.loader.exec_module(_lb)
        _lb.write(folder, d, "사용자가 시트로 되박은 값")
        print(f"🔒 {len(rows(d))}칸을 확정했다 — 이제 사람 말고는 못 고친다 (E26)")
    except Exception as e:                                     # noqa: BLE001
        # 자물쇠를 못 채워도 되박기 자체는 성공했다 — 조용히 죽이지 말고 알린다.
        print(f"🔺 자물쇠를 못 채웠다 ({e}) — `lock-brief.py {folder} --relock` 로 손으로 채운다")
    return 0


if __name__ == "__main__":
    sys.exit(main())
