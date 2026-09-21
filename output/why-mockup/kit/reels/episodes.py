# -*- coding: utf-8 -*-
from gen import A, W, build, burst, bubble

BASEV = '--ink:#1A1512;--paper:#FFF4E4;--bad:#FF4A26;--good:#16A460;--muted:#8C7C6D;'

# ---------------------------------------------------------------- EP01
def hook1(s, L, c):
    return 'ink', f'''
<div class="cam1" style="--d:0s;position:absolute;left:0;top:370px;width:1080px;height:1349px;transform-origin:35% 55%;animation-duration:1.2s"><img class="a kb" src="img1/cover.png" style="--d:0s;width:1080px;transform-origin:50% 55%"></div>
<div style="position:absolute;left:0;right:0;top:0;height:780px;background:var(--ink);clip-path:polygon(0 0,100% 0,100% 710px,0 770px);z-index:2"></div>
<div class="safe tp" style="z-index:3">
  {W('아이의 뻔한 거짓말,', 0.1, 0.1, '', 'font-size:50px;font-weight:900;color:var(--th2)')}
  {W('<span style="color:var(--bad)">혼내도</span> 안 줄어요', 0.45, 0.16, 'd', 'font-size:128px;margin-top:18px;white-space:nowrap', pop=True)}
  {W('거짓말을 절반으로 줄인 건<br><span style="background:var(--th2);color:var(--ink);padding:0 10px;font-weight:900">딱 한마디</span>였어요.', 0, 0.08, '', 'font-size:50px;font-weight:700;line-height:1.35;margin-top:26px;color:#fff')}
</div>
{bubble('“내가 안 했어.”', 0.35, 'left:470px;top:1010px')}'''

STAMP1 = '<div style="border:12px solid #D7261E;border-radius:26px;padding:6px 46px 14px;transform:rotate(-10deg)"><div style="font-weight:900;font-size:32px;letter-spacing:14px">판정</div><div class="d" style="font-size:170px;line-height:1">거짓</div></div>'

EP1 = dict(no=1, hook=hook1, hook_sfx=[(0.02,'swish'),(0.35,'pop')],
  vars=BASEV+'--th:#FF4A26;--on-th:#fff;--th2:#FFD233;--lead:#FF4A26;--lead-dark:#FFD233;--tagc:#FFD233;--bubbg:#FFD233;--r:24px;--rb:26px;--rl:50%;--rbadge:26px;',
  css='''.qchip,.vchip{background:var(--bad);color:#fff;border:5px solid var(--ink);box-shadow:6px 6px 0 var(--ink);transform:rotate(-2deg)}
.tchip{background:var(--th2);color:var(--ink);transform:rotate(-2deg)}
.hl{background:linear-gradient(transparent 58%,var(--th2) 58%,var(--th2) 92%,transparent 92%)}''',
  scenes=[
   ('hook', 1.2, {}),
   ('context', 5.8, dict(lead='이런 적 있죠?', l1='바닥에 컵이 깨져 있어서<br>“네가 그랬어?” 물었더니,', key='“내가 안 했어.”',
        l2='뻔히 보이는 거짓말.<br>그래서 보통 이렇게 말하죠.', img='img1/scold.png', pos='50% 28%', focus='72% 25%',
        bub='“거짓말하면 혼난다고 했지!”', think='혼날까 봐 그런 건데…')),
   ('super', 5.8, dict(l1='4~8세 아이 372명을 실험해 보니', key='‘혼난다’는 말은<br><span style="color:var(--th2)">거짓말을 줄이지<br>못했어요.</span>',
        l2='대신 딱 한마디를 들은 아이들은<br>거짓말한 비율이', **{'from':87,'to':46}, tease='그 한마디, 뭘까요?')),
   ('quiz', 5.2, dict(bg='th2', q='어떤 한마디가<br>아이를 더 솔직하게<br>만들까요?',
        opts=[('A','“거짓말하면 혼날 줄 알아.”'),('B','“사실대로 말하는 게 옳은 일이야.”'),('C','“사실대로 말해주면<br>난 정말 기쁠 거야.”')])),
   ('bars', 6.6, dict(ans='C', head='“사실대로 말해주면<br>난 정말 기쁠 거야.”', hs=74, sub='몰래 본 아이 중 거짓말한 비율',
        bars=[('한마디 없음',87,'bad'),('B 옳은 일이야',66,'mid'),('C 기쁠 거야',46,'good')],
        note='‘혼날 거야’ 경고만으로는<br><b style="font-weight:900" class="bad">거짓말이 줄지 않았어요.</b>',
        exp='4~8세 372명 · 숨은 카메라 실험 · 한마디는 연구자가 건넸어요')),
   ('twist', 5.0, dict(chip='반전', head='‘옳은 일이야’에<br><span class="bad">‘혼날 줄 알아’</span>를 더하면',
        a=(45,'‘옳은 일이야’만','good'), b=(86,'+ ‘혼날 줄 알아’','bad',45), arrow=True,
        line='겁이 나면 <span style="color:var(--th2)">‘옳은 일’은<br>들리지 않아요.</span>')),
   ('verdict', 3.8, dict(stmt='혼내면<br>거짓말이 줄어든다', stamp=STAMP1, line='혼내기보다<br>“말해줘서 고마워”가 먼저.')),
   ('script', 6.2, dict(head='그래서 오늘 밤엔<br><span class="hl">이 한마디</span>', no='“거짓말하면 혼날 줄 알아.”',
        yes='“사실대로 말해주면<br>엄마는 정말 기쁠 거야.”', img='img1/thanks.png', pos='50% 55%',
        bl='“…내가 깼어.”', br='“말해줘서 고마워!”', cta='저장해 두고 그 순간 꺼내 쓰세요')),
   ('cta', 4.0, dict(next_no=2, next='어린이집에서 우는 아이는<br>적응을 못 하는 걸까요?')),
  ])

