# -*- coding: utf-8 -*-
"""새 시리즈 '우리 집은 몇 번?' — 육아 유형 테스트 카드뉴스 생성기
사용: python3 build.py  → ep1/ep2/ep3 cards.html 생성 후 render_cards.py 로 PNG"""
import os

HEAD = '''<!doctype html><html lang="ko"><head><meta charset="utf-8"><title>우리 집은 몇 번? #{no:02d}</title>
<link rel="stylesheet" href="fonts/x_fontsource-black-han-sans-5.3.0/index.css">
<link rel="stylesheet" href="fonts/x_fontsource-gaegu-5.3.0/700.css">
<style>
@font-face{{font-family:P;font-weight:500;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Medium.otf)}}
@font-face{{font-family:P;font-weight:600;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-SemiBold.otf)}}
@font-face{{font-family:P;font-weight:700;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Bold.otf)}}
@font-face{{font-family:P;font-weight:800;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-ExtraBold.otf)}}
@font-face{{font-family:P;font-weight:900;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Black.otf)}}
@font-face{{font-family:Q;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Black.otf);unicode-range:U+0022,U+0027,U+2018-201D}}
:root{{--ink:#1A1512;--paper:#FFF4E4;--bg:{bg};--bgtx:{bgtx};--acc:{acc};--muted:#8C7C6D;}}
*{{box-sizing:border-box;margin:0;padding:0}}
body{{background:#555;font-family:P,sans-serif;color:var(--ink);word-break:keep-all}}
.card{{width:1080px;height:1350px;position:relative;overflow:hidden;margin:0 0 40px;background:var(--bg);color:var(--bgtx);
  background-image:radial-gradient(rgba(255,255,255,.10) 3px,transparent 3.5px);background-size:44px 44px}}
.card.pp{{background-color:var(--paper);color:var(--ink);background-image:radial-gradient(rgba(26,21,18,.07) 3px,transparent 3.5px)}}
.d{{font-family:Q,'Black Han Sans',P,sans-serif;font-weight:400;letter-spacing:-1px;line-height:1.1}}
.hand{{font-family:'Gaegu',P,sans-serif;font-weight:700}}
.top{{position:absolute;top:44px;left:64px;right:64px;display:flex;justify-content:space-between;align-items:center;z-index:20}}
.tag{{display:inline-flex;gap:12px;align-items:center;background:var(--acc);color:var(--ink);border:4px solid var(--ink);box-shadow:5px 5px 0 var(--ink);padding:8px 20px 8px 16px;border-radius:14px;font-weight:900;font-size:26px}}
.tag b{{font-family:'Black Han Sans';font-weight:400;font-size:30px}}
.tag em{{font-style:normal;background:var(--ink);color:var(--acc);border-radius:8px;padding:2px 10px;font-size:22px}}
.pg{{font-weight:900;font-size:26px;letter-spacing:1px}}
.pad{{position:absolute;inset:0;padding:170px 64px 100px}}
.swipe{{position:absolute;right:64px;bottom:44px;font-weight:900;font-size:28px;display:flex;gap:10px;align-items:center;background:#fff;color:var(--ink);border:4px solid var(--ink);box-shadow:5px 5px 0 var(--ink);border-radius:999px;padding:8px 22px}}
/* 표지 타일 */
.grid{{display:grid;grid-template-columns:1fr 1fr;gap:26px;margin-top:54px}}
.tile{{position:relative;background:var(--c);color:var(--ink);border:6px solid var(--ink);border-radius:30px;box-shadow:10px 10px 0 var(--ink);padding:24px 26px 26px;height:300px}}
.tile .no{{position:absolute;top:-6px;left:-6px;width:84px;height:84px;background:var(--ink);color:#fff;border-radius:28px 0 28px 0;font-family:'Black Han Sans';font-size:58px;display:flex;align-items:center;justify-content:center}}
.tile .em{{font-size:108px;line-height:1;text-align:right}}
.tile .nm{{font-family:Q,'Black Han Sans',P,sans-serif;font-size:50px;line-height:1.15;margin-top:18px}}
/* 유형 카드 */
.tc{{position:absolute;left:64px;right:64px;top:160px;bottom:120px;background:var(--c);color:var(--ink);border:7px solid var(--ink);border-radius:44px;box-shadow:16px 16px 0 var(--ink);padding:44px 48px}}
.tc .hd{{display:flex;align-items:center;gap:26px}}
.tc .bn{{flex:none;width:150px;height:150px;border-radius:40px;background:var(--ink);color:#fff;font-family:'Black Han Sans';font-size:120px;display:flex;align-items:center;justify-content:center;transform:rotate(-5deg)}}
.tc .ty{{font-size:32px;font-weight:900;opacity:.75}}
.tc .nm{{font-family:Q,'Black Han Sans',P,sans-serif;font-size:78px;line-height:1.08;margin-top:4px}}
.tc .em{{position:absolute;right:40px;top:230px;font-size:190px;line-height:1;transform:rotate(8deg)}}
.tc .say{{margin-top:40px;display:inline-block;max-width:720px;background:#fff;border:5px solid var(--ink);border-radius:36px 36px 36px 6px;padding:20px 32px;font-family:'Gaegu',P,sans-serif;font-weight:700;font-size:54px;line-height:1.2;box-shadow:7px 7px 0 var(--ink)}}
.tc .say small{{display:block;font-family:P,sans-serif;font-size:24px;font-weight:900;opacity:.6;margin-bottom:4px}}
.tc ul{{list-style:none;margin-top:28px}}
.tc .mom{{margin-top:30px;position:relative;display:inline-block;max-width:780px}}
.tc .mom small{{display:inline-block;font-size:26px;font-weight:900;background:var(--ink);color:#fff;border-radius:999px;padding:4px 16px;margin-bottom:10px}}
.tc .mom p{{background:rgba(255,255,255,.85);border:4px dashed var(--ink);border-radius:46px;padding:14px 30px;font-family:'Gaegu',P,sans-serif;font-weight:700;font-size:46px;line-height:1.2}}
.tc .mom i{{position:absolute;border:4px dashed var(--ink);border-radius:50%;background:rgba(255,255,255,.85)}}
.tc li{{font-size:40px;font-weight:700;line-height:1.35;padding-left:46px;position:relative;margin-top:14px}}
.tc li:before{{content:'✔';position:absolute;left:0;top:0;font-weight:900}}
.st{{position:absolute;left:48px;right:48px;bottom:40px;background:rgba(255,255,255,.72);border:5px solid var(--ink);border-radius:26px;padding:14px 28px}}
.st .r{{display:grid;grid-template-columns:200px 1fr 120px;gap:18px;align-items:center;margin:8px 0}}
.st .k{{font-size:30px;font-weight:900}}
.st .bar{{height:28px;border:4px solid var(--ink);border-radius:999px;background:#fff;overflow:hidden}}
.st .bar i{{display:block;height:100%;background:var(--ink)}}
.st .bar.hp i{{background:#FF4A26}}
.st .v{{font-family:'Black Han Sans';font-size:36px;text-align:right}}
/* 공통 */
.box{{background:#fff;color:var(--ink);border:6px solid var(--ink);border-radius:32px;box-shadow:12px 12px 0 var(--ink);padding:40px 44px}}
.fr{{display:flex;align-items:center;justify-content:space-between;gap:18px;border:5px solid var(--ink);border-radius:22px;padding:18px 26px;margin-top:14px}}
.fr span{{font-size:34px;font-weight:800}}
.fr b{{font-size:38px;font-weight:900;text-align:right}}
.fr.g{{background:#DDF5E7}}.fr.g b{{color:#0E7C45}}
.fr.x{{background:#FFE3DC}}.fr.x b{{color:#D7261E}}
.cta{{flex:1;text-align:center;border:5px solid var(--ink);border-radius:999px;padding:18px 0;font-weight:900;font-size:34px;background:#fff;color:var(--ink);box-shadow:6px 6px 0 var(--ink)}}
.chk{{display:flex;align-items:center;gap:22px;background:#fff;color:var(--ink);border:5px solid var(--ink);border-radius:22px;padding:18px 24px;margin-top:16px;box-shadow:6px 6px 0 var(--ink)}}
.chk i{{flex:none;width:52px;height:52px;border:5px solid var(--ink);border-radius:12px}}
.chk span{{flex:1;font-size:36px;font-weight:800;line-height:1.3}}
.chk b{{flex:none;font-family:'Black Han Sans';font-weight:400;font-size:42px;color:#FF4A26}}
.hpbar{{height:70px;border:6px solid var(--ink);border-radius:999px;background:#fff;overflow:hidden;box-shadow:8px 8px 0 var(--ink);position:relative}}
.hpbar i{{position:absolute;left:0;top:0;bottom:0;background:linear-gradient(90deg,#FF4A26,#FFD233 60%,#16A460)}}
.hpbar span{{position:absolute;right:26px;top:50%;transform:translateY(-50%);font-family:'Black Han Sans';font-size:40px}}
</style></head><body>
'''

