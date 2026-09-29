#!/usr/bin/env python3
"""threads-write.py — 스레드 편을 **여러 판 쓰고, 심판이 이긴 판만 남긴다.**

왜 (2026-09-11~12 · ADR 참조):
  심판(`check-threads-readable.py`)을 심고도 사용자가 다섯 번 결함을 잡았다. 구조가
  «내가 한 판 쓰고 → 채점 → 걸리면 고치고 → 다시 채점» 이라, **생성이 여전히 머리 하나**
  였기 때문이다. 사각지대에서 나온 글을 사각지대 밖에서 채점만 하면 왕복이 는다.
  → 생성 단계를 바꾼다: **여러 판을 쓰고 전부 채점해서 이긴 판에서 시작한다.**

🔴 **규격은 복제하지 않는다.** `docs/THREADS.md` 를 **통째로** 프롬프트에 넣는다 —
   규칙을 여기 옮겨 적으면 두 곳이 어긋나는 순간 이 생성기가 낡은 규칙으로 쓴다.

🔴 **사람 승인을 대신하지 않는다.** 이 스크립트는 `output/threads/<편>/post.md` 를 쓸 뿐,
   Buffer 에 안 올린다. 적재는 `publish-threads.py`(거기 심판이 또 걸려 있다).

사용법:
  python3 scripts/threads-write.py output/drafts/2026-09-02-비교당할때
  python3 scripts/threads-write.py <릴스편> -n 6 --show    # 파일로 안 쓰고 보기만
"""
import argparse, importlib.util, json, os, re, subprocess, sys, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

import importlib.util as _ilu, os as _os
_s = _ilu.spec_from_file_location("_tr", _os.path.join(
    _os.path.dirname(_os.path.abspath(__file__)), "_threads_retired.py"))
_TR = _ilu.module_from_spec(_s); _s.loader.exec_module(_TR)


def _load(name, path):
    s = importlib.util.spec_from_file_location(name, os.path.join(ROOT, "scripts", path))
    m = importlib.util.module_from_spec(s); s.loader.exec_module(m); return m


J = _load("j", "check-threads-readable.py")     # 심판 — judge / judge_chain / judge_reply / judge_question

CTA = """아이의 진짜 속마음이 궁금할 때마다
짧게 읽고 가는 공간이에요.

피드에서 자주 보고 싶다면 팔로우해 주세요 :)

@littletale_official"""

# 🔴 few-shot 은 «심판을 통과한 편»에서만 고른다. 통과 안 한 걸 보여주면 그 결함을 배운다.
SHOTS = ["2026-08-18-깜깜한방", "2026-08-29-부부싸움", "2026-09-02-친구랑싸웠대"]


def material(draft):
    """릴스 편에서 재료를 뽑는다. 🔴 여기 없는 사실은 쓰지 않는다 (절대룰 7)."""
    sb = json.load(open(os.path.join(draft, "storyboard.json"), encoding="utf-8"))
    m = sb.get("meta", {})
    cuts = sb.get("cuts") or sb.get("scenes") or []
    vo = [c.get("vo") or c.get("sub") or "" for c in cuts]
    return {
        "제목": m.get("title", ""),
        "한 줄 통찰": m.get("insight", ""),
        "개념": m.get("concept", ""),
        "착지": m.get("landing", ""),
        "연구 카드": m.get("research"),
        "컷 대사": [v for v in vo if v],
    }


def shots():
    out = []
    for s in SHOTS:
        p = os.path.join(ROOT, "output", "threads", s, "post.md")
        if os.path.exists(p):
            out.append(f"### 통과한 편: {s}\n" + open(p, encoding="utf-8").read())
    return "\n\n".join(out)


def load_existing(slug):
    p = os.path.join(ROOT, "output", "threads", slug, "post.md")
    return open(p, encoding="utf-8").read() if os.path.exists(p) else None


