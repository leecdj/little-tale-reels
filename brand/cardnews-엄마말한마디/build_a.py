# -*- coding: utf-8 -*-
"""「엄마 말 한 마디」 A안 — 풀블리드 컬러 (흰 시트 없음)
사용: python3 build_a.py  →  ep1~ep5/cards.html  →  python3 render_cards.py ep1"""
import os, shutil
import build as D   # 에피소드 데이터 재사용

IMG = D.IMG

# 편별 배경색 + 본문색 (노랑 형광펜 · 잉크 · ✕색은 전 편 공통 = 브랜드 실)
PAL = {
    1: dict(bg='#F7DCC6', body='#8A6A54', soft='#C1A184'),
    2: dict(bg='#DCE7D5', body='#5F7358', soft='#9DB294'),
    3: dict(bg='#E1DCF1', body='#6A6189', soft='#A69EC4'),
    4: dict(bg='#D8E4F1', body='#586E86', soft='#93A9BE'),
    5: dict(bg='#F6D9DE', body='#8A5D68', soft='#C39BA5'),
}
INK, HL, XC = '#2B211C', '#F2B705', '#B5453A'

HEAD = """<!doctype html><html lang="ko"><head><meta charset="utf-8"><title>엄마 말 한 마디 #{no:02d}</title>
<link rel="stylesheet" href="fonts/x_fontsource-gaegu-5.3.0/700.css">
<style>
@font-face{{font-family:P;font-weight:400;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Regular.otf)}}
@font-face{{font-family:P;font-weight:500;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Medium.otf)}}
@font-face{{font-family:P;font-weight:600;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-SemiBold.otf)}}
@font-face{{font-family:P;font-weight:700;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Bold.otf)}}
@font-face{{font-family:P;font-weight:800;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-ExtraBold.otf)}}
@font-face{{font-family:P;font-weight:900;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Black.otf)}}
:root{{--bg:{bg};--ink:{ink};--body:{body};--soft:{soft};--hl:{hl};--x:{xc}}}
*{{box-sizing:border-box;margin:0;padding:0}}
body{{background:#5A5A5A;font-family:P,sans-serif;color:var(--ink);word-break:keep-all}}
.card{{width:1080px;height:1350px;position:relative;overflow:hidden;margin:0 0 40px;background:var(--bg)}}
.pad{{position:absolute;left:84px;right:84px;top:76px;bottom:76px}}
.tag{{display:inline-block;background:var(--ink);color:var(--bg);font-size:26px;font-weight:800;padding:12px 26px;border-radius:999px;letter-spacing:-.3px}}
.pg{{position:absolute;right:0;top:12px;font-size:26px;font-weight:800;color:var(--soft)}}
.h1{{font-weight:900;line-height:1.16;letter-spacing:-3px}}
.h2{{font-weight:900;font-size:66px;line-height:1.22;letter-spacing:-2px}}
.hl,.mark{{background:var(--hl);padding:0 10px;border-radius:4px;box-decoration-break:clone;-webkit-box-decoration-break:clone}}
.hand{{font-family:'Gaegu',P,sans-serif;font-weight:700}}
.t{{font-size:38px;font-weight:500;color:var(--body);line-height:1.72}}
.t b{{font-weight:800;color:var(--ink)}}
.sub{{font-size:40px;font-weight:600;color:var(--body);line-height:1.55}}
.ph{{position:absolute;left:0;right:0;bottom:0;height:640px}}
.ph img{{width:100%;height:100%;object-fit:cover;display:block}}
.ph:after{{content:'';position:absolute;left:0;right:0;top:0;height:170px;background:linear-gradient(var(--bg),rgba(0,0,0,0))}}
.orb{{position:absolute;right:-120px;bottom:120px;width:620px;height:620px;border-radius:50%;background:rgba(43,33,28,.05)}}
.qwrap{{position:absolute;left:0;right:0;bottom:104px;display:flex;flex-direction:column}}
.bub{{max-width:88%;background:#FFFEFB;border-radius:36px;padding:20px 30px;font-size:42px;font-weight:800;color:var(--ink);margin-top:16px;line-height:1.3;letter-spacing:-1.5px}}
.bub.l{{align-self:flex-start;border-bottom-left-radius:12px}}
.bub.r{{align-self:flex-end;border-bottom-right-radius:12px;text-align:right}}
.num{{font-size:120px;font-weight:900;color:var(--soft);line-height:1}}
.x{{font-size:64px;font-weight:900;color:var(--x);line-height:1.3;letter-spacing:-2px}}
.subx{{font-size:33px;font-weight:700;color:var(--x);opacity:.6;margin-top:14px}}
.arw{{font-size:46px;color:var(--soft);margin:30px 0}}
.o{{font-size:60px;font-weight:900;line-height:1.4;letter-spacing:-2px}}
.o span{{background:var(--hl);padding:2px 8px;box-decoration-break:clone;-webkit-box-decoration-break:clone}}
.sm{{font-size:36px;font-weight:800;color:var(--ink);line-height:1.5}}
.q{{font-size:44px;font-weight:800;color:var(--ink);line-height:1.85}}
.pill{{display:inline-block;background:var(--ink);color:var(--bg);font-size:30px;font-weight:800;padding:14px 32px;border-radius:999px}}
.row{{display:flex;align-items:flex-start;gap:24px;padding:22px 0;border-top:2px solid rgba(43,33,28,.12)}}
.row:last-child{{border-bottom:2px solid rgba(43,33,28,.12)}}
.row .n{{flex:none;font-size:34px;font-weight:900;color:var(--soft);width:44px;line-height:1.35}}
.row .a{{font-size:28px;font-weight:600;color:var(--soft);text-decoration:line-through;text-decoration-thickness:3px}}
.row .b{{font-size:38px;font-weight:800;color:var(--ink);margin-top:4px;line-height:1.35}}
.foot{{position:absolute;left:0;right:0;bottom:0;text-align:center;font-size:24px;font-weight:700;color:var(--soft);letter-spacing:.5px}}
.nxt{{position:absolute;right:0;bottom:-8px;width:104px;height:50px;border-radius:999px;background:var(--ink);color:var(--bg);display:flex;align-items:center;justify-content:center;font-size:30px;font-weight:900}}
/* CTA */
.dark{{background:var(--ink)}}
.dark .tag{{background:var(--bg);color:var(--ink)}}
.dark .pg{{color:rgba(255,255,255,.4)}}
.btn{{display:flex;align-items:center;gap:26px;width:100%;border-radius:30px;padding:26px 34px;margin-top:20px;text-align:left}}
.btn .ic{{flex:none;width:96px;height:96px;border-radius:26px;display:flex;align-items:center;justify-content:center}}
.btn .lb{{font-size:46px;font-weight:900;line-height:1.1}}
.btn .wy{{font-size:28px;font-weight:600;margin-top:8px;line-height:1.35;opacity:.75}}
</style></head><body>
"""

