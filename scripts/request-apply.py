#!/usr/bin/env python3
"""지시함(`mkt_requests`) 한 건의 «그 컷만» 고침을 기계가 지킨다 — 스냅샷 · 되돌리기 · 파급 계산 · 피드백 원장 (ADR-0755 D3·D4 · P5 Task 4 · 2026-10-29).

왜: 사장님이 /admin 에서 「cut2 를 ○○로」를 적으면 러너가 reel-writer 에게 고치게 한다. 모델은 「흐름상」 옆 컷을 손댄다 —
  그래서 바꾸기 **전**에 컷을 찍어 두고(`--snapshot`), 바꾼 **뒤** 스냅샷과 비교해(`--settle`) 지시 밖 컷이 바뀌었으면 **전부 되돌리고 종료 4** 다.
  파급도 여기서 센다: 바뀐 컷에 그림이 있으면 `scenes/.approved` 를 지운다(한 장이 바뀌면 해시가 깨진다 · CLAUDE.md) ·
  대사가 바뀐 컷에 클립이 있으면 reply 에 「컷 N 클립 다시 필요」(대사 클립은 소리가 구워져 있다 · ADR-0662) ·
  대사가 바뀌었으면 `data/script-feedback/<slug>.jsonl` 에 한 줄(사장님이 고친 대사는 원장에 쌓인다 · D4 · 러너는 git 을 안 쓴다).

사용법:
  python3 scripts/request-apply.py <폴더> --cut <n|all> --text "<지시>" --snapshot before.json
  python3 scripts/request-apply.py <폴더> --revert before.json
  python3 scripts/request-apply.py <폴더> --settle before.json --text "<지시>" [--by cockpit] [--json]
before.json = {slug, cut, meta, cuts:{"<n>": {cut 전체, has_png, has_clip}}, approved}
--settle 출력 = {changed_cuts[], out_of_scope[], meta_changed, approval_dropped, clip_redo[], feedback_lines, reply}
  🔴 meta(띠·parentLine·insight·coverQuote…)도 비교한다(리뷰 I1 · 2026-10-29) — 띠는 0초 화면이고 parentLine 은 캡션 💡 첫 줄이라
  컷 지시가 meta 를 건드리면 «사장님이 모르는 채 바뀐 것»이 발행된다. `--cut n` 이면 meta 변경은 지시 밖(종료 4) · `--cut all` 이면 범위 안.
종료: 0 · 1 폴더·storyboard 못 읽음 · 2 사용법(스냅샷 없음 포함) · 4 지시 밖(컷·meta)이 바뀌어 전부 되돌렸다 · 5 바뀐 것이 없다(지시가 반영되지 않았다 — done 이 아니다)
"""
import argparse, copy, datetime as dt, json, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from _clip_path import clip_path  # noqa: E402  (클립 이름은 한 곳 — ADR-0135)

KST = dt.timezone(dt.timedelta(hours=9))
SB = "storyboard.json"


def _now():
    return dt.datetime.now(KST).isoformat(timespec="minutes")


def _load_sb(folder):
    return json.load(open(os.path.join(folder, SB), encoding="utf-8"))


def _save_sb(folder, sb):
    with open(os.path.join(folder, SB), "w", encoding="utf-8") as f:
        f.write(json.dumps(sb, ensure_ascii=False, indent=1) + "\n")


def _n(c, i):
    """컷 번호 — `n` 이 있으면 그것, 없으면 자리(1부터)."""
    try:
        return int(c.get("n")) if c.get("n") is not None else i + 1
    except (TypeError, ValueError):
        return i + 1


def _vo(c):
    v = c.get("vo")
    if isinstance(v, list):
        return " / ".join(str(x) for x in v if isinstance(x, str))
    return str(v) if isinstance(v, str) else ""


def _root_of(folder):
    """편 폴더(`<root>/output/drafts|held/<slug>`)에서 레포 루트 — 피드백 원장이 거기 `data/` 에 선다."""
    return os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(folder))))