def top(no, i, n):
    pg = '' if i == 1 else f'<span class="pg">{i} / {n}</span>'
    return f'<div class="top"><span class="tag"><b>우리 집은 몇 번?</b><em>#{no:02d}</em></span>{pg}</div>'


def cover(ep, n):
    tiles = ''.join(f'<div class="tile" style="--c:{t["c"]}"><div class="no">{k+1}</div><div class="em">{t["em"]}</div><div class="nm">{t["short"]}</div></div>' for k, t in enumerate(ep['types']))
    return f'''<section class="card" id="c1">{top(ep['no'],1,n)}
<div class="pad">
  <div style="font-size:42px;font-weight:900;color:var(--acc)">{ep['lead']}</div>
  <div class="d" style="font-size:118px;margin-top:14px">{ep['title']}</div>
  <div class="grid">{tiles}</div>
  <div style="margin-top:50px;font-size:40px;font-weight:900">댓글에 <span style="background:var(--acc);color:var(--ink);padding:2px 12px;border-radius:10px">번호만</span> 남겨 주세요 👇</div>
</div><div class="swipe">유형 보기 →</div></section>'''


def type_card(ep, k, t, i, n):
    lis = ''.join(f'<li>{x}</li>' for x in t['feat'])
    stats = ''.join(f'<div class="r"><div class="k">{a}</div><div class="bar{" hp" if hp else ""}"><i style="width:{v}%"></i></div><div class="v">{lab}</div></div>' for a, v, lab, hp in t['stats'])
    return f'''<section class="card" id="c{i}">{top(ep['no'],i,n)}
<div class="tc" style="--c:{t['c']}">
  <div class="hd"><div class="bn">{k+1}</div><div><div class="ty">{k+1}번 유형</div><div class="nm" style="font-size:{78 if len(t['name'].replace('<br>',''))<=9 else 62}px">{t['name'].replace('<br>',' ')}</div></div></div>
  <div class="em">{t['em']}</div>
  <div class="say"><small>명대사</small>{t['say']}</div>
  <ul>{lis}</ul>
  <div class="mom"><small>💭 엄마 속마음</small><p>{t['mom']}</p><i style="right:-34px;bottom:-6px;width:26px;height:26px"></i><i style="right:-58px;bottom:-26px;width:16px;height:16px"></i></div>
  <div class="st">{stats}</div>
</div><div class="swipe">{'다음 유형 →' if k < 3 else '끝이 아니에요 →'}</div></section>'''


