# -*- coding: utf-8 -*-
"""'우리 집은 몇 번?' 릴스 — 카드 데이터(mybn/build.py)를 그대로 읽어 9:16 장면으로 만든다.
장면: 훅(표지) → [체크리스트: 배터리 편만] → 유형 1~4 → 숨은 5번+알고 보니 → CTA
사용: python3 episodes_mybn.py  → ep101.html, ep102.html, ep103.html (+ sfx/scenes json, meta.json)"""
import json, sys
sys.path.insert(0, '/home/claude/mybn')
import build as CARDS          # 카드뉴스 원본 데이터
import gen
from gen import W, burst, cnt, punch, ICON_SAVE, ICON_SHARE, ICON_FOLLOW

gen.SCENES['custom'] = lambda s, L, c: c['fn'](s, L, c)
BASEV = '--ink:#1A1512;--paper:#FFF4E4;--bad:#FF4A26;--good:#16A460;--muted:#8C7C6D;'

CSS = '''
.tag{background:var(--th2)!important;color:var(--ink)!important;border:5px solid var(--ink)!important;box-shadow:6px 6px 0 var(--ink);border-radius:16px!important}
.tag b{color:var(--ink)!important;font-size:34px!important}
.tag em{background:var(--ink)!important;color:var(--th2)!important;border-radius:8px!important}
.sc.th{background-image:radial-gradient(rgba(255,255,255,.10) 4px,transparent 4.5px);background-size:54px 54px}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:30px;margin-top:70px}
.tile{position:relative;background:var(--c);color:var(--ink);border:7px solid var(--ink);border-radius:36px;box-shadow:12px 12px 0 var(--ink);padding:28px 30px;height:330px}
.tile .no{position:absolute;top:-7px;left:-7px;width:96px;height:96px;background:var(--ink);color:#fff;border-radius:34px 0 34px 0;font-family:'Black Han Sans';font-size:66px;display:flex;align-items:center;justify-content:center}
.tile .em{font-size:120px;line-height:1;text-align:right}
.tile .nm{font-family:Q,'Black Han Sans',P,sans-serif;font-size:54px;line-height:1.15;margin-top:22px}
.tcv{position:absolute;left:56px;right:56px;top:300px;height:1270px;background:var(--c);color:var(--ink);border:8px solid var(--ink);border-radius:54px;box-shadow:18px 18px 0 var(--ink);padding:50px 52px 46px;display:flex;flex-direction:column;justify-content:space-between;gap:24px}
.tcv .row2{display:flex;align-items:center;gap:24px}
.tcv .row2 .emx{flex:none;width:200px;text-align:center;font-size:170px;line-height:1}
.tcv .hd{display:flex;align-items:center;gap:30px}
.tcv .bn{flex:none;width:170px;height:170px;border-radius:46px;background:var(--ink);color:#fff;font-family:'Black Han Sans';font-size:136px;display:flex;align-items:center;justify-content:center;transform:rotate(-5deg)}
.tcv .ty{font-size:38px;font-weight:900;opacity:.75}
.tcv .nm{font-family:Q,'Black Han Sans',P,sans-serif;line-height:1.08;margin-top:4px}
.tcv .say{display:inline-block;max-width:760px;background:#fff;border:6px solid var(--ink);border-radius:44px 44px 44px 8px;padding:20px 34px;font-family:'Gaegu',P,sans-serif;font-weight:700;font-size:58px;line-height:1.18;box-shadow:8px 8px 0 var(--ink)}
.tcv .say small{display:block;font-family:P,sans-serif;font-size:28px;font-weight:900;opacity:.6;margin-bottom:4px}
.tcv li{list-style:none;font-size:44px;font-weight:700;line-height:1.35;padding-left:56px;position:relative}
.tcv li+li{margin-top:12px}
.tcv li:before{content:'✔';position:absolute;left:0;top:0;font-weight:900}
.mom small{display:inline-block;font-size:32px;font-weight:900;background:var(--ink);color:#fff;border-radius:999px;padding:6px 20px;margin-bottom:14px}
.mom p{display:inline-block;background:rgba(255,255,255,.88);border:5px dashed var(--ink);border-radius:56px;padding:14px 32px;font-family:'Gaegu',P,sans-serif;font-weight:700;font-size:50px;line-height:1.2}
.st{background:rgba(255,255,255,.75);border:6px solid var(--ink);border-radius:30px;padding:20px 32px}
.st .r{display:grid;grid-template-columns:240px 1fr 150px;gap:20px;align-items:center;margin:16px 0}
.st .k{font-size:36px;font-weight:900;line-height:1}
.st .bar{display:block;margin:0;height:30px;border:5px solid var(--ink);border-radius:999px;background:#fff;overflow:hidden}
.st .bar i{display:block;height:100%;background:var(--ink)}
.st .bar.hp i{background:#FF4A26}
.st .v{font-family:'Black Han Sans';font-size:44px;text-align:right;line-height:1}
.box{background:#fff;color:var(--ink);border:7px solid var(--ink);border-radius:40px;box-shadow:14px 14px 0 var(--ink);padding:40px 46px}
.fr{display:flex;align-items:center;justify-content:space-between;gap:18px;border:6px solid var(--ink);border-radius:26px;padding:22px 30px;margin-top:18px}
.fr span{font-size:36px;font-weight:800;white-space:nowrap}.fr b{font-size:38px;font-weight:900;text-align:right;white-space:nowrap}
.fr.g{background:#DDF5E7}.fr.g b{color:#0E7C45}.fr.x{background:#FFE3DC}.fr.x b{color:#D7261E}
.chk{display:flex;align-items:center;gap:24px;background:#fff;color:var(--ink);border:6px solid var(--ink);border-radius:26px;padding:20px 28px;margin-top:18px;box-shadow:7px 7px 0 var(--ink)}
.chk i{flex:none;width:62px;height:62px;border:6px solid var(--ink);border-radius:14px;display:flex;align-items:center;justify-content:center;font-style:normal;font-size:44px;font-weight:900;color:#fff}
.chk span{flex:1;font-size:42px;font-weight:800;line-height:1.3}
.chk b{flex:none;font-family:'Black Han Sans';font-weight:400;font-size:50px;color:#FF4A26}
.batt{height:96px;border:7px solid var(--ink);border-radius:26px;background:#fff;position:relative;box-shadow:9px 9px 0 var(--ink);overflow:hidden}
.batt i{position:absolute;left:0;top:0;bottom:0;width:100%;background:linear-gradient(90deg,#FF4A26,#FFD233 55%,#16A460)}
.batt span{position:absolute;right:30px;top:50%;transform:translateY(-50%);font-family:'Black Han Sans';font-size:60px}
.drain{animation-name:drain;animation-timing-function:linear;animation-fill-mode:both;animation-delay:calc(var(--s) + var(--d,0s))}
@keyframes drain{from{width:100%}to{width:0%}}
.chkon{animation-name:chkon;animation-duration:.2s} @keyframes chkon{from{background:#fff}to{background:#16A460}}
'''


