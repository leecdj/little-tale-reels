# -*- coding: utf-8 -*-
"""WHY? 릴스 생성기: 에피소드 스펙 -> 9:16 타임라인 HTML"""
import json

FONTS = '''
<link rel="stylesheet" href="fonts/x_fontsource-black-han-sans-5.3.0/index.css">
<link rel="stylesheet" href="fonts/x_fontsource-gaegu-5.3.0/700.css">
<style>
@font-face{font-family:P;font-weight:500;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Medium.otf)}
@font-face{font-family:P;font-weight:600;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-SemiBold.otf)}
@font-face{font-family:P;font-weight:700;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Bold.otf)}
@font-face{font-family:P;font-weight:800;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-ExtraBold.otf)}
@font-face{font-family:P;font-weight:900;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Black.otf)}
@font-face{font-family:Q;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Black.otf);unicode-range:U+0022,U+0027,U+2018-201D}
</style>'''

BASE_CSS = '''
*{box-sizing:border-box;margin:0;padding:0}
html,body{width:1080px;height:1920px;overflow:hidden;background:#000}
body{font-family:P,sans-serif;color:var(--ink);word-break:keep-all}
#stage{position:relative;width:1080px;height:1920px;overflow:hidden;background:var(--paper)}
.sc{position:absolute;inset:0;opacity:0;overflow:hidden}
.sc.paper{background:var(--paper)} .sc.ink{background:var(--ink);color:var(--paper)}
.sc.th{background:var(--th);color:var(--on-th)} .sc.th2{background:var(--th2);color:var(--ink)}
.safe{position:absolute;left:64px;right:64px;top:290px;bottom:330px;display:flex;flex-direction:column;justify-content:safe center}
.safe.tp{bottom:auto;display:block}
.d{font-family:Q,'Black Han Sans',P,sans-serif;font-weight:400;letter-spacing:-1px;line-height:1.1}
.hand{font-family:'Gaegu',P,sans-serif;font-weight:700}
.lead{font-size:52px;font-weight:900;color:var(--lead)}
.ink .lead{color:var(--lead-dark)}
.txt{font-size:58px;font-weight:700;line-height:1.4}
.bad{color:var(--bad)} .good{color:var(--good)}
.tag{position:absolute;left:64px;top:196px;z-index:50;display:inline-flex;gap:12px;align-items:center;background:var(--ink);color:var(--paper);padding:12px 24px 12px 22px;border-radius:999px;font-weight:800;font-size:30px;border:3px solid var(--paper)}
.tag b{font-family:'Black Han Sans';font-weight:400;font-size:32px;color:var(--tagc)}
.tag em{font-style:normal;background:var(--th);color:var(--on-th);border-radius:999px;padding:2px 12px;font-size:24px;font-weight:900}
.frame{border:6px solid var(--ink);border-radius:var(--r);overflow:hidden;background:#fff;position:relative}
.frame img{display:block;width:100%;height:100%;object-fit:cover}
.bub{position:absolute;color:var(--ink);background:#fff;border:5px solid var(--ink);border-radius:var(--rb);padding:16px 30px;font-weight:800;font-size:42px;box-shadow:6px 6px 0 var(--ink);z-index:5;white-space:nowrap}
.think{position:absolute;color:var(--ink);background:#FFFDF6;border:4px dashed var(--ink);border-radius:30px;padding:10px 26px;font-size:46px;z-index:5;white-space:nowrap;line-height:1.15}
.opt{display:flex;align-items:center;gap:26px;background:#fff;color:var(--ink);border:6px solid var(--ink);border-radius:var(--r);box-shadow:9px 9px 0 var(--ink);padding:28px 30px 28px 24px;margin-top:32px}
.opt i{font-style:normal;flex:none;width:84px;height:84px;border-radius:var(--rl);background:var(--ink);color:#fff;font-family:'Black Han Sans';font-size:52px;display:flex;align-items:center;justify-content:center}
.opt span{font-weight:800;font-size:48px;letter-spacing:-.5px;line-height:1.3}
.bar{display:grid;grid-template-columns:300px 1fr 180px;gap:20px;align-items:center;margin-top:44px}
.bar .lb{font-size:40px;font-weight:900;line-height:1.2}
.bar .tr{height:96px;border:6px solid var(--ink);border-radius:14px;background:#fff;overflow:hidden}
.bar .fl{height:100%;border-right:6px solid var(--ink)}
.bar .pc{font-family:'Black Han Sans';font-size:90px;text-align:right}
.badge{display:flex;flex-direction:column;align-items:center;justify-content:center;background:var(--good);color:#fff;border:6px solid var(--ink);box-shadow:9px 9px 0 var(--ink);border-radius:var(--rbadge);width:220px;height:230px}
.plq{background:var(--paper);color:var(--ink);border:6px solid var(--ink);box-shadow:16px 16px 0 var(--ink);border-radius:var(--r);padding:70px 56px;position:relative}
.stampbox{position:absolute;right:-10px;bottom:-190px;color:#D7261E;background:rgba(255,244,228,.95);text-align:center;z-index:4}
.scr .no{display:flex;align-items:center;gap:22px;background:#EFE3D2;border-radius:var(--r);padding:20px 26px;position:relative}
.scr .no>span,.scr .yes>span{flex:none;font-size:30px;font-weight:900;padding:10px 16px;border-radius:12px}
.scr .no>span{background:#CDBBA6;color:#fff}
.scr .no s{font-size:44px;font-weight:700;color:#9A8A7B;text-decoration:none;position:relative}
.scr .no s i{position:absolute;left:0;right:0;top:52%;height:6px;background:var(--bad);transform-origin:left}
.scr .yes{display:flex;align-items:center;gap:22px;background:#fff;border:6px solid var(--ink);box-shadow:10px 10px 0 var(--good);border-radius:var(--r);padding:22px 26px;margin-top:20px}
.scr .yes>span{background:var(--good);color:#fff}
.scr .yes b{font-size:54px;font-weight:900;line-height:1.3}
.cta{display:inline-block;background:var(--ink);color:#fff;border-radius:var(--rb);padding:18px 30px;font-weight:900;font-size:40px}
.chip{display:inline-block;font-family:'Black Han Sans';font-size:40px;padding:10px 30px 8px}

/* ---------- 모션 ---------- */
.a{animation-duration:.55s;animation-fill-mode:both;animation-delay:calc(var(--s) + var(--d,0s));animation-timing-function:cubic-bezier(.2,.9,.25,1.12)}
.fu{animation-name:fu} .pop{animation-name:pop} .su{animation-name:su;animation-duration:.75s}
.sl{animation-name:sl;animation-duration:.7s} .sr{animation-name:sr;animation-duration:.7s}
.stamp{animation-name:stamp;animation-duration:.42s;animation-timing-function:cubic-bezier(.3,1.4,.5,1)}
.grow{animation-name:grow;animation-duration:1s;animation-timing-function:cubic-bezier(.2,.8,.2,1);transform-origin:left}
.shrink{animation-name:shrink;animation-timing-function:linear;transform-origin:left}
.kb{animation-name:kb;animation-duration:var(--len);animation-timing-function:linear}
.shake{animation-name:shake;animation-duration:.4s}
.bob{animation:bob 1.8s ease-in-out infinite;animation-delay:calc(var(--s) + var(--d,0s))}
@keyframes fu{from{opacity:0;transform:translateY(46px)}to{opacity:1;transform:none}}
@keyframes pop{0%{opacity:0;transform:scale(.55)}70%{opacity:1;transform:scale(1.07)}100%{opacity:1;transform:scale(1)}}
@keyframes su{from{opacity:0;transform:translateY(160px)}to{opacity:1;transform:none}}
@keyframes sl{from{opacity:0;transform:translateX(-420px) rotate(-8deg)}to{opacity:1;transform:none}}
@keyframes sr{from{opacity:0;transform:translateX(420px) rotate(8deg)}to{opacity:1;transform:none}}
@keyframes stamp{0%{opacity:0;transform:scale(2.6)}100%{opacity:1;transform:scale(1)}}
@keyframes grow{from{transform:scaleX(0)}to{transform:scaleX(1)}}
@keyframes shrink{from{transform:scaleX(1)}to{transform:scaleX(0)}}
@keyframes kb{from{transform:scale(1.0)}to{transform:scale(1.1)}}
@keyframes shake{0%,100%{transform:none}20%{transform:translate(-10px,6px)}40%{transform:translate(9px,-6px)}60%{transform:translate(-6px,4px)}80%{transform:translate(4px,-2px)}}
@keyframes bob{0%,100%{transform:translateY(0)}50%{transform:translateY(-10px)}}

/* ---------- animatic ---------- */
.w{display:inline-block;animation:wIn .42s cubic-bezier(.2,.9,.25,1.15) both;animation-delay:calc(var(--s) + var(--d))}
.wp{display:inline-block;animation:wPop .5s cubic-bezier(.2,1.3,.4,1) both;animation-delay:calc(var(--s) + var(--d))}
@keyframes wIn{from{opacity:0;transform:translateY(.55em)}to{opacity:1;transform:none}}
@keyframes wPop{0%{opacity:0;transform:translateY(.3em) scale(.3) rotate(-6deg)}65%{opacity:1;transform:scale(1.15) rotate(2deg)}100%{opacity:1;transform:none}}
.cam1{width:100%;height:100%;animation:cam1 1.4s cubic-bezier(.3,.7,.2,1) both;animation-delay:calc(var(--s) + var(--d))}
@keyframes cam1{from{transform:scale(1.45)}to{transform:scale(1)}}
.toss{animation-name:toss;animation-duration:.8s;animation-timing-function:cubic-bezier(.2,1.2,.35,1)}
@keyframes toss{0%{opacity:0;transform:translateY(260px) rotate(9deg) scale(.85)}100%{opacity:1;transform:none}}
.punch{display:inline-block;animation-name:punch;animation-duration:.45s}
@keyframes punch{0%{transform:scale(1)}40%{transform:scale(1.22)}100%{transform:scale(1)}}
.dim{animation-name:dim;animation-duration:.4s} @keyframes dim{to{opacity:.3;transform:scale(.95)}}
.win{animation-name:win;animation-duration:.5s} @keyframes win{0%{transform:none}50%{transform:scale(1.08)}100%{transform:scale(1.05);filter:drop-shadow(0 0 26px var(--glow))}}
.wipe{position:absolute;top:-10%;left:-15%;width:130%;height:120%;z-index:45;animation:wipe .52s cubic-bezier(.65,0,.35,1) both;animation-delay:var(--s);transform:translateX(-120%) skewX(-14deg)}
@keyframes wipe{0%{transform:translateX(-120%) skewX(-14deg)}100%{transform:translateX(120%) skewX(-14deg)}}
.flash{position:absolute;inset:0;background:#fff;z-index:44;pointer-events:none;animation:flash .3s ease-out both;animation-delay:var(--s);opacity:0}
@keyframes flash{0%{opacity:0}25%{opacity:.7}100%{opacity:0}}
.burst{position:absolute;width:0;height:0;z-index:9}
.burst b{position:absolute;left:0;top:-7px;width:190px;height:14px;transform-origin:0 50%}
.burst b i{display:block;width:70px;height:14px;border-radius:9px;background:var(--rayc,#FFD233);animation:ray .5s ease-out both;animation-delay:calc(var(--s) + var(--d))}
@keyframes ray{0%{opacity:0;transform:translateX(40px) scaleX(.2)}20%{opacity:1}100%{opacity:0;transform:translateX(170px) scaleX(1)}}
.deco{position:absolute;z-index:0;animation:flo var(--fd) ease-in-out infinite alternate;animation-delay:calc(var(--s) * -1)}
@keyframes flo{from{transform:translateY(-18px) rotate(-10deg)}to{transform:translateY(18px) rotate(12deg)}}
.safe{z-index:2}
#prog{position:absolute;left:64px;right:64px;top:160px;height:10px;display:flex;gap:8px;z-index:50}
#prog span{flex:1;border-radius:9px;background:rgba(140,124,109,.35);overflow:hidden}
#prog span i{display:block;height:100%;width:0;background:var(--th)}

.tap{animation-name:tap;animation-duration:.5s} @keyframes tap{0%{transform:scale(1)}35%{transform:scale(.9)}100%{transform:scale(1.04)}}
.ring{width:40px;height:40px;border-radius:50%;border:8px solid #fff;animation-name:ring;animation-duration:.7s;animation-timing-function:ease-out;opacity:0;z-index:20}
@keyframes ring{0%{opacity:1;transform:scale(.3)}100%{opacity:0;transform:scale(5)}}

.iris{position:absolute;inset:0;z-index:45;clip-path:circle(0% at 50% 50%);animation:iris .56s cubic-bezier(.6,0,.4,1) both;animation-delay:var(--s)}
@keyframes iris{0%{clip-path:circle(0% at 50% 55%)}48%{clip-path:circle(80% at 50% 55%)}52%{clip-path:circle(80% at 50% 55%)}100%{clip-path:circle(0% at 50% 45%)}}
.bar3{position:absolute;top:0;height:100%;width:34%;z-index:45;transform:translateY(105%);animation:bar3 .5s cubic-bezier(.6,0,.4,1) both;animation-delay:var(--s)}
@keyframes bar3{0%{transform:translateY(105%)}35%,65%{transform:none}100%{transform:translateY(-105%)}}
.zoomt{position:absolute;left:50%;top:50%;width:260px;height:260px;margin:-130px 0 0 -130px;z-index:45;border-radius:40px;transform:scale(0) rotate(0);animation:zoomt .52s cubic-bezier(.6,0,.4,1) both;animation-delay:var(--s)}
@keyframes zoomt{0%{transform:scale(0) rotate(-40deg)}45%,55%{transform:scale(12) rotate(0)}100%{transform:scale(0) rotate(40deg)}}
.bobw{animation:bob 1.8s ease-in-out infinite;animation-delay:calc(var(--s) + var(--d,0s))}
'''

