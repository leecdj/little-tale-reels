#!/usr/bin/env python3
"""v2/f1~f9.html + v2/_toon.css → artifact/index.html 을 «통째로» 다시 짓는다.

🔴 아티팩트를 정규식으로 패치하지 않는다 — 2026-09-21 에 `.*?(</div></div>)` 로
   카드 본문을 갈아끼웠다가 DOM 이 말려 9장 중 8장이 1장 안에 들어갔다.
   껍데기(_tpl-*)는 손으로 고치고, index.html 은 항상 여기서 나온다.
"""
import re, sys, pathlib

BASE = pathlib.Path(__file__).parent
V2, ART = BASE / "v2", BASE / "artifact"

TITLES = ["제보 · 훅", "명제 · 빈칸", "흔한 오해", "추적 ① 방법", "추적 ② 결과",
          "반전", "판정", "행동", "예고 · CTA"]


def card_css() -> str:
    """_toon.css 를 카드 스코프로 옮긴다 (body → .card)."""
    css = (V2 / "_toon.css").read_text(encoding="utf-8")
    css = re.sub(r"^@import[^\n]*\n", "", css)                    # 폰트는 <link> 가 받는다
    css = css.replace("*{margin:0;padding:0;box-sizing:border-box}",
                      ".card *{margin:0;padding:0;box-sizing:border-box}")
    css = re.sub(r"(?m)^body(?=[{.\s])", ".card", css)            # body{ · body.cover
    return css


def card_body(n: int) -> tuple[str, str]:
    """f<n>.html 에서 <body> 클래스와 알맹이를 뽑는다."""
    raw = (V2 / f"f{n}.html").read_text(encoding="utf-8")
    m = re.search(r"<body([^>]*)>(.*)", raw, re.S)
    if not m:
        sys.exit(f"f{n}.html 에 <body> 가 없습니다")
    cls = (re.search(r'class="([^"]*)"', m.group(1)) or [None, ""])[1]
    body = re.sub(r"</body>\s*$", "", m.group(2).strip(), flags=re.S)
    return cls, body


def main() -> None:
    figs = []
    for n in range(1, 10):
        cls, body = card_body(n)
        figs.append(
            f'<figure><figcaption><b>{n}</b><span>{TITLES[n-1]}</span></figcaption>'
            f'<div class="stage"><div class="card {cls}">{body}</div></div>'
            f'<div class="note-field" data-n="{n}" data-ph="이 장에서 고칠 것 · 뺄 것"></div></figure>'
        )

    out = "".join([
        (ART / "_tpl-head.html").read_text(encoding="utf-8"),
        card_css(),
        (ART / "_tpl-stage.css").read_text(encoding="utf-8"),
        (ART / "_tpl-shell.html").read_text(encoding="utf-8"),
        "".join(figs),
        (ART / "_tpl-tail.html").read_text(encoding="utf-8"),
    ])
    (ART / "index.html").write_text(out, encoding="utf-8")

    # 🔴 DOM 무결성 — 지난번 사고를 기계가 본다
    nf = out.count("<figure>")
    div_o, div_c = out.count("<div"), out.count("</div>")
    print(f"figure {nf}/9 · <div> {div_o} vs </div> {div_c} · {len(out):,}바이트")
    if nf != 9 or div_o != div_c:
        sys.exit("🔴 DOM 이 안 맞습니다 — 게시하지 마세요")


if __name__ == "__main__":
    main()
