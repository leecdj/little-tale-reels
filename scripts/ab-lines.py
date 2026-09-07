#!/usr/bin/env python3
"""대사 펜 블라인드 A/B — Gemini vs Claude (2026-09-07 · ADR-0348 D3).

같은 짧은 주문서(`ab/brief.md`)로 두 펜이 11컷을 쓰고, CEO 가 누가 썼는지 모른 채 고른다.
🔴 규칙 112개 계약은 주문서에 넣지 않는다 — 계약은 **뒤에서** 거른다(모델과 무관). 이 스크립트가
재는 «객관» 부분은 둘뿐이다: 줄 폭(13.5 · `check-storyboard.cap_width`)과 컷 수.

쓰는 법 (편 폴더 안의 `ab/` 가 작업장이다):
    python3 scripts/ab-lines.py gemini <편폴더>          # Gemini 2.5 Pro → ab/gemini.json  (맥 · .env 의 GEMINI_API_KEY)
    # Claude 쪽은 reel-writer 가 같은 ab/brief.md 로 써서 ab/claude.json 에 둔다 (같은 스키마)
    python3 scripts/ab-lines.py blind  <편폴더>          # 둘을 섞어 ab/blind.md + ab/key.json
    python3 scripts/ab-lines.py reveal <편폴더> A|B      # CEO 가 고른 쪽이 누구였나

출력 스키마 (둘 다 같다):
    {"pen": "gemini"|"claude", "cuts": [{"n": 0, "vo": ["…", "…"]}, … 11개]}
"""
import argparse, json, os, pathlib, random, re, sys, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

MODEL = "gemini-2.5-pro"
CAP_MAX = 13.5