JS = '''
<script>
document.querySelectorAll('.ww').forEach(el=>{let i=0;const d0=+el.dataset.d0,st=+(el.dataset.step||0.06),k=el.dataset.k==='p'?'wp':'w';
  const walk=n=>{[...n.childNodes].forEach(c=>{if(c.nodeType===3){const f=document.createDocumentFragment();
    c.textContent.split(/(\s+)/).forEach(tok=>{if(!tok)return;if(/^\s+$/.test(tok)){f.appendChild(document.createTextNode(tok));return;}
      const sp=document.createElement('span');sp.className=k;sp.style.setProperty('--d',(d0+i*st).toFixed(3)+'s');sp.textContent=tok;i++;f.appendChild(sp);});
    c.replaceWith(f);}else if(c.nodeType===1&&(c.classList.contains('hl')||c.classList.contains('nw')||c.style.background)){c.classList.add(k);c.style.display='inline-block';c.style.setProperty('--d',(d0+i*st).toFixed(3)+'s');i++;}else if(c.nodeType===1&&c.tagName!=='BR')walk(c);});};walk(el);});
const SC=[...document.querySelectorAll('.sc')];
const PG=[...document.querySelectorAll('#prog i')];
const CN=[...document.querySelectorAll('[data-cnt]')];
function ease(x){return 1-Math.pow(1-x,3)}
function setTime(t){
  document.getAnimations().forEach(a=>{a.pause();a.currentTime=t*1000;});
  SC.forEach(el=>{const s=+el.dataset.s,e=+el.dataset.e;
    const on=(t>=s&&t<e);
    el.style.opacity=on?1:0; el.style.visibility=on?'visible':'hidden';});
  SC.forEach((el,i)=>{const s=+el.dataset.s,e=+el.dataset.e;PG[i].style.width=Math.max(0,Math.min(1,(t-s)/(e-s)))*100+'%';});
  CN.forEach(el=>{const [f,to,t0,dur]=el.dataset.cnt.split(',').map(Number);
    const x=Math.max(0,Math.min(1,(t-t0)/dur));el.textContent=Math.round(f+(to-f)*ease(x))+(el.dataset.suf||'');});
}
window.setTime=setTime; setTime(0);
</script>'''


