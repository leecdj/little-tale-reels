#!/usr/bin/env python3
"""부모 노트 → Artifact HTML.

왜 스크립트인가 (2026-08-24 · ADR-0058):
    15문장은 세 편 카드뉴스의 `items[].alt` 가 진실이다. 손으로 HTML 에 옮기면
    카드·PDF·웹이 세 벌로 갈린다 — 이 레포가 반복해서 밟은 함정이다.
    그래서 **읽어서 굽는다.** 문장이 바뀌면 이 명령만 다시 돌리면 된다.

    ./scripts/build-note-artifact.py  →  output/drafts/2026-08-24-부모노트01/note.html

디자인:
    brand/tokens.css 의 브랜드 시스템을 그대로 쓴다 (Jua · Gowun Dodum · Quicksand · 코랄).
    이 문서의 주제가 «한 말을 다른 말로 바꾸는 것»이라, 페이지의 뼈대도 **교체**다 —
    했던 말은 흐리게 위에, 바꿀 말은 코랄로 아래에.
"""
import html
import importlib.util
import re
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CARDS = {
    "anger": "2026-08-23-화났을때하는말5",
    "cry":   "2026-08-23-울때하는말5",
    "fit":   "2026-08-23-떼쓸때하는말5",
}
OUT_DIR = os.path.join(ROOT, "output/drafts/2026-08-24-부모노트01")


def items(key):
    p = os.path.join(ROOT, "output/drafts", CARDS[key], "slides.json")
    with open(p, encoding="utf-8") as fh:
        slides = json.load(fh)
    top = next(s for s in slides if s.get("type") == "top5")
    return top["items"], top


def e(t):
    return html.escape(t or "", quote=False)


def strip_marks(t):
    """카드뉴스 인라인 표기(==형광==·[[코랄]]·**파랑**)를 웹에서는 안 쓴다."""
    for a, b in (("==", ""), ("[[", ""), ("]]", ""), ("**", "")):
        t = t.replace(a, b)
    return t


# 🔴 산문은 **여기서 안 쓴다.** 2026-08-25 실측: 이 파일의 STEPS 가 합니다체였고
#    PDF 쪽 slides.json 은 해요체라, 같은 노트가 웹과 PDF 로 어투가 갈렸다
#    (한 절 안에 두 어투 — CLAUDE.md 절대룰 1 이 «최악»이라 부른 그 형태).
#    이제 두 판이 같은 원본을 읽는다. 문장을 고칠 자리는 build-note-slides.py 하나다.
_spec = importlib.util.spec_from_file_location(
    "build_note_slides", os.path.join(ROOT, "scripts/build-note-slides.py"))
_bns = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_bns)


def _plain(t):
    """카드뉴스 인라인 표기와 줄바꿈을 웹 제목용 한 줄로 편다."""
    for a in ("==", "[[", "]]", "**"):
        t = t.replace(a, "")
    return t.replace("\n", " ")


STEPS = [
    {"n": mark, "key": key,
     "head": _plain(src["title"]),
     "lead": src["lead"],
     "quote_en": q["en"], "quote_ko": q["ko"],
     "src": "Gottman, Katz &amp; Hooven (1996) · p.244"}
    for mark, key, src, q in zip(
        ("①", "②", "③"),
        ("anger", "cry", "fit"),
        _bns.STEPS,
        (_bns.Q_FIVE, _bns.Q_FIVE, _bns.Q_FIVE))
]

SITUATION = {"anger": "아이한테 화가 났을 때",
             "cry":   "아이가 울 때",
             "fit":   "아이가 떼를 쓸 때"}


def swap_rows(key):
    its, _ = items(key)
    out = []
    for it in its:
        out.append(
            '<li class="swap">'
            f'<p class="swap__said">{e(strip_marks(it["said"]))}</p>'
            f'<p class="swap__why">{e(strip_marks(it["why"]))}</p>'
            f'<p class="swap__alt">{e(strip_marks(it["alt"]))}</p>'
            '</li>')
    return "\n".join(out)