def bonus(ep, i, n):
    b = ep['bonus']
    rows = ''.join(f'<div class="fr {k}"><span>{a}</span><b>{v}</b></div>' for a, v, k in b['rows'])
    return f'''<section class="card pp" id="c{i}">{top(ep['no'],i,n)}
<div class="pad">
  <div class="box" style="background:var(--acc);transform:rotate(-1.5deg);padding:30px 36px">
    <div style="display:flex;align-items:center;gap:24px"><div class="d" style="flex:none;width:104px;height:104px;border-radius:30px;background:var(--ink);color:#fff;font-size:80px;display:flex;align-items:center;justify-content:center">5</div>
    <div><div style="font-size:28px;font-weight:900;opacity:.7">숨은 5번 유형</div><div class="d" style="font-size:66px">{b['five']}</div></div></div>
    <div style="font-size:36px;font-weight:700;margin-top:16px;line-height:1.4">{b['five_sub']}</div>
  </div>
  <div class="box" style="margin-top:56px;padding:34px 40px 38px">
    <span style="display:inline-block;background:var(--ink);color:#fff;font-weight:900;font-size:30px;padding:6px 18px;border-radius:999px">🔍 알고 보니</span>
    <div class="d" style="font-size:66px;margin-top:18px">{b['tip_head']}</div>
    <div style="margin-top:26px">{rows}</div>
    <div style="font-size:30px;font-weight:700;color:var(--muted);margin-top:20px">{b['who']}</div>
  </div>
  <div style="margin-top:40px;display:flex;align-items:center;gap:20px"><span style="flex:none;background:#16A460;color:#fff;font-weight:900;font-size:32px;padding:10px 18px;border-radius:14px;border:4px solid var(--ink)">오늘 해 볼 것</span><b style="font-size:42px;font-weight:900;line-height:1.3">{b['tryit']}</b></div>
</div>
<div style="position:absolute;left:64px;bottom:54px;font-size:22px;color:var(--muted);font-weight:600">{b['src']}</div>
<div class="swipe">우리 집은? →</div></section>'''