def A(cls, d, inner, style='', tag='div'):
    return f'<{tag} class="a {cls}" style="--d:{d}s;{style}">{inner}</{tag}>'


def W(html, d0, step=0.06, cls='', style='', pop=False):
    # 단어별로 날아오지 않음. 씬 시작 0.5초 이내 문장은 처음부터 보이고, 이후 문장은 한 덩어리로 부드럽게 등장
    if d0 <= 0.5:
        return f'<div class="{cls}" style="{style}">{html}</div>'
    return f'<div class="a fu {cls}" style="--d:{d0}s;{style}">{html}</div>'


def cnt(frm, to, t0, dur, suf='%', cls='', style=''):
    return f'<span class="{cls}" style="{style}" data-cnt="{frm},{to},{t0:.3f},{dur}" data-suf="{suf}">{frm}{suf}</span>'


def punch(inner, d):
    return f'<span class="a punch" style="--d:{d}s">{inner}</span>'


def burst(x, y, d, color='#FFD233', n=12):
    rays = ''.join(f'<b style="transform:rotate({k*360/n}deg)"><i></i></b>' for k in range(n))
    return f'<div class="burst" style="left:{x}px;top:{y}px;--d:{d}s;--rayc:{color}">{rays}</div>'


def bubble(inner, d, pos, cls='bub', bg='', origin='left bottom'):
    return (f'<div class="a pop" style="--d:{d}s;position:absolute;{pos};z-index:6;transform-origin:{origin}">'
            f'<div class="bobw" style="--d:{d+0.6}s"><div class="{cls}" style="position:relative;{bg}">{inner}</div></div></div>')