def summary_block(key):
    its, top = items(key)
    lines = "".join(f"<li>{e(strip_marks(i['alt']))}</li>" for i in its)
    return (f'<div class="sum__group"><h3>{e(SITUATION[key])}</h3>'
            f'<ol class="sum__list">{lines}</ol></div>')


CSS = """
:root{
  --paper:#FAF8F5; --paper-2:#F3EEE7; --card:#FFFFFF;
  --ink:#3A2F28; --ink-2:#5F5349; --ink-3:#8A7F75;
  --coral:#EE7455; --coral-deep:#D9522F; --peach:#FDEAE3; --butter:#F8ECBE;
  --rule:rgba(58,47,40,.14); --rule-2:rgba(58,47,40,.08);
  --shadow:0 18px 44px rgba(58,47,40,.09);
}
@media (prefers-color-scheme: dark){
  :root:not([data-theme="light"]){
    --paper:#221B17; --paper-2:#2C231E; --card:#2A211C;
    --ink:#F2ECE6; --ink-2:#CFC3B9; --ink-3:#9C8F84;
    --coral:#FF8A69; --coral-deep:#FFA285; --peach:#3A2620; --butter:#3A3221;
    --rule:rgba(242,236,230,.16); --rule-2:rgba(242,236,230,.09);
    --shadow:0 18px 44px rgba(0,0,0,.4);
  }
}
:root[data-theme="dark"]{
  --paper:#221B17; --paper-2:#2C231E; --card:#2A211C;
  --ink:#F2ECE6; --ink-2:#CFC3B9; --ink-3:#9C8F84;
  --coral:#FF8A69; --coral-deep:#FFA285; --peach:#3A2620; --butter:#3A3221;
  --rule:rgba(242,236,230,.16); --rule-2:rgba(242,236,230,.09);
  --shadow:0 18px 44px rgba(0,0,0,.4);
}

*{box-sizing:border-box}
body{
  margin:0; background:var(--paper); color:var(--ink-2);
  font-family:"Gowun Dodum","Quicksand",ui-sans-serif,system-ui,sans-serif;
  font-size:17px; line-height:1.78; letter-spacing:-.1px;
  -webkit-font-smoothing:antialiased;
}
.wrap{max-width:720px; margin:0 auto; padding:0 22px 96px}

/* ── 발행처 ─────────────────────────────────────────── */
.mast{
  display:flex; align-items:baseline; gap:10px;
  padding:34px 0 14px; border-bottom:2px solid var(--rule);
}
.mast__name{
  font-family:"Jua","Quicksand",sans-serif; font-size:19px; color:var(--ink);
  letter-spacing:.2px;
}
.mast__no{
  font-family:"Quicksand",sans-serif; font-weight:700; font-size:19px;
  color:var(--coral); font-variant-numeric:tabular-nums;
}
.mast__date{margin-left:auto; font-size:13px; color:var(--ink-3)}

/* ── 표제 ───────────────────────────────────────────── */
.hero{padding:56px 0 8px}
.hero h1{
  font-family:"Jua","Quicksand",sans-serif; font-weight:400;
  font-size:clamp(38px,8.4vw,60px); line-height:1.2; letter-spacing:-1px;
  color:var(--ink); margin:0; text-wrap:balance;
}
.hero h1 em{font-style:normal; color:var(--coral)}
.hero p{margin:26px 0 0; font-size:18px; color:var(--ink-2)}
.hero p b{color:var(--ink); font-weight:400; background:linear-gradient(transparent 62%,var(--butter) 62%)}

/* ── 절 ─────────────────────────────────────────────── */
section{padding-top:62px}
.eyebrow{
  font-family:"Quicksand",sans-serif; font-weight:700; font-size:12px;
  letter-spacing:1.6px; text-transform:uppercase; color:var(--coral); margin:0 0 12px;
}
h2{
  font-family:"Jua","Quicksand",sans-serif; font-weight:400;
  font-size:clamp(25px,5vw,32px); line-height:1.32; color:var(--ink);
  margin:0 0 20px; text-wrap:balance; letter-spacing:-.4px;
}
section p{margin:0 0 18px}

/* ── 연구 인용 — 왼쪽 막대 대신 매달린 따옴표 + 윗선 ── */
.finding{
  margin:30px 0 8px; padding:26px 0 0; border-top:2px solid var(--rule);
  position:relative;
}
.finding::before{
  content:"\\201C"; position:absolute; top:2px; left:-2px;
  font-family:"Quicksand",sans-serif; font-weight:700; font-size:64px;
  line-height:1; color:var(--coral); opacity:.26;
}
.finding__en{
  font-family:"Quicksand",sans-serif; font-size:14.5px; line-height:1.66;
  color:var(--ink-3); font-style:italic; margin:0 0 14px; padding-left:34px;
}
.finding__ko{
  font-size:19px; line-height:1.7; color:var(--ink); margin:0 0 14px;
}
.finding__src{
  font-family:"Quicksand",sans-serif; font-size:13px; letter-spacing:.2px;
  color:var(--ink-3); margin:0; font-variant-numeric:tabular-nums;
}

/* ── 단계 머리 ──────────────────────────────────────── */
.step{border-top:2px solid var(--rule); margin-top:14px; padding-top:34px}
.step__head{display:flex; gap:16px; align-items:flex-start}
.step__no{
  font-family:"Jua","Quicksand",sans-serif; font-size:34px; line-height:1;
  color:var(--coral); flex:0 0 auto; padding-top:2px;
}
.step__head h2{margin:0}
.step__situation{
  font-family:"Quicksand",sans-serif; font-weight:600; font-size:13px;
  letter-spacing:1.2px; color:var(--ink-3); margin:22px 0 10px;
  text-transform:uppercase;
}

/* ── 교체 — 이 문서의 뼈대 ─────────────────────────── */
.swaps{list-style:none; margin:0; padding:0; display:flex; flex-direction:column; gap:2px}
.swap{
  background:var(--card); border:1px solid var(--rule-2);
  padding:20px 22px; transition:border-color .18s ease, transform .18s ease;
}
.swap:first-child{border-radius:16px 16px 4px 4px}
.swap:last-child{border-radius:4px 4px 16px 16px}
.swap:hover{border-color:var(--coral); transform:translateX(3px)}
.swap__said{
  margin:0; font-size:17px; color:var(--ink-3);
  text-decoration:line-through; text-decoration-color:rgba(238,116,85,.45);
  text-decoration-thickness:1.5px;
}
.swap__why{margin:6px 0 0; font-size:14.5px; color:var(--ink-3); line-height:1.6}
.swap__alt{
  margin:12px 0 0; padding-top:12px; border-top:1px dashed var(--rule);
  font-size:19px; line-height:1.6; color:var(--coral-deep); font-weight:400;
}
.swap__alt::before{
  content:"→"; font-family:"Quicksand",sans-serif; font-weight:700;
  margin-right:9px; color:var(--coral); opacity:.75;
}

/* ── 요약 ───────────────────────────────────────────── */
.sum{
  margin-top:26px; padding:30px 26px; border-radius:22px;
  background:var(--paper-2); box-shadow:var(--shadow);
  display:flex; flex-direction:column; gap:24px;
}
.sum__group h3{
  font-family:"Jua","Quicksand",sans-serif; font-weight:400; font-size:19px;
  color:var(--coral); margin:0 0 8px;
}
.sum__list{margin:0; padding-left:1.35em; display:flex; flex-direction:column; gap:5px}
.sum__list li{color:var(--ink); font-size:16.5px; line-height:1.62}

/* ── 출처 ───────────────────────────────────────────── */
.refs{list-style:none; margin:0; padding:0; display:flex; flex-direction:column; gap:22px}
.refs li{
  font-family:"Quicksand",sans-serif; font-size:14.5px; line-height:1.68;
  color:var(--ink-2); padding-left:16px; border-left:2px solid var(--rule);
}
.refs b{color:var(--ink); font-weight:700}
.refs span{display:block; color:var(--ink-3); margin-top:4px}
.refs a{color:var(--coral-deep); text-decoration-color:var(--rule)}
.refs a:focus-visible, .swap:focus-visible{outline:3px solid var(--coral); outline-offset:3px}

.limitnote{
  margin:18px 0 0; padding:16px 20px; border-radius:14px;
  background:var(--peach); font-size:15.5px; line-height:1.66; color:var(--ink-2);
}
.limitnote b{color:var(--coral-deep); font-weight:700}
.five{margin:0; padding-left:0; list-style:none; display:flex; flex-direction:column; gap:9px}
.five li{font-size:16.5px; line-height:1.6; color:var(--ink)}
.five li.off{color:var(--ink-3)}
.five li b{font-family:"Quicksand",sans-serif; color:var(--coral); margin-right:7px}
.five li span{font-family:"Quicksand",sans-serif; font-size:13.5px; color:var(--ink-3)}

.colophon{
  margin-top:60px; padding-top:26px; border-top:2px solid var(--rule);
  font-size:14.5px; color:var(--ink-3);
}
.colophon b{font-family:"Jua","Quicksand",sans-serif; font-weight:400; color:var(--coral)}

@media (prefers-reduced-motion: reduce){
  *{transition:none !important; animation:none !important}
}
@media (max-width:520px){
  .wrap{padding:0 18px 72px}
  .step__no{font-size:28px}
}
"""



