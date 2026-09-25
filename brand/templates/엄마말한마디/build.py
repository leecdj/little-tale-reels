# -*- coding: utf-8 -*-
"""리틀테일 새 시리즈 「엄마 말 한 마디」 — 심플 리스트형 카드뉴스 생성기
구성: 표지 → 혹시 이렇게 말하고 있나요? → ①~N (✕ → ○) → 저장용 한 장 요약 + 팔로우
사용: python3 build.py  →  ep1/ ep2/ ep3/ cards.html  →  python3 render_cards.py ep1"""
import os, shutil

IMG = {
    'scold': '/home/claude/reels/img1/scold.png',
    'draw': '/home/claude/reels/img3/calm.png',
    'again': '/home/claude/b456/ep5/img/again.png',
    'acc': '/home/claude/b456/ep4/img/acc.png',
    'meal': '/home/claude/b456/ep5/img/cover.png',
    'screen': '/home/claude/b456/ep4/img/scene.png',
}

HEAD = """<!doctype html><html lang="ko"><head><meta charset="utf-8"><title>엄마 말 한 마디 #{no:02d}</title>
<link rel="stylesheet" href="fonts/x_fontsource-gaegu-5.3.0/700.css">
<style>
@font-face{{font-family:P;font-weight:400;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Regular.otf)}}
@font-face{{font-family:P;font-weight:500;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Medium.otf)}}
@font-face{{font-family:P;font-weight:600;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-SemiBold.otf)}}
@font-face{{font-family:P;font-weight:700;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Bold.otf)}}
@font-face{{font-family:P;font-weight:800;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-ExtraBold.otf)}}
@font-face{{font-family:P;font-weight:900;src:url(fonts/x_pretendard-1.3.9/dist/public/static/Pretendard-Black.otf)}}
:root{{--bg:{bg};--sheet:#FFFEFB;--ink:#2E2A2B;--body:#6E6660;--soft:#ABA298;--acc:{acc};--accd:{accd};--no:#B5605A;--nobg:#F6ECEA;--ok:var(--accd);--okbg:var(--acc)}}
*{{box-sizing:border-box;margin:0;padding:0}}
body{{background:#666;font-family:P,sans-serif;color:var(--ink);word-break:keep-all}}
.card{{width:1080px;height:1350px;position:relative;overflow:hidden;margin:0 0 40px;background:var(--bg)}}
.sheet{{position:absolute;left:44px;right:44px;top:44px;bottom:44px;background:var(--sheet);border-radius:48px;box-shadow:0 10px 30px rgba(80,60,30,.06)}}
.hdr{{position:absolute;left:70px;right:70px;top:50px;display:flex;justify-content:space-between;align-items:center;font-size:24px;font-weight:700;color:var(--soft)}}
.hdr b{{color:var(--ink);font-weight:800}}
.hdr .dot{{display:inline-block;width:14px;height:14px;border-radius:50%;background:var(--accd);margin-right:10px;vertical-align:1px}}
.in{{position:absolute;left:84px;right:84px;top:120px;bottom:110px;display:flex;flex-direction:column;align-items:center;justify-content:center;text-align:center}}
.pill{{display:inline-flex;align-items:center;gap:10px;background:var(--acc);color:var(--ink);font-weight:800;font-size:30px;padding:12px 30px;border-radius:999px}}
.hand{{font-family:'Gaegu',P,sans-serif;font-weight:700}}
.h1{{font-weight:900;line-height:1.2;letter-spacing:-2.5px}}
.mark{{background:linear-gradient(transparent 60%,var(--acc) 60%,var(--acc) 94%,transparent 94%);padding:0 6px}}
.t{{font-weight:500;font-size:38px;line-height:1.75;color:var(--body)}}
.t b{{font-weight:800;color:var(--ink)}}
.foot{{position:absolute;left:0;right:0;bottom:70px;text-align:center;font-size:24px;color:var(--soft);font-weight:600;letter-spacing:.5px}}
.nxt{{position:absolute;right:84px;bottom:62px;width:104px;height:50px;border-radius:999px;background:var(--acc);display:flex;align-items:center;justify-content:center;font-size:30px;font-weight:900;color:var(--ink)}}
/* 말풍선 */
.bub{{display:inline-block;background:#fff;border:3px solid #EEE5DA;border-radius:40px;padding:16px 34px;font-size:40px;font-weight:600;color:var(--ink);box-shadow:0 6px 16px rgba(80,60,30,.06);position:relative}}
.bub.l{{border-bottom-left-radius:8px;align-self:flex-start}} .bub.r{{border-bottom-right-radius:8px;align-self:flex-end}}
/* 항목 */
.num{{width:96px;height:96px;border-radius:50%;background:var(--acc);display:flex;align-items:center;justify-content:center;font-weight:900;font-size:52px;color:var(--ink)}}
.h2{{font-weight:900;font-size:64px;letter-spacing:-1.5px;line-height:1.25}}
.panel{{width:100%;border-radius:36px;padding:30px 36px 32px;text-align:center;position:relative}}
.panel .lab{{position:absolute;left:50%;top:-24px;transform:translateX(-50%);font-size:26px;font-weight:800;padding:8px 22px;border-radius:999px;white-space:nowrap}}
.panel.x{{background:var(--nobg)}} .panel.x .lab{{background:var(--no);color:#fff}}
.panel.o{{background:var(--okbg)}} .panel.o .lab{{background:var(--ok);color:#fff}}
.panel.x p{{font-size:40px;font-weight:600;color:#9A6A66;line-height:1.6}}
.panel.o p{{font-size:44px;font-weight:800;color:var(--ink);line-height:1.6}}
.sum{{font-size:40px;font-weight:800;color:var(--ink)}}
.sum:before{{content:'';display:inline-block;width:34px;height:6px;border-radius:3px;background:var(--accd);vertical-align:12px;margin-right:16px}}
.sum:after{{content:'';display:inline-block;width:34px;height:6px;border-radius:3px;background:var(--accd);vertical-align:12px;margin-left:16px}}
.blob{{border-radius:46% 54% 44% 56% / 52% 44% 56% 48%;overflow:hidden;box-shadow:0 16px 40px rgba(80,60,30,.14)}}
.blob img{{display:block;width:100%;height:100%;object-fit:cover}}
.spark{{position:absolute;color:var(--accd);font-size:46px}}
.lab2{{display:inline-block;font-size:28px;font-weight:800;padding:8px 22px;border-radius:999px}}
.lab2.x{{background:var(--nobg);color:var(--no)}} .lab2.o{{background:var(--acc);color:var(--ink)}}
.bigx{{font-size:54px;font-weight:800;color:#9A6E69;line-height:1.35;letter-spacing:-1px}}
.subx{{font-size:34px;font-weight:500;color:#B8928E;margin-top:10px}}
.bigo{{font-size:54px;font-weight:900;color:var(--ink);line-height:1.45;letter-spacing:-1px}}
.bigo span{{background:linear-gradient(transparent 62%,var(--acc) 62%,var(--acc) 94%,transparent 94%);padding:0 4px}}
.down{{width:4px;height:70px;background:linear-gradient(var(--accd),transparent);border-radius:2px}}
.qlist{{font-size:42px;font-weight:700;color:var(--ink);line-height:1.9}}
/* 요약 */
.srow{{display:flex;align-items:center;gap:16px;width:100%;margin-top:12px;background:#fff;border-radius:26px;padding:14px 26px}}
.srow .n{{flex:none;width:52px;height:52px;border-radius:50%;background:var(--acc);font-weight:900;font-size:28px;display:flex;align-items:center;justify-content:center}}
.srow .a{{font-size:28px;font-weight:600;color:#B08E8A;text-decoration:line-through;text-decoration-color:var(--no);text-decoration-thickness:3px}}
.srow .ar{{flex:none;font-size:30px;color:var(--soft)}}
.srow .b{{font-size:36px;font-weight:800;color:var(--ink);margin-top:4px}}
.cta{{font-size:28px;font-weight:800;padding:12px 26px;border-radius:999px;background:#fff;border:3px solid #EEE5DA}}
</style></head><body>
"""