def snapshot(folder, cut):
    sb = _load_sb(folder)
    cuts = {}
    for i, c in enumerate(sb.get("cuts") or []):
        n = _n(c, i)
        d = copy.deepcopy(c)
        d["has_png"] = os.path.isfile(os.path.join(folder, "scenes", f"cut{n}.png"))
        d["has_clip"] = clip_path(folder, n) is not None
        cuts[str(n)] = d
    return {"slug": os.path.basename(os.path.normpath(folder)), "cut": cut, "at": _now(),
            "meta": copy.deepcopy(sb.get("meta") or {}),
            "cuts": cuts, "approved": os.path.isfile(os.path.join(folder, "scenes", ".approved"))}


def _strip(d):
    return {k: v for k, v in d.items() if k not in ("has_png", "has_clip")}


def revert(folder, before):
    """스냅샷의 컷(과 meta · 스냅샷에 있으면)으로 되돌린다 — cta 등 다른 칸은 손대지 않는다. 스냅샷에 없는 컷(모델이 새로 넣은 것)은 버린다."""
    sb = _load_sb(folder)
    cur = {str(_n(c, i)): c for i, c in enumerate(sb.get("cuts") or [])}
    order = [k for k in cur if k in before["cuts"]] + [k for k in before["cuts"] if k not in cur]
    sb["cuts"] = [_strip(copy.deepcopy(before["cuts"][k])) for k in sorted(order, key=lambda s: int(s))]
    if "meta" in before:                       # 리뷰 I1 — 옛 스냅샷(meta 없음)은 meta 를 그대로 둔다
        sb["meta"] = copy.deepcopy(before["meta"])
    _save_sb(folder, sb)
    return sb


