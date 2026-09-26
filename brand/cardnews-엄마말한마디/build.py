# -*- coding: utf-8 -*-
"""리틀테일 새 시리즈 「엄마 말 한 마디」 — 심플 리스트형 카드뉴스 생성기
구성: 표지 → 혹시 이렇게 말하고 있나요? → ①~N (✕ → ○) → 저장용 한 장 요약 + 팔로우
사용: python3 build.py  →  ep1/ ep2/ ep3/ cards.html  →  python3 render_cards.py ep1"""
import os, shutil

IMG = {
    'scold': '/home/claude/reels/img1/scold.png',
    'draw': '/home/claude/reels/img3/calm.png',
    'again': '/home/claude/reels/img4/calm.png',
    'acc': '/home/claude/b456/ep4/img/acc.png',
    'meal': '/home/claude/b456/ep5/img/cover.png',
    'screen': '/home/claude/b456/ep4/img/scene.png',
    'book': '/home/claude/reels/img5/together.png',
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
  intro_why='아이한테 중요한 건 누가 잘못했는지가 아니라<br><b>엄마가 누구 편인지</b>예요.<br>그래서 엄마가 한쪽 손을 들어 주는 순간<br>싸움이 엄마를 차지하는 일로 바뀌어요.',
  items=[
    dict(title='네가 형이니까 참아', bad=['네가 형이니까 참아.', '동생한테 양보해야지.'],
         why='형이라서 참으라고 하면<br>큰아이는 자기만 늘 손해를 본다고 느껴요.<br>그 억울함이 쌓이면<br>동생을 더 미워하게 되고요.',
         good=['너도 그거 갖고 싶었구나.', '속상했겠다. 같이 방법을 찾아보자.'],
         sum='나이보다 마음을 먼저 봐 주세요.'),
    dict(title='누가 먼저 그랬어?', bad=['누가 먼저 그랬어?', '누가 잘못했는지 말해 봐.'],
         why='누가 먼저였는지를 물으면<br>아이들은 서로 “쟤가 먼저 그랬어!” 하고<br>엄마한테 이르기부터 해요.<br>정작 엄마는 못 본 일이라 알 수도 없고요.',
         good=['둘 다 화가 많이 났구나.', '이제 어떻게 하면 좋을까?'],
         sum='누가 먼저였는지는 넘어가고,<br>다음에 어떻게 할지만 정해요.'),
    dict(title='동생 좀 보고 배워', bad=['동생은 안 그러잖아.', '형 좀 보고 배워.'],
         why='동생이랑 비교하면<br>아이는 동생을 이겨야 할 상대로 보게 돼요.<br>칭찬을 받은 쪽도<br>형 눈치를 보느라 편하지 않고요.',
         good=['네가 먼저 “미안해” 해서 멋졌어.'], short='네가 먼저 사과해서 멋졌어.',
         sum='칭찬도 꾸중도 한 명씩 따로 하세요.'),
    dict(title='둘 다 똑같아!', bad=['둘 다 똑같아!', '시끄러워, 둘 다 방에 들어가!'],
         why='둘 다 혼나면<br>억울한 쪽은 말도 못 하고 끝나요.<br>풀리지 않은 마음이 남으니까<br>조금 뒤에 또 싸우게 되고요.',
         good=['한 명씩 말해 볼래?', '엄마가 둘 다 들을게.'],
         sum='혼내기 전에 한 번씩 말하게 해 주세요.'),
  ],
  sum_title='형제 싸움, 이 말로 바꿔요',
  closing='※ 누가 다칠 것 같을 땐<br>말보다 <b>떼어 놓는 것</b>부터예요.',
  cta_hook='다음 싸움은… 오늘 저녁이에요 🙃', cta_save='싸움 터지기 직전에 꺼내 보게', cta_share='형제 키우는 친구에게 보내 주세요',
  next='아이 자존감 낮추는 칭찬 4가지')