def hook_for(ep):
    def hook(s, L, c):
        tiles = ''.join(f'<div class="tile" style="--c:{t["c"]}"><div class="no">{k+1}</div><div class="em">{t["em"]}</div><div class="nm">{t["short"]}</div></div>' for k, t in enumerate(ep['types']))
        return 'th', f'''
<div class="safe tp">
  <div style="font-size:50px;font-weight:900;color:var(--th2)">{ep['lead']}</div>
  <div class="d" style="font-size:138px;margin-top:16px;color:var(--on-th)">{ep['title']}</div>
  <div class="grid">{tiles}</div>
  <div style="margin-top:56px;font-size:50px;font-weight:900;color:var(--on-th)">댓글에 <span style="display:inline-block;background:var(--th2);color:var(--ink);padding:2px 14px;border-radius:12px">번호만</span> 남겨 주세요 👇</div>
</div>'''
    return hook


def type_scene(k, t):
    def fn(s, L, c):
        lis = ''.join(f'<li>{x}</li>' for x in t['feat'])
        stats = ''.join(f'<div class="r"><div class="k">{a}</div><div class="bar{" hp" if hp else ""}"><i class="a grow" style="--d:{2.7+j*0.15}s;width:{max(v,2)}%"></i></div><div class="v">{lab}</div></div>' for j, (a, v, lab, hp) in enumerate(t['stats']))
        nm = t['name'].replace('<br>', ' ')
        fs = 88 if len(nm) <= 9 else 70
        return 'th', f'''
<div class="a pop" style="--d:0s;position:absolute;inset:0;transform-origin:50% 60%">
<div class="tcv" style="--c:{t['c']}">
  <div class="hd"><div class="bn">{k+1}</div><div><div class="ty">{k+1}번 유형</div><div class="nm" style="font-size:{fs}px">{nm}</div></div></div>
  <div class="row2"><div class="a pop" style="--d:0.5s;flex:1;transform-origin:left bottom"><div class="say"><small>명대사</small>{t['say']}</div></div><div class="emx"><div class="bobw" style="--d:0.4s">{t['em']}</div></div></div>
  <div class="a fu" style="--d:1.2s">{lis}</div>
  <div class="a pop mom" style="--d:1.9s;transform-origin:left top"><small>💭 엄마 속마음</small><br><p>{t['mom']}</p></div>
  <div class="a fu st" style="--d:2.5s">{stats}</div>
</div></div>'''
    return fn