def scene_img(src, pos, focus, d, h):
    return (f'<div class="a toss" style="--d:{d}s"><div class="frame" style="height:{h}px">'
            f'<div class="cam1" style="--d:{d}s;transform-origin:{focus}"><img class="a kb" src="{src}" style="--d:0s;object-position:{pos};transform-origin:{focus}"></div></div></div>')


# ---------------- 공통 씬 ----------------
def sc_context(s, L, c):
    return 'paper', f"""
<div class="safe">
  {W(c['lead'], 0.1, 0.08, 'lead')}
  {W(c['l1'], 0.4, 0.07, 'txt', 'margin-top:22px')}
  {W(c['key'], 1.2, 0.12, 'd', f"font-size:{c.get('ks',124)}px;margin-top:22px", pop=True)}
  {W(c['l2'], 2.0, 0.07, 'txt', 'margin-top:40px')}
  <div style="position:relative;margin-top:96px">
    {scene_img(c['img'], c['pos'], c.get('focus','70% 30%'), 2.7, 600)}
    {bubble(c['bub'], 3.4, 'right:-20px;top:-56px', bg='background:var(--bubbg)', origin='right bottom')}
    {bubble(c['think'], 4.0, 'left:-20px;bottom:24px', cls='think hand', origin='left')}
  </div>
</div>"""


