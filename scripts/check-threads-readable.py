#!/usr/bin/env python3
"""check-threads-readable.py — 스레드 원고를 «처음 보는 부모»가 한 번에 알아듣는지 본다.

왜 기계인가 (2026-09-11 신설):
  쓴 쪽은 자기 글의 가독성을 못 잰다. 실측으로 증명됐다 — 실측 표본(1~3줄)을 보고
  원글을 5~7줄로 잘랐고 «스레드답다»고 판정했는데, 사용자가 읽고 「너무 짧아서 무슨
  말을 하고 싶은지 이해가 잘 안 돼」라고 했다. 압축하면서 **부모 감정(T2)** 과
  **통찰을 풀어 주는 줄**을 같이 잘라냈는데, 쓴 쪽에는 그게 안 보였다.
  같은 지적이 두 번 나오면 편을 또 고칠 게 아니라 기계를 심는다.

  🔴 **심판은 쓰는 쪽과 다른 모델이다.** 독립성이 이 검사의 전부다
  (`copy-referee` 의 「카피를 쓰지 않은 쪽이 읽어야 한다」와 같은 이유).

무엇을 보나 — 형식이 아니라 **«전달됐나»** 다. 형식(T1·T11 등)은 사람이 THREADS.md 로 본다.

사용법:
  python3 scripts/check-threads-readable.py output/threads/2026-08-17-거짓말
  python3 scripts/check-threads-readable.py --all
  python3 scripts/check-threads-readable.py --all --json
"""
import argparse, importlib.util, json, os, re, sys, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL = os.environ.get("GEMINI_THREADS_JUDGE", "gemini-3.6-flash")


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(ROOT, "scripts", path))
    m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m); return m


pt = _load("pt", "publish-threads.py")


def key():
    k = os.environ.get("GEMINI_API_KEY", "").strip()
    if k:
        return k
    p = os.path.join(ROOT, ".env")
    if os.path.exists(p):
        for ln in open(p, encoding="utf-8"):
            if ln.strip().startswith("GEMINI_API_KEY="):
                return ln.split("=", 1)[1].strip().strip('"').strip("'")
    sys.exit("❌ GEMINI_API_KEY 가 없다 — .env 를 확인해라 (워크트리면 링크가 있어야 한다)")


PROMPT = """너는 네 살 아이를 키우는 한국 부모다. 스레드를 넘기다가 아래 글을 봤다.
**딱 한 번만** 읽는다. 다시 안 읽는다.

🔴 너는 심판이지 작가가 아니다. **고쳐 쓰지 마라.** 무엇이 안 읽혔는지만 말해라.
🔴 **인용 없는 지적은 무효다.** 걸린 줄을 글자 그대로 옮겨라.

--- 원글 ---
{root}
--- 자답들 ---
{rest}
--- 끝 ---

한 번 읽고 답해라.

1. `gist` — 이 글이 하려는 말을 **네 말로** 한 문장. 모르겠으면 정확히 "모르겠다".
2. `reread` — **두 번 읽어야 이해된 줄**을 그대로 인용. 없으면 빈 배열.
3. `unexplained` — **설명 없이 던져진 말**(비유·개념을 압축해 놓고 안 풀어 준 것)을 인용.
   예: 「아직 같은 자리에 있대요」 — 무슨 뜻인지 다음 줄이 없으면 여기 해당.
4. `felt` — 글 안에 **부모의 감정**이 느껴지나 (true/false). 장면만 있고 마음이 없으면 false.
5. `fragment` — **문장이 아니라 조각**인 곳을 인용.
   🔴 **한 문장이 여러 줄로 나뉜 건 조각이 아니다** — 다음 줄까지 읽어서 문장이 끝나면 통과다.
   🔴 **목록 항목(「첫째, …」 「둘째, …」)도 조각이 아니다.**
   조각은 **다음 줄로도 안 이어지고 서술어 없이 끝나는 곳**만 말한다.
6. `answerable` — 마지막 질문에 **내 얘기로 바로 답이 떠오르나** (true/false).
   🔴 질문이 **글쓴이의 장면을 가리키면** false 다 — 「**그** 방에서」·「**그** 밤에」처럼
   내가 겪지 않은 장면을 「그」로 가리키면 나는 답할 게 없다.
7. `q_deictic` — 질문이 우리 장면을 가리키는 지시어로 서 있으면 그 질문을 인용 (T4-c).
   없으면 빈 배열.
8. `verdict` — "pass" 또는 "fail". 🔴 `gist` 가 "모르겠다"거나 `unexplained` 가
   하나라도 있으면 **무조건 fail**.
9. `why` — 판정 한 줄.

JSON 만 내라:
{{"gist":"","reread":[],"unexplained":[],"felt":true,"fragment":[],"answerable":true,"q_deictic":[],"verdict":"pass","why":""}}
"""


