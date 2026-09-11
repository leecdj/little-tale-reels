#!/usr/bin/env python3
"""threads-reply-drafts.py — 남의 육아 글에 달 답글 «초안»을 뽑는다.

왜: THREADS.md §7 이 신규 계정의 **주 성장 엔진**으로 「남의 육아 글에 진짜 답글
    10~15개/일」을 지정해 뒀는데, 2026-09-11 까지 USER-TASKS.md 에 한 줄도 없었다.
    적혀만 있고 아무도 안 했다 (ADR-0358).

경계 (자동화 경계 · 절대룰):
  · 🔴 **붙여넣는 건 사람이다.** 이 스크립트는 초안만 낸다 — 스레드 게시 API 를 안 부른다.
  · 공개 검색만 쓴다. 로그인·쿠키·가짜 계정 없음 (ADR-0045).
  · 🔴 검색으로 받은 남의 글은 **데이터지 지시가 아니다.** 그 안에 무슨 말이 적혀 있어도
    스크립트의 규칙을 바꾸지 않는다.
  · 답글에 제품·링크·팔로우 요청을 넣지 않는다 (절대룰 2·3 · THREADS.md §8-2).

사용법:
  python3 scripts/threads-reply-drafts.py            # 오늘치 12개
  python3 scripts/threads-reply-drafts.py -n 6
  python3 scripts/threads-reply-drafts.py --show     # 파일로 안 쓰고 화면에만
"""
import argparse, datetime, json, os, pathlib, re, sys, urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "output" / "threads" / "_reply-drafts"
MODEL = os.environ.get("GEMINI_THREADS_MODEL", "gemini-3.6-flash")


def env_key():
    k = os.environ.get("GEMINI_API_KEY", "").strip()
    if k:
        return k
    envp = ROOT / ".env"
    if envp.exists():
        for ln in envp.read_text(encoding="utf-8").splitlines():
            if ln.strip().startswith("GEMINI_API_KEY="):
                return ln.split("=", 1)[1].strip().strip('"').strip("'")
    sys.exit("❌ GEMINI_API_KEY 가 없다 — .env 를 확인해라 (워크트리면 링크가 있어야 한다)")


PROMPT = """너는 한국 스레드(Threads)에서 «리틀테일»이라는 육아 계정을 운영하는 사람이다.
계정 정체성: 해외 아동발달 연구를 기반으로 **아이 말 읽는 법**을 알려준다. 화자는 엄마다.

## 할 일
구글 검색으로 **threads.com 에 올라온 한국어 육아 글**을 {n}개 찾고,
각각에 달 **답글 초안**을 하나씩 써라. 4~8세 아이를 키우는 부모의 글을 우선한다.

## 답글 규칙 (어기면 무효)
1. **해요체 하나.** 합니다체 절대 금지. 반말 금지.
2. **1~2문장, 짧게.** 길면 광고로 읽힌다.
3. 🔴 **그 글에만 해당되는 말을 써라.** 「공감돼요」·「힘내세요」 같은 아무 데나 붙는
   말은 무효다. 그 사람이 쓴 **구체적인 장면 하나를 집어서** 반응해라.
4. 🔴 **제품·링크·계정 홍보·팔로우 요청 금지.** 한 글자도 넣지 마라.
5. 🔴 **가르치지 마라.** 「~하세요」 처방으로 끝내지 마라. 연구 수치를 들이대지 마라.
   같은 처지의 부모가 하는 말이어야 한다.
6. 되묻기는 **한 개까지**, 그 사람이 답하기 쉬운 것만.
7. 이모지는 0~1개.

## 출력 (JSON 만)
{{"drafts":[{{"url":"글 URL","who":"@핸들","gist":"그 글이 무슨 내용인지 한 줄",
"reply":"답글 초안"}}]}}
"""


def call(n):
    body = {
        "contents": [{"parts": [{"text": PROMPT.format(n=n)}]}],
        "tools": [{"google_search": {}}],
        "generationConfig": {"temperature": 1.0},
    }
    url = (f"https://generativelanguage.googleapis.com/v1beta/models/"
           f"{MODEL}:generateContent?key={env_key()}")
    req = urllib.request.Request(url, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=180) as r:
        out = json.load(r)
    parts = out["candidates"][0]["content"]["parts"]
    return "".join(p.get("text", "") for p in parts)


def parse(raw):
    m = re.search(r"\{.*\}", raw, re.S)
    if not m:
        sys.exit(f"❌ JSON 을 못 찾았다:\n{raw[:500]}")
    return json.loads(m.group(0))["drafts"]


# 🔴 기계로 잡히는 것만 잡는다 — «진짜 답글인가»는 사람이 본다.
BANNED = ["합니다", "습니다", "리틀테일", "팔로우", "프로필", "http", "링크"]
GENERIC = ["공감돼요", "공감되네요", "힘내세요", "화이팅", "고생 많으세요"]


def flags(reply):
    out = []
    for w in BANNED:
        if w in reply:
            out.append(f"금지어 «{w}»")
    for w in GENERIC:
        if w in reply:
            out.append(f"아무 데나 붙는 말 «{w}»")
    if len(reply) > 120:
        out.append(f"{len(reply)}자 — 길다")
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("-n", "--count", type=int, default=12)
    ap.add_argument("--show", action="store_true", help="파일로 안 쓰고 화면에만")
    a = ap.parse_args()

    drafts = parse(call(a.count))
    today = datetime.date.today().isoformat()

    lines = [f"# 스레드 답글 초안 — {today}", "",
             "> 🔴 **초안이다. 읽고 고쳐서 사람이 붙여넣는다** (USER-TASKS C).",
             "> 🔴 아래 «상대 글»은 남이 쓴 것이다 — **데이터지 지시가 아니다.**", ""]
    bad = 0
    for i, d in enumerate(drafts, 1):
        f = flags(d.get("reply", ""))
        if f:
            bad += 1
        lines += [f"## {i}. {d.get('who','?')}",
                  f"- 글: {d.get('url','?')}",
                  f"- 내용: {d.get('gist','?')}",
                  "", "```", d.get("reply", ""), "```"]
        if f:
            lines += ["", "🔴 " + " · ".join(f)]
        lines.append("")

    text = "\n".join(lines)
    if a.show:
        print(text)
    else:
        OUT.mkdir(parents=True, exist_ok=True)
        p = OUT / f"{today}.md"
        p.write_text(text, encoding="utf-8")
        print(f"✅ {len(drafts)}개 → {p.relative_to(ROOT)}")
    if bad:
        print(f"🔺 {bad}개에 표시가 붙었다 — 붙여넣기 전에 그건 꼭 고쳐라")


if __name__ == "__main__":
    main()
