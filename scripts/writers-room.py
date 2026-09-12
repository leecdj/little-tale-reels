#!/usr/bin/env python3
"""작가실 v2 — 펜 둘(Gemini · Claude) · 후보 셋 · 사장님이 편집장 (2026-09-07 · ADR-0348 D3 · CEO 확정).

대사가 약했던 원인은 모델이 아니라 «쓰는 방식»이었다: 규칙 112개짜리 주문서 · 편당 초안 1개 ·
사장님 취향이 맨 끝(게이트)에만. 그래서 이 스크립트는 셋을 뒤집는다 —
  ① 주문서는 **짧다** — 골격 + 금지선 넷 + **예시 은행**(승인된 줄 · 사장님이 고친 전/후) + 씨앗(사장님 한두 줄)
  ② 초안은 **여럿**이다 — Gemini ×N + Claude ×1, 같은 주문서로
  ③ 사장님이 **블라인드로 고르고 책상에서 고친다** — 고친 전/후는 은행으로 돌아간다
🔴 **`blind` 전에는 후보를 펜 이름과 함께 사람에게 보여주지 않는다** (2026-09-07 실측 — 이 세션이 첫 편에서
   「Claude 초안」이라고 이름 붙여 보여줘 그 편의 펜 비교가 무효가 됐다). 보여줄 일이 있으면 `A`·`B`·`C` 로만 부른다.
🔴 규칙 112개 계약은 주문서에 넣지 않는다 — 계약(check-storyboard)은 **뒤에서** 거른다(모델과 무관).
이 스크립트가 재는 «객관» 부분은 둘뿐이다: 줄 폭(13.5 · `check-storyboard.cap_width`)과 컷 수.

쓰는 법 (편 폴더의 `ab/` 가 작업장이다):
    python3 scripts/writers-room.py brief  <편폴더> --premise "…" --seed "「…」" [--seed "…"] [--label-hint "…"]
                                                        # → ab/brief.md (예시 은행에서 최근 편의 줄을 끌어온다)
    python3 scripts/writers-room.py gemini <편폴더> [--n 2]   # Gemini 2.5 Pro → ab/gemini-1.json … (맥 · .env 의 GEMINI_API_KEY)
    # Claude 쪽은 reel-writer 가 같은 ab/brief.md 만 보고 ab/claude-1.json 에 쓴다 (같은 스키마)
    python3 scripts/writers-room.py blind  <편폴더>          # ab/*-N.json 전부 섞어 ab/blind.md + ab/key.json
    python3 scripts/writers-room.py reveal <편폴더> A|B|C    # 사장님이 고른 쪽이 누구였나 → ab/result.json
    python3 scripts/writers-room.py bank add <편폴더> [--why "…"]   # 승인된 storyboard.json 의 줄을 예시 은행에
    python3 scripts/writers-room.py bank list

출력 스키마 (모든 펜이 같다):
    {"pen": "gemini"|"claude", "cuts": [{"n": 0, "vo": ["…", "…"]}, … 11개]}
"""
import argparse, datetime, json, os, pathlib, random, re, sys, urllib.error, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

MODEL = "gemini-3.1-pro-preview"   # 2026-09-08: gemini-2.5-pro 가 이 키에 404 —
#   「no longer available to new users. Please update your code to use models/gemini-3.1-pro-preview」.
#   🔴 ListModels 에는 아직 뜬다 — 목록에 있다고 부를 수 있는 게 아니다. 재보려면 :generateContent 를 직접 친다.
CAP_MAX = 13.5
BANK = ROOT / "data" / "golden-lines.json"