TAG = '🔍 리틀테일의 엄마 말 한 마디'
NUM = '①②③④⑤⑥'


def frame(ep, i, n, inner, foot=True, nxt=True):
    pg = '' if i == 1 else f'<span>{i:02d} / {n:02d}</span>'
    return f"""<section class="card" id="c{i}"><div class="sheet">
<div class="hdr"><span><span class="dot"></span><b>엄마 말 한 마디</b> #{ep['no']:02d}</span>{pg}</div>
{inner}
{'<div class="foot">@littletale.kids</div>' if foot else ''}{'<div class="nxt">→</div>' if nxt else ''}
</div></section>"""


def cover(ep, n):
    return frame(ep, 1, n, f"""<div class="in" style="justify-content:flex-start;padding-top:50px">
  <div class="pill">{TAG}</div>
  <div class="h1" style="margin-top:40px;font-size:{ep.get('ts',86)}px">{ep['title']}</div>
  <div class="hand" style="margin-top:24px;font-size:50px;color:var(--body)">{ep['sub']}</div>
  <div style="position:relative;margin-top:44px">
    <div class="blob" style="width:560px;height:400px"><img src="img/cover.png" style="object-position:{ep['pos']}"></div>
  </div>
</div>""", foot=False)


def intro(ep, n):
    qs = '<br>'.join(f'“{x}”' for x in ep['bad_all'])
    return frame(ep, 2, n, f"""<div class="in">
  <div class="t" style="font-size:42px;line-height:1.5">{ep['intro_sit']}</div>
  <div class="h2" style="font-size:62px;margin-top:40px">이때 엄마 입에서<br>나오는 말.</div>
  <div class="qlist" style="margin-top:34px">{qs}</div>
  <div class="down" style="margin-top:38px"></div>
  <div class="t" style="margin-top:30px">{ep['intro_why']}</div>
  <div style="margin-top:40px" class="pill">바꾸면 좋은 말 {len(ep['items'])}가지 👉</div>
</div>""", foot=False)