def sc_super(s, L, c):
    if c.get('static'):
        nums = f'<div class="a stamp d bad" style="--d:2.7s;font-size:170px;line-height:1;margin-top:26px;transform-origin:left">{c["static"]}</div>' + burst(300, 1300, 2.75, 'var(--bad)')
    else:
        f, t = c['from'], c['to']
        nums = f"""<div class="a fu" style="--d:2.5s;display:flex;align-items:center;gap:30px;margin-top:26px">
      <div class="d bad" style="font-size:200px;line-height:1">{f}%</div>
      <div class="d" style="font-size:90px;color:#6E6259">→</div>
      <div class="d good" style="font-size:200px;line-height:1">{punch(cnt(f, t, s+2.8, 1.1), 3.9)}</div></div>"""
    return 'ink', f"""
<div class="safe">
  {W('그런데,', 0.05, 0.1, 'lead', 'font-size:56px', pop=True)}
  {W(c['l1'], 0.35, 0.06, 'txt', 'margin-top:18px')}
  {W(c['key'], 0.9, 0.1, 'd', 'font-size:122px;margin-top:26px', pop=True)}
  <div class="a grow" style="--d:1.9s;height:5px;background:#3A322C;margin:54px 0 46px"></div>
  {W(c['l2'], 2.0, 0.06, 'txt')}
  {nums}
  {W(c['tease'], L-1.5, 0.1, '', 'margin-top:54px;font-size:60px;font-weight:900;color:var(--lead-dark)', pop=True)}
</div>"""


def sc_quiz(s, L, c):
    ans = c.get('ans', 'C')
    opts = ''.join(A('sl', 1.0+i*0.3, A('dim' if k != ans else 'win', L-1.1, f'<div class="opt"><i>{k}</i><span>{v}</span></div>'))
                   for i, (k, v) in enumerate(c['opts']))
    return c.get('bg', 'th2'), f"""
<div class="safe">
  <div class="a pop" style="--d:0s;transform-origin:left"><span class="chip qchip">QUIZ</span></div>
  {W(c['q'], 0.25, 0.08, 'd', 'font-size:112px;margin-top:30px', pop=True)}
  <div style="margin-top:30px">{opts}</div>
  <div class="a fu" style="--d:2.0s;margin-top:50px;font-size:44px;font-weight:900">3초 안에 골라 보세요!</div>
  <div class="a fu" style="--d:2.0s;margin-top:18px;height:22px;border:5px solid var(--ink);border-radius:999px;overflow:hidden;background:#fff">
    <div class="a shrink" style="--d:2.2s;animation-duration:{L-3.3}s;height:100%;background:var(--ink)"></div></div>
</div>"""


def answer_head(c):
    return f"""<div style="display:flex;align-items:center;gap:34px;position:relative">
    <div class="a stamp" style="--d:0.15s;flex:none;transform-origin:center"><div class="badge" style="transform:rotate(-6deg)"><div style="font-weight:900;font-size:32px">정답</div><div class="d" style="font-size:118px;line-height:.95">{c['ans']}</div></div></div>
    {burst(110, 115, 0.3, 'var(--good)')}
    {W(c['head'], 0, 0.08, 'd', f"font-size:{c.get('hs',84)}px;line-height:1.15")}</div>"""