def build_prompt(mat, n, avoid=None):
    rules = open(os.path.join(ROOT, "docs", "THREADS.md"), encoding="utf-8").read()
    avoid_block = ""
    if avoid:
        avoid_block = f"""════════ 🔴 같은 소재로 **이미 나간 편** ════════
{avoid}
════════ 끝 ════════

🔴 **이 편과 겹치면 안 된다.** 같은 소재를 다시 쓰는 것이지 다시 내는 게 아니다.
   · 같은 «왜 그런가»를 쓰지 마라 — 기제가 달라야 한다
   · 같은 대사·같은 질문·같은 장면을 쓰지 마라
   · 읽은 사람이 **두 편을 나란히 놓았을 때 새로 아는 게 있어야** 한다
   재료의 통찰이 위 편과 같은 말이면, 재료 안에서 **다른 각도**를 찾아라.

"""
    return f"""너는 «리틀테일» 스레드 계정에 글을 쓴다. 화자는 네 살~여덟 살 아이를 키우는 엄마다.

아래 **규격 문서 전체**가 이 계정의 법이다. T1~T17 을 하나도 어기지 마라.

════════ 규격 (docs/THREADS.md) ════════
{rules}
════════ 규격 끝 ════════

════════ 통과한 편 (이 결이다) ════════
{shots()}
════════ 예시 끝 ════════

{avoid_block}════════ 이번 편의 재료 ════════
{json.dumps(mat, ensure_ascii=False, indent=1)}
════════ 재료 끝 ════════

🔴 **재료에 없는 사실을 지어내지 마라** (절대룰 7). 연구 카드가 없으면 «연구»를 부르지 말고
   관찰로 쓴다. 숫자·표본·저널은 재료에 있는 것만.
🔴 **예시의 문장을 베끼지 마라.** 결만 가져온다.
🔴 **CTA 는 고정 문안이라 네가 쓰지 않는다** — 내가 붙인다.
🔴 **위 «통과한 편» 예시는 옛 3단 구조(자답 3개)다.** 문장의 결만 가져오고,
   **구조는 지금 규격(원글 + 자답 하나)** 을 따라라.

**서로 다른 {n}판**을 써라. 판마다 다르게 가라 — 여는 장면, 질문이 묻는 것,
그리고 자답 1 첫 줄의 **동사**. 같은 글의 말만 바꾼 판은 세지 않는다.
🔴 **자답 1 의 첫 줄은 판마다 「저는」으로 연다** (T9) — 그 자리는 «내가 뭘 했는데 안 됐다»다.
   문형을 돌리지 마라. 연구·기제·대사로 자답 1 을 열면 그 판은 버린다.

🔴 **칸마다 몫이 있다. 앞 칸이 뒤 칸 몫을 가져오면 그 판은 버린다** (T17):

  원글    아이 말 + 장면 한 줄 + 낙차 한 줄 + 질문. **4~6줄.**
          🔴 **«왜»도 «어떻게»도 쓰지 마라.** 설명과 처방은 원글에 한 글자도 넣지 않는다 —
             전부 자답의 몫이다. 원글은 **장면과 낙차까지만** 간다.
  자답    **왜 그런가 + 그래서 어떻게**를 한 덩어리로. 따라 할 대사를 통째로 준다.
          🔴 **안에도 순서가 있다** (T17-a): ①「저는 …했어요. …더라고요」(내 실패)
             → ②왜 그런가 → ③대사 + 그 결과.
          🔴 **묶음은 둘이다** (T13): [①+②] / 빈 줄 / [③]. 줄마다 빈 줄을 두지 마라.

🔴 **질문은 «판단»을 묻는다** (T4-a). 읽는 사람이 **이미 의견을 갖고 있는 자리**를 건드려라.
   ❌ 「뭐라고 하세요?」·「뭐예요?」 — 기억을 꺼내오라는 질문. 받아 적을 말은 있어도
      **하고 싶은 말이 없다.** 실측에서 이 꼴이 제일 약했다.
   ✅ 「이거 혼낼 일일까요?」·「그냥 둬도 될까요?」·「제가 너무 예민한 걸까요?」
      — 읽는 사람이 **편을 들고 싶어지는** 자리.
   🔴 단, 갈래를 우리가 만들지 않는다 — 「A할까요 B할까요」는 안 쓴다 (Q3).

🔴 **자답도 한 호흡마다 빈 줄을 둬라.** 두 문장 이상을 한 줄에 붙이지 마라.

🔴 **한 호흡마다 빈 줄을 둬라** (T13). 문장 «중간»은 끊지 말고, 호흡 «사이»는 띄운다.
   전부 붙여 쓰면 빽빽해서 안 읽힌다.

🔴 대사(따옴표)에 **아이 이름을 넣지 마라** (T18). 「밀리가 골라줄래?」❌ →
   「네가 골라줄래?」✅. 독자가 자기 아이한테 그대로 써야 한다.

각 판은 이렇게:
- `원글`: T1~T5 · T11~T15 · T17 · 질문은 T4·T4-a~f
- `reply`: «왜 그런가» + «그래서 어떻게»를 **한 덩어리로** (T6 · T7 · T9 · T16)
- `tag`: `육아` `훈육` `아이마음` 중 하나
- `why`: 이 판이 다른 판과 무엇이 다른지 한 줄

JSON 만 내라:
{{"drafts":[{{"원글":"","reply":"","tag":"육아","why":""}}]}}
"""