# ---------------------------------------------------------------- EP02
def hook2(s, L, c):
    card = lambda side, img, pos, lab, labbg, labc, anim, d, rot: f'''
<div class="a {anim}" style="--d:{d}s;position:absolute;{side}:50px;top:780px;width:462px;height:790px;z-index:4">
  <div style="width:100%;height:100%;transform:rotate({rot}deg);background:#fff;border:7px solid var(--ink);border-radius:32px;box-shadow:12px 12px 0 var(--ink);overflow:hidden;display:flex;flex-direction:column">
    <div style="flex:1;overflow:hidden;background:#FFF4E4"><img src="{img}" style="width:100%;height:100%;object-fit:cover;object-position:{pos}"></div>
    <div style="border-top:7px solid var(--ink);text-align:center;font-weight:900;font-size:46px;padding:20px 0;background:{labbg};color:{labc}">{lab}</div></div></div>'''
    return 'th', f'''
<div class="safe tp">
  {W('어린이집 첫 등원,', 0.1, 0.1, '', 'font-size:50px;font-weight:900;color:var(--th2)')}
  {W('더 많이 운 아이가<br><span style="color:var(--th2)">애착이 더 튼튼</span>했어요', 0.35, 0.1, 'd', 'font-size:112px;line-height:1.1;margin-top:16px;color:#fff', pop=True)}
  {W('덜 우는 아이도 속은 똑같이 힘들었어요.', 0, 0.06, '', 'font-size:44px;font-weight:700;margin-top:24px;color:#fff')}
</div>
{card('left','img2/crop_cry.png','50% 40%','많이 우는 아이','var(--bad)','#fff','',0,-2.5)}
{card('right','img2/crop_calm.png','50% 38%','덜 우는 아이','#fff','var(--ink)','',0,2.5)}
{burst(540, 1180, 0.4, '#FFD233', 14)}
<div class="a stamp" style="--d:0.3s;position:absolute;left:440px;top:1080px;z-index:8">
  <div class="d" style="width:200px;height:200px;border-radius:50%;background:#FFD233;color:var(--ink);border:9px solid var(--ink);box-shadow:9px 9px 0 var(--ink);display:flex;align-items:center;justify-content:center;font-size:96px;transform:rotate(-8deg)">VS</div></div>'''

STAMP2 = '<div style="width:300px;height:300px;border:12px solid #D7261E;border-radius:50%;display:flex;flex-direction:column;align-items:center;justify-content:center;transform:rotate(8deg);background:rgba(255,244,228,.95)"><div style="font-weight:900;font-size:30px;letter-spacing:12px">판정</div><div class="d" style="font-size:130px;line-height:1">거짓</div></div>'