def cta(ep, i, n):
    return f'''<section class="card" id="c{i}">{top(ep['no'],i,n)}
<div class="pad">
  <div class="d" style="font-size:112px">{ep['cta_title']}</div>
  <div style="font-size:44px;font-weight:700;margin-top:30px;line-height:1.45">{ep['cta_sub']}</div>
  <div class="box" style="margin-top:60px;display:flex;flex-direction:column;gap:18px">
{''.join(f'<div style="font-size:40px;font-weight:900">{x}</div>' for x in ep['cta_list'])}
  </div>
  <div style="display:flex;gap:16px;margin-top:56px"><div class="cta" style="background:var(--acc)">저장</div><div class="cta">공유</div><div class="cta" style="flex:1.9">팔로우 @littletale.kids</div></div>
  <div style="margin-top:50px;border:4px dashed currentColor;border-radius:24px;padding:26px 32px;opacity:.95">
    <div style="font-weight:900;font-size:30px;color:var(--acc)">다음 편 #{ep['no']+1:02d}</div>
    <div style="font-size:42px;font-weight:900;margin-top:8px">{ep['next']}</div></div>
</div></section>'''


def hp_check(ep, i, n):
    rows = ''.join(f'<div class="chk"><i></i><span>{a}</span><b>−{b}%</b></div>' for a, b in ep['checks'])
    return f'''<section class="card pp" id="c{i}">{top(ep['no'],i,n)}
<div class="pad">
  <div class="d" style="font-size:84px">오늘 겪은 것에<br>체크해 보세요 ✔</div>
  <div style="font-size:36px;font-weight:700;margin-top:18px;color:#5E5147">아침엔 모두 100% 충전에서 시작해요.</div>
  <div style="margin-top:30px">{rows}</div>
  <div style="margin-top:34px;font-size:40px;font-weight:900">체크한 만큼 빼면, <span style="background:var(--acc);padding:0 10px;border-radius:8px">남은 배터리</span>는?</div>
</div><div class="swipe">결과 보기 →</div></section>'''