# ── 되감기 골격 (ADR-0343 D1) — 주문서에 들어가는 «자리» 표 ─────────────────────────
SKELETON = """| 컷 | 자리 | 화면 | 이 줄이 하는 일 |
|---|---|---|---|
| 0 | 관찰 | 저녁 집. 사건 한가운데 | **엄마 소리 대사** 또는 아이가 실제로 한 말 — 부모가 매일 듣는 문장 그대로 |
| 1 | 관찰 | 밀리 얼굴로 붙는다 | 밀리 속마음 — 그 말 뒤에 삼킨 것 |
| 2 | 이름표 | 두 사람 컷. 엄마가 이름표를 붙인다 | **엄마 소리 대사** — 부모가 실제로 쓰는 판정 한 줄. 엄마를 고치지 마세요 |
| 3 | 되감기 | 그 순간으로 돌아간다. 사람은 멈추고 자막만 바뀐다 | 「사실 그때 …」 같은 고백 어조로 첫 줄 |
| 4 | 아이 시점 | 밀리 얼굴로 다가간다 | **낙차** — 여섯 살이 그 순간 실제로 하는 말 |
| 5 | 아이 시점 | 밀리의 손·눈이 보는 것 | 아이 머릿속 — 왜 그랬는지, 설명이 아니라 그 순간의 생각 |
| 6 | 착지 | 몇 분 뒤 | 아이가 실제로 한 행동 (말로) |
| 7 | 착지 | 붙은 컷 | 결론이 아니라 **증거** — 화면에 보이는 것 하나 |
| 8 | 정리 ① | 연구 선생님 | **부모가 본 것을 인정** — 「~처럼 보이죠.」 한 줄. 컷0·2 를 되받지 않는다 |
| 9 | 정리 ②③ | 선생님 | 첫 줄 「~한 게 아니라,」로 이름표를 떼고, 둘째 줄에서 **새 이름**(성격이 아니라 «상태»)으로 닫는다 |
| 10 | 정리 ④ | 선생님 | 오늘 밤 부모가 할 **한 마디** — 처방 어미(~하세요·~해야 해요) 금지. 「"A" 대신 "B"면 돼요」 꼴이 한 번 쓰였으니 다른 꼴을 찾아도 좋아요 |"""

RULES = """## 지켜야 할 것 (넷)
1. **줄마다 폭 13.5 이하** — 한글 한 자 1.0 · 공백 0.35 · 숫자·문장부호·라틴 0.55 로 셉니다. 「건넬 첫마디를 고르던 거예요」가 13.1 이에요. 넘으면 화면에서 잘려요. 컷마다 줄은 1~2개.
2. **보고체 금지** — 「~대요」 「~라고 했대요」 0줄. 밀리는 남의 말을 옮기지 않고 그 순간을 살아요.
3. **비유 금지** — 「자리를 센다」 「마음의 문」 같은 만들어 낸 비유 0개. 낙차는 아이가 실제로 하는 말 안에 있어야 해요.
4. **실존 인물·프로그램·유행어 금지.** 선생님 줄은 해석이지 연구 인용이 아니에요(수치·연구자 이름 쓰지 마세요)."""

VOICE = """## 화자와 말투
- 화자는 여섯 살 밀리예요. 밀리가 **자기 하루를 되짚는 나레이션**이에요 — 반말 「~했어」 「~였어」. 설명하지 않고 **그 순간을 다시 살아요**.
- 소리가 나는 줄은 **엄마 두 줄**(컷0 · 컷2)뿐이고, 그 둘은 따옴표로 감싸요. 아이가 소리 내어 한 말도 따옴표예요. 나머지는 밀리 속마음이라 따옴표가 없어요.
- 컷8~10 은 화면 아래 **연구 선생님**이 부모에게 하는 말이에요. 해요체 「~죠 / ~예요 / ~해 줘요」. 진단·처방·훈계가 아니라 **이름표를 떼고 새 이름을 붙이는** 말이에요."""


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


def _bank():
    if not BANK.exists():
        return {"episodes": []}
    return json.loads(BANK.read_text(encoding="utf-8"))


def _examples(n_eps=2):
    """예시 은행에서 최근 편 n개 — 승인된 줄 전문 + 사장님이 고친 전/후."""
    eps = sorted(_bank().get("episodes", []), key=lambda e: e.get("approved", ""), reverse=True)[:n_eps]
    out = []
    for e in eps:
        out.append(f"### {e['slug']} ({e.get('speaker','child')} · {e.get('format','')})")
        if e.get("why_good"):
            out.append(f"왜 좋았나 — {e['why_good']}")
        out.append("")
        for i, ln in enumerate(e.get("lines", [])):
            out.append(f"- 컷{i}: " + " / ".join(ln))
        if e.get("ceo_edits"):
            out.append("")
            out.append("**사장님이 책상에서 고친 것 (전 → 후 · 왜)**")
            for ed in e["ceo_edits"]:
                out.append(f"- 컷{ed['cut']}: 「{ed['before']}」 → 「{ed['after']}」 — {ed['why']}")
        out.append("")
    return "\n".join(out).rstrip()