def sc_bars(s, L, c):
    rows = ''
    for i, (lb, v, cl) in enumerate(c['bars']):
        d = 1.5 + i*0.35
        col = {'bad': 'var(--bad)', 'good': 'var(--good)', 'mid': '#B9A898'}[cl]
        rows += f"""<div class="a fu bar" style="--d:{d-0.2}s"><div class="lb">{lb}</div>
      <div class="tr"><div class="fl a grow" style="--d:{d}s;width:{v}%;background:{col}"></div></div>
      <div class="pc {cl if cl!='mid' else ''}">{punch(cnt(0, v, s+d, 1.0), d+1.0)}</div></div>"""
    return 'paper', f"""
<div class="safe">
  {answer_head(c)}
  <div class="a fu" style="--d:1.2s;margin-top:60px;font-size:40px;font-weight:800;color:#6E6259">{c['sub']}</div>
  {rows}
  {W(c['note'], 2.9 if len(c['bars'])>2 else 2.6, 0.07, 'txt', 'margin-top:56px;font-size:52px')}
  <div class="a fu" style="--d:3.4s;margin-top:26px;font-size:30px;font-weight:700;color:var(--muted)">{c['exp']}</div>
</div>"""


def sc_compare(s, L, c):
    cols = ''
    for i, col in enumerate(c['cols']):
        rows = ''.join(f'<div class="a fu" style="--d:{1.5+i*0.5+j*0.35}s;padding:24px 28px;border-top:4px dashed #E6D8C4;{"background:#FFF7EC;font-size:38px;font-weight:900" if j==2 else "font-size:44px;font-weight:700"};line-height:1.35">{r}</div>' for j, r in enumerate(col['rows']))
        cols += f"""<div class="a {'sl' if i==0 else 'sr'}" style="--d:{1.1+i*0.25}s"><div style="background:#fff;border:6px solid {col['c']};border-radius:var(--r);overflow:hidden">
      <div style="background:{col['c']};color:#fff;font-weight:900;font-size:40px;padding:22px 28px">{col['h']}</div>{rows}</div></div>"""
    return 'paper', f"""
<div class="safe">
  {answer_head(c)}
  <div style="display:grid;grid-template-columns:1fr 1fr;gap:26px;margin-top:66px">{cols}</div>
</div>"""


def sc_twist(s, L, c):
    a, b = c['a'], c['b']
    arrow = '<div class="a pop d" style="--d:2.0s;font-size:80px;color:#6E6259;padding-bottom:90px">→</div>' if c.get('arrow') else ''
    num = lambda n, d: f"""<div class="a stamp" style="--d:{d-0.1}s;text-align:center"><div class="d {n[2]}" style="font-size:196px;line-height:1">{punch(cnt(n[3] if len(n)>3 else 0, n[0], s+d, 1.0), d+1.0)}</div>
      <div style="font-size:38px;font-weight:800;margin-top:16px;color:#D9CCBC">{n[1]}</div></div>"""
    return 'ink', f"""
<div class="safe">
  <div class="a pop" style="--d:0s;transform-origin:left"><span class="chip tchip">{c['chip']}</span></div>
  {W(c['head'], 0.3, 0.09, 'd', 'font-size:112px;margin-top:34px', pop=True)}
  {W(c['l'], 0.9, 0.06, 'txt', 'margin-top:34px') if c.get('l') else ''}
  <div style="display:flex;align-items:flex-end;justify-content:space-between;margin-top:70px">
    {num(a,1.5)}{arrow}{num(b,2.3)}</div>
  <div class="a grow" style="--d:3.1s;height:5px;background:#3A322C;margin:70px 0 50px"></div>
  {W(c['line'], 3.3, 0.08, '', 'font-size:58px;font-weight:800;line-height:1.4')}
</div>"""


def sc_facts(s, L, c):
    facts = ''.join(f"""<div class="a toss" style="--d:{1.1+i*1.2}s;margin-top:{60 if i==0 else 34}px;background:#2A231F;border-radius:var(--r);padding:40px 44px">
      <div style="font-size:40px;font-weight:900;color:{f['c']}">{f['k']}</div>
      {W(f['v'], 1.4+i*1.2, 0.06, '', 'font-size:54px;font-weight:600;line-height:1.45;margin-top:12px;color:#E9DED0')}</div>""" for i, f in enumerate(c['facts']))
    return 'ink', f"""
<div class="safe">
  <div class="a pop" style="--d:0s;transform-origin:left"><span class="chip tchip">{c['chip']}</span></div>
  {W(c['head'], 0.3, 0.09, 'd', 'font-size:100px;margin-top:34px', pop=True)}
  {facts}
</div>"""