EP2 = dict(no=2, bg='#E6F0E8', acc='#D5E6D8', accd='#5C9A75', img='draw', pos='50% 50%',
  title='아이 자존감<br><span class="mark">낮추는 칭찬</span><br>4가지',
  sub='“천재네!” 소리를 들은 아이가<br>어려운 문제는 피하게 돼요.',
  intro_sit='아이가 그림을 들고 달려와요.<br>“엄마, 이거 봐!”',
  bad_all=['천재네!', '역시 1등이야!', '세상에서 제일 잘 그렸어!', '잘했네. 근데 여기는 좀 삐뚤었다.'],
  intro_why='이런 칭찬만 듣고 자라면<br>아이는 <b>잘했을 때만 괜찮은 아이</b>라고 배워요.<br>그래서 못할 것 같은 일은<br>아예 시작하지 않게 되고요.',
  items=[
    dict(title='천재네! 똑똑하다!', bad=['천재네!', '넌 머리가 좋아서 그래.'],
         why='머리를 칭찬하면<br>잘한 이유가 타고난 것에 붙어요.<br>그래서 문제가 어려워지는 순간<br>“나 똑똑한 거 아니었나 봐” 하고 손을 놔요.',
         good=['끝까지 해 봤구나!', '이 방법은 어떻게 생각해 냈어?'],
         sum='머리 말고 방법을 칭찬해 주세요.'),
    dict(title='역시 1등이야!', bad=['역시 1등이야!', '친구보다 잘했네!'],
         why='이겼을 때만 칭찬을 받으면<br>지는 날에는 아무것도 아닌 아이가 돼요.<br>그래서 질 것 같은 일은<br>시작조차 안 하려고 해요.',
         good=['지난번보다 더 오래 했네!', '어제보다 늘었다!'],
         sum='친구 말고 어제랑 비교해 주세요.'),
    dict(title='세상에서 제일 잘 그렸어!', bad=['세상에서 제일 잘 그렸어!', '우와 완벽해! 최고야!'],
         why='칭찬을 부풀리면<br>다음에 넘어야 할 기준도 같이 올라가요.<br>자신이 없는 아이일수록<br>그 기준이 부담스러워서 피하게 되고요.',
         good=['빨강이랑 파랑을 섞었네!', '여기는 어떻게 그린 거야?'], short='빨강이랑 파랑을 섞었네!',
         sum='부풀리지 말고 본 대로 말해 주세요.'),
    dict(title='잘했네. 근데…', bad=['잘했네. 근데 여기는 좀 삐뚤었다.', '다 좋은데 색칠이 좀 그렇다.'],
         why='칭찬 뒤에 “근데”가 붙으면<br>아이 귀에는 뒷말만 남아요.<br>다음부터는 칭찬을 들어도<br>또 무슨 말이 나올까 먼저 기다리게 되고요.',
         good=['오늘은 좋았던 것만 말할게.', '다음엔 뭐 그릴 거야?'], short='오늘은 좋았던 것만 말할게.',
         sum='칭찬에 “근데”를 붙이지 마세요.'),
  ],
  sum_title='칭찬, 이렇게 바꿔요',
  closing='칭찬을 줄일 필요는 없어요.<br><b>무엇을 칭찬하는지</b>만 바꿔 주세요.',
  cta_hook='오늘도 “잘했어~” 할 거잖아요 😉', cta_save='칭찬하기 전에 한 번 꺼내 보게', cta_share='“천재네!” 자주 하는 친구에게',
  next='안 자려는 아이에게 줄여야 할 말 4가지')

