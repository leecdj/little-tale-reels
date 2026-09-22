#!/usr/bin/env python3
"""나가는 링크를 «한 곳»에서 만든다 — 어디서 왔는지 세려면 꼬리표가 붙어야 한다.

  python3 ops/link.py                  등록부 전부 + 만들어진 링크
  python3 ops/link.py igbio            그 자리의 링크 한 줄
  python3 ops/link.py --check          지금 실제로 걸린 링크에 꼬리표가 있나

🔴 제품 쪽은 이미 받는다 (`wonder-words-ai/src/lib/funnelClient.ts:309`):
     `?src=` 또는 `?utm_source=` 를 읽어 세션에 넣고, 퍼널 단계 이름에 붙여 센다.
     개인을 추적하는 게 아니라 **카운터를 출처별로 쪼개는 것**이라 쿠키도 기기 식별자도 없다.

🔴 값 규격은 제품이 강제한다 — 어기면 조용히 잘린다:
     clean = raw.toLowerCase().replace(/[^a-z0-9]/g, '').slice(0, 12)
     → 소문자 영숫자만 · 12자 이하. 대시·밑줄을 쓰면 **사라진다**(`ig-bio` → `igbio`).
     그래서 여기서 미리 같은 자를 대고, 안 맞으면 만들기를 거부한다.
"""
from __future__ import annotations
import json, os, re, sys

PRODUCT = "https://littletale.co.kr"
REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# ── 출처 등록부 ────────────────────────────────────────────────────
# 🔴 새 자리를 열면 여기에 먼저 적는다. 안 적고 손으로 붙이면 대시보드에서
#    «other» 로 뭉쳐 들어와 무엇이 데려왔는지 영영 모른다.
SOURCES = {
    "igbio":   "인스타 프로필 링크 — 릴스를 본 부모가 거치는 **유일한 길** (캡션은 링크가 안 눌린다)",
    "threads": "스레드 글 안의 링크 — 스레드는 본문 링크가 눌린다",
    "igstory": "인스타 스토리 스티커",
    "igad":    "인스타 유료 광고 (아직 예산 0 · 켤 때)",
    "share":   "제품이 스스로 쓰는 값 — 공유 링크(`?src=share&ref=…`). 여기서 만들지 않는다",
}

BAD = re.compile(r"[^a-z0-9]")


def clean(src: str) -> str:
    """제품이 대는 자를 똑같이 댄다. 다르면 그건 다른 값이 된다."""
    return BAD.sub("", src.lower())[:12]


def build(src: str, path: str = "/") -> str:
    c = clean(src)
    if c != src:
        raise SystemExit(
            f"❌ «{src}» 는 제품이 «{c}» 로 잘라 받는다 — 소문자 영숫자 12자까지다.\n"
            f"   그대로 쓰면 대시보드에 «{c}» 로 뜬다. 등록부 이름을 «{c}» 로 맞춰라.")
    if c not in SOURCES:
        raise SystemExit(f"❌ 등록부에 없는 출처: «{c}»\n"
                         f"   ops/link.py 의 SOURCES 에 먼저 적어라 — "
                         f"안 적으면 대시보드에서 «other» 로 뭉친다.\n"
                         f"   지금 있는 것: {', '.join(sorted(SOURCES))}")
    return f"{PRODUCT}{path}?src={c}"


def check() -> int:
    """지금 «실제로» 걸린 링크에 꼬리표가 있나."""
    bad = 0
    p = os.path.join(REPO, "brand/profile.json")
    link = (json.load(open(p, encoding="utf-8")).get("link") or {})
    url, state = link.get("url"), link.get("state")
    print("· 인스타 프로필 링크")
    if not url:
        print(f"  🔴 비어 있다 (state={state!r}) — **릴스를 본 부모가 갈 곳이 없다.**")
        print(f"     걸려면: {build('igbio')}")
        bad += 1
    elif "src=" not in url and "utm_source=" not in url:
        print(f"  🔴 꼬리표가 없다: {url}")
        print(f"     → {build('igbio')}")
        bad += 1
    else:
        got = re.search(r"[?&](?:src|utm_source)=([^&]*)", url)
        tag = got.group(1) if got else ""
        ok = tag in SOURCES
        print(f"  {'✅' if ok else '🔺'} {url}  (src={tag!r}{'' if ok else ' — 등록부에 없다'})")
        bad += 0 if ok else 1
    return bad


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("-")]
    if "--check" in sys.argv:
        n = check()
        print(f"\n{'✅ 꼬리표 정상' if not n else '🔴 손봐야 할 자리 ' + str(n) + '곳'}")
        sys.exit(1 if n else 0)
    if args:
        print(build(args[0]))
        return
    print(f"제품: {PRODUCT}\n")
    for k, why in SOURCES.items():
        mark = "  (제품이 씀)" if k == "share" else ""
        print(f"  {k:9s} {PRODUCT}/?src={k}{mark}")
        print(f"            {why}")
    print("\n지금 걸린 링크 점검: python3 ops/link.py --check")


if __name__ == "__main__":
    main()
