#!/usr/bin/env python3
"""check-threads-overlap.py — 두 스레드 편이 **같은 편인지** 본다.

왜 (2026-09-12): `THREADS.md` §6-2 는 「주제가 겹치면 건너뛴다」인데, «겹친다»를
**사람이 편 이름으로** 판정하고 있었다. 이름이 달라도 같은 편일 수 있고 반대도 있다.
사용자가 「주제 겹치는 4편도 돌려줘」라고 해서 `--avoid` 로 다른 각도를 지시해 써 봤더니,
**4편 중 1편만 진짜 다른 편**이었다. 나머지 셋은 재료(릴스 원본)의 통찰·연구가 같아서
각도를 지시해도 같은 말이 나왔다.

🔴 **재료가 같으면 다른 편이 안 나온다.** 이 검사는 그걸 쓰기 전에 알려준다.

🔴 자답 3(CTA)은 전 편이 글자 그대로 같은 고정 문안이라 **비교에서 뺀다** —
   넣으면 무조건 «같은 말»로 잡힌다.

사용법:
  python3 scripts/check-threads-overlap.py <기존 편> <새 편>
  python3 scripts/check-threads-overlap.py 2026-09-02-미워 2026-08-16-미워
"""
import importlib.util, json, os, re, sys, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_s = importlib.util.spec_from_file_location("j", os.path.join(ROOT, "scripts", "check-threads-readable.py"))
J = importlib.util.module_from_spec(_s); _s.loader.exec_module(J)

P = """같은 계정이 **같은 소재**로 올린 글 두 편이다. 한 편은 이미 나갔고, 한 편은 나갈 예정이다.
너는 두 편을 다 본 부모다.

--- 먼저 나간 편 ---
{a}
--- 나갈 편 ---
{b}
--- 끝 ---

🔴 인용 없는 지적은 무효다.

1. `a_says` — 먼저 나간 편이 하는 말 한 문장.
2. `b_says` — 나갈 편이 하는 말 한 문장.
3. `new` — 나갈 편에 **먼저 나간 편에 없던 것**이 있나 (true/false). 말만 바꾼 같은 얘기면 false.
4. `dupes` — 두 편에서 **같은 말을 하는 대목**을 인용 (통찰·대사·질문). 없으면 빈 배열.
5. `verdict` — "다른 편" 또는 "같은 편".

JSON 만: {{"a_says":"","b_says":"","new":true,"dupes":[],"verdict":"다른 편"}}
"""


def body(slug):
    p = os.path.join(ROOT, "output", "threads", slug, "post.md")
    if not os.path.exists(p):
        sys.exit(f"❌ 편을 못 찾았습니다: output/threads/{slug}")
    _, posts = J.pt.parse_post(p)
    return "\n\n---\n\n".join(posts[:-1])      # CTA 제외


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    old, new = sys.argv[1], sys.argv[2]
    b = {"contents": [{"parts": [{"text": P.format(a=body(old), b=body(new))}]}],
         "generationConfig": {"temperature": 0.2, "responseMimeType": "application/json"}}
    u = (f"https://generativelanguage.googleapis.com/v1beta/models/"
         f"{J.MODEL}:generateContent?key={J.key()}")
    rq = urllib.request.Request(u, data=json.dumps(b).encode(),
                                headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(rq, timeout=180) as r:
        o = json.load(r)
    v = json.loads(re.search(r"\{.*\}", o["candidates"][0]["content"]["parts"][0]["text"], re.S).group(0))

    ok = v.get("verdict") == "다른 편" and v.get("new", True) and not v.get("dupes")
    print(f"{'✅ 다른 편' if ok else '❌ 같은 편'}  {new}  ↔  {old}")
    print(f"     기존: {v.get('a_says','?')}")
    print(f"     신규: {v.get('b_says','?')}")
    for d in v.get("dupes") or []:
        print(f"     🔴 같은 말: 「{d}」")
    if not v.get("new", True):
        print("     🔴 새로 아는 게 없다")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