EP3 = dict(no=3, notext_cover=True, bg='#ECE9F7', acc='#DFD9F0', accd='#7A6BB8', img='again', pos='50% 45%',
  title='<span class="mark">안 자려는 아이</span>에게<br>엄마가 줄여야 할 말<br>4가지', ts=84,
  sub='자라고 재촉할수록<br>아이 눈은 더 말똥말똥해져요.',
  intro_sit='밤 9시, 이제 자야 하는데<br>“안 졸려!” “더 놀 거야!”',
  bad_all=['빨리 자!', '지금 몇 시인 줄 알아?', '안 자면 도깨비 온다!', '한 번만 더 나오면 혼난다!'],
  intro_why='재촉하는 말도, 겁주는 말도<br>아이를 <b>더 못 자게 깨워요.</b><br>마음이 급해지면 몸에 힘이 들어가는데,<br>그 상태로는 잠이 안 오거든요.',
  items=[
    dict(title='빨리 자!', bad=['빨리 자!', '눈 감아, 얼른!'],
         why='“빨리”라는 말을 들으면<br>아이 마음이 급해져요.<br>급해지면 몸이 긴장하고,<br>긴장한 몸은 더 늦게 잠들어요.',
         good=['이제 불 끄고 같이 누워 보자.'],
         sum='재촉 대신 다음에 할 일을 알려 주세요.'),
    dict(title='지금 몇 시인 줄 알아?', bad=['지금 몇 시인 줄 알아?', '벌써 10시야!'],
         why='3~7살은 “10분”이 얼마나 긴지<br>아직 감이 없어요.<br>그래서 시각을 말해 줘도<br>남는 건 엄마가 화났다는 것뿐이에요.',
         good=['책 한 권 읽고 불 끄자.'],
         sum='시계 말고 순서로 말해 주세요.'),
    dict(title='안 자면 도깨비 온다!', bad=['안 자면 도깨비 온다!', '경찰 아저씨 부른다!'],
         why='무서운 말에 한두 번은 눕지만<br>아이는 어두운 방을<br>무서운 곳으로 기억하게 돼요.<br>그다음부터는 눕는 것부터 싫어지고요.',
         good=['엄마가 옆에 있을게.', '오늘 재밌었던 거 하나만 말해 줘.'],
         sum='겁 대신 옆에 있다고 말해 주세요.'),
    dict(title='한 번만 더 나오면 혼난다!', bad=['한 번만 더 나오면 혼난다!', '또 나왔어?!'],
         why='혼날까 봐 누워는 있어도<br>마음이 긴장해서 잠은 안 와요.<br>결국 참다가 또 나오게 되고요.',
         good=['물 마시고 싶으면<br>딱 한 번만 엄마 불러 줘.'], short='딱 한 번만 불러 줘.',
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
  intro_why='이 말이 쌓이면 아이한테<br>밥 먹는 시간이 <b>혼나는 시간</b>이 돼요.<br>그래서 배가 고파도<br>식탁 앞에서 먼저 버티게 되고요.',
  items=[
    dict(title='한 입만 더 먹어!', bad=['한 입만 더 먹어!', '이것까지만 먹자, 응?'],
         why='“한 입만”이 한 입으로 끝난 적이 없다는 걸<br>아이도 알고 있어요.<br>한 번 벌리면 계속 들어오니까<br>처음부터 입을 안 벌리는 거예요.',
         good=['배부르면 “배불러” 말해 줘.'], short='배부르면 말해 줘.',
         sum='얼마나 먹을지는 아이가 정하게 해 주세요.'),
    dict(title='다 먹어야 과자 줄 거야', bad=['다 먹어야 과자 줄 거야.', '밥 먹으면 사탕 줄게.'],
         why='밥에 보상을 붙이면<br>아이는 밥은 참고 먹는 거고<br>과자는 좋은 거라고 배워요.<br>먹이려던 밥이 더 싫어지는 거죠.',
         good=['간식은 3시에 먹는 거야.'], short='간식은 3시에 먹자.',
         sum='간식은 상이 아니라<br>정해진 시간에 주세요.'),
    dict(title='형은 잘 먹잖아', bad=['형은 잘 먹잖아.', '친구는 다 먹었대.'],
         why='형이랑 비교하면<br>아이는 “나는 못 먹는 애”가 돼요.<br>그 기분이 음식이랑 같이 기억되니까<br>그 반찬까지 더 싫어지고요.',
         good=['이건 아삭아삭한 소리가 나네!'], short='아삭아삭 소리 나네!',
         sum='비교 말고 음식 이야기를 해 주세요.'),
    dict(title='안 먹으면 키 안 큰다!', bad=['안 먹으면 키 안 큰다!', '이거 안 먹으면 아파!'],
         why='겁을 주면 한두 입은 먹어요.<br>대신 아이는 밥상에 앉을 때마다<br>걱정을 먼저 하게 돼요.<br>편하게 먹는 자리가 아니게 되는 거예요.',
         good=['오늘은 냄새만 맡아 볼까?', '한 번 핥아만 봐도 좋아.'], short='냄새만 맡아 볼까?',
         sum='겁 대신 냄새부터 맡게 해 주세요.'),
  ],
  sum_title='식탁에서, 이 말로 바꿔요',
  closing='처음 보는 음식은 <b>여러 번 봐야</b> 익숙해져요.<br>오늘 안 먹어도 괜찮아요.',
  cta_hook='오늘 저녁도 식탁에 앉을 거잖아요 🍚', cta_save='밥 차리기 전에 한 번 꺼내 보게', cta_share='밥 먹이느라 지친 친구에게',
  next='책 읽어 줄 때 줄여야 할 말 4가지')

EP5 = dict(no=5, bg='#F6D9DE', acc='#F0D4DC', accd='#B8657D', img='book', pos='50% 45%',
  title='<span class="mark">책 읽어 줄 때</span><br>엄마가 줄여야 할 말<br>4가지',
  sub='열심히 읽어 줄수록<br>아이는 책을 더 싫어해요.',
  intro_sit='아이가 책을 들고 와요.<br>“엄마, 이거 읽어 줘!”',
  bad_all=['이 글자 뭐야?', '또 이 책이야? 다른 거 읽자.', '가만히 좀 들어 봐.', '그래서 뭘 배웠어?'],
  intro_why='읽어 주는 내내 질문이 나오면<br>아이한테는 책이 <b>공부</b>가 돼요.<br>그래서 다음에 책을 들고 올 일이<br>점점 줄어들고요.',
  items=[
    dict(title='이 글자 뭐야?', bad=['이 글자 뭐야?', '이거 아까 읽었잖아. 뭐였지?'],
         why='읽어 주다 말고 물어보면<br>아이는 답을 맞혀야 해요.<br>틀릴까 봐 긴장하니까<br>이야기는 귀에 안 들어오고요.',
         good=['여기 강아지가<br>뭐 하고 있는 것 같아?'], short='뭐 하고 있는 것 같아?',
         sum='맞히게 하지 말고 같이 상상해 주세요.'),
    dict(title='또 이 책이야? 다른 거 읽자', bad=['또 이 책이야?', '이건 어제도 읽었잖아.'],
         why='같은 책을 다시 들을 때<br>아이는 줄거리를 이미 아니까<br>새로 나온 단어에 더 집중해요.<br>반복은 지겨운 게 아니라 배우는 중이에요.',
         good=['이 책 좋아하는구나. 또 읽자.'], short='좋아하는구나. 또 읽자.',
         sum='또 읽어 달라면 또 읽어 주세요.'),
    dict(title='가만히 좀 들어 봐', bad=['가만히 좀 들어 봐.', '끝까지 듣고 말해.'],
         why='아이가 중간에 끼어드는 건<br>딴짓이 아니라 대화예요.<br>아이가 말을 많이 할수록<br>쓸 수 있는 말이 늘어나요.',
         good=['어, 그래서<br>어떻게 됐을 것 같아?'], short='그래서 어떻게 됐을 것 같아?',
         sum='끝까지 읽는 것보다<br>같이 떠드는 게 나아요.'),
    dict(title='그래서 뭘 배웠어?', bad=['그래서 뭘 배웠어?', '이 책 교훈이 뭐야?'],
         why='마지막에 교훈을 물으면<br>책이 숙제처럼 끝나요.<br>아이는 다음 책도<br>답해야 하는 것으로 기억하고요.',
         good=['어느 장면이 제일 재밌었어?'], short='어느 장면이 제일 재밌었어?',
         sum='교훈 말고 좋았던 장면을 물어봐 주세요.'),
  ],
  sum_title='책 읽어 줄 때, 이 말로 바꿔요',
  closing='하루 한 권보다<br><b>아이가 고른 한 권</b>이 더 오래 남아요.',
  cta_hook='오늘 밤에도 “한 권만 더!” 📖', cta_save='책 펴기 전에 한 번 꺼내 보게', cta_share='매일 책 읽어 주는 친구에게',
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