def _rich(t, br=False):
    """카드뉴스 인라인 표기를 웹 태그로. 🔴 이스케이프 «뒤»에 바꾼다."""
    t = e(t)
    t = t.replace("\n", "<br>" if br else " ")
    t = re.sub(r"\[\[(.+?)\]\]", r"<b>\1</b>", t)
    t = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", t)
    return t


def _pages():
    out = {}
    for sl in _bns.build():
        out["cover" if sl.get("cover") else sl.get("no")] = sl
    return out


def _section(sl, ko_html=None):
    """PDF 한 장 → 웹 한 절. 제목·본문·인용·한계를 그대로 옮긴다.
    🔴 웹에만 따로 쓰지 않는다 — 그러면 또 갈린다 (2026-08-25)."""
    leads = "\n    ".join(f"<p>{_rich(x)}</p>" for x in sl.get("lead", []))
    find = ""
    if sl.get("quote"):
        q = sl["quote"]
        ko = ko_html or f'<p class="finding__ko">{_rich(q["ko"])}</p>'
        find = ('<div class="finding">\n'
                f'      <p class="finding__en">{e(q["en"])}</p>\n'
                f'      {ko}\n'
                f'      <p class="finding__src">{_rich(q["src"])}</p>\n'
                '    </div>')
    lim = f'<p class="limitnote">{_rich(sl["limit"])}</p>' if sl.get("limit") else ""
    return (f'  <section>\n'
            f'    <p class="eyebrow">{_rich(sl.get("kicker", ""))}</p>\n'
            f'    <h2>{_rich(sl["title"], br=True)}</h2>\n'
            f'    {leads}\n    {find}\n    {lim}\n  </section>')