def item(ep, k, it, i, n):
    others = ' · '.join(f'“{x}”' for x in it['bad'][1:])
    good = '<br>'.join(f'<span>“{x}”</span>' for x in it['good'])
    return frame(ep, i, n, f"""<div class="in">
  <div class="num" style="width:84px;height:84px;font-size:44px">{k+1}</div>
  <div style="margin-top:34px"><span class="lab2 x">✕ 이 말 대신</span></div>
  <div class="bigx" style="margin-top:22px">“{it['bad'][0]}”</div>
  {f'<div class="subx">{others}</div>' if others else ''}
  <div class="t" style="margin-top:44px">{it['why']}</div>
  <div class="down" style="margin-top:36px"></div>
  <div style="margin-top:30px"><span class="lab2 o">○ 이렇게 바꿔 보세요</span></div>
  <div class="bigo" style="margin-top:22px">{good}</div>
  <div class="t" style="margin-top:44px;font-weight:800;color:var(--ink)">{it['sum']}</div>
</div>""", foot=False, nxt=False)


def summary(ep, i, n):
    rows = ''.join(f'<div class="srow"><div class="n">{k+1}</div><div style="flex:1;text-align:left"><div class="a">{it["title"]}</div><div class="b">→ {it.get("short", it["good"][0])}</div></div></div>' for k, it in enumerate(ep['items']))
    return frame(ep, i, n, f"""<div class="in">
  <div class="pill" style="font-size:28px">📌 저장해 두고 꺼내 보세요</div>
  <div class="h2" style="margin-top:20px;font-size:58px">{ep['sum_title']}</div>
  <div style="width:100%;margin-top:26px;background:var(--bg);border-radius:36px;padding:10px 22px 28px">{rows}</div>
  <div class="t" style="margin-top:24px;font-size:32px;line-height:1.6">{ep['closing']}</div>
  {f'<div style="margin-top:16px;font-size:24px;color:var(--body);opacity:.7;line-height:1.5">{ep["src"]}</div>' if ep.get('src') else ''}
</div>
""", foot=False)