def check_scene(ep):
    def fn(s, L, c):
        n = len(ep['checks']); total = sum(b for _, b in ep['checks'])
        step = 0.5; d0 = 0.9
        rows = ''.join(f'<div class="a sl chk" style="--d:{d0+i*step}s"><i class="a chkon" style="--d:{d0+i*step+0.25}s">✔</i><span>{a}</span><b>−{b}%</b></div>' for i, (a, b) in enumerate(ep['checks']))
        return 'paper', f'''
<div class="safe tp">
  <div class="d" style="font-size:96px">오늘 겪은 것에<br>체크해 보세요 ✔</div>
  <div class="batt" style="margin-top:40px"><i class="a drain" style="--d:{d0+0.25}s;animation-duration:{n*step}s"></i><span>{cnt(100, 100-total, s+d0+0.25, n*step)}</span></div>
  <div style="margin-top:14px">{rows}</div>
  <div class="a pop d" style="--d:{d0+n*step+0.4}s;margin-top:40px;font-size:72px;transform-origin:left">남은 배터리, <span style="background:var(--th2);padding:0 12px;border-radius:12px">몇 %</span>예요?</div>
</div>'''
    return fn


def bonus_scene(ep):
    b = ep['bonus']
    def fn(s, L, c):
        return 'th', f'''
<div class="safe" style="align-items:stretch">
  <div class="a stamp" style="--d:0.1s"><div class="box" style="background:var(--th2);transform:rotate(-2deg);padding:60px 56px 64px;text-align:center">
    <div class="d" style="margin:0 auto;width:200px;height:200px;border-radius:56px;background:var(--ink);color:#fff;font-size:160px;display:flex;align-items:center;justify-content:center;transform:rotate(-6deg)">5</div>
    <div style="font-size:44px;font-weight:900;opacity:.7;margin-top:40px">숨은 5번 유형</div>
    <div class="d" style="font-size:104px;margin-top:10px;white-space:nowrap">{b['five']}</div>
    <div class="a fu" style="--d:1.0s;font-size:48px;font-weight:700;line-height:1.45;margin-top:34px">{b['five_sub']}</div>
  </div></div>
</div>'''
    return fn