def gen(prompt):
    body = {"contents": [{"parts": [{"text": prompt}]}],
            "generationConfig": {"temperature": 1.0, "responseMimeType": "application/json"}}
    url = (f"https://generativelanguage.googleapis.com/v1beta/models/"
           f"{J.MODEL}:generateContent?key={J.key()}")
    req = urllib.request.Request(url, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=300) as r:
        o = json.load(r)
    txt = o["candidates"][0]["content"]["parts"][0]["text"]
    return json.loads(re.search(r"\{.*\}", txt, re.S).group(0))["drafts"]


def score(d):
    """심판 전부를 걸고 (감점, 사유들) 를 낸다. 0점이 통과."""
    root = d["원글"]
    # 🔴 모델이 옛 키(reply1/reply2)로 낼 때가 있다 — 받아서 합친다.
    r1 = d.get("reply") or "\n\n".join(
        x for x in (d.get("reply1"), d.get("reply2")) if x)
    if not r1:
        return 99, ["자답이 비었다"]
    bad, why = 0, []

    v = J.judge(root, [r1])
    if v.get("gist") == "모르겠다":       bad += 5; why.append("원글이 무슨 말인지 모르겠다")
    for x in v.get("unexplained") or []:  bad += 3; why.append(f"설명 없이 던짐: 「{x}」")
    if not v.get("felt", True):           bad += 2; why.append("부모 감정이 없다 (T2)")
    for x in v.get("reread") or []:       bad += 1; why.append(f"두 번 읽어야 함: 「{x}」")

    for k, body in ((1, r1),):
        c = J.judge_chain(root, body)
        for x in c.get("spoiled") or []:  bad += 3; why.append(f"원글이 자답{k} 을 미리 깜 (T17): 「{x}」")
        if not c.get("new", True):        bad += 3; why.append(f"자답{k} 에 새로 아는 게 없다 (T17)")
        if not c.get("connects", True):   bad += 2; why.append(f"원글→자답{k} 이 안 이어진다 (T17)")
        for x in c.get("named") or []:    bad += 3; why.append(f"대사에 아이 이름이 박힘 (T18): 「{x}」")

    for i, body in ((1, r1),):
        rr = J.judge_reply(root, body)
        for x in rr.get("imported") or []: bad += 3; why.append(f"자답{i} 이 원글에 없는 말을 던짐 (T16): 「{x}」")
        if not rr.get("spoken", True):     bad += 2; why.append(f"자답{i} 이 문어체다 (T12)")

    q = [l.strip() for l in root.splitlines() if l.strip().endswith("?")]
    if not q:
        bad += 5; why.append("원글에 질문이 없다 (T4)")
    else:
        qa = J.judge_question(q[-1])
        for x in qa.get("dangling") or []: bad += 3; why.append(f"질문이 혼자 못 섬 (T4-e): 「{x}」")
        if not qa.get("standalone", True): bad += 2; why.append("질문만 떼면 답을 못 한다 (T4-e)")
    return bad, why


