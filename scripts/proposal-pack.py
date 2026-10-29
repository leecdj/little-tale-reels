#!/usr/bin/env python3
"""편 폴더 → 조종간 **제안함 문서** 하나 (설계서 §3-6 ① · P2 Task 1).

왜 (2026-10-16): 조종간 제안함은 db 의 `proposals/{id16}` 문서를 그대로 그린다 — 컷별 화자 색(아이 말 · 속마음 · 엄마) ·
변수 · 가설 · 사건 비율 · 엄마에게 돌아오는 한 줄. 그 꼴을 만드는 자리가 한 곳이어야 페이지와 제안함 스킬이 같은 걸 본다.

문서 꼴:
  {"slug","ep"(정수|null),"title"(==·// 걷음),"topic","hyp","tv","ending","place","parentLine",
   "cuts":[{"who":"said|inner|parent","vo":[...],"sec"}],"flow","flowLow","status":"pending","created_at"}
화자 접기: child·밀리 → said(아이가 소리 낸 말) · parent·엄마·아빠 → parent · 그 밖·없음 → inner(속마음 자막).
flow: check-flow.py 출력에서 「드라마 N줄 · 사건 M (P%)」 → 「사건 M/N줄 (P%) · 목표 60%+」(flowLow = P<60) ·
      「밝힘형」 → 「밝힘형 · 흐름 검사 밖」 · 못 읽으면 「흐름 — 확인 필요」.

사용법:
  python3 scripts/proposal-pack.py <폴더> [--out <json>] [--hook-id <uuid>]     # check-flow 를 돌려 flow 를 채운다 · hook_id 는 인자 > meta.hook_id (P5)
"""
import argparse, datetime as dt, json, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KST = dt.timezone(dt.timedelta(hours=9))
SAID = ("child", "밀리", "said", "아이")
PARENT = ("parent", "엄마", "아빠", "mom", "dad")


def _who(c):
    w = c.get("voWho", c.get("who"))
    if isinstance(w, list):
        w = w[0] if w else None
    w = str(w or "").lower()
    if w in SAID:
        return "said"
    if w in PARENT:
        return "parent"
    return "inner"


def _clean(s):
    return re.sub(r"==|//", lambda m: " " if m.group(0) == "//" else "", str(s or "")).strip()


def flow_text(out):
    m = re.search(r"드라마 (\d+)줄 · 사건 (\d+) \((\d+)%\)", out or "")
    if m:
        return f"사건 {m.group(2)}/{m.group(1)}줄 ({m.group(3)}%) · 목표 60%+", int(m.group(3)) < 60
    if "밝힘형" in (out or ""):
        return "밝힘형 · 흐름 검사 밖", False
    return "흐름 — 확인 필요", False


def pack(folder, flow_out, hook_id=None):
    """hook_id (P5 · ADR-0755 D2): 인자 > storyboard meta.hook_id > None — 첫마디 행(mkt_hooks.id)과 제안을 잇는 칸."""
    sb = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    m = sb.get("meta") or {}
    cuts = []
    for c in sb.get("cuts") or []:
        vo = c.get("vo")
        vo = [v for v in vo if isinstance(v, str)] if isinstance(vo, list) else ([vo] if isinstance(vo, str) else [])
        cuts.append({"who": _who(c), "vo": [_clean(v) for v in vo], "sec": c.get("sec", c.get("voSec"))})
    ep = re.search(r"(\d+)", str(m.get("ep") or ""))
    flow, low = flow_text(flow_out)
    return {
        "slug": os.path.basename(os.path.normpath(folder)),
        "ep": int(ep.group(1)) if ep else None,
        "title": _clean(m.get("title")), "topic": m.get("topic"), "hyp": m.get("hypothesis"),
        "tv": m.get("test_variable"), "ending": m.get("ending"), "place": m.get("place"),
        "parentLine": _clean(m.get("parentLine")),
        "cuts": cuts, "flow": flow, "flowLow": low,
        "hook_id": hook_id or m.get("hook_id") or None,
        "status": "pending", "created_at": dt.datetime.now(KST).isoformat(timespec="minutes"),
    }


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder"); ap.add_argument("--out"); ap.add_argument("--hook-id", help="mkt_hooks.id (P5 · 러너 hook 공정) · 없으면 meta.hook_id")
    a = ap.parse_args()
    r = subprocess.run([sys.executable, os.path.join(ROOT, "scripts", "check-flow.py"), a.folder], capture_output=True, text=True)
    doc = pack(a.folder, (r.stdout or "") + (r.stderr or ""), hook_id=a.hook_id)
    text = json.dumps(doc, ensure_ascii=False, indent=1)
    if a.out:
        with open(a.out, "w", encoding="utf-8") as f:
            f.write(text + "\n")
        print(f"✓ {a.out} — {doc['slug']} · 컷 {len(doc['cuts'])} · {doc['flow']}")
    else:
        print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