def build(ep):
    cards = [cover]
    if ep.get('checks'):
        cards.append(hp_check)
    n = len(cards) + 4 + 2
    out = HEAD.format(no=ep['no'], bg=ep['bg'], bgtx=ep['bgtx'], acc=ep['acc'])
    i = 1
    out += cover(ep, n); i += 1
    if ep.get('checks'):
        out += hp_check(ep, i, n); i += 1
    for k, t in enumerate(ep['types']):
        out += type_card(ep, k, t, i, n); i += 1
    out += bonus(ep, i, n); i += 1
    out += cta(ep, i, n)
    return out + '</body></html>'


Y, M, P, S, V = '#FFD233', '#5ED6B4', '#FF9EC0', '#8FD0FF', '#C3AEFF'

EP1 = dict(no=1, bg='#2B2F5E', bgtx='#FFF4E4', acc='#FFD233',
  lead='불 끄고 나서부터가 진짜 시작,', title='재우기 전쟁<br>우리 애는 몇 번?',
  types=[
    dict(c=S, em='🥤', short='“물 마실래”형', name='“물 마실래”형', mom='(물 떠 오는 거, 오늘만 4번째…)', say='엄마… 물…<br>한 모금만…',
         feat=['불 끄는 순간 입이 사막이 됨', '물 → 쉬 → 또 물, 무한 반복'],
         stats=[('지연 기술', 80, '★4', False), ('연기력', 60, '★3', False), ('엄마 배터리', 30, '−30%', True)]),
    dict(c=Y, em='📚', short='“하나만 더”형', name='“하나만 더”형', mom='(이제 눈 감고도 읽겠다…)', say='진짜 진짜<br>마지막 한 권!',
         feat=['책 한 권 = 다섯 권', '‘진짜 마지막’이 세 번 나옴'],
         stats=[('협상력', 100, '★5', False), ('끈기', 80, '★4', False), ('엄마 배터리', 50, '−50%', True)]),
    dict(c=M, em='🦉', short='“눈 감고 수다”형', name='“눈 감고<br>수다”형', mom='(대답하다 내 잠이 다 깼네…)', say='엄마, 근데<br>공룡은 왜 없어졌어?',
         feat=['눈은 감았는데 입이 안 잠', '불 끄면 갑자기 철학자가 됨'],
         stats=[('질문력', 100, '★5', False), ('졸림', 20, '★1', False), ('엄마 배터리', 40, '−40%', True)]),
    dict(c=P, em='😴', short='“엄마가 먼저 잠듦”형', name='“엄마가 먼저<br>잠듦”형', mom='(오늘 밤 계획… 다 날아갔다)', say='(엄마 코 고는 소리)<br>드르렁…',
         feat=['재우다가 엄마가 먼저 기절', '눈 떠 보니 새벽 2시, 할 일은 그대로'],
         stats=[('아이 승률', 100, '★5', False), ('엄마 의지', 10, '★½', False), ('엄마 배터리', 0, '방전', True)]),
  ],
  bonus=dict(five='1~4번 전부 다 😇', five_sub='물 마시고, 한 권 더 읽고, 수다 떨다가…<br>결국 엄마가 먼저 잠드는 집.',
    tip_head='매일 같은 순서로 재우면<br>더 푹 자요',
    rows=[('매일 순서가 같은 집', '1시간 넘게 더 잤어요 😴', 'g'), ('순서가 들쭉날쭉한 집', '늦게 자고, 더 자주 깼어요', 'x')],
    who='0~6살 아이 엄마 1만 명에게 물어봤어요 (14개 나라)',
    tryit='씻기 → 책 1권 → 불 끄기, 매일 같은 순서로!',
    src='Mindell 외 (2015), Sleep · 엄마 10,085명 조사'),
  cta_title='우리 집은<br>몇 번이에요?', cta_sub='댓글에 번호만 남겨도 돼요.<br>“5번이요…” 도 환영이에요 😇',
  cta_list=['💬 댓글에 <span style="background:var(--acc);padding:0 10px;border-radius:8px">번호</span> 남기기','👯 같은 번호일 것 같은 친구 <span style="background:var(--acc);padding:0 10px;border-radius:8px">태그</span>','📌 내일 또 겪을 테니 <span style="background:var(--acc);padding:0 10px;border-radius:8px">저장</span>'],
  next='등원 전쟁, 우리 애는 몇 번?')