def post_md(slug, draft, mat):
    d = draft
    reply = d.get("reply") or "\n\n".join(
        x for x in (d.get("reply1"), d.get("reply2")) if x)
    return f"""# 스레드 — 「{mat.get('제목') or slug}」

- 원본 편: `output/drafts/{slug}`
- 태그: `{d.get('tag','육아')}` (1개)
- 🔴 **기계가 여러 판을 쓰고 심판이 고른 판이다** (`scripts/threads-write.py`).
  사람이 아직 안 봤다 — 나가기 전에 [교정 책상](../../../scripts/make-threads-copydesk.py)으로 본다.

---

## 원글

```
{d['원글'].strip()}
```

## 자답 1 — 왜 그런가 + 어떻게

```
{reply.strip()}
```

## 자답 2 — CTA

```
{CTA}
```
"""


def main():
    _TR.die_if_retired("스레드 편 자동 생성(threads-write.py)")
    ap = argparse.ArgumentParser()
    ap.add_argument("draft", help="릴스 편 폴더 (output/drafts/<편>)")
    ap.add_argument("-n", "--num", type=int, default=5, help="쓸 판 수 (기본 5)")
    ap.add_argument("--show", action="store_true", help="파일로 안 쓰고 화면에만")
    ap.add_argument("--avoid", default=None, metavar="슬러그",
                    help="같은 소재로 이미 나간 스레드 편 — 그것과 «다른 각도»로 쓴다")
    a = ap.parse_args()

    draft = a.draft.rstrip("/")
    slug = os.path.basename(draft)
    if not os.path.exists(os.path.join(draft, "storyboard.json")):
        sys.exit(f"❌ storyboard.json 이 없습니다: {draft}")

    mat = material(draft)
    avoid = None
    if a.avoid:
        avoid = load_existing(a.avoid)
        if avoid is None:
            sys.exit(f"❌ --avoid 편을 못 찾았습니다: output/threads/{a.avoid}")
        print(f"   (같은 소재 기존 편: {a.avoid} — 다른 각도로 씁니다)")
    print(f"▶ {slug} — {a.num}판을 씁니다")
    drafts = gen(build_prompt(mat, a.num, avoid))
    print(f"   {len(drafts)}판 나왔습니다. 전부 채점합니다 (판당 심판 4회)\n")

    scored = []
    for i, d in enumerate(drafts, 1):
        bad, why = score(d)
        scored.append((bad, i, d, why))
        mark = "✅" if bad == 0 else f"−{bad}"
        print(f"  {mark:>4}  판{i}  {d.get('why','')[:52]}")
        for w in why:
            print(f"          · {w}")
    scored.sort(key=lambda x: (x[0], x[1]))

    bad, i, best, why = scored[0]
    print(f"\n{'✅' if bad == 0 else '🔺'} 판{i} 를 고릅니다" + (f" (감점 {bad} — 남은 흠이 있습니다)" if bad else ""))

    md = post_md(slug, best, mat)
    if a.show:
        print("\n" + md)
        return 0
    out = os.path.join(ROOT, "output", "threads", slug)
    os.makedirs(out, exist_ok=True)
    p = os.path.join(out, "post.md")
    open(p, "w", encoding="utf-8").write(md)
    print(f"   → {os.path.relpath(p, ROOT)}")
    if bad:
        print("   🔴 감점이 남았습니다 — 사람이 보고 고치세요 (교정 책상)")

    # 🔴 --avoid 로 «다른 각도»를 지시했으면, 실제로 갈렸는지 대조한다.
    #    재료가 같으면 각도를 지시해도 같은 말이 나온다 (THREADS.md §6-2 실측).
    if a.avoid:
        print()
        r = subprocess.run(
            [sys.executable, os.path.join(ROOT, "scripts", "check-threads-overlap.py"),
             a.avoid, slug], cwd=ROOT)
        if r.returncode != 0:
            print("   🔴 «같은 편»으로 나왔습니다 — 내보내면 같은 글이 두 번 나갑니다.")
            print("      재료를 바꾸거나 이 편을 버리세요 (THREADS.md §6-2).")
            return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