def sc_verdict(s, L, c):
    return 'th', f"""
<div class="safe">
  <div class="a toss" style="--d:0.1s"><div class="a shake" style="--d:1.35s">
    <div class="plq">
      <div style="position:absolute;top:-34px;left:46px"><span class="chip vchip">오늘의 명제</span></div>
      {W(c['stmt'], 0.45, 0.1, 'd', 'font-size:118px;line-height:1.15')}
      <div class="stampbox a stamp" style="--d:1.2s">{c['stamp']}</div>
      {burst(760, 330, 1.3, '#fff', 14)}
    </div></div></div>
  {W(c['line'], 2.0, 0.08, '', 'margin-top:260px;font-size:62px;font-weight:900;line-height:1.4;color:var(--on-th)', pop=True)}
</div>
<div class="flash" style="--s:{s+1.3:.3f}s"></div>"""


def sc_script(s, L, c):
    return 'paper', f"""
<div class="safe">
  {W(c['head'], 0.1, 0.1, 'd', 'font-size:96px', pop=True)}
  <div class="scr" style="margin-top:40px">
    <div class="a fu no" style="--d:0.6s"><span>이 말 대신</span><s>{c['no']}<i class="a grow" style="--d:1.0s;animation-duration:.45s"></i></s></div>
    <div class="a pop yes" style="--d:1.4s;transform-origin:left"><span>이 한마디</span><b>{c['yes']}</b></div>
  </div>
  <div style="position:relative;margin-top:96px">
    {scene_img(c['img'], c['pos'], c.get('focus','50% 40%'), 2.3, 480)}
    {bubble(c['bl'], 2.9, 'left:-20px;top:-56px')}
    {bubble(c['br'], 3.3, 'right:-20px;top:-56px', bg='background:var(--bubbg)', origin='right bottom')}
  </div>
</div>"""


ICON_SAVE = '<svg width="70" height="70" viewBox="0 0 24 24"><path d="M6 3h12v18l-6-4.5L6 21z" fill="currentColor"/></svg>'
ICON_SHARE = '<svg width="70" height="70" viewBox="0 0 24 24"><path d="M3 11l18-8-8 18-2-8z" fill="currentColor"/></svg>'
ICON_FOLLOW = '<svg width="70" height="70" viewBox="0 0 24 24"><circle cx="10" cy="8" r="4.2" fill="currentColor"/><path d="M2 21c0-4.4 3.6-7 8-7s8 2.6 8 7z" fill="currentColor"/><path d="M19 6v6M16 9h6" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"/></svg>'


def sc_cta(s, L, c):
    btn = lambda icon, lab, d, hot=False, tp=None: f"""<div class="a pop" style="--d:{d}s;flex:1"><div class="{'a tap' if hot else ''}" style="--d:{tp if tp else d+0.9}s;background:{'var(--ink)' if hot else '#fff'};color:{'#fff' if hot else 'var(--ink)'};border:6px solid var(--ink);border-radius:var(--r);box-shadow:9px 9px 0 var(--ink);padding:30px 0 26px;text-align:center">
      {icon}<div style="font-weight:900;font-size:44px;margin-top:10px">{lab}</div></div></div>"""
    return 'th', f"""
<div class="safe">
  <div style="font-size:52px;font-weight:900;color:var(--on-th);opacity:.85">도움이 됐다면,</div>
  <div class="d" style="font-size:124px;line-height:1.1;margin-top:18px;color:var(--on-th)">저장해 두고<br>필요할 때 꺼내 봐요</div>
  <div style="display:flex;gap:26px;margin-top:70px">
    {btn(ICON_SAVE, '저장', 0.4, True)}{btn(ICON_SHARE, '공유', 0.6)}{btn(ICON_FOLLOW, '팔로우', 0.8, True, 2.1)}
  </div>
  <div class="a fu" style="--d:1.2s;margin-top:56px;font-family:'Black Han Sans';font-size:76px;color:var(--on-th)">@littletale.kids</div>
  <div class="a su" style="--d:1.7s;margin-top:44px;background:var(--paper);color:var(--ink);border:6px solid var(--ink);border-radius:var(--r);padding:34px 40px">
    <div style="font-size:36px;font-weight:900;color:var(--lead)">다음 WHY? #{c['next_no']:02d}</div>
    <div style="font-size:54px;font-weight:900;line-height:1.35;margin-top:10px">{c['next']}</div></div>
</div>
<div class="a ring" style="--d:1.25s;position:absolute;left:150px;top:940px"></div><div class="a ring" style="--d:2.05s;position:absolute;left:840px;top:940px"></div>"""


SCENES = {'context': sc_context, 'super': sc_super, 'quiz': sc_quiz, 'bars': sc_bars, 'compare': sc_compare,
          'twist': sc_twist, 'facts': sc_facts, 'verdict': sc_verdict, 'script': sc_script, 'cta': sc_cta}