EP2 = dict(no=2, hook=hook2, hook_sfx=[(0.02,'swish'),(0.3,'stamp')],
  vars=BASEV+'--th:#2F55F5;--on-th:#fff;--th2:#FFB4CE;--lead:#2F55F5;--lead-dark:#FFB4CE;--tagc:#FFB4CE;--bubbg:#FFB4CE;--r:36px;--rb:999px;--rl:50%;--rbadge:50%;',
  css='''.qchip,.vchip{background:var(--th);color:#fff;border:5px solid var(--ink);border-radius:999px;box-shadow:6px 6px 0 var(--ink);transform:rotate(-3deg)}
.tchip{background:var(--th2);color:var(--ink);border-radius:999px;transform:rotate(-3deg)}
.hl{background:var(--th2);border-radius:12px;padding:0 10px}
.badge{width:210px;height:210px}
.stampbox{background:transparent}''',
  scenes=[
   ('hook', 1.2, {}),
   ('context', 5.8, dict(lead='이런 아침 있죠?', l1='어린이집 현관에서<br>아이가 엄마 손을 붙잡고,', key='“엄마, 가지 마!”',
        l2='마음은 급하고, 괜히 비교도 되죠.<br>그래서 보통 이렇게 달래죠.', img='img2/gate.png', pos='50% 40%', focus='35% 40%',
        bub='“울지 말고 얼른 들어가~”', think='(저 집 애는 안 우는데…)')),
   ('super', 5.8, dict(l1='15개월 아기 70명의 침으로<br>스트레스 호르몬을 재 보니', key='덜 운다고<br><span style="color:var(--th2)">덜 힘든 게<br>아니었어요.</span>',
        l2='엄마가 떠나고 한 시간,<br>스트레스 호르몬은 집보다', static='75~100%↑', tease='그럼 많이 운 건 누구였을까요?')),
   ('quiz', 5.2, dict(bg='th2', q='엄마와 헤어질 때<br>더 많이 운 아이는<br>누구였을까요?',
        opts=[('A','엄마와 애착이 약한 아이'),('B','원래 예민한 아이'),('C','엄마와 애착이 튼튼한 아이')])),
   ('compare', 6.8, dict(ans='C', head='더 많이 운 건<br><span class="hl">애착이 튼튼한</span><br>아기였어요', hs=76,
        cols=[dict(h='애착이 튼튼한 아기', c='var(--th)', rows=['<b style="font-family:Black Han Sans;font-weight:400;font-size:54px">더 많이 울었어요</b>','많이 울수록<br>스트레스도 높았어요','→ 힘든 만큼<br>울음으로 알렸어요']),
              dict(h='애착이 약한 아기', c='#B9A898', rows=['<b style="font-family:Black Han Sans;font-weight:400;font-size:54px">덜 울었어요</b>','그런데 스트레스는<br>똑같이 높았어요','→ 힘들어도<br>티를 덜 냈어요'])])),
   ('facts', 5.4, dict(chip='하나 더', head='엄마랑 같이<br>등원한 날이 <span style="color:var(--th2)">많을수록</span>',
        facts=[dict(k='3개월 뒤', c='var(--th2)', v='엄마와의 애착이 <b style="color:#fff;font-weight:900">튼튼하게 남았어요.</b><br>약했던 아기는 <b style="color:#fff;font-weight:900">튼튼해지기도</b> 했어요.'),
               dict(k='다만', c='#FF8B73', v='스트레스는 금방 사라지지 않았어요.<br><b style="color:#fff;font-weight:900">5개월 뒤에도 집에서보다 높았어요.</b>')])),
   ('verdict', 3.8, dict(stmt='안 우는 아이가<br>더 잘 적응한 거다', stamp=STAMP2, line='우는 건 힘들다는 신호예요.<br>막지 말고 받아 주세요.')),
   ('script', 6.2, dict(head='그래서 내일 아침엔<br><span class="hl">이 한마디</span>', no='“울지 말고 얼른 들어가.”',
        yes='“울어도 괜찮아.<br>이따 꼭 데리러 올게.”', img='img2/play.png', pos='50% 55%',
        bl='“엄마 여기 있지?”', br='“응, 엄마 여기 있어.”', cta='저장해 두고 그 아침 꺼내 쓰세요')),
   ('cta', 4.0, dict(next_no=3, next='우리 아이가 산만한 걸까요,<br>교실이 산만한 걸까요?')),
  ])

# ---------------------------------------------------------------- EP03
def hook3(s, L, c):
    return 'th2', f'''
<div class="safe tp">
  {W('“집중 좀 해!” 해도 자꾸 두리번대는 아이,', 0.1, 0.06, '', 'font-size:44px;font-weight:900')}
  {W('산만한 건<br><span style="color:#fff;-webkit-text-stroke:7px var(--ink);paint-order:stroke fill">아이 탓</span>이<br>아니었어요', 0.45, 0.14, 'd', 'font-size:162px;line-height:1.02;margin-top:22px', pop=True)}
</div>
<div style="position:absolute;left:64px;top:930px;width:430px;font-size:44px;font-weight:700;line-height:1.45">같은 아이, 같은 수업.<br><b style="font-weight:900;background:#fff;padding:0 8px">딱 하나</b> 바꿨더니<br>집중을 더 잘했어요.</div>
<div style="position:absolute;left:64px;top:1170px;background:var(--ink);color:#fff;font-weight:900;font-size:32px;padding:12px 20px;border-radius:12px">유치원생 24명 실험</div>
<div style="position:absolute;right:40px;top:920px;width:560px;height:700px;z-index:6">
  <div style="width:100%;height:100%;background:#fff;border:7px solid var(--ink);border-radius:18px;padding:14px;box-shadow:12px 12px 0 var(--ink);transform:rotate(3deg);overflow:hidden">
    <div style="width:100%;height:100%;overflow:hidden;border-radius:8px"><img class="a kb" src="img3/cover.png" style="--d:0s;width:100%;height:100%;object-fit:cover;object-position:40% 60%"></div></div></div>
{bubble('“집중 좀 해!”', 0.3, 'right:30px;top:850px', bg='transform:rotate(3deg);background:var(--th)', origin='right bottom').replace('z-index:6','z-index:7')}
{bubble('(저기 무지개다…)', 0.55, 'left:300px;top:1500px', cls='think hand', origin='left').replace('z-index:6','z-index:7')}'''