def _five_list():
    """🔴 웹에는 그림 3 이 없다. 같은 FIVE 를 목록으로 편다 —
       PDF 의 인용 우리말은 «위 그림에 옮겨놨어요» 라 웹에서는 가리킬 데가 없다."""
    li = []
    for mark, label, step in _bns.FIVE:
        used = f"{step}단계로 썼어요" if step else "이 노트는 안 썼어요"
        cls = "" if step else ' class="off"'
        li.append(f'<li{cls}><b>{mark}</b> {e(label)} <span>&rarr; {used}</span></li>')
    return '<ol class="five">' + "".join(li) + '</ol>'


def build():
    steps_html = []
    for st in STEPS:
        leads = "".join(f"<p>{e(p)}</p>" for p in st["lead"])
        steps_html.append(f"""
    <section class="step">
      <div class="step__head">
        <div class="step__no">{st['n']}</div>
        <h2>{e(st['head'])}</h2>
      </div>
      {leads}
      <div class="finding">
        <p class="finding__en">{e(st['quote_en'])}</p>
        <p class="finding__ko">{e(st['quote_ko'])}</p>
        <p class="finding__src">{st['src']}</p>
      </div>
      <p class="step__situation">{e(SITUATION[st['key']])}</p>
      <ul class="swaps">
{swap_rows(st['key'])}
      </ul>
    </section>""")

    summary = "".join(summary_block(k) for k in ("anger", "cry", "fit"))

    pg = _pages()
    cov = pg["cover"]
    research = "\n\n".join([
        _section(pg["01"]),
        _section(pg["02"]),
        _section(pg["03"], ko_html=_five_list()),
    ])
    hero_lead = "".join(f"<p>{_rich(x)}</p>" for x in cov["lead"])

    return f"""<title>부모가 하는 말 15개</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Gowun+Dodum&family=Jua&family=Quicksand:wght@400;500;600;700&display=swap">
<style>{CSS}</style>

<div class="wrap">
  <header class="mast">
    <span class="mast__name">Little Tale · 부모 노트</span>
    <span class="mast__no">01</span>
  </header>

  <div class="hero">
    <h1>{_rich(cov["title"], br=True)}</h1>
    {hero_lead}
  </div>

{research}

{''.join(steps_html)}

  <section>
    <p class="eyebrow">한 장 요약</p>
    <h2>바꿀 말 15개</h2>
    <div class="sum">{summary}</div>
  </section>

  <section>
    <p class="eyebrow">출처</p>
    <h2>이 노트가 쓴 연구</h2>
    <ul class="refs">
      <li><b>Gottman, J. M., Katz, L. F. &amp; Hooven, C. (1996).</b>
        Parental Meta-Emotion Philosophy and the Emotional Life of Families.
        <a href="https://www.johngottman.net/wp-content/uploads/2011/05/Parental-meta-emotion-philosophy-and-the-emotional-life-of-families-Theoretical-models-and-preliminary-data.pdf">Journal of Family Psychology, 10(3), 243–268</a>
        <span>56가족 · 아이가 5세일 때 시작해 8세에 종료 · 추적 시점 평균 96.9개월</span></li>
      <li><b>Potegal, M., Kosorok, M. R. &amp; Davidson, R. J. (2003).</b>
        Temper tantrums in young children: 2. Tantrum duration and temporal organization.
        <a href="https://doi.org/10.1097/00004703-200306000-00003">J Dev Behav Pediatr, 24(3), 148–154</a>
        <span>부모 보고 335명 · 18~60개월</span></li>
    </ul>
    <p class="colophon">인용한 문장은 모두 논문 원문에서 그대로 옮겼고 쪽수를 같이 적었어요.<br>
      <b>Little Tale</b> · 4~8세 아이가 AI와 대화하며 자기 동화책을 만드는 서비스예요.</p>
  </section>
</div>
"""


if __name__ == "__main__":
    os.makedirs(OUT_DIR, exist_ok=True)
    out = os.path.join(OUT_DIR, "note.html")
    with open(out, "w", encoding="utf-8") as fh:
        fh.write(build())
    n = sum(len(items(k)[0]) for k in CARDS)
    print(f"✅ {out} — 문장 {n}개 (세 편 slides.json 에서 읽음)")
    sys.exit(0)
