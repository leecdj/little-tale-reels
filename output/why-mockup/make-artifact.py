#!/usr/bin/env python3
"""v2/<접두어>1~9.html + v2/_toon.css → <편>/index.html 을 «통째로» 다시 짓는다.

🔴 아티팩트를 정규식으로 패치하지 않는다 — 2026-09-21 에 `.*?(</div></div>)` 로
   카드 본문을 갈아끼웠다가 DOM 이 말려 9장 중 8장이 1장 안에 들어갔다.
   껍데기(artifact/_tpl-*)는 손으로 고치고, index.html 은 항상 여기서 나온다.

사용법:
  python3 make-artifact.py                      # 1화 (f1~f9 → artifact/)
  python3 make-artifact.py --ep 2               # 2화 (g1~g9 → artifact-ep2/)
"""
import argparse, re, shutil, sys, pathlib

BASE = pathlib.Path(__file__).parent
V2 = BASE / "v2"
TPL = BASE / "artifact"          # 껍데기 템플릿은 한 곳에서만 관리한다

TITLES = ["제보 · 훅", "명제 · 빈칸", "흔한 오해", "추적 ① 방법", "추적 ② 결과",
          "반전", "판정", "행동", "예고 · CTA"]

# 편마다 다른 것 — 접두어 · 내보낼 폴더 · 머리글 · 쓰는 그림 · 근거 줄
EPISODES = {
    1: dict(prefix="f", out="artifact",
            h1="육아 미스터리 <em>WHY?</em> — 1화 거짓말",
            title="육아 미스터리 WHY? 1화",
            assets=["s1-v1.png", "s3-v1.png", "s8-v1.png", "acc-milli.png"],
            source="근거 — Talwar V, Arruda C, Yachison S. <i>J. Exp. Child Psychol.</i> 130, 2015 · 4~8세 372명"),
    2: dict(prefix="g", out="artifact-ep2",
            h1="육아 미스터리 <em>WHY?</em> — 2화 어린이집",
            title="육아 미스터리 WHY? 2화",
            assets=["d1-v1.png", "d3-v1.png", "d8-v1.png", "acc-milli.png"],
            source="근거 — Ahnert L, Gunnar MR, Lamb ME, Barthel M. <i>Child Development</i> 75(3), 2004 · 15개월 70명"),
}


def card_css() -> str:
    """_toon.css 를 카드 스코프로 옮긴다 (body → .card)."""
    css = (V2 / "_toon.css").read_text(encoding="utf-8")
    css = re.sub(r"^@import[^\n]*\n", "", css)                    # 폰트는 <link> 가 받는다
    css = css.replace("*{margin:0;padding:0;box-sizing:border-box}",
                      ".card *{margin:0;padding:0;box-sizing:border-box}")
    css = re.sub(r"(?m)^body(?=[{.\s])", ".card", css)            # body{ · body.cover
    return css


def card_body(prefix: str, n: int) -> tuple[str, str]:
    """<prefix><n>.html 에서 <body> 클래스와 알맹이를 뽑는다."""
    src = V2 / f"{prefix}{n}.html"
    if not src.exists():
        sys.exit(f"🔴 {src} 가 없습니다")
    raw = src.read_text(encoding="utf-8")
    m = re.search(r"<body([^>]*)>(.*)", raw, re.S)
    if not m:
        sys.exit(f"{src.name} 에 <body> 가 없습니다")
    cls = (re.search(r'class="([^"]*)"', m.group(1)) or [None, ""])[1]
    body = re.sub(r"</body>\s*$", "", m.group(2).strip(), flags=re.S)
    return cls, body


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ep", type=int, default=1, choices=sorted(EPISODES))
    ep = EPISODES[ap.parse_args().ep]

    out_dir = BASE / ep["out"]
    out_dir.mkdir(exist_ok=True)
    # 그림은 편 폴더로 «복제»한다 — 링크면 한쪽을 지울 때 다른 쪽이 깨진다
    for a in ep["assets"]:
        src = V2 / a
        if not src.exists():
            sys.exit(f"🔴 그림이 없습니다: {src}")
        shutil.copy2(src, out_dir / a)

    figs = []
    for n in range(1, 10):
        cls, body = card_body(ep["prefix"], n)
        figs.append(
            f'<figure><figcaption><b>{n}</b><span>{TITLES[n-1]}</span></figcaption>'
            f'<div class="stage"><div class="card {cls}">{body}</div></div>'
            f'<div class="note-field" data-n="{n}" data-ph="이 장에서 고칠 것 · 뺄 것"></div></figure>'
        )

    head = (TPL / "_tpl-head.html").read_text(encoding="utf-8")
    shell = (TPL / "_tpl-shell.html").read_text(encoding="utf-8")
    tail = (TPL / "_tpl-tail.html").read_text(encoding="utf-8")

    # 편마다 머리글·제목·근거 줄만 갈아 끼운다 (템플릿은 1화 문구를 담고 있다)
    head = head.replace("<title>육아 미스터리 WHY? 1화</title>",
                        f"<title>{ep['title']}</title>", 1)
    shell = shell.replace("육아 미스터리 <em>WHY?</em> — 1화 거짓말", ep["h1"], 1)
    tail = re.sub(r"근거 — Lee K[^<]*<br>", ep["source"] + "<br>", tail, count=1)
    tail = re.sub(r"근거 — [A-Z][^<]*<i>[^<]*</i>[^<]*<br>", ep["source"] + "<br>", tail, count=1)

    out = "".join([head, card_css(),
                   (TPL / "_tpl-stage.css").read_text(encoding="utf-8"),
                   shell, "".join(figs), tail])
    (out_dir / "index.html").write_text(out, encoding="utf-8")

    # 🔴 DOM 무결성 — 지난번 사고를 기계가 본다
    nf = out.count("<figure>")
    div_o, div_c = out.count("<div"), out.count("</div>")
    print(f"[{ep['out']}] figure {nf}/9 · <div> {div_o} vs </div> {div_c} · {len(out):,}바이트")
    if nf != 9 or div_o != div_c:
        sys.exit("🔴 DOM 이 안 맞습니다 — 게시하지 마세요")


if __name__ == "__main__":
    main()
