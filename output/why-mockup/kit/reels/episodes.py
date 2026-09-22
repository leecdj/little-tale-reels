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

EPISODES = [EP1, EP2, EP3]   # 새 회차: EP4 = dict(...) 를 위에 추가하고 여기에 넣기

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