STAMP3 = '<div style="border:8px double #D7261E;outline:5px solid #D7261E;outline-offset:8px;border-radius:6px;padding:8px 40px 14px;transform:rotate(-7deg);background:rgba(255,244,228,.95)"><div style="font-weight:900;font-size:30px;letter-spacing:14px">판정</div><div class="d" style="font-size:150px;line-height:1">거짓</div></div>'

EP3 = dict(no=3, hook=hook3, hook_sfx=[(0.02,'swish'),(0.3,'pop'),(0.55,'pop')],
  vars=BASEV+'--th:#12B5A5;--on-th:#1A1512;--th2:#C9B6FF;--lead:#0E8C80;--lead-dark:#12B5A5;--tagc:#12B5A5;--bubbg:#12B5A5;--r:18px;--rb:16px;--rl:14px;--rbadge:18px;',
  css='''.qchip,.tchip,.vchip{background:rgba(201,182,255,.92);color:var(--ink);transform:rotate(2deg);clip-path:polygon(2% 0,98% 4%,100% 50%,97% 100%,3% 96%,0 50%)}
.qchip{background:#fff}
.hl{text-decoration:underline wavy var(--th);text-decoration-thickness:6px;text-underline-offset:14px}
.opt i{background:var(--th2);color:var(--ink);border:4px solid var(--ink)}
.stampbox{background:transparent}''',
  scenes=[
   ('hook', 1.2, {}),
   ('context', 5.8, dict(lead='이런 적 있죠?', l1='책상도 새로 사 주고<br>벽도 예쁘게 꾸며 줬는데,', key='5분도 못 앉아 있어요.', ks=104,
        l2='눈이 자꾸 벽으로 가요.<br>그래서 보통 이렇게 말하죠.', img='img3/desk.png', pos='50% 35%', focus='40% 40%',
        bub='“집중 좀 해!”', think='(저기 곰돌이다…)')),
   ('super', 5.8, dict(l1='유치원생 24명이<br>같은 수업을 여섯 번 받았더니', key='아이는 그대로인데<br><span style="color:var(--th)">집중이 좋아졌어요.</span>',
        l2='딱 하나 바꿨더니<br>수업 중 <b style="color:#fff;font-weight:900">집중 못 한 시간</b>이', **{'from':39,'to':28}, tease='뭘 바꿨을까요?')),
   ('quiz', 5.2, dict(bg='th', q='무엇을 바꿨더니<br>아이가 더<br>집중했을까요?',
        opts=[('A','수업을 더 쉽게 했어요'),('B','아이를 앞자리에 앉혔어요'),('C','교실 벽 장식을 걷어냈어요')])),
   ('bars', 6.2, dict(ans='C', head='바꾼 건<br><span class="hl">교실 벽</span>뿐이었어요', hs=78, sub='수업 중 집중 못 한 시간',
        bars=[('벽이 빽빽한 교실',39,'bad'),('벽이 텅 빈 교실',28,'good')],
        note='선생님도, 수업 내용도<br><b style="font-weight:900">똑같았어요.</b>',
        exp='유치원생 24명 · 같은 수업 6번 (빽빽 3번 / 텅 빈 3번)')),
   ('twist', 5.2, dict(chip='하나 더', head='배운 것도<br><span style="color:var(--th)">달랐어요</span>', l='수업 끝나고 본 퀴즈에서 맞힌 비율',
        a=(55,'벽이 텅 빈 교실','good'), b=(42,'벽이 빽빽한 교실','bad'),
        line='장식이 나쁜 게 아니라<br><span style="color:var(--th2)">너무 많은 게 문제였어요.</span>')),
   ('verdict', 3.8, dict(stmt='예쁘게 꾸며 주면<br>집중이 잘 된다', stamp=STAMP3, line='바꿀 건 아이가 아니라<br>아이 눈앞의 벽.')),
   ('script', 6.2, dict(head='그래서 오늘 저녁엔<br><span class="hl">이렇게</span> 해요', no='“집중 좀 해. 왜 자꾸 딴 데 봐.”',
        yes='“앉는 자리 앞만<br>같이 비워 볼까?”', img='img3/calm.png', pos='50% 45%',
        bl='“여기서 하니까 좋아.”', br='“눈앞이 깔끔하지?”', cta='저장해 두고 그 자리에서 꺼내요')),
   ('cta', 4.0, dict(next_no=4, next='하지 말라고 했는데<br>왜 또 할까요?')),
  ])