ICON_SAVE = '<svg width="64" height="64" viewBox="0 0 24 24"><path d="M6 3h12v18l-6-4.5L6 21z" fill="currentColor"/></svg>'
ICON_SHARE = '<svg width="64" height="64" viewBox="0 0 24 24"><path d="M3 11l18-8-8 18-2-8z" fill="currentColor"/></svg>'
ICON_FOLLOW = '<svg width="64" height="64" viewBox="0 0 24 24"><circle cx="10" cy="8" r="4.2" fill="currentColor"/><path d="M2 21c0-4.4 3.6-7 8-7s8 2.6 8 7z" fill="currentColor"/><path d="M19 6v6M16 9h6" stroke="currentColor" stroke-width="2.4" stroke-linecap="round"/></svg>'


def cta(ep, i, n):
    btn = lambda ic, lab, why, hot: f"""<div style="display:flex;align-items:center;gap:28px;width:100%;background:{'var(--ink)' if hot else '#fff'};color:{'#fff' if hot else 'var(--ink)'};border-radius:34px;padding:30px 38px;margin-top:22px;text-align:left">
      <div style="flex:none;width:110px;height:110px;border-radius:30px;background:{'var(--accd)' if hot else 'var(--acc)'};color:{'#fff' if hot else 'var(--ink)'};display:flex;align-items:center;justify-content:center">{ic}</div>
      <div><div style="font-size:50px;font-weight:900">{lab}</div><div style="font-size:30px;font-weight:600;opacity:.75;margin-top:6px;line-height:1.35">{why}</div></div></div>"""
    return f"""<section class="card" id="c{i}" style="background:var(--accd)"><div class="sheet" style="background:var(--bg)">
<div class="hdr"><span><span class="dot"></span><b>엄마 말 한 마디</b> #{ep['no']:02d}</span><span>{i:02d} / {n:02d}</span></div>
<div class="in">
  <div class="hand" style="font-size:52px;color:var(--accd)">{ep['cta_hook']}</div>
  <div class="h2" style="font-size:80px;margin-top:10px;line-height:1.2">지금 <span class="mark">저장</span>해 두세요</div>
  <div style="width:100%;margin-top:44px">
    {btn(ICON_SAVE, '저장', ep['cta_save'], True)}
    {btn(ICON_SHARE, '공유', ep['cta_share'], False)}
    {btn(ICON_FOLLOW, '팔로우 @littletale.kids', ep.get('cta_follow', f'다음 편 예고<br><b style="font-weight:800">{ep["next"]}</b>'), False)}
  </div>
</div></div></section>"""


def build(ep):
    n = len(ep['items']) + 4
    out = HEAD.format(no=ep['no'], bg=ep['bg'], acc=ep['acc'], accd=ep['accd'])
    out += cover(ep, n) + intro(ep, n)
    for k, it in enumerate(ep['items']):
        out += item(ep, k, it, k + 3, n)
    out += summary(ep, n - 1, n) + cta(ep, n, n)
    return out + '</body></html>'