EP2 = dict(no=2, bg='#FF7A3D', bgtx='#1A1512', acc='#FFF4E4',
  lead='현관문까지 가는 길이 제일 멀어요,', title='등원 전쟁<br>우리 애는 몇 번?',
  types=[
    dict(c=Y, em='🧦', short='“양말 거부”형', name='“양말 거부”형', mom='(양말 앞에서 10분 순삭…)', say='이거 따가워!<br>그거! 그거 신을래!',
         feat=['어제 잘 신은 양말이 오늘은 따가움', '‘그거’가 뭔지 아무도 모름'],
         stats=[('까다로움', 100, '★5', False), ('설명력', 10, '★½', False), ('엄마 배터리', 40, '−40%', True)]),
    dict(c=S, em='⏰', short='“5분만”형', name='“5분만”형', mom='(나도 5분만 더 자고 싶다…)', say='5분만…<br>(이불 속)',
         feat=['5분만 더 = 50분', '깨우면 더 깊이 들어감'],
         stats=[('이불 방어력', 100, '★5', False), ('시간 감각', 10, '★½', False), ('엄마 배터리', 50, '−50%', True)]),
    dict(c=M, em='🧸', short='“현관에서 장난감”형', name='“현관에서<br>장난감”형', mom='(빨간 거… 대체 뭔데…)', say='그 빨간 거!<br>그거 가져가야 돼!',
         feat=['신발 다 신고 나서 생각남', '찾는 동안 버스 떠남'],
         stats=[('기억력(타이밍만)', 90, '★4', False), ('집착', 100, '★5', False), ('엄마 배터리', 45, '−45%', True)]),
    dict(c=P, em='🤒', short='“오늘 안 갈래”형', name='“오늘 안 갈래”형', mom='(어린이집 앞에선 싹 낫겠지…)', say='나 배 아파…<br>(방금까지 뛰어다님)',
         feat=['현관에서만 아픔', '어린이집 앞에선 멀쩡'],
         stats=[('연기력', 100, '★5', False), ('회복 속도', 100, '★5', False), ('엄마 배터리', 60, '−60%', True)]),
  ],
  bonus=dict(five='1~4번 전부 다 😇', five_sub='5분만 자고, 양말 바꾸고, 장난감 찾고,<br>현관에서 배 아프다는 집.',
    tip_head='아이는 ‘5분’이<br>얼마나 긴지 몰라요',
    rows=[('3~7살이 아는 것', '1시간이 1분보다 길다 ✔', 'g'), ('아직 모르는 것', '5분이 얼마나 긴지 ✘', 'x')],
    who='아이 귀엔 ‘5분만’이나 ‘50분만’이나 비슷해요',
    tryit='“5분 뒤에” 대신 “이 노래 끝나면 출발!”',
    src='Tillman & Barner (2015), Cognitive Psychology · 3~7살'),
  cta_title='우리 집은<br>몇 번이에요?', cta_sub='댓글에 번호만 남겨도 돼요.<br>내일 아침에도 또 만나요 🫠',
  cta_list=['💬 댓글에 <span style="background:var(--acc);padding:0 10px;border-radius:8px">번호</span> 남기기','👯 같은 번호일 것 같은 친구 <span style="background:var(--acc);padding:0 10px;border-radius:8px">태그</span>','📌 내일 또 겪을 테니 <span style="background:var(--acc);padding:0 10px;border-radius:8px">저장</span>'],
  next='엄마 배터리, 오늘 몇 % 남았어요?')