def settle(folder, before, text, by="cockpit", now=None):
    now = now or _now()
    sb = _load_sb(folder)
    cur = {str(_n(c, i)): c for i, c in enumerate(sb.get("cuts") or [])}
    bef = {k: _strip(v) for k, v in before["cuts"].items()}
    changed = sorted({int(k) for k in set(cur) | set(bef) if cur.get(k) != bef.get(k)})
    meta_changed = ("meta" in before) and ((sb.get("meta") or {}) != (before.get("meta") or {}))
    scope = before.get("cut")
    whole = scope in (None, "all")
    out_of_scope = [] if whole else [n for n in changed if n != int(scope)]
    r = {"changed_cuts": changed, "out_of_scope": out_of_scope, "meta_changed": meta_changed, "approval_dropped": False, "clip_redo": [], "feedback_lines": 0, "reply": ""}
    if out_of_scope or (meta_changed and not whole):
        revert(folder, before)
        what = [f"컷 {', '.join(map(str, out_of_scope))}"] if out_of_scope else []
        if meta_changed and not whole:
            what.append("meta(띠·parentLine 등)")
        r["reply"] = f"지시 밖 {' · '.join(what)} 이 바뀌어 전부 되돌렸어요 — 컷 {scope} 만 다시 시켜 주세요"
        return r, 4
    if not changed and not meta_changed:
        r["reply"] = "바뀐 것 없음 — 지시가 대본에 반영되지 않았어요"
        return r, 5
    parts, pic_redo = [], []
    slug = before.get("slug") or os.path.basename(os.path.normpath(folder))
    fb_path = os.path.join(_root_of(folder), "data", "script-feedback", f"{slug}.jsonl")
    lines = []
    for n in changed:
        k = str(n); b, c = bef.get(k) or {}, cur.get(k) or {}
        vo_b, vo_c = _vo(b), _vo(c)
        info = before["cuts"].get(k) or {}
        has_png = info.get("has_png") or os.path.isfile(os.path.join(folder, "scenes", f"cut{n}.png"))
        if vo_b != vo_c:
            parts.append(f"컷 {n} 대사 「{vo_b}」 → 「{vo_c}」")
            if info.get("has_clip") or clip_path(folder, n):
                r["clip_redo"].append(n)
            lines.append({"at": now, "slug": slug, "cut": n, "before": vo_b, "after": vo_c, "instruction": text, "by": by})
        else:
            parts.append(f"컷 {n} 장면·지시문")
        if has_png and (b.get("scene") != c.get("scene") or b.get("face") != c.get("face")):
            pic_redo.append(n)
    if lines:
        os.makedirs(os.path.dirname(fb_path), exist_ok=True)
        with open(fb_path, "a", encoding="utf-8") as f:
            for l in lines:
                f.write(json.dumps(l, ensure_ascii=False) + "\n")
        r["feedback_lines"] = len(lines)
    ap = os.path.join(folder, "scenes", ".approved")
    if os.path.isfile(ap) and any((before["cuts"].get(str(n)) or {}).get("has_png") or os.path.isfile(os.path.join(folder, "scenes", f"cut{n}.png")) for n in changed):
        os.remove(ap); r["approval_dropped"] = True
    tail = []
    if meta_changed:
        diff = [k for k in set(sb.get("meta") or {}) | set(before.get("meta") or {}) if (sb.get("meta") or {}).get(k) != (before.get("meta") or {}).get(k)]
        parts.append(f"meta {', '.join(sorted(diff))} 바뀜")
    if r["approval_dropped"]:
        tail.append("그림 승인 다시 필요(바뀐 컷에 그림이 있어요)")
    if pic_redo:
        tail.append(f"컷 {', '.join(map(str, pic_redo))} 그림 다시 필요(장면이 바뀌었어요)")
    for n in r["clip_redo"]:
        tail.append(f"컷 {n} 클립 다시 필요(대사 소리가 구워져 있어요)")
    r["reply"] = " · ".join(parts + tail)
    return r, 0


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("folder"); ap.add_argument("--cut", help="n 또는 all(편 전체)"); ap.add_argument("--text", default="")
    ap.add_argument("--snapshot", metavar="before.json"); ap.add_argument("--revert", metavar="before.json"); ap.add_argument("--settle", metavar="before.json")
    ap.add_argument("--by", default="cockpit"); ap.add_argument("--json", action="store_true")
    a = ap.parse_args()
    if sum(bool(x) for x in (a.snapshot, a.revert, a.settle)) != 1:
        print("❌ --snapshot · --revert · --settle 중 하나만", file=sys.stderr); return 2
    if not os.path.isfile(os.path.join(a.folder, SB)):
        print(f"❌ 편 폴더가 아니에요(storyboard.json 없음): {a.folder}", file=sys.stderr); return 1
    if a.snapshot:
        if not a.cut:
            print("❌ --snapshot 에는 --cut <n|all> 이 필요해요", file=sys.stderr); return 2
        cut = "all" if a.cut == "all" else (int(a.cut) if a.cut.isdigit() else None)
        if cut is None:
            print(f"❌ --cut 은 숫자 또는 all (받음: {a.cut})", file=sys.stderr); return 2
        b = snapshot(a.folder, cut); b["text"] = a.text
        with open(a.snapshot, "w", encoding="utf-8") as f:
            f.write(json.dumps(b, ensure_ascii=False, indent=1) + "\n")
        print(f"✓ 스냅샷 {a.snapshot} — {b['slug']} · 컷 {len(b['cuts'])} · 지시 컷 {cut} · 승인 {'있음' if b['approved'] else '없음'}"); return 0
    path = a.revert or a.settle
    try:
        before = json.load(open(path, encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as e:
        print(f"❌ 스냅샷을 못 읽었어요: {e}", file=sys.stderr); return 2
    if a.revert:
        revert(a.folder, before); print(f"✓ 되돌림 — 컷 {len(before.get('cuts') or {})}개를 {path} 로"); return 0
    r, code = settle(a.folder, before, a.text or before.get("text") or "", by=a.by)
    if a.json:
        print(json.dumps(r, ensure_ascii=False))
    else:
        print(("🔺 " if code else "✓ ") + r["reply"])
    return code


if __name__ == "__main__":
    sys.exit(main())