EP1 = dict(no=1, bg='#FBEBDF', acc='#F8D9C4', accd='#D9794A', img='scold', pos='50% 40%',
  title='<span class="mark">형제 싸움</span>할 때<br>엄마가 줄여야 할 말<br>4가지',
  sub='누가 잘못했는지 따지면<br>싸움만 더 길어져요.',
  intro_sit='장난감 하나로 또 시작됐어요.<br>소리 지르고, 밀고, 울고…',
  bad_all=['네가 형이잖아!', '누가 먼저 그랬어?', '동생 좀 보고 배워.', '둘 다 똑같아!'],
  intro_why='아이는 누가 잘못했는지보다<br><b>엄마가 누구 편인지</b>를<br>먼저 봐요.',
  items=[
    dict(title='네가 형이니까 참아', bad=['네가 형이니까 참아.', '동생한테 양보해야지.'],
         why='형이라서 참으라고 하면<br>큰아이는 늘 자기만 손해예요.<br>그래서 동생이 더 미워져요.',
         good=['너도 그거 갖고 싶었구나.', '속상했겠다. 같이 방법을 찾아보자.'],
         sum='나이보다 마음을 먼저 봐 주세요.'),
    dict(title='누가 먼저 그랬어?', bad=['누가 먼저 그랬어?', '누가 잘못했는지 말해 봐.'],
         why='이렇게 물으면 둘 다<br>“쟤가 먼저 그랬어!”만 해요.<br>엄마가 못 본 일은 알 수도 없고요.',
         good=['둘 다 화가 많이 났구나.', '이제 어떻게 하면 좋을까?'],
         sum='누가 먼저였는지는 넘어가고,<br>다음에 어떻게 할지만 정해요.'),
    dict(title='동생 좀 보고 배워', bad=['동생은 안 그러잖아.', '형 좀 보고 배워.'],
         why='둘을 나란히 놓고 비교하면<br>사이만 더 나빠져요.<br>칭찬받은 아이도 눈치를 봐요.',
         good=['네가 먼저 “미안해” 해서 멋졌어.'], short='네가 먼저 사과해서 멋졌어.',
         sum='칭찬도 꾸중도 한 명씩 따로 하세요.'),
    dict(title='둘 다 똑같아!', bad=['둘 다 똑같아!', '시끄러워, 둘 다 방에 들어가!'],
         why='이 말은 둘 다 입을 막아요.<br>한 명이라도 억울하면<br>조금 뒤에 또 싸워요.',
         good=['한 명씩 말해 볼래?', '엄마가 둘 다 들을게.'],
         sum='혼내기 전에 한 번씩 말하게 해 주세요.'),
  ],
  sum_title='형제 싸움, 이 말로 바꿔요',
  closing='※ 누가 다칠 것 같을 땐<br>말보다 <b>떼어 놓는 것</b>부터예요.',
  cta_hook='다음 싸움은… 오늘 저녁이에요 🙃', cta_save='싸움 터지기 직전에 꺼내 보게', cta_share='형제 키우는 친구에게 보내 주세요',
  next='아이 자존감 낮추는 칭찬 4가지')