def _cap_width(text):
    """`check-storyboard.cap_width` 를 그대로 쓴다 — 저울이 둘이면 갈린다."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("_cs", str(ROOT / "scripts" / "check-storyboard.py"))
    m = importlib.util.module_from_spec(spec)
    _argv = sys.argv; sys.argv = ["x"]
    try:
        spec.loader.exec_module(m)
    except SystemExit:
        pass
    finally:
        sys.argv = _argv
    return m.cap_width(text)


def _key():
    v = os.environ.get("GEMINI_API_KEY")
    if v:
        return v
    env = ROOT / ".env"
    if env.exists():
        for line in env.read_text(encoding="utf-8").splitlines():
            if line.startswith("GEMINI_API_KEY="):
                return line.split("=", 1)[1].strip().strip('"').strip("'")
    sys.exit("❌ GEMINI_API_KEY 없음 (.env) — 이 단계는 맥에서 돈다")


def _ab_dir(folder):
    d = pathlib.Path(folder) / "ab"
    d.mkdir(parents=True, exist_ok=True)
    return d


def _parse_cuts(text):
    """모델 답에서 JSON 을 꺼낸다 — 코드펜스·앞뒤 말을 벗긴다."""
    m = re.search(r"\{.*\}", text, re.S)
    if not m:
        raise ValueError("JSON 을 못 찾았다")
    obj = json.loads(m.group(0))
    cuts = obj.get("cuts") if isinstance(obj, dict) else obj
    out = []
    for c in cuts:
        vo = c.get("vo") if isinstance(c, dict) else c
        vo = [str(v).strip() for v in (vo if isinstance(vo, list) else [vo]) if str(v).strip()]
        out.append({"n": int(c.get("n", len(out))) if isinstance(c, dict) else len(out), "vo": vo})
    return out


def cmd_gemini(folder):
    d = _ab_dir(folder)
    brief = (d / "brief.md").read_text(encoding="utf-8")
    body = {
        "contents": [{"role": "user", "parts": [{"text": brief}]}],
        "generationConfig": {"temperature": 0.9, "responseMimeType": "application/json"},
    }
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{MODEL}:generateContent?key={_key()}"
    req = urllib.request.Request(url, data=json.dumps(body).encode("utf-8"),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=180) as r:
        res = json.loads(r.read().decode("utf-8"))
    try:
        text = res["candidates"][0]["content"]["parts"][0]["text"]
    except (KeyError, IndexError) as e:
        sys.exit(f"❌ Gemini 응답 형식이 다르다: {e}\n{json.dumps(res, ensure_ascii=False)[:800]}")
    cuts = _parse_cuts(text)
    (d / "gemini.json").write_text(json.dumps({"pen": "gemini", "model": MODEL, "cuts": cuts},
                                              ensure_ascii=False, indent=1), encoding="utf-8")
    (d / "gemini.raw.txt").write_text(text, encoding="utf-8")
    print(f"✅ {d/'gemini.json'} · 컷 {len(cuts)}개")
    _report(cuts, "gemini")


def _report(cuts, pen):
    over = [(c["n"], v, round(_cap_width(v), 2)) for c in cuts for v in c["vo"] if _cap_width(v) > CAP_MAX]
    print(f"   {pen}: 줄 {sum(len(c['vo']) for c in cuts)} · 폭 {CAP_MAX} 초과 {len(over)}줄")
    for n, v, w in over:
        print(f"     컷{n} {w} 「{v}」")


def cmd_blind(folder, seed=None):
    d = _ab_dir(folder)
    pens = {}
    for name in ("gemini", "claude"):
        p = d / f"{name}.json"
        if not p.exists():
            sys.exit(f"❌ {p} 가 없다 — 두 펜이 다 써야 섞는다")
        pens[name] = json.loads(p.read_text(encoding="utf-8"))["cuts"]
    rnd = random.Random(seed)
    order = ["gemini", "claude"]
    rnd.shuffle(order)
    key = {"A": order[0], "B": order[1]}
    (d / "key.json").write_text(json.dumps(key, ensure_ascii=False, indent=1), encoding="utf-8")
    lines = ["# 대사 A/B — 누가 썼는지는 `ab/key.json` 에만 있다 (읽지 말 것)", ""]
    for label in ("A", "B"):
        cuts = pens[key[label]]
        lines.append(f"## {label}")
        lines.append("")
        lines.append("| 컷 | 자막 | 폭 |")
        lines.append("|---|---|---|")
        for c in cuts:
            for i, v in enumerate(c["vo"]):
                w = _cap_width(v)
                flag = " 🔴" if w > CAP_MAX else ""
                lines.append(f"| {c['n'] if i == 0 else ''} | {v} | {w:.1f}{flag} |")
        lines.append("")
    (d / "blind.md").write_text("\n".join(lines), encoding="utf-8")
    print(f"✅ {d/'blind.md'} (열쇠는 key.json — 고른 뒤 `reveal` 로 연다)")
    for name, cuts in pens.items():
        _report(cuts, name)


def cmd_reveal(folder, pick):
    d = _ab_dir(folder)
    key = json.loads((d / "key.json").read_text(encoding="utf-8"))
    pick = pick.upper()
    if pick not in key:
        sys.exit("A 또는 B")
    print(f"{pick} = {key[pick]}   (다른 쪽 = {key['B' if pick == 'A' else 'A']})")
    (d / "result.json").write_text(json.dumps({"picked": pick, "pen": key[pick], "key": key},
                                              ensure_ascii=False, indent=1), encoding="utf-8")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    g = sub.add_parser("gemini"); g.add_argument("folder")
    b = sub.add_parser("blind"); b.add_argument("folder"); b.add_argument("--seed", type=int, default=None)
    r = sub.add_parser("reveal"); r.add_argument("folder"); r.add_argument("pick")
    a = ap.parse_args()
    if a.cmd == "gemini":
        cmd_gemini(a.folder)
    elif a.cmd == "blind":
        cmd_blind(a.folder, a.seed)
    else:
        cmd_reveal(a.folder, a.pick)


if __name__ == "__main__":
    main()