ICON_SAVE = '<svg width="56" height="56" viewBox="0 0 24 24"><path d="M6 3h12v18l-6-4.5L6 21z" fill="currentColor"/></svg>'
ICON_SHARE = '<svg width="56" height="56" viewBox="0 0 24 24"><path d="M3 11l18-8-8 18-2-8z" fill="currentColor"/></svg>'
ICON_FOLLOW = '<svg width="56" height="56" viewBox="0 0 24 24"><circle cx="10" cy="8" r="4.2" fill="currentColor"/><path d="M2 21c0-4.4 3.6-7 8-7s8 2.6 8 7z" fill="currentColor"/><path d="M19 6v6M16 9h6" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"/></svg>'


def head(ep, i, n, foot=True, nxt=True):
    pg = '' if i == 1 else f'<div class="pg">{i:02d} / {n:02d}</div>'
    return (f'<div class="tag">엄마 말 한 마디 #{ep["no"]:02d}</div>{pg}',
            ('<div class="foot">@littletale.kids</div>' if foot else '') +
            ('<div class="nxt">→</div>' if nxt else ''))


def card(ep, i, n, inner, foot=True, nxt=True, dark=False):
    h, f = head(ep, i, n, foot, nxt)
    return f'<section class="card{" dark" if dark else ""}" id="c{i}"><div class="pad">{h}{inner}{f}</div></section>'


def cover(ep, n):
    inner = f"""
  <div class="h1" style="margin-top:44px;font-size:{ep.get('ts2',96)}px">{ep['title']}</div>
  <div class="sub" style="margin-top:30px">{ep['sub']}</div>"""
    if ep.get('notext_cover'):
        lines = ''.join(f'<div class="bub {"r" if k%2 else "l"}">“{x}”</div>' for k, x in enumerate(ep['bad_all']))
        return ('<section class="card" id="c1"><div class="orb"></div><div class="pad">'
                + f'<div class="tag">엄마 말 한 마디 #{ep["no"]:02d}</div>{inner}'
                + f'<div class="qwrap">{lines}</div>'
                + '<div class="nxt">→</div></div></section>')
    return f'<section class="card" id="c1"><div class="ph"><img src="img/cover.png" style="object-position:{ep["pos"]}"></div><div class="pad">' \
           + f'<div class="tag">엄마 말 한 마디 #{ep["no"]:02d}</div>{inner}' \
           + '<div class="nxt">→</div></div></section>'