EP2 = dict(no=2, bg='#E6F0E8', acc='#D5E6D8', accd='#5C9A75', img='draw', pos='50% 50%',
  title='아이 자존감<br><span class="mark">낮추는 칭찬</span><br>4가지',
  sub='칭찬했는데<br>아이가 더 조심스러워져요.',
  intro_sit='아이가 그림을 들고 달려와요.<br>“엄마, 이거 봐!”',
  bad_all=['천재네!', '역시 1등이야!', '잘했어~ (폰 보면서)', '착하지? 양보해야 착한 아이지.'],
  intro_why='이런 칭찬을 듣고 자란 아이는<br><b>잘할 때만 괜찮은 아이</b>라고<br>느껴요.',
  items=[
    dict(title='천재네! 똑똑하다!', bad=['천재네!', '넌 머리가 좋아서 그래.'],
         why='머리를 칭찬하면<br>어려운 문제 앞에서<br>“나 똑똑한 거 아닌가 봐” 해요.',
         good=['끝까지 해 봤구나!', '이 방법은 어떻게 생각해 냈어?'],
         sum='머리 말고 방법을 칭찬해 주세요.'),
    dict(title='역시 1등이야!', bad=['역시 1등이야!', '친구보다 잘했네!'],
         why='이겼을 때만 칭찬받으면<br>진 날엔 아무것도 아닌 것 같아요.<br>질까 봐 시작을 안 해요.',
         good=['지난번보다 더 오래 했네!', '어제보다 늘었다!'],
         sum='친구 말고 어제랑 비교해 주세요.'),
    dict(title='잘했어~', bad=['잘했어~', '우와 멋지다~ (폰 보면서)'],
         why='뭘 잘했는지가 없으면<br>아이도 그냥 흘려들어요.<br>폰 보면서 하면 더 그래요.',
         good=['빨강이랑 파랑을 섞었네!', '여기는 어떻게 그린 거야?'],
         sum='본 걸 그대로 말해 주세요.'),
    dict(title='착하지? 양보해야 착한 아이지', bad=['착하지?', '양보해야 착한 아이지.'],
         why='착해야 사랑받는다고 느끼면<br>싫은 것도 싫다고<br>말하지 못해요.',
         good=['양보해 줘서 동생이 기뻐하네.', '싫으면 싫다고 말해도 돼.'],
         sum='“착한 아이” 말고<br>방금 한 행동을 말해 주세요.'),
  ],
  sum_title='칭찬, 이렇게 바꿔요',
  closing='칭찬을 줄일 필요는 없어요.<br><b>무엇을 칭찬하는지</b>만 바꿔 주세요.',
  cta_hook='오늘도 “잘했어~” 할 거잖아요 😉', cta_save='칭찬하기 전에 한 번 꺼내 보게', cta_share='“천재네!” 자주 하는 친구에게',
  next='자기 싫어하는 아이에게 줄여야 할 말 4가지')

EP3 = dict(no=3, bg='#ECE9F7', acc='#DFD9F0', accd='#7A6BB8', img='again', pos='50% 45%',
  title='<span class="mark">자기 싫어하는</span><br>아이에게 줄여야 할 말<br>4가지', ts=84,
  sub='재촉할수록<br>아이 눈은 더 말똥말똥해져요.',
  intro_sit='밤 9시, 이제 자야 하는데<br>“안 졸려!” “더 놀 거야!”',
  bad_all=['빨리 자!', '지금 몇 시인 줄 알아?', '안 자면 도깨비 온다!', '한 번만 더 나오면 혼난다!'],
  intro_why='재촉하고 겁주면<br>아이 마음이 급해져요.<br>급하면 <b>더 안 자요.</b>',
  items=[
    dict(title='빨리 자!', bad=['빨리 자!', '눈 감아, 얼른!'],
         why='“빨리”를 들으면<br>아이 마음이 급해져요.<br>급하면 더 못 자요.',
         good=['이제 불 끄고 같이 누워 보자.'],
         sum='재촉 대신 다음에 할 일을 알려 주세요.'),
    dict(title='지금 몇 시인 줄 알아?', bad=['지금 몇 시인 줄 알아?', '벌써 10시야!'],
         why='3~7살은 “10분”이<br>얼마나 긴지 아직 몰라요.<br>들리는 건 화난 목소리뿐이에요.',
         good=['책 한 권 읽고 불 끄자.'],
         sum='시계 말고 순서로 말해 주세요.'),
    dict(title='안 자면 도깨비 온다!', bad=['안 자면 도깨비 온다!', '경찰 아저씨 부른다!'],
         why='한두 번은 눕지만<br>아이는 어두운 방을<br>무서운 곳으로 기억해요.',
         good=['엄마가 옆에 있을게.', '오늘 재밌었던 거 하나만 말해 줘.'],
         sum='겁 대신 옆에 있다고 말해 주세요.'),
    dict(title='한 번만 더 나오면 혼난다!', bad=['한 번만 더 나오면 혼난다!', '또 나왔어?!'],
         why='혼날까 봐 누워는 있지만<br>잠은 안 와요.<br>그래서 또 나와요.',
         good=['물 마시고 싶으면', '딱 한 번만 엄마 불러 줘.'], short='딱 한 번만 불러 줘.',
         sum='막는 대신 한 번은 부를 수 있게 해 주세요.'),
  ],
  sum_title='잠자리, 이 말로 바꿔요',
  closing='매일 <b>같은 순서</b>(씻기 → 책 → 불 끄기)로<br>재우면 더 쉽게 잠들어요.',
  cta_hook='오늘 밤 9시, 또 시작될 거예요 🌙', cta_save='불 끄기 전에 꺼내 보게', cta_share='오늘도 재우느라 지친 친구에게',
  next='밥 안 먹는 아이에게 줄여야 할 말 4가지')