def cmd_brief(folder, premise, seeds, label_hint):
    d = _ab_dir(folder)
    slug = pathlib.Path(folder).name
    seeds_md = "\n".join(f"- {s}" for s in seeds) if seeds else "- (없음 — 후보를 내세요)"
    hint = f"\n- 이름표 후보(엄마가 실제로 하는 말): {label_hint}" if label_hint else ""
    doc = f"""# 주문서 — 「{slug}」 되감기 편 · 11컷 자막

당신은 육아 릴스의 대본 작가예요. 아래 골격 그대로 **11컷의 자막**만 써 주세요. 설명·해설 없이, 화면에 뜨는 줄만이에요.
답은 **JSON 하나**로만 주세요: `{{"cuts":[{{"n":0,"vo":["줄","줄"]}}, … 11개]}}`. 컷마다 줄은 1~2개예요.

## 이 편이 하는 일 한 줄
{premise}

## 씨앗 — 사장님이 준 줄 (이 줄은 살려요. 자리는 골격에서 제일 맞는 컷에)
{seeds_md}{hint}

{VOICE}

## 골격 (자리를 바꾸지 마세요)
{SKELETON}

{RULES}

## 승인된 예시 (다른 편 · 이 결을 참고하세요 — 문장은 베끼지 마세요)
{_examples()}
"""
    (d / "brief.md").write_text(doc, encoding="utf-8")
    print(f"✅ {d/'brief.md'} · 씨앗 {len(seeds)}개 · 예시 편 {min(2, len(_bank().get('episodes', [])))}")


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


def _report(cuts, pen):
    over = [(c["n"], v, round(_cap_width(v), 2)) for c in cuts for v in c["vo"] if _cap_width(v) > CAP_MAX]
    print(f"   {pen}: 컷 {len(cuts)} · 줄 {sum(len(c['vo']) for c in cuts)} · 폭 {CAP_MAX} 초과 {len(over)}줄")
    for n, v, w in over:
        print(f"     컷{n} {w} 「{v}」")