def cta_scene(ep):
    def fn(s, L, c):
        btn = lambda icon, lab, d, hot=False, tp=None: f'''<div class="a pop" style="--d:{d}s;flex:1"><div class="{'a tap' if hot else ''}" style="--d:{tp if tp else d+0.9}s;background:{'var(--th2)' if hot else '#fff'};color:var(--ink);border:6px solid var(--ink);border-radius:30px;box-shadow:9px 9px 0 var(--ink);padding:30px 0 26px;text-align:center">
      {icon}<div style="font-weight:900;font-size:44px;margin-top:10px">{lab}</div></div></div>'''
        return 'th', f'''
<div class="safe">
  <div class="d" style="font-size:140px;line-height:1.08;color:var(--on-th)">{ep['cta_title']}</div>
  <div style="font-size:52px;font-weight:800;margin-top:26px;color:var(--on-th)">{ep['cta_sub'].split('<br>')[0]} 👇</div>
  <div style="display:flex;gap:26px;margin-top:70px">
    {btn(ICON_SAVE, '저장', 0.4, True)}{btn(ICON_SHARE, '공유', 0.6)}{btn(ICON_FOLLOW, '팔로우', 0.8, True, 2.1)}
  </div>
  <div class="a fu" style="--d:1.2s;margin-top:50px;font-family:'Black Han Sans';font-size:76px;color:var(--on-th)">@littletale.kids</div>
  <div class="a su" style="--d:1.7s;margin-top:40px;background:var(--paper);color:var(--ink);border:6px solid var(--ink);border-radius:30px;padding:30px 38px">
    <div style="font-size:36px;font-weight:900;color:var(--muted)">다음 편 #{ep['no']+1:02d}</div>
    <div style="font-size:52px;font-weight:900;line-height:1.3;margin-top:8px">{ep['next']}</div></div>
</div>
<div class="a ring" style="--d:1.25s;position:absolute;left:150px;top:1010px"></div><div class="a ring" style="--d:2.05s;position:absolute;left:840px;top:1010px"></div>'''
    return fn


def make(ep):
    secs = ['super', 'super', 'bars', 'bars']
    scenes = [('hook', 1.2, {})]
    if ep.get('checks'):
        scenes.append(('custom', 5.2, dict(fn=check_scene(ep), sec='quiz', sfx=[(0.9 + i*0.5 + 0.25, 'tick') for i in range(len(ep['checks']))] + [(0.9 + len(ep['checks'])*0.5 + 0.3, 'thud')])))
    for k, t in enumerate(ep['types']):
        scenes.append(('custom', 4.6, dict(fn=type_scene(k, t), sec=secs[k], sfx=[(0.5, 'pop'), (1.9, 'pop'), (2.7, 'rise')])))
    scenes.append(('custom', 3.4, dict(fn=bonus_scene(ep), sec='facts', sfx=[(0.1, 'stamp'), (1.0, 'ding')])))
    scenes.append(('custom', 4.0, dict(fn=cta_scene(ep), sec='cta', sfx=[(1.25, 'click'), (2.05, 'dingdong')])))
    no = 100 + ep['no']
    return dict(no=no, series_no=ep['no'], hook=hook_for(ep), hook_sfx=[(0.02, 'swish'), (0.3, 'pop')],
                vars=BASEV + f"--th:{ep['bg']};--on-th:{ep['bgtx']};--th2:{ep['acc']};--lead:{ep['bg']};--lead-dark:{ep['acc']};--tagc:{ep['acc']};--bubbg:{ep['acc']};--r:30px;--rb:30px;--rl:50%;--rbadge:30px;",
                css=CSS, scenes=scenes)


if __name__ == '__main__':
    meta = json.load(open('meta.json'))
    for src in (CARDS.EP1, CARDS.EP2, CARDS.EP3):
        ep = make(src)
        html, T, ev = gen.build(ep)
        t = 0.0
        for kind, L, c in ep['scenes']:
            if kind == 'custom':
                ev += [(t + x, k) for x, k in c.get('sfx', [])]
            t += L
        html = html.replace(f'<div class="tag">육아 미스터리 <b>WHY?</b> <em>#{ep["no"]:02d}</em></div>',
                            f'<div class="tag"><b>우리 집은 몇 번?</b> <em>#{ep["series_no"]:02d}</em></div>')
        open(f'ep{ep["no"]}.html', 'w', encoding='utf-8').write(html)
        meta[str(ep['no'])] = T
        json.dump(ev, open(f'sfx{ep["no"]}.json', 'w'))
        tt, sc = 0.0, []
        for kind, L, c in ep['scenes']:
            sc.append([tt, c.get('sec', kind) if kind == 'custom' else kind]); tt += L
        json.dump(sc, open(f'scenes{ep["no"]}.json', 'w'))
        print(ep['no'], round(T, 2), 's')
    json.dump(meta, open('meta.json', 'w'))