def intro(ep, n):
    qs = '<br>'.join(f'“{x}”' for x in ep['bad_all'])
    return card(ep, 2, n, f"""
  <div style="position:absolute;left:0;right:0;top:110px;bottom:40px;display:flex;flex-direction:column;justify-content:center">
    <div class="t" style="font-size:40px">{ep['intro_sit']}</div>
    <div class="h2" style="margin-top:36px">이때 엄마 입에서<br>나오는 말.</div>
    <div class="q" style="margin-top:34px">{qs}</div>
    <div class="t" style="margin-top:40px">{ep['intro_why']}</div>
    <div style="margin-top:44px"><span class="pill">바꾸면 좋은 말 {len(ep['items'])}가지 👉</span></div>
  </div>""", foot=False)


def item(ep, k, it, i, n):
    others = ' · '.join(f'“{x}”' for x in it['bad'][1:])
    good = '<br>'.join(f'<span>“{x}”</span>' for x in it['good'])
    return card(ep, i, n, f"""
  <div style="position:absolute;left:0;right:0;top:110px;bottom:40px;display:flex;flex-direction:column;justify-content:center">
    <div class="num">{k+1:02d}</div>
    <div class="x" style="margin-top:14px">“{it['bad'][0]}”</div>
    {f'<div class="subx">{others}</div>' if others else ''}
    <div class="t" style="margin-top:38px">{it['why']}</div>
    <div class="arw">↓</div>
    <div class="o">{good}</div>
    <div class="sm" style="margin-top:44px">{it['sum']}</div>
  </div>""", foot=False, nxt=False)


def summary(ep, i, n):
    rows = ''.join(
        f'<div class="row"><div class="n">{k+1:02d}</div><div><div class="a">“{it["title"]}”</div>'
        f'<div class="b">“{it.get("short", it["good"][0])}”</div></div></div>'
        for k, it in enumerate(ep['items']))
    return card(ep, i, n, f"""
  <div style="position:absolute;left:0;right:0;top:110px;bottom:40px;display:flex;flex-direction:column;justify-content:center">
    <div style="font-size:30px;font-weight:800;color:var(--body)">📌 저장해 두고 꺼내 보세요</div>
    <div class="h2" style="margin-top:16px;font-size:62px">{ep['sum_title']}</div>
    <div style="margin-top:34px">{rows}</div>
    <div class="t" style="margin-top:34px;font-size:34px">{ep['closing']}</div>
  </div>""", foot=False)


def cta(ep, i, n):
    def btn(ic, lab, why, hot):
        bg = 'var(--hl)' if hot else 'rgba(255,255,255,.08)'
        fg = 'var(--ink)' if hot else '#FFF'
        icbg = 'rgba(0,0,0,.12)' if hot else 'var(--bg)'
        icfg = 'var(--ink)' if hot else 'var(--ink)'
        return (f'<div class="btn" style="background:{bg};color:{fg}">'
                f'<div class="ic" style="background:{icbg};color:{icfg}">{ic}</div>'
                f'<div><div class="lb">{lab}</div><div class="wy">{why}</div></div></div>')
    follow = ep.get('cta_follow', f'다음 편 예고<br><b style="font-weight:800">{ep["next"]}</b>')
    return card(ep, i, n, f"""
  <div style="position:absolute;left:0;right:0;top:110px;bottom:40px;display:flex;flex-direction:column;justify-content:center">
    <div class="hand" style="font-size:52px;color:var(--hl)">{ep['cta_hook']}</div>
    <div class="h1" style="margin-top:12px;font-size:78px;color:#FFF">지금 <span class="hl" style="color:var(--ink)">저장</span>해 두세요</div>
    <div style="margin-top:40px">
      {btn(ICON_SAVE, '저장', ep['cta_save'], True)}
      {btn(ICON_SHARE, '공유', ep['cta_share'], False)}
      {btn(ICON_FOLLOW, '팔로우 @littletale.kids', follow, False)}
    </div>
  </div>""", foot=False, nxt=False, dark=True)


def build(ep):
    n = len(ep['items']) + 4
    p = PAL[ep['no']]
    out = HEAD.format(no=ep['no'], bg=p['bg'], ink=INK, body=p['body'], soft=p['soft'], hl=HL, xc=XC)
    out += cover(ep, n) + intro(ep, n)
    for k, it in enumerate(ep['items']):
        out += item(ep, k, it, k + 3, n)
    out += summary(ep, n - 1, n) + cta(ep, n, n)
    return out + '</body></html>'


if __name__ == '__main__':
    for ep in (D.EP1, D.EP2, D.EP3, D.EP4, D.EP5):
        d = os.path.join(os.path.dirname(os.path.abspath(__file__)), f'ep{ep["no"]}')
        os.makedirs(os.path.join(d, 'img'), exist_ok=True)
        shutil.copy(IMG[ep['img']], os.path.join(d, 'img', 'cover.png'))
        fp = os.path.join(d, 'fonts')
        if not os.path.exists(fp):
            os.symlink('/home/claude/build/fonts', fp)
        open(os.path.join(d, 'cards.html'), 'w', encoding='utf-8').write(build(ep))
        print('ok', d)