EP4 = dict(no=4, bg='#E6EEF5', acc='#D2E1EE', accd='#5B85AA', img='meal', pos='40% 60%',
  title='<span class="mark">밥 안 먹는</span> 아이에게<br>줄여야 할 말<br>4가지',
  sub='한 숟가락 더 먹이려다<br>밥시간이 한 시간이 돼요.',
  intro_sit='한 시간째 밥그릇은 그대로,<br>숟가락 들고 엄마만 애가 타요.',
  bad_all=['한 입만 더 먹어!', '다 먹어야 과자 줄 거야.', '형은 잘 먹잖아.', '안 먹으면 키 안 큰다!'],
  intro_why='이 말이 쌓이면 아이한테<br>밥 먹는 시간이<br><b>혼나는 시간</b>이 돼요.',
  items=[
    dict(title='한 입만 더 먹어!', bad=['한 입만 더 먹어!', '이것까지만 먹자, 응?'],
         why='“한 입만”이 한 입으로<br>끝난 적이 없잖아요.<br>그래서 처음부터 입을 안 벌려요.',
         good=['배부르면 “배불러” 말해 줘.'], short='배부르면 말해 줘.',
         sum='얼마나 먹을지는 아이가 정하게 해 주세요.'),
    dict(title='다 먹어야 과자 줄 거야', bad=['다 먹어야 과자 줄 거야.', '밥 먹으면 사탕 줄게.'],
         why='이러면 아이한테<br>밥은 참고 먹는 거고<br>과자는 좋은 게 돼요.',
         good=['간식은 3시에 먹는 거야.'], short='간식은 3시에 먹자.',
         sum='간식은 상이 아니라<br>정해진 시간에 주세요.'),
    dict(title='형은 잘 먹잖아', bad=['형은 잘 먹잖아.', '친구는 다 먹었대.'],
         why='비교하면 아이는<br>“나는 못 먹는 애”가 돼요.<br>그 음식까지 더 싫어져요.',
         good=['이건 아삭아삭한 소리가 나네!'], short='아삭아삭 소리 나네!',
         sum='비교 말고 음식 이야기를 해 주세요.'),
    dict(title='안 먹으면 키 안 큰다!', bad=['안 먹으면 키 안 큰다!', '이거 안 먹으면 아파!'],
         why='겁주면 한두 입은 먹어요.<br>대신 밥상에 앉을 때마다<br>걱정부터 해요.',
         good=['오늘은 냄새만 맡아 볼까?', '한 번 핥아만 봐도 좋아.'], short='냄새만 맡아 볼까?',
         sum='겁 대신 냄새부터 맡게 해 주세요.'),
  ],
  sum_title='식탁에서, 이 말로 바꿔요',
  closing='처음 보는 음식은 <b>여러 번 봐야</b> 익숙해져요.<br>오늘 안 먹어도 괜찮아요.',
  cta_hook='오늘 저녁도 식탁에 앉을 거잖아요 🍚', cta_save='밥 차리기 전에 한 번 꺼내 보게', cta_share='밥 먹이느라 지친 친구에게',
  next='TV 끌 때 줄여야 할 말 4가지')