EP3 = dict(no=3, bg='#E8385A', bgtx='#FFF4E4', acc='#FFD233',
  lead='오늘 하루, 솔직하게 체크해 봐요,', title='엄마 배터리<br>몇 % 남았어요?',
  checks=[('“엄마 이거 봐” 10번째', 10), ('치운 거실, 30초 만에 원상복구', 20), ('밥 차렸더니 “이거 안 먹어”', 20),
          ('화장실까지 따라와서 문 두드림', 15), ('조용해서 가 보니 벽에 그림 🎨', 25), ('눕자마자 “엄마, 내일 준비물…”', 30)],
  types=[
    dict(c=M, em='🔋', short='“풀충전”형', name='“풀충전”형', mom='(이 기분 오래가라…)', say='오늘 무슨 날이지?<br>운 좋은 날!',
         feat=['남은 배터리 70% 이상', '이 기분, 캡처해 두세요'],
         stats=[('남은 배터리', 85, '70%↑', True), ('여유', 80, '★4', False), ('웃음', 80, '★4', False)]),
    dict(c=Y, em='🪫', short='“절전 모드”형', name='“절전 모드”형', mom='(귀는 열려 있음. 마음은 퇴근.)', say='응~ 응~<br>그래~ 멋지다~',
         feat=['남은 배터리 40~69%', '대답이 자동응답기가 됨'],
         stats=[('남은 배터리', 55, '40~69%', True), ('자동응답', 100, '★5', False), ('영혼', 40, '★2', False)]),
    dict(c=S, em='🫠', short='“녹는 중”형', name='“녹는 중”형', mom='(내일 후회할 거 알면서…)', say='애 재웠다…<br>이제 내 시간… (새벽 1시)',
         feat=['남은 배터리 10~39%', '잠은 오는데 폰은 못 내려놓음'],
         stats=[('남은 배터리', 25, '10~39%', True), ('폰 시간', 100, '★5', False), ('내일의 나', 10, '★½', False)]),
    dict(c=P, em='🔌', short='“방전”형', name='“방전”형', mom='(누가 나 좀 재워 줘…)', say='엄마는<br>퇴근했습니다…',
         feat=['남은 배터리 0%', '말 걸면 “응?” 만 나옴'],
         stats=[('남은 배터리', 2, '0%', True), ('멍 때리기', 100, '★5', False), ('버틴 나', 100, '★5', False)]),
  ],
  bonus=dict(five='배터리 마이너스 😇', five_sub='여섯 개 다 체크했다면 −20%.<br>그래도 오늘 하루, 끝까지 해냈어요.',
    tip_head='완벽한 엄마<br>아니어도 돼요',
    rows=[('완벽한 엄마', '필요 없어요 ✘', 'x'), ('충분히 괜찮은 엄마', '이걸로 충분해요 ✔', 'g')],
    who='소아과 의사 위니콧이 한 말이에요 (good enough mother)',
    tryit='오늘 밤엔 “나 오늘 잘 버텼다” 한마디',
    src='D. W. Winnicott · ‘충분히 괜찮은 엄마’'),
  cta_title='오늘 배터리<br>몇 % 남았어요?', cta_sub='댓글에 % 숫자만 남겨 주세요.<br>같이 버티는 엄마들이 여기 있어요 🫶',
  cta_list=['💬 댓글에 남은 <span style="background:var(--acc);padding:0 10px;border-radius:8px">배터리 %</span> 남기기','👯 오늘 방전됐을 것 같은 친구 <span style="background:var(--acc);padding:0 10px;border-radius:8px">태그</span>','📌 힘든 날 꺼내 보게 <span style="background:var(--acc);padding:0 10px;border-radius:8px">저장</span>'],
  next='다음 테스트는 댓글로 정해요! 뭐가 궁금해요?')

if __name__ == '__main__':
    for ep in (EP1, EP2, EP3):
        d = f'/home/claude/mybn/ep{ep["no"]}'
        os.makedirs(d, exist_ok=True)
        if not os.path.exists(d + '/fonts'):
            os.symlink('/home/claude/build/fonts', d + '/fonts')
        open(d + '/cards.html', 'w').write(build(ep))
        print('ok', d)
