#!/usr/bin/env python3
"""사용자가 확정한 문장에 자물쇠를 채운다 — `locked.json`.

왜 있나 (2026-09-05 · 사용자 「심판이 글을 수정하는 일은 절대 없도록 해.
내가 주는 것이 맞는 거야」 · ADR-0322):

  심판(`brief-referee`·`brief-page-referee`)은 **보고서**다. 문장을 고칠 권한은
  사람한테만 있다. 그런데 이 규율이 **문서에만** 있었다 — `docs/BRIEF.md` Phase 6 의
  「사용자가 쓴 워딩이 규격이에요」 한 줄, 그리고 기억 하나. 기계가 한 줄도 없었다.

  그래서 하루에 두 번 같은 자리를 다퉜다:
    ① E19 가 의견 장 강조 셋을 세 번 막았고, 사용자가 세 번 다 「그대로 해」 했다
    ② 원고 심판이 ④로 반려하면서 3장 제목(사용자가 직접 써 준 「배우는 순서가
       달라졌어요」)을 근거로 들었고, 에이전트가 그걸 «고칠 것»으로 읽으려 했다

  ②가 이 파일의 이유다. 심판은 문장을 못 고친다 — 도구가 `Read`·`Write`(판정문)뿐이다.
  🔴 **위험한 건 심판이 아니라 판정문을 읽는 쪽이다.** 반려를 받으면 «고쳐서 통과시키자»가
  자연스러워지고, 그 손이 닿는 자리가 하필 사용자 문장이다. 자물쇠는 심판이 아니라
  **에이전트를 향해** 채운다.

무엇이 «사용자 확정»인가:
  🔴 사람이 시트(`edit-brief.py --apply`)로 되박은 값 **전부**다. 되박기가 곧 확정
  행위라, 자물쇠는 그때 **자동으로** 새로 채워진다. 사람이 또 고치면 또 갱신된다 —
  사람 앞을 막지 않는다. 막는 건 **그 밖의 모든 손**이다.

풀 때:
  `python3 scripts/lock-brief.py <폴더> --relock` — 지금 `brief.json` 을 새 기준으로 삼는다.
  🔴 **사용자가 그러라고 했을 때만** 부른다. 심판 반려를 통과시키려고 부르면
  이 파일이 존재하는 이유가 사라진다. 그럴 땐 고치는 게 아니라 **사람한테 묻는다.**

기계로 보는 쪽: `check-brief.py` **E26**.
"""
import importlib.util
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# `edit-brief.py` 는 하이픈이 들어가 그냥 import 가 안 된다 — 파일로 싣는다.
# 🔴 필드 표를 여기서 다시 적지 않는다. 갈리면 «자물쇠가 안 채워진 칸»이 생기는데,
#    그건 «막힌다»가 아니라 «조용히 통과한다»라 아무도 못 본다 (CLAUDE.md §9).
_spec = importlib.util.spec_from_file_location(
    "edit_brief", os.path.join(ROOT, "scripts/edit-brief.py"))
_eb = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_eb)

NAME = "locked.json"


def snapshot(d):
    """{주소: 값} — `edit-brief.rows()` 가 뽑는 산문 칸 전부."""
    return {k: v for k, v in ((r[0], r[1]) for r in _eb.rows(d))}


def path_for(folder):
    return os.path.join(folder, NAME)


def write(folder, d, why=""):
    p = path_for(folder)
    body = {"why": why or "사용자가 시트로 되박은 값", "fields": snapshot(d)}
    with open(p, "w", encoding="utf-8") as f:
        json.dump(body, f, ensure_ascii=False, indent=1)
        f.write("\n")
    return p


def load(folder):
    p = path_for(folder)
    if not os.path.exists(p):
        return None
    try:
        with open(p, encoding="utf-8") as f:
            return json.load(f).get("fields") or {}
    except (ValueError, OSError):
        # 🔴 깨진 자물쇠를 «없는 자물쇠»로 읽지 않는다 — 그러면 잠긴 편이 조용히 열린다.
        raise


def diff(folder, d):
    """[(주소, 확정값, 지금값)] — 잠긴 값이 바뀐 자리. 새로 생긴 칸은 안 센다."""
    was = load(folder)
    if was is None:
        return []
    now = snapshot(d)
    out = []
    for k, v in was.items():
        cur = now.get(k)
        if cur != v:
            out.append((k, v, cur))
    return out


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    flags = {a for a in sys.argv[1:] if a.startswith("--")}
    if not args:
        print(__doc__.strip().splitlines()[0], file=sys.stderr)
        print("쓰는 법: python3 scripts/lock-brief.py <폴더> [--relock]", file=sys.stderr)
        return 2
    folder = args[0]
    bp = os.path.join(folder, "brief.json")
    if not os.path.exists(bp):
        print(f"❌ brief.json 이 없어요: {bp}", file=sys.stderr)
        return 2
    with open(bp, encoding="utf-8") as f:
        d = json.load(f)

    # 🔴 «자물쇠가 없으면 지금 것으로 채운다» 를 하지 않는다 (2026-09-05, 심자마자 물렸다).
    #    자물쇠를 처음 채운 게 **내 수정 직후**라, 사용자 문장이 아니라 **내 문장이 확정**으로
    #    굳었다. 그 뒤 사용자가 「6페이지는 전거를 쓰자」 했을 때 되돌리는 쪽이 E26 에 걸렸다.
    #    자물쇠는 «사람이 확정했다»는 뜻이지 «지금 상태»라는 뜻이 아니다 — 없으면 없는 채로 둔다.
    if "--relock" in flags:
        p = write(folder, d, "사용자 확정 (--relock)")
        print(f"🔒 {len(snapshot(d))}칸을 확정했어요 — {p}")
        return 0

    if not os.path.exists(path_for(folder)):
        print("자물쇠가 아직 없어요 — 사람이 확정한 적이 없다는 뜻이에요 (E26 은 조용히 지나가요).\n"
              "   채우려면: `edit-brief.py --apply` (사람이 시트로 되박기) 또는 `--relock`")
        return 0

    bad = diff(folder, d)
    if not bad:
        print(f"🔒 잠긴 {len(load(folder))}칸 그대로예요.")
        return 0
    print(f"🔴 확정된 문장이 {len(bad)}칸 바뀌었어요 (E26):")
    for k, was, now in bad:
        print(f"   {k}\n     확정 「{was}」\n     지금 「{now}」")
    print("   👉 사람이 고친 것이면 `python3 scripts/edit-brief.py --apply <폴더>` 로 되박으세요")
    print("      (되박기가 자물쇠를 새로 채웁니다).")
    return 1


if __name__ == "__main__":
    sys.exit(main())