# ---------------------------------------------------------------- EP04
def hook4(s, L, c):
    line = lambda who, txt, d, side, bg, fg: f'''
<div class="a {'sl' if side=='left' else 'sr'}" style="--d:{d}s;display:flex;align-items:center;gap:22px;margin-top:22px;{'justify-content:flex-end;flex-direction:row-reverse' if side=='right' else ''}">
  <span style="flex:none;font-size:30px;font-weight:900;padding:10px 20px;border-radius:999px;border:4px solid var(--ink);background:#fff">{who}</span>
  <b style="font-size:52px;font-weight:900;background:{bg};color:{fg};border:6px solid var(--ink);border-radius:26px;padding:20px 32px;box-shadow:8px 8px 0 var(--ink)">{txt}</b></div>'''
    return 'th2', f'''
<div class="safe tp">
  {W('“하지 말랬지!” 해도 또 하는 아이,', 0.1, 0.08, '', 'font-size:46px;font-weight:900;color:#B35A00')}
  {W('말을 안 듣는 게<br>아니었어요', 0.4, 0.14, 'd', 'font-size:138px;line-height:1.06;margin-top:16px', pop=True)}
  {W('아이는 규칙을 <b style="font-weight:900;background:#fff;padding:0 10px">정확히 알고</b> 있었어요.', 0, 0.06, '', 'font-size:44px;font-weight:700;margin-top:24px')}
</div>
<div style="position:absolute;left:64px;right:64px;top:940px;z-index:5">
  {line('엄마', '“소파에서 뛰지 마.”', 0.30, 'left', '#fff', 'var(--ink)')}
  {line('아이', '“응, 알겠어.”', 0.55, 'right', 'var(--th)', '#fff')}
  {line('3초 뒤', '또 뛰고 있어요.', 0.85, 'right', 'var(--ink)', 'var(--paper)')}
</div>'''

STAMP4 = '<div style="border:10px solid #D7261E;color:#D7261E;padding:10px 44px 16px;background:rgba(255,244,228,.95);transform:rotate(-8deg);clip-path:polygon(18% 0,82% 0,100% 22%,100% 78%,82% 100%,18% 100%,0 78%,0 22%)"><div style="font-weight:900;font-size:30px;letter-spacing:12px">판정</div><div class="d" style="font-size:150px;line-height:1">거짓</div></div>'

EP4 = dict(no=4, hook=hook4, hook_sfx=[(0.02,'swish'),(0.3,'pop'),(0.55,'pop'),(0.85,'stamp')],
  vars=BASEV+'--th:#FF8A1F;--on-th:#1A1512;--th2:#9ED8FF;--lead:#D96A00;--lead-dark:#FF8A1F;--tagc:#FF8A1F;--bubbg:#FF8A1F;--r:22px;--rb:22px;--rl:50%;--rbadge:22px;',
  css='''.qchip,.vchip{background:var(--th);color:#fff;border:4px solid var(--ink);box-shadow:5px 5px 0 var(--ink);clip-path:polygon(0 0,100% 0,90% 50%,100% 100%,0 100%);padding-right:52px}
.tchip{background:var(--th2);color:var(--ink);clip-path:polygon(0 0,100% 0,90% 50%,100% 100%,0 100%);padding-right:52px}
.hl{background:linear-gradient(transparent 62%,var(--th2) 62%,var(--th2) 96%,transparent 96%)}''',
  scenes=[
   ('hook', 1.2, {}),
   ('context', 5.8, dict(lead='이런 적 있죠?', l1='방금 “하지 마”라고 했는데<br>돌아서면 또 그러고 있어요.', key='“알겠다”고 해놓고요.', ks=100,
        l2='일부러 약 올리는 걸까요?<br>그래서 보통 이렇게 말하죠.', img='img4/scene.png', pos='50% 42%', focus='38% 40%',
        bub='“몇 번을 말해!”', think='알겠다고 했는데…')),
   ('super', 5.8, dict(l1='3~4세 아이들에게<br>카드를 나눠 놓게 해 보니', key='규칙을 맞게 말하면서<br><span style="color:var(--th2)">손은 옛날대로<br>움직였어요.</span>',
        l2='“모양 카드는 어디?” 물으면 맞혔는데,<br>카드를 놓을 땐 색깔대로 놓은 아이가', static='거의 모두', tease='아는데 왜 못 할까요?')),
   ('quiz', 5.2, dict(bg='th2', q='규칙을 바꿔 말해줬을 때<br>3세 아이들은<br>어떻게 했을까요?',
        opts=[('A','새 규칙대로 놓았어요'),('B','헷갈려서 멈췄어요'),('C','규칙은 맞게 말하면서<br>옛날대로 놓았어요')])),
   ('compare', 6.8, dict(ans='C', head='아는 것과 하는 것이<br><span class="hl">아직 달라요</span>', hs=80,
        cols=[dict(h='“모양 카드는 어디?”', c='var(--good)', rows=['<b style="font-family:Black Han Sans;font-weight:400;font-size:54px">맞는 자리를 가리켰어요</b>','규칙을 정확히<br>알고 있었어요','→ 머리로는<br>이미 알아요']),
              dict(h='카드를 놓게 하면', c='var(--th)', rows=['<b style="font-family:Black Han Sans;font-weight:400;font-size:54px">색깔대로 놓았어요</b>','바로 직전에 말한<br>규칙인데도요','→ 손이 아직<br>못 따라가요'])])),
   ('facts', 5.4, dict(chip='하나 더', head='그럼 더 세게 하면<br><span style="color:var(--th2)">들을까요?</span>',
        facts=[dict(k='아이 16만 명을 모아 보니', c='var(--th2)', v='체벌은 17가지 결과 중 <b style="color:#fff;font-weight:900">13가지</b>에서<br>나쁜 쪽과 이어졌어요.'),
               dict(k='좋은 쪽으로 이어진 결과는', c='#FFB78B', v='<b style="color:#fff;font-weight:900">하나도 없었어요.</b>')])),
   ('verdict', 3.8, dict(stmt='말로 안 들으면<br>더 세게 해야 한다', stamp=STAMP4, line='아직 자라는 중인 건<br>“멈추는 힘”이에요.')),
   ('script', 6.2, dict(head='그래서 오늘 저녁엔<br><span class="hl">이렇게</span>', no='“몇 번을 말해! 하지 말랬지.”',
        yes='“여기서 뛰면 다쳐.<br>내려와서 같이 하자.”', img='img4/calm.png', pos='50% 48%',
        bl='“…알겠어.”', br='“내려와서 같이 하자.”', cta='같은 말을 또 하게 되는 게 정상이에요')),
   ('cta', 4.0, dict(next_no=5, next='“왜?”를 백 번 묻는 건<br>관심 끌려는 걸까요?')),
  ])