EP5 = dict(no=5, bg='#F6E8EC', acc='#F0D4DC', accd='#B8657D', img='screen', pos='45% 45%',
  title='<span class="mark">TV 끌 때</span><br>엄마가 줄여야 할 말<br>4가지',
  sub='“당장 꺼!” 한마디에<br>아이가 바로 울어요.',
  intro_sit='한 편만 보기로 했는데<br>“하나만 더!”가 세 번째예요.',
  bad_all=['당장 꺼!', '너 이러다 중독된다.', '이번 편만이야! (또 연장)', '말 안 들으면 이제 TV 없어!'],
  intro_why='아이는 보던 게<br>아직 안 끝났어요.<br>그래서 <b>제일 억울해요.</b>',
  items=[
    dict(title='당장 꺼!', bad=['당장 꺼!', '(말없이 리모컨 뺏기)'],
         why='보던 게 아직 안 끝났는데<br>갑자기 꺼지면<br>울음부터 나와요.',
         good=['이거 끝나면 끄자.', '한 편 끝나는 데까지 같이 보자.'], short='이거 끝나면 끄자.',
         sum='끝나는 데까지 보고 끄면 덜 싸워요.'),
    dict(title='너 이러다 중독된다', bad=['너 이러다 중독된다.', '눈 나빠져! 바보 된다!'],
         why='아이한테는 이 말이<br>“내가 좋아하는 게 나쁜 거”로<br>들려요.',
         good=['TV 재밌지. 근데 눈도 쉬어야 해.'], short='재밌지. 눈도 쉬자.',
         sum='겁 대신 이유를 짧게 말해 주세요.'),
    dict(title='이번 편만이야! (또 연장)', bad=['이번 편만이야!', '(그리고 또 한 편…)'],
         why='약속이 자꾸 늘어나면<br>아이는 조르면 된다고 배워요.<br>다음엔 더 오래 버텨요.',
         good=['두 편 보기로 했지? 약속 지키자.'], short='약속한 만큼만 보자.',
         sum='정한 만큼만. 연장은 없어요.'),
    dict(title='말 안 들으면 TV 없어!', bad=['말 안 들으면 이제 TV 없어!', '일주일 동안 금지야!'],
         why='못 보게 할수록<br>TV가 더 귀해져요.<br>아이는 더 보고 싶어 하고요.',
         good=['끄고 나서 뭐 하고 놀까?', '블록 할까, 그림 그릴까?'], short='끄고 뭐 하고 놀까?',
         sum='금지 말고 다음에 뭐 할지 같이 골라 주세요.'),
  ],
  sum_title='TV 끌 때, 이 말로 바꿔요',
  closing='보기 전에 <b>몇 편 볼지 같이 정하면</b><br>끌 때 훨씬 덜 싸워요.',
  cta_hook='“하나만 더!” 오늘도 들을 거예요 📺', cta_save='리모컨 들기 전에 꺼내 보게', cta_share='TV 끄기 전쟁 중인 친구에게',
  cta_follow='다음 편 주제는 댓글로 추천해 주세요', next='댓글로 정하는 다음 편')

if __name__ == '__main__':
    for ep in (EP1, EP2, EP3, EP4, EP5):
        d = f'/home/claude/malhan/ep{ep["no"]}'
        os.makedirs(d + '/img', exist_ok=True)
        if not os.path.exists(d + '/fonts'):
            os.symlink('/home/claude/build/fonts', d + '/fonts')
        shutil.copy(IMG[ep['img']], d + '/img/cover.png')
        open(d + '/cards.html', 'w').write(build(ep))
        print('ok', d)