DECO_POS = [(40, 1560, 70), (930, 1640, 90), (820, 1500, 46), (120, 1760, 54), (960, 360, 40), (560, 1800, 60)]


def deco(bg, s):
    col = {'paper': 'var(--th)', 'ink': 'var(--th2)', 'th': '#fff', 'th2': 'var(--th)'}[bg]
    out = ''
    for k, (x, y, z) in enumerate(DECO_POS):
        shape = ['border-radius:50%;border:8px solid ' + col, 'border-radius:14px;background:' + col,
                 'clip-path:polygon(50% 0,61% 38%,100% 38%,68% 60%,79% 100%,50% 76%,21% 100%,32% 60%,0 38%,39% 38%);background:' + col][k % 3]
        out += f'<div class="deco" style="left:{x}px;top:{y}px;width:{z}px;height:{z}px;opacity:.4;--fd:{2.2+k*0.37:.2f}s;{shape}"></div>'
    return out


SFX = {
  'context': [(3.4,'pop'),(4.0,'pop')],
  'super': [(0.9,'swish')],
  'quiz': [(1.0,'pop'),(1.3,'pop'),(1.6,'pop')],
  'bars': [(0.15,'stamp'),(0.3,'ding'),(1.5,'rise')],
  'compare': [(0.15,'stamp'),(0.3,'ding'),(1.1,'swish'),(1.35,'swish')],
  'twist': [(1.4,'stamp'),(2.2,'stamp')],
  'facts': [(1.1,'swish'),(2.3,'swish')],
  'verdict': [(1.2,'thud')],
  'script': [(1.0,'scratch'),(1.4,'ding'),(2.9,'pop'),(3.3,'pop')],
  'cta': [(1.25,'click'),(2.05,'dingdong')],
}


def build(ep):
    t = 0.0
    events = []
    parts, wipes = [], []
    seq = ep['scenes']
    colors = ['var(--th)', 'var(--th2)', 'var(--ink)']
    for idx, (kind, L, c) in enumerate(seq):
        if kind == 'hook':
            bg, html = ep['hook'](t, L, c)
            events += [(t + x, k) for x, k in ep.get('hook_sfx', [])]
        else:
            events += [(t + x, k) for x, k in SFX.get(kind, [])]
            if kind == 'super':
                events.append((t + (2.7 if c.get('static') else 3.9), 'stamp' if c.get('static') else 'pop'))
            if kind == 'quiz':
                events += [(t + x/2, 'tick') for x in range(5, int((L-1.1)*2))] + [(t + L-1.1, 'ding')]
            bg, html = SCENES[kind](t, L, c)
        parts.append(f'<section class="sc {bg}" data-s="{t:.3f}" data-e="{t+L:.3f}" style="--s:{t:.3f}s;--len:{L}s">{deco(bg, t)}{html}</section>')
        if idx > 0:
            kind_t = ['wipe', 'iris', 'bars', 'zoom'][(idx - 1) % 4]
            c1, c2 = colors[idx % 3], colors[(idx + 1) % 3]
            if kind_t == 'wipe':
                events.append((t - 0.2, 'tr_wipe'))
                wipes.append(f'<div class="wipe" style="--s:{t-0.26:.3f}s;background:{c1}"></div>')
                wipes.append(f'<div class="wipe" style="--s:{t-0.2:.3f}s;background:{c2}"></div>')
            elif kind_t == 'iris':
                events.append((t - 0.26, 'tr_iris'))
                wipes.append(f'<div class="iris" style="--s:{t-0.28:.3f}s;background:var(--th)"></div>')
            elif kind_t == 'bars':
                events.append((t - 0.28, 'tr_bars'))
                for k in range(3):
                    wipes.append(f'<div class="bar3" style="--s:{t-0.3+k*0.05:.3f}s;left:{k*33}%;background:{[c1,c2,c1][k]}"></div>')
            else:
                events.append((t - 0.24, 'tr_zoom'))
                wipes.append(f'<div class="zoomt" style="--s:{t-0.26:.3f}s;background:var(--th2)"></div>')
        t += L
    tag = f'<div class="tag">육아 미스터리 <b>WHY?</b> <em>#{ep["no"]:02d}</em></div>'
    prog = '<div id="prog">' + '<span><i></i></span>' * len(seq) + '</div>'
    html = f"""<!doctype html><html lang="ko"><head><meta charset="utf-8">{FONTS}
<style>:root{{{ep['vars']}--glow:rgba(255,255,255,.9);}}{BASE_CSS}{ep['css']}</style></head><body>
<div id="stage">{''.join(parts)}{''.join(wipes)}{prog}{tag}</div>{JS}</body></html>"""
    return html, t, events