# ---------------------------------------------------------------- EP05
def hook5(s, L, c):
    return 'th2', f'''
<div class="safe tp">
  {W('“왜? 왜? 왜?” 하루 종일 묻는 아이,', 0.1, 0.08, '', 'font-size:46px;font-weight:900;color:#B31438')}
  {W('관심 끌려는 게<br>아니었어요', 0.4, 0.14, 'd', 'font-size:146px;line-height:1.06;margin-top:16px', pop=True)}
  {W('제대로 된 답을 들으면<br><b style="font-weight:900;background:#fff;padding:0 10px">그 질문을 멈췄거든요.</b>', 0, 0.06, '', 'font-size:44px;font-weight:700;line-height:1.4;margin-top:24px')}
</div>
<div style="position:absolute;left:0;right:0;bottom:0;height:880px;overflow:hidden;border-top:8px solid var(--ink);z-index:4">
  <img class="a kb" src="img5/cover.png" style="--d:0s;width:100%;margin-top:-14%">
</div>
{bubble('“이건 왜 이래?”', 0.35, 'left:80px;bottom:700px', bg='background:var(--th);color:#fff').replace('z-index:6','z-index:7')}
{bubble('“그럼 저건 왜?”', 0.6, 'right:70px;bottom:560px', bg='background:#fff').replace('z-index:6','z-index:7')}'''

STAMP5 = '<div style="border:10px solid #D7261E;color:#D7261E;padding:10px 46px 18px;background:rgba(255,244,228,.95);transform:rotate(-7deg);clip-path:polygon(0 0,100% 0,100% 100%,50% 86%,0 100%)"><div style="font-weight:900;font-size:30px;letter-spacing:12px">판정</div><div class="d" style="font-size:146px;line-height:1">거짓</div></div>'