# 🔴 **격리 시험이다.** 본문을 같이 주면 심판이 본문으로 빈칸을 메워 읽어서
#    「없어」가 무엇이 없다는 건지 몰라도 통과한다 — 쓴 쪽이 저지른 실수와 똑같은 실수다.
#    그래서 질문 «한 줄만» 준다. 피드에서 질문만 눈에 걸리는 독자와 같은 조건이다.
Q_PROMPT = """너는 네 살 아이를 키우는 한국 부모다. 아래 **한 줄**만 봤다.
앞뒤 맥락은 없다. 이게 전부다.

--- 질문 ---
{q}
--- 끝 ---

1. `asks` — 이 질문이 **무엇을 묻는지** 네 말로 한 문장. 모르겠으면 정확히 "모르겠다".
2. `dangling` — **가리키는 게 뭔지 알 수 없는 말**을 인용.
   따옴표 안이 잘려서 무엇을 말하는지 모르겠으면 여기 해당
   (예: 「"없어"라고 하면」 — 뭐가 없다는 건지 알 수 없다).
   지시어(그·저·그때)가 가리킬 게 없어도 여기 해당. 없으면 빈 배열.
3. `standalone` — 이 한 줄만으로 **내 얘기로 답할 수 있나** (true/false).

JSON 만: {{"asks":"","dangling":[],"standalone":true}}
"""


def judge_question(q):
    body = {"contents": [{"parts": [{"text": Q_PROMPT.format(q=q)}]}],
            "generationConfig": {"temperature": 0.2, "responseMimeType": "application/json"}}
    url = (f"https://generativelanguage.googleapis.com/v1beta/models/"
           f"{MODEL}:generateContent?key={key()}")
    req = urllib.request.Request(url, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        out = json.load(r)
    txt = out["candidates"][0]["content"]["parts"][0]["text"]
    return json.loads(re.search(r"\{.*\}", txt, re.S).group(0))


def judge(root, rest):
    body = {"contents": [{"parts": [{"text": PROMPT.format(root=root, rest="\n\n".join(rest))}]}],
            "generationConfig": {"temperature": 0.2, "responseMimeType": "application/json"}}
    url = (f"https://generativelanguage.googleapis.com/v1beta/models/"
           f"{MODEL}:generateContent?key={key()}")
    req = urllib.request.Request(url, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        out = json.load(r)
    txt = out["candidates"][0]["content"]["parts"][0]["text"]
    return json.loads(re.search(r"\{.*\}", txt, re.S).group(0))


def report(slug, v):
    ok = v.get("verdict") == "pass"
    print(f"{'✅' if ok else '❌'} {slug}")
    print(f"     읽은 것: {v.get('gist','?')}")
    for k, label in (("unexplained", "🔴 설명 없이 던져진 말"),
                     ("reread", "🔺 두 번 읽어야 이해됨"),
                     ("fragment", "🔺 문장이 아닌 조각"),
                     ("q_deictic", "🔴 질문이 우리 장면을 가리킨다 (T4-c)")):
        for q in v.get(k) or []:
            print(f"     {label}: 「{q}」")
    if not v.get("felt", True):
        print("     🔴 부모 감정이 없다 (T2)")
    if not v.get("answerable", True):
        print("     🔺 질문에 바로 답이 안 떠오른다 (T4-a)")
    qa = v.get("_q") or {}
    if qa:
        print(f"     질문만 떼어 읽으면: {qa.get('asks','?')}")
        for d in qa.get("dangling") or []:
            print(f"     🔴 가리키는 게 없는 말 (T4-e): 「{d}」")
    if not ok:
        print(f"     → {v.get('why','')}")
    return ok


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folders", nargs="*")
    ap.add_argument("--all", action="store_true")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()

    base = os.path.join(ROOT, "output", "threads")
    if a.all:
        targets = [os.path.join(base, n) for n in sorted(os.listdir(base))
                   if not n.startswith(".") and
                   os.path.exists(os.path.join(base, n, "post.md"))]
    else:
        targets = a.folders
    if not targets:
        sys.exit("사용법: check-threads-readable.py <편폴더> | --all")

    results, bad = {}, 0
    for d in targets:
        slug = os.path.basename(d.rstrip("/"))
        _, posts = pt.parse_post(os.path.join(d, "post.md"))
        v = judge(posts[0], posts[1:-1] if len(posts) > 2 else posts[1:])
        # 🔴 질문 «격리 시험» (T4-e) — 본문 없이 질문 한 줄만 보여 준다.
        qline = [l for l in posts[0].splitlines() if l.strip().endswith("?")]
        if qline:
            qa = judge_question(qline[-1].strip())
            v["_q"] = qa
            if qa.get("dangling") or qa.get("asks") == "모르겠다" or not qa.get("standalone", True):
                v["verdict"] = "fail"
                v["why"] = (v.get("why", "") + " · 질문이 혼자 서지 못한다 (T4-e)").strip(" ·")
        results[slug] = v
        if not (a.json or report(slug, v)):
            bad += 1
        elif a.json and v.get("verdict") != "pass":
            bad += 1

    if a.json:
        print(json.dumps(results, ensure_ascii=False, indent=1))
    else:
        print(f"\n{len(targets) - bad}/{len(targets)} 통과")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