def cmd_gemini(folder, n):
    d = _ab_dir(folder)
    brief = (d / "brief.md").read_text(encoding="utf-8")
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{MODEL}:generateContent?key={_key()}"
    for i in range(1, n + 1):
        body = {
            "contents": [{"role": "user", "parts": [{"text": brief}]}],
            "generationConfig": {"temperature": 0.85 + 0.1 * (i - 1), "responseMimeType": "application/json"},
        }
        req = urllib.request.Request(url, data=json.dumps(body).encode("utf-8"),
                                     headers={"Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=180) as r:
                res = json.loads(r.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            # 본문에 «왜»가 있다(모델 은퇴·키 권한·쿼터). 안 찍으면 다음 사람이 손으로 재현한다.
            sys.exit(f"❌ Gemini HTTP {e.code} ({MODEL}): {e.read().decode('utf-8', 'replace')[:600]}")
        try:
            text = res["candidates"][0]["content"]["parts"][0]["text"]
        except (KeyError, IndexError) as e:
            sys.exit(f"❌ Gemini 응답 형식이 다르다: {e}\n{json.dumps(res, ensure_ascii=False)[:800]}")
        cuts = _parse_cuts(text)
        (d / f"gemini-{i}.json").write_text(json.dumps({"pen": "gemini", "model": MODEL, "cuts": cuts},
                                                       ensure_ascii=False, indent=1), encoding="utf-8")
        (d / f"gemini-{i}.raw.txt").write_text(text, encoding="utf-8")
        print(f"✅ {d/f'gemini-{i}.json'}")
        _report(cuts, f"gemini-{i}")


def _candidates(d):
    """ab/<pen>-<n>.json 전부 (옛 이름 gemini.json · claude.json 도 받는다)."""
    out = {}
    for p in sorted(d.glob("*.json")):
        if p.name in ("key.json", "result.json"):
            continue
        m = re.match(r"(gemini|claude)(?:-(\d+))?\.json$", p.name)
        if not m:
            continue
        out[p.stem] = json.loads(p.read_text(encoding="utf-8"))["cuts"]
    return out


def cmd_blind(folder, seed=None):
    d = _ab_dir(folder)
    pens = _candidates(d)
    if len(pens) < 2:
        sys.exit(f"❌ 후보가 {len(pens)}개 — 둘 이상이어야 섞는다 ({d})")
    rnd = random.Random(seed)
    names = list(pens)
    rnd.shuffle(names)
    labels = [chr(ord("A") + i) for i in range(len(names))]
    key = dict(zip(labels, names))
    (d / "key.json").write_text(json.dumps(key, ensure_ascii=False, indent=1), encoding="utf-8")
    lines = ["# 대사 블라인드 — 누가 썼는지는 `ab/key.json` 에만 있다 (읽지 말 것)", ""]
    for label in labels:
        lines += [f"## {label}", "", "| 컷 | 자막 | 폭 |", "|---|---|---|"]
        for c in pens[key[label]]:
            for i, v in enumerate(c["vo"]):
                w = _cap_width(v)
                lines.append(f"| {c['n'] if i == 0 else ''} | {v} | {w:.1f}{' 🔴' if w > CAP_MAX else ''} |")
        lines.append("")
    (d / "blind.md").write_text("\n".join(lines), encoding="utf-8")
    print(f"✅ {d/'blind.md'} · 후보 {len(names)}개 (열쇠는 key.json — 고른 뒤 `reveal` 로 연다)")
    for name, cuts in pens.items():
        _report(cuts, name)


def cmd_reveal(folder, pick):
    d = _ab_dir(folder)
    key = json.loads((d / "key.json").read_text(encoding="utf-8"))
    pick = pick.upper()
    if pick not in key:
        sys.exit("라벨은 " + " / ".join(key))
    print(f"{pick} = {key[pick]}   (나머지: " + ", ".join(f"{k}={v}" for k, v in key.items() if k != pick) + ")")
    (d / "result.json").write_text(json.dumps({"picked": pick, "pen": key[pick], "key": key,
                                               "at": datetime.date.today().isoformat()},
                                              ensure_ascii=False, indent=1), encoding="utf-8")


def cmd_bank_add(folder, why):
    """승인된 storyboard.json 의 자막을 은행에 넣는다. 고른 후보(result.json)가 있으면 전/후를 같이 적는다."""
    f = pathlib.Path(folder)
    sb = json.loads((f / "storyboard.json").read_text(encoding="utf-8"))
    lines = [list(c.get("vo") or []) for c in sb["cuts"] if c.get("kind") != "cta"]
    edits = []
    res = f / "ab" / "result.json"
    if res.exists():
        r = json.loads(res.read_text(encoding="utf-8"))
        cand = f / "ab" / f"{r['pen']}.json"
        if cand.exists():
            before = {c["n"]: c["vo"] for c in json.loads(cand.read_text(encoding="utf-8"))["cuts"]}
            for c in sb["cuts"]:
                b = before.get(c.get("n"))
                if b is not None and b != list(c.get("vo") or []):
                    edits.append({"cut": c["n"], "before": " / ".join(b), "after": " / ".join(c.get("vo") or []), "why": ""})
    bank = _bank()
    bank.setdefault("episodes", [])
    bank["episodes"] = [e for e in bank["episodes"] if e.get("slug") != f.name]
    bank["episodes"].append({"slug": f.name, "approved": datetime.date.today().isoformat(),
                             "speaker": sb["meta"].get("speaker", "child"),
                             "format": f"{sb['meta'].get('format','')} {sb['meta'].get('concept','')[:12]}".strip(),
                             "why_good": why or "", "lines": lines, "ceo_edits": edits})
    BANK.write_text(json.dumps(bank, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"✅ 은행에 {f.name} · 줄 {sum(len(l) for l in lines)} · 고친 컷 {len(edits)} (why 는 손으로 채워도 된다)")


def cmd_bank_list():
    for e in sorted(_bank().get("episodes", []), key=lambda e: e.get("approved", "")):
        print(f"  {e.get('approved','?')}  {e['slug']:32s} {e.get('speaker','')}  줄 {sum(len(l) for l in e.get('lines', []))} · 고침 {len(e.get('ceo_edits', []))}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    b = sub.add_parser("brief"); b.add_argument("folder"); b.add_argument("--premise", required=True)
    b.add_argument("--seed", action="append", default=[]); b.add_argument("--label-hint", default="")
    g = sub.add_parser("gemini"); g.add_argument("folder"); g.add_argument("--n", type=int, default=2)
    bl = sub.add_parser("blind"); bl.add_argument("folder"); bl.add_argument("--seed", type=int, default=None)
    r = sub.add_parser("reveal"); r.add_argument("folder"); r.add_argument("pick")
    bk = sub.add_parser("bank"); bk.add_argument("op", choices=["add", "list"]); bk.add_argument("folder", nargs="?")
    bk.add_argument("--why", default="")
    a = ap.parse_args()
    if a.cmd == "brief":
        cmd_brief(a.folder, a.premise, a.seed, a.label_hint)
    elif a.cmd == "gemini":
        cmd_gemini(a.folder, a.n)
    elif a.cmd == "blind":
        cmd_blind(a.folder, a.seed)
    elif a.cmd == "reveal":
        cmd_reveal(a.folder, a.pick)
    elif a.cmd == "bank":
        if a.op == "add":
            if not a.folder:
                sys.exit("bank add <편폴더>")
            cmd_bank_add(a.folder, a.why)
        else:
            cmd_bank_list()


if __name__ == "__main__":
    main()