EP5 = dict(no=5, hook=hook5, hook_sfx=[(0.02,'swish'),(0.35,'pop'),(0.6,'pop')],
  vars=BASEV+'--th:#E8385A;--on-th:#fff;--th2:#FFE68A;--lead:#C41F41;--lead-dark:#FFE68A;--tagc:#FFE68A;--bubbg:#FFE68A;--r:30px;--rb:30px;--rl:50%;--rbadge:30px;',
  css='''.qchip,.vchip{background:var(--th);color:#fff;border:4px solid var(--ink);border-radius:999px;box-shadow:5px 5px 0 var(--ink)}
.tchip{background:var(--th2);color:var(--ink);border-radius:999px}
.hl{background:linear-gradient(transparent 84%,var(--th) 84%,var(--th) 90%,transparent 90%),linear-gradient(transparent 96%,var(--th) 96%,var(--th) 99%,transparent 99%)}''',
  scenes=[
   ('hook', 1.2, {}),
   ('context', 5.8, dict(lead='이런 적 있죠?', l1='대답해 주면 또 “왜?”<br>또 대답하면 또 “왜?”', key='“이제 그만 좀…”', ks=104,
        l2='진짜 궁금한 걸까요,<br>그냥 말을 걸고 싶은 걸까요?', img='img5/again.png', pos='50% 42%', focus='62% 40%',
        bub='“이제 그만 물어봐~”', think='아직 모르겠는데…')),
   ('super', 5.8, dict(l1='아이와 어른의 대화를<br>통째로 받아 적어 세어 보니', key='한 시간에<br><span style="color:var(--th2)">107개</span>를<br>물었어요.',
        l2='그중 답을 구하는 질문이', static='76개', tease='그럼 답을 주면 어떻게 될까요?')),
   ('quiz', 5.2, dict(bg='th2', q='제대로 된 답을<br>해 줬을 때<br>어떻게 됐을까요?',
        opts=[('A','신나서 더 많이 물었어요'),('B','상관없이 똑같이 물었어요'),('C','그 질문을 멈추고<br>다음으로 넘어갔어요')])),
   ('compare', 6.8, dict(ans='C', head='아이가 구하던 건<br><span class="hl">관심이 아니라 답</span>', hs=78,
        cols=[dict(h='제대로 된 답을 받으면', c='var(--good)', rows=['<b style="font-family:Black Han Sans;font-weight:400;font-size:52px">그 질문을 멈췄어요</b>','그리고 다음 것을<br>물었어요','→ 필요한 걸<br>받았으니까요']),
              dict(h='답이 시원찮으면', c='var(--th)', rows=['<b style="font-family:Black Han Sans;font-weight:400;font-size:52px">다시 물었어요</b>','같은 것을<br>또 물었어요','→ 아직<br>못 받았으니까요'])])),
   ('twist', 5.2, dict(chip='하나 더', head='질문도 같이<br><span style="color:var(--th2)">자라고 있었어요</span>', l='질문 가운데 «왜 그래?»처럼 설명을 구한 비율',
        a=(4,'두 살 무렵',''), b=(30,'다섯 살','good'), arrow=True,
        line='“이게 뭐야?”에서 <span style="color:var(--th2)">“왜 그래?”</span>로요.')),
   ('verdict', 3.8, dict(stmt='“왜?”를 반복하는 건<br>관심 끌려는 거다', stamp=STAMP5, line='“왜?”가 느는 건<br>더 깊이 알고 싶어진 신호.')),
   ('script', 6.2, dict(head='그래서 “왜?”가 오면<br><span class="hl">이렇게</span>', no='“그건 그냥 그런 거야.”',
        yes='“음, 왜 그럴까?<br>같이 찾아볼까?”', img='img5/together.png', pos='50% 50%',
        bl='“이게 왜 이래?”', br='“같이 찾아볼까?”', cta='모를 땐 모른다고 해도 괜찮아요')),
   ('cta', 4.0, dict(next_no=6, next='혼잣말하는 아이,<br>아직 미숙한 걸까요?')),
  ])

# ---------------------------------------------------------------- EP06
def hook6(s, L, c):
    mut = lambda txt, d, pos, rot: f'''<div class="a pop" style="--d:{d}s;position:absolute;{pos};z-index:7;transform-origin:left bottom">
  <div class="hand" style="font-size:46px;font-weight:700;background:#FFFDF6;border:5px dashed var(--ink);border-radius:28px;padding:10px 26px;white-space:nowrap;transform:rotate({rot}deg)">{txt}</div></div>'''
    return 'th2', f'''
<div class="safe tp">
  {W('혼자 중얼중얼하는 아이,', 0.1, 0.08, '', 'font-size:46px;font-weight:900;color:#5B34C0')}
  {W('미숙한 게<br>아니었어요', 0.4, 0.14, 'd', 'font-size:156px;line-height:1.04;margin-top:16px', pop=True)}
  {W('소리 내서 <b style="font-weight:900;background:#fff;padding:0 10px">자기를 조종하는 중</b>이에요.', 0, 0.06, '', 'font-size:44px;font-weight:700;margin-top:24px')}
</div>
<div style="position:absolute;left:0;right:0;bottom:0;height:900px;overflow:hidden;border-top:8px solid var(--ink);z-index:4">
  <img class="a kb" src="img6/alone.png" style="--d:0s;width:100%;margin-top:-20%">
</div>
{mut('“빨간 거 먼저…”', 0.35, 'left:70px;bottom:700px', -4)}
{mut('“아니다, 이거부터”', 0.6, 'right:60px;bottom:560px', 3)}
{mut('“됐다!”', 0.85, 'left:120px;bottom:420px', 2)}'''

STAMP6 = '<div style="width:300px;height:300px;border:11px solid #D7261E;outline:5px solid #D7261E;outline-offset:10px;border-radius:50%;color:#D7261E;background:rgba(255,244,228,.95);display:flex;flex-direction:column;align-items:center;justify-content:center;transform:rotate(-8deg)"><div style="font-weight:900;font-size:28px;letter-spacing:11px">판정</div><div class="d" style="font-size:126px;line-height:1">거짓</div></div>'

