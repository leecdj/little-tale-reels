#!/usr/bin/env python3
"""부모 노트 → Artifact HTML.

왜 스크립트인가 (2026-08-24 · ADR-0050):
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


STEPS = [
    {"n": "①", "key": "anger",
     "head": "내가 화났다는 걸 아이 탓으로 말하지 않아요",
     "lead": [
       "「너 때문에 화나잖아」와 「엄마가 지금 화가 났어」는 같은 상황을 말하지만 주어가 "
       "다릅니다. 앞 문장은 아이가 내 감정을 만들었다고 말하고, 뒤 문장은 내 감정을 내가 "
       "설명합니다. 아이가 받는 정보가 완전히 달라집니다.",
       "감정 코칭 연구에서 첫 번째로 나오는 요소는 아이를 다루는 기술이 아니라 부모가 자기 "
       "감정을 알아차리는지였습니다. 순서가 그렇게 돼 있어요."],
     "quote_en": "parents (a) said that they were aware of low intensity emotions "
                 "in themselves and in their children",
     "quote_ko": "감정 코칭을 하는 부모는 자기 안에서, 그리고 아이 안에서 세지 않은 감정까지 "
                 "알아차린다고 답했어요.",
     "src": "Gottman, Katz &amp; Hooven (1996) · p.244"},
    {"n": "②", "key": "cry",
     "head": "감정을 인정하고, 이름을 붙이게 도와요",
     "lead": [
       "아이가 울 때 부모가 가장 자주 하는 일은 울음을 빨리 멈추게 하는 것입니다. "
       "「울지 마」도, 「괜찮아, 별일 아니야」도, 「울어도 소용없어」도 목적이 같아요.",
       "감정 코칭의 세 번째와 네 번째 요소는 그 반대입니다. 아이가 느끼는 감정이 맞다고 "
       "인정하고, 아이가 그 감정을 말로 부를 수 있게 돕는 것. 「많이 속상했구나」 한 문장에 "
       "두 가지가 같이 들어 있습니다."],
     "quote_en": "(c) validated their child's emotion; (d) assisted the child in "
                 "verbally labeling the child's emotions",
     "quote_ko": "아이의 감정을 인정했고, 아이가 그 감정에 말로 이름을 붙이도록 도왔어요.",
     "src": "Gottman, Katz &amp; Hooven (1996) · p.244"},
    {"n": "③", "key": "fit",
     "head": "감정은 받아주되, 행동의 선은 그대로 둬요",
     "lead": [
       "②만 하면 「그럼 다 받아주라는 거냐」는 질문이 남습니다. 감정 코칭의 다섯 번째 요소가 "
       "그 답입니다. 아이와 함께 문제를 풀되 행동의 한계를 정하는 것이 같은 목록 안에 들어 "
       "있어요.",
       "그래서 이 단계의 문장들은 두 부분으로 돼 있습니다. 앞부분이 마음을 받고, 뒷부분이 "
       "선을 유지합니다. 「많이 갖고 싶었구나. 그래도 오늘은 안 돼」가 그 형태예요."],
     "quote_en": "(e) problem solved with the child, setting behavioral limits, "
                 "and discussing goals and strategies",
     "quote_ko": "아이와 함께 문제를 풀었고, 행동의 한계를 정했고, 목표와 방법을 같이 "
                 "이야기했어요.",
     "src": "Gottman, Katz &amp; Hooven (1996) · p.244"},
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

    return f"""<title>아이가 무너질 때 하는 말</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Gowun+Dodum&family=Jua&family=Quicksand:wght@400;500;600;700&display=swap">
<style>{CSS}</style>

<div class="wrap">
  <header class="mast">
    <span class="mast__name">리틀테일 부모 노트</span>
    <span class="mast__no">01</span>
    <span class="mast__date">2026년 8월</span>
  </header>

  <div class="hero">
    <h1>아이가 무너질 때<br><em>하는 말</em></h1>
    <p>울 때, 화가 났을 때, 떼를 쓸 때 — 부모가 실제로 자주 하는 말 15개를 골랐어요.
       그 말이 아이에게 어떻게 들리는지, 그리고 <b>앞으로는 뭐라고 말하면 좋을지</b>를
       연구와 함께 적어놨어요.</p>
  </div>

  <section>
    <p class="eyebrow">먼저 알아야 할 것</p>
    <h2>떼는 시작하자마자 가장 셉니다</h2>
    <p>떼를 쓰는 아이를 보면 점점 심해진다고 느끼기 쉬운데, 관찰 연구는 반대를 보고했습니다.
       화는 시작 직후에 가장 높고 그다음부터 내려갑니다. 뒤에 오는 건 화가 아니라 울음과
       안아달라는 요구예요.</p>
    <p>그리고 대부분 짧습니다. 가장 흔한 길이는 30초에서 1분 사이였고, 넷 중 셋은 5분 안에
       끝났습니다.</p>
    <div class="finding">
      <p class="finding__en">Modal tantrum durations were 0.5 to 1 minute; 75% of the tantrums
        lasted 5 minutes or less. Anger rises quickly, has its peak at or near the beginning
        of the tantrum, and declines thereafter.</p>
      <p class="finding__ko">가장 흔한 떼의 길이는 30초~1분이었고, 75%는 5분 이내에 끝났어요.
        화는 빠르게 올라 시작 지점에서 정점을 찍고 그 뒤로 내려가요.</p>
      <p class="finding__src">Potegal, Kosorok &amp; Davidson (2003) · 부모 보고 335명 · 18~60개월</p>
    </div>
  </section>

  <section>
    <p class="eyebrow">세 단계</p>
    <h2>세 단계는 감정 코칭 연구가<br>정의한 다섯 요소를 묶은 것입니다</h2>
    <p>1996년에 발표된 감정 코칭 연구는 부모의 태도를 다섯 가지 요소로 정의했습니다.
       아이가 5세일 때 시작해 8세까지 따라간 연구예요. 아래 세 단계가 그중 ⓐ, ⓒⓓ, ⓔ에
       해당합니다.</p>
    <div class="finding">
      <p class="finding__en">parents (a) said that they were aware of low intensity emotions in
        themselves and in their children; (b) viewed the child's negative emotion as an
        opportunity for intimacy or teaching; (c) validated their child's emotion;
        (d) assisted the child in verbally labeling the child's emotions; and (e) problem
        solved with the child, setting behavioral limits</p>
      <p class="finding__ko">감정 코칭을 하는 부모는 ⓐ자기 안과 아이 안의 약한 감정까지
        알아차리고 ⓑ아이의 부정적 감정을 가까워질 기회로 보고 ⓒ아이의 감정을 인정하고
        ⓓ아이가 그 감정에 말로 이름을 붙이도록 돕고 ⓔ행동의 한계를 정하면서 함께 문제를
        풀었어요.</p>
      <p class="finding__src">Gottman, Katz &amp; Hooven (1996) · 56가족 · 5세 → 8세 · p.244</p>
    </div>
  </section>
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
    <p class="colophon">인용한 문장은 모두 논문 원문에서 그대로 옮겼고 쪽수를 같이 적었습니다.<br>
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