EP6 = dict(no=6, hook=hook6, hook_sfx=[(0.02,'swish'),(0.35,'pop'),(0.6,'pop'),(0.85,'pop')],
  vars=BASEV+'--th:#7B4FE0;--on-th:#fff;--th2:#D4F55C;--lead:#5B34C0;--lead-dark:#D4F55C;--tagc:#D4F55C;--bubbg:#D4F55C;--r:16px;--rb:18px;--rl:12px;--rbadge:16px;',
  css='''.qchip,.vchip{background:var(--th);color:#fff;clip-path:polygon(14px 0,100% 0,100% calc(100% - 14px),calc(100% - 14px) 100%,0 100%,0 14px);filter:drop-shadow(5px 5px 0 var(--ink))}
.tchip{background:var(--th2);color:var(--ink);clip-path:polygon(14px 0,100% 0,100% calc(100% - 14px),calc(100% - 14px) 100%,0 100%,0 14px)}
.hl{background:var(--th2);padding:2px 10px;box-shadow:4px 4px 0 var(--ink)}''',
  scenes=[
   ('hook', 1.2, {}),
   ('context', 5.8, dict(lead='이런 적 있죠?', l1='블록을 쌓으면서 혼자 중얼중얼.<br>퍼즐을 맞추면서도 계속 말해요.', key='“누구랑 얘기해?”', ks=100,
        l2='물어봐도 대답이 없어요.<br>혼자 하는 말이거든요.', img='img6/watch.png', pos='50% 44%', focus='62% 45%',
        bub='“혼자 뭐라고 하는 거야?”', think='다음은 파란 거…')),
   ('super', 5.8, dict(l1='아이 72명에게<br>같은 과제를 두 번 시켜 보니', key='소리 내서 말하며<br>할 때 <span style="color:var(--th2)">더 잘했어요.</span>',
        l2='한 번은 말없이, 또 한 번은 말하면서.<br>같은 아이, 같은 과제였는데', static='더 잘했어요', tease='혼잣말이 뭘 하는 걸까요?')),
   ('quiz', 5.2, dict(bg='th2', q='아이가 혼잣말을<br>«더 많이» 하는 건<br>어떤 때였을까요?',
        opts=[('A','심심할 때'),('B','혼자 있을 때'),('C','하는 일이 어려울 때')])),
   ('compare', 6.8, dict(ans='C', head='혼잣말은 막을 버릇이 아니라<br><span class="hl">쓰고 있는 도구</span>', hs=72,
        cols=[dict(h='말없이 했을 때', c='#B9A898', rows=['<b style="font-family:Black Han Sans;font-weight:400;font-size:52px">평소만큼</b>','입을 다물고<br>혼자 풀었어요','→ 도구 없이<br>한 셈이에요']),
              dict(h='말하면서 했을 때', c='var(--th)', rows=['<b style="font-family:Black Han Sans;font-weight:400;font-size:52px">더 잘했어요</b>','두 집단 모두<br>성적이 올랐어요','→ 어려울수록<br>더 많이 나와요'])])),
   ('facts', 5.4, dict(chip='하나 더', head='혼잣말이 유난히<br><span style="color:var(--th2)">많던 아이들은</span>',
        facts=[dict(k='스스로 하는 혼잣말이', c='var(--th2)', v='<b style="color:#fff;font-weight:900">더 많았고,</b> 과제 성적은<br><b style="color:#fff;font-weight:900">다른 아이들과 같았어요.</b>'),
               dict(k='네 살에서 여섯 살 사이', c='#C9A8FF', v='가장 많이 나오고, 그 뒤엔<br>소리가 작아지다 <b style="color:#fff;font-weight:900">속으로 들어가요.</b>')])),
   ('verdict', 3.8, dict(stmt='혼잣말하는 아이는<br>아직 미숙한 거다', stamp=STAMP6, line='소리 내서<br>자기를 조종하는 연습이에요.')),
   ('script', 6.2, dict(head='그래서 중얼거릴 땐<br><span class="hl">이렇게</span>', no='“조용히 해. 혼자 뭐라는 거야.”',
        yes='“말하면서 해도 돼.”', img='img6/let.png', pos='50% 48%',
        bl='“이거 여기에…”', br='(그냥 지켜봐요)', cta='막지 않는 게 도와주는 거예요')),
   ('cta', 4.0, dict(next_no=7, next='어떤 육아 속설이 궁금하세요?<br>댓글로 알려주세요.')),
  ])

EPISODES = [EP1, EP2, EP3, EP4, EP5, EP6]

if __name__ == '__main__':
    import json
    meta = {}
    for ep in EPISODES:
        html, T, ev = build(ep)
        open(f'ep{ep["no"]}.html', 'w', encoding='utf-8').write(html)
        meta[ep['no']] = T
        json.dump(ev, open(f'sfx{ep["no"]}.json', 'w'))
        tt, sc = 0.0, []
        for kind, L, _ in ep['scenes']:
            sc.append([tt, kind]); tt += L
        json.dump(sc, open(f'scenes{ep["no"]}.json', 'w'))
        print(ep['no'], round(T, 2), 's')
    json.dump(meta, open('meta.json', 'w'))
