#!/usr/bin/env python3
"""이식편 대조 교정 책상 — 원본 자막 ↔ 우리 자막을 좌우로 놓고 우리 쪽만 고친다.

  python3 scripts/make-copydesk-ref.py <편 폴더> <out.html>

표준 copydesk(`~/.claude/skills/copydesk/build.py`)와 무엇이 다른가:
  표준은 왼쪽이 **렌더 이미지** 자리다. 이식편의 게이트 ①-A 는 그림을 굽기 전이라
  그 칸이 비고, 정작 사람이 대조하고 싶은 건 **원본 대사**다. 그래서 왼쪽을
  «원본 자막(읽기 전용)»으로 바꾼 변형이다.

🔴 **돌려받는 형식은 표준과 똑같다** — `컷n.vo[i]: 문장`. 적용 경로(`edit-texts.py`)가
   그대로 산다. 포맷을 하나로 두는 게 copydesk 규약의 핵심이라 거기만은 안 바꿨다.

입력 둘:
  · `storyboard.json` — 우리 자막 (칸의 진실)
  · `refmap.json`     — 원본 자막과 «어느 자리에 대응하나» (사람이 `analysis.md` 를 읽고 적는다)

🔴 폭 한계(음성편 13 · 무음 19)는 글자 수가 아니라 **가중 폭**(한글1·공백0.35·라틴0.55)이다.
   화면에 폭을 계산해 보여준다 — 안 보이면 사람이 한계를 모르고 고치고, 돌아온 워딩이 게이트에 걸린다.
   연구 컷(`rcard`)은 상한이 다르다(두 줄까지) — 그 칸은 폭 경고를 띄우지 않는다.
"""
import html
import json
import os
import sys


def width(t):
    s = 0.0
    for ch in t:
        if ch.isspace():
            s += 0.35
        elif "가" <= ch <= "힣" or "ㄱ" <= ch <= "ㆎ":
            s += 1.0
        else:
            s += 0.55
    return round(s, 1)


def esc(t):
    return html.escape(str(t), quote=True)


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    folder, out = sys.argv[1], sys.argv[2]
    sb = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    rm = json.load(open(os.path.join(folder, "refmap.json"), encoding="utf-8"))
    meta = sb["meta"]
    by_n = {c["n"]: c for c in sb["cuts"]}
    # 🔴 한계를 여기 적지 않는다 — 린터에서 **그대로 가져온다** (copydesk 규약).
    #    두 곳에 따로 적으면 반드시 어긋나고, 어긋나면 사람이 통과할 워딩을 고치게 된다.
    #    2026-08-25 에 실제로 13.0 이라 적어놨는데 계약은 13.5 였다.
    import importlib.util as _ilu
    _sp = _ilu.spec_from_file_location(
        "_cs", os.path.join(os.path.dirname(os.path.abspath(__file__)), "check-storyboard.py"))
    _cs = _ilu.module_from_spec(_sp); _sp.loader.exec_module(_cs)
    cap, cap_rcard = _cs.CAP_WIDTH_MAX, _cs.CAP_WIDTH_RCARD
    slug = os.path.basename(os.path.abspath(folder))

    groups = []
    for g in rm["groups"]:
        fields = []
        for n in g.get("cuts", []):
            c = by_n.get(n)
            if not c:
                continue
            for i, line in enumerate(c.get("vo", [])):
                fields.append({
                    "id": f"컷{n}.vo[{i}]",
                    "v": line,
                    "w": width(line),
                    # 연구 컷은 두 줄까지라 상한이 다르다 — 여기서 폭으로 겁주지 않는다
                    "cap": cap_rcard if c.get("rcard") else cap,
                    "role": ("호명" if c.get("label") and line.endswith(c["label"]) else
                             "실물" if line.strip().startswith(('"', "“")) else
                             "착지" if n == sb["cuts"][-1]["n"] else
                             "예고" if c.get("rpeek") else
                             "연구" if c.get("rcard") else
                             "훅" if c.get("seg") == "H" else "해석"),
                })
        groups.append({**g, "fields": fields})

    # 🔴 제목의 렌더 마크업(`//` 줄바꿈 · `==강조==`)을 벗긴다 — 화면엔 사람 말만 나간다
    _title = meta.get("title", "").replace("//", " ").replace("==", "")
    D = {"slug": slug, "title": _title,
         "ref": rm, "groups": groups, "cap": cap,
         "insight": meta.get("insight", ""), "concept": meta.get("concept", "")}

    body = []
    for gi, g in enumerate(groups):
        src = "".join(f'<li>{esc(s)}</li>' for s in g.get("src", [])) or \
              '<li class="none">— 원본에 없는 자리 —</li>'
        slots = "".join(
            f'<div class="slot" data-id="{esc(f["id"])}" data-orig="{esc(f["v"])}"'
            f' data-cap="{f["cap"] or 0}">'
            f'<div class="sh"><span class="sid">{esc(f["id"])}</span>'
            f'<span class="srole">{esc(f["role"])}</span>'
            f'<span class="w"></span>'
            f'<button class="undo" type="button">되돌리기</button></div>'
            f'<textarea rows="2">{esc(f["v"])}</textarea>'
            f'<div class="was" hidden></div></div>'
            for f in g["fields"]) or '<p class="dropped">이 자리는 우리 편에 없습니다.</p>'
        body.append(f'''
<section class="grp{' dropped-grp' if not g["fields"] else ''}">
  <div class="ghead"><h2>{esc(g["role"])}</h2><p>{esc(g.get("why",""))}</p></div>
  <div class="cols">
    <div class="side src"><div class="lab">원본 · {esc(rm["refAccount"])}</div><ul>{src}</ul></div>
    <div class="side ours"><div class="lab">우리 — 여기를 고치세요</div>{slots}</div>
  </div>
  <div class="diff"><b>바꾼 것</b> {esc(g.get("diff",""))}</div>
</section>''')

    tpl = TEMPLATE.replace("__DATA__", json.dumps(D, ensure_ascii=False)) \
                  .replace("__BODY__", "".join(body)) \
                  .replace("__SLUG__", esc(slug)) \
                  .replace("__TITLE__", esc(D["title"])) \
                  .replace("__REFTITLE__", esc(rm["refTitle"])) \
                  .replace("__REFSTATS__", esc(rm["refStats"])) \
                  .replace("__CAP__", f"{cap} (연구 컷은 {cap_rcard})")
    open(out, "w", encoding="utf-8").write(tpl)
    print(f"✅ {out}  ({len(groups)}자리 · 칸 {sum(len(g['fields']) for g in groups)}개)")


TEMPLATE = r"""<title>__TITLE__ 교정 책상</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Gowun+Batang:wght@400;700&family=IBM+Plex+Sans+KR:wght@300;400;500;600&family=IBM+Plex+Mono:wght@400;500&display=swap">
<style>
:root{--paper:#F4F6F3;--raise:#FFF;--sunk:#EAEEE9;--ink:#16242A;--ink-2:#41545A;--ink-3:#78898D;
 --rule:#DBE1DB;--rule-2:#C3CEC4;--teal:#0E7C74;--teal-wash:#E2F1EF;--rust:#C0492C;--rust-wash:#FAEAE5;
 --navy:#2B4A6F;--navy-wash:#E9F0F7}
@media (prefers-color-scheme:dark){:root:not([data-theme="light"]){
 --paper:#111A1E;--raise:#172228;--sunk:#0D1518;--ink:#E3EAE7;--ink-2:#AEBCB9;--ink-3:#7C8D8B;
 --rule:#293539;--rule-2:#38484D;--teal:#5FCFC0;--teal-wash:#0F2A29;--rust:#F08A6A;--rust-wash:#2B1B16;
 --navy:#8FB4DC;--navy-wash:#16232E}}
:root[data-theme="dark"]{--paper:#111A1E;--raise:#172228;--sunk:#0D1518;--ink:#E3EAE7;--ink-2:#AEBCB9;
 --ink-3:#7C8D8B;--rule:#293539;--rule-2:#38484D;--teal:#5FCFC0;--teal-wash:#0F2A29;--rust:#F08A6A;
 --rust-wash:#2B1B16;--navy:#8FB4DC;--navy-wash:#16232E}
*{box-sizing:border-box}
body{margin:0;background:var(--paper);color:var(--ink);font-family:"IBM Plex Sans KR",system-ui,sans-serif;
 font-weight:300;font-size:15px;line-height:1.7}
.wrap{max-width:64rem;margin:0 auto;padding:2.5rem 1.25rem 5rem;display:flex;flex-direction:column;gap:2rem}
h1,h2{font-family:"Gowun Batang",serif;font-weight:700;margin:0;line-height:1.35;text-wrap:balance}
h1{font-size:1.9rem}h2{font-size:1.1rem}
p{margin:0}
.mono,.sid,.w,.lab,.eyebrow{font-family:"IBM Plex Mono",ui-monospace,monospace}
.eyebrow{font-size:.68rem;letter-spacing:.16em;text-transform:uppercase;color:var(--ink-3)}
header{border-bottom:2px solid var(--ink);padding-bottom:1.25rem;display:flex;flex-direction:column;gap:.6rem}
.vs{display:flex;flex-wrap:wrap;gap:.5rem 1.25rem;font-size:.85rem;color:var(--ink-2)}
.vs b{font-weight:500;color:var(--ink)}
.bar{position:sticky;top:0;z-index:5;background:var(--raise);border:1px solid var(--rule);
 padding:.7rem .9rem;display:flex;flex-wrap:wrap;gap:.6rem;align-items:center;font-size:.85rem}
.bar .cnt{font-family:"IBM Plex Mono",monospace;color:var(--teal);font-weight:500}
.bar button{font:inherit;font-size:.82rem;padding:.35rem .8rem;border:1px solid var(--rule-2);
 background:var(--sunk);color:var(--ink);cursor:pointer;border-radius:2px}
.bar button.primary{background:var(--navy);border-color:var(--navy);color:#fff}
:root[data-theme="dark"] .bar button.primary,
:root:not([data-theme="light"]) .bar button.primary{color:#0B1A20}
@media (prefers-color-scheme:light){:root:not([data-theme="dark"]) .bar button.primary{color:#fff}}
.bar button:focus-visible{outline:2px solid var(--rust);outline-offset:2px}
.grp{background:var(--raise);border:1px solid var(--rule)}
.grp.dropped-grp{opacity:.72}
.ghead{padding:1rem 1.1rem .8rem;border-bottom:1px solid var(--rule)}
.ghead p{font-size:.86rem;color:var(--ink-2);margin-top:.2rem}
.cols{display:grid;grid-template-columns:1fr 1fr}
@media (max-width:820px){.cols{grid-template-columns:1fr}}
.side{padding:1rem 1.1rem}
.side.src{background:var(--sunk);border-right:1px solid var(--rule)}
@media (max-width:820px){.side.src{border-right:0;border-bottom:1px solid var(--rule)}}
.lab{font-size:.64rem;letter-spacing:.14em;text-transform:uppercase;color:var(--ink-3);margin-bottom:.7rem}
.side.src ul{margin:0;padding:0;list-style:none;display:flex;flex-direction:column;gap:.45rem}
.side.src li{font-family:"Gowun Batang",serif;font-size:1rem;line-height:1.5;color:var(--ink-2);
 padding-left:.7rem;border-left:2px solid var(--rule-2)}
.side.src li.none{font-family:inherit;font-size:.85rem;color:var(--ink-3);border-left-color:transparent;font-style:italic}
.slot{margin-bottom:.85rem}
.sh{display:flex;align-items:center;gap:.5rem;margin-bottom:.25rem;flex-wrap:wrap}
.sid{font-size:.66rem;color:var(--ink-3)}
.srole{font-size:.63rem;letter-spacing:.08em;padding:.08rem .35rem;background:var(--navy-wash);color:var(--navy);border-radius:2px}
.w{font-size:.66rem;color:var(--ink-3);margin-left:auto;font-variant-numeric:tabular-nums}
.w.over{color:var(--rust);font-weight:500}
.undo{font:inherit;font-size:.66rem;padding:.1rem .4rem;border:1px solid var(--rule-2);background:transparent;
 color:var(--ink-3);cursor:pointer;border-radius:2px;visibility:hidden}
.slot.changed .undo{visibility:visible}
textarea{width:100%;font-family:"Gowun Batang",serif;font-size:1.02rem;line-height:1.5;color:var(--ink);
 background:var(--paper);border:1px solid var(--rule-2);border-radius:2px;padding:.5rem .6rem;resize:vertical;
 overflow-y:auto;min-height:0}
textarea:focus{outline:2px solid var(--navy);outline-offset:-1px}
.slot.changed textarea{border-color:var(--teal);background:var(--teal-wash)}
.slot.over textarea{border-color:var(--rust);background:var(--rust-wash)}
.was{font-size:.75rem;color:var(--ink-3);margin-top:.2rem}
.was s{text-decoration-color:var(--ink-3)}
.dropped{font-size:.86rem;color:var(--ink-3);font-style:italic}
.diff{padding:.75rem 1.1rem;border-top:1px solid var(--rule);background:var(--sunk);font-size:.85rem;color:var(--ink-2)}
.diff b{font-family:"IBM Plex Mono",monospace;font-size:.64rem;letter-spacing:.12em;text-transform:uppercase;
 color:var(--teal);margin-right:.5rem}
#out{width:100%;min-height:11rem;font-family:"IBM Plex Mono",monospace;font-size:.78rem;line-height:1.6;
 background:var(--sunk);color:var(--ink);border:1px solid var(--rule-2);padding:.8rem;border-radius:2px}
footer{border-top:1px solid var(--rule);padding-top:1rem;font-size:.8rem;color:var(--ink-3)}
@media (prefers-reduced-motion:reduce){*{transition:none!important}}
</style>
<div class="wrap">
<header>
  <div class="eyebrow">__SLUG__ · 이식편 대조 교정</div>
  <h1>__TITLE__</h1>
  <div class="vs">
    <span><b>원본</b> __REFTITLE__</span>
    <span>__REFSTATS__</span>
    <span><b>자막 폭 한계</b> __CAP__ (한글1 · 공백0.35 · 라틴0.55)</span>
  </div>
</header>
<div class="bar">
  <span class="cnt" id="cnt">고친 칸 0</span>
  <button type="button" id="all">전부 되돌리기</button>
  <button type="button" class="primary" id="copy">근거 + 수정본 복사</button>
  <span id="msg" style="color:var(--teal);font-size:.8rem"></span>
</div>
__BODY__
<section class="grp"><div class="ghead"><h2>돌려줄 것</h2>
  <p>고친 칸만 나옵니다. 위 버튼으로 복사하거나 여기서 그대로 긁어 주세요.</p></div>
  <div style="padding:1rem 1.1rem"><textarea id="out" readonly></textarea></div></section>
<footer>고친 워딩도 계약(<span class="mono">check-storyboard.py</span>)을 다시 통과해야 합니다.
 걸리면 제가 고치지 않고 왜 걸렸는지 알려 드립니다 — 고르신 워딩이니까요.</footer>
</div>
<script id="lt-data" type="application/json">__DATA__</script>
<script>
(function(){
  var D = JSON.parse(document.getElementById('lt-data').textContent);
  function width(t){var s=0;for(var i=0;i<t.length;i++){var c=t[i];
    if(/\s/.test(c))s+=0.35;else if(c>='가'&&c<='힣')s+=1;else s+=0.55;}
    return Math.round(s*10)/10;}
  function fit(ta){ta.style.height='auto';ta.style.height=(ta.scrollHeight+2)+'px';}

  function paint(slot){
    var ta=slot.querySelector('textarea'), v=ta.value, o=slot.dataset.orig;
    var cap=parseFloat(slot.dataset.cap)||0, w=width(v);
    var changed=v!==o;
    slot.classList.toggle('changed',changed);
    var over=cap>0&&w>cap;
    slot.classList.toggle('over',over);
    var wl=slot.querySelector('.w');
    wl.textContent=cap>0?('폭 '+w+' / '+cap):('폭 '+w);
    wl.classList.toggle('over',over);
    var was=slot.querySelector('.was');
    was.hidden=!changed;
    if(changed) was.innerHTML='본래 <s>'+o.replace(/[&<>]/g,function(m){
      return {'&':'&amp;','<':'&lt;','>':'&gt;'}[m];})+'</s>';
    fit(ta);
  }
  function render(){
    var ch=[].slice.call(document.querySelectorAll('.slot')).filter(function(s){
      return s.querySelector('textarea').value!==s.dataset.orig;});
    document.getElementById('cnt').textContent='고친 칸 '+ch.length;
    var L=['# '+D.slug+' — 워딩 검수','','## 왜 이 흐름인가',
      '- 형식: F3 이식편 — '+D.concept,
      '- 원본: '+D.ref.refTitle+' ('+D.ref.refAccount+')',
      '- 아이 쪽 한 줄: '+D.insight,'','## 고친 칸 ('+ch.length+')'];
    if(!ch.length) L.push('(없음 — 워딩 그대로 간다)');
    ch.forEach(function(s){
      L.push(s.dataset.id+': '+s.querySelector('textarea').value.replace(/\n/g,'//'));});
    document.getElementById('out').value=L.join('\n');
  }
  document.querySelectorAll('.slot').forEach(function(s){
    var ta=s.querySelector('textarea');
    ta.addEventListener('input',function(){paint(s);render();});
    s.querySelector('.undo').addEventListener('click',function(){
      ta.value=s.dataset.orig;paint(s);render();ta.focus();});
    paint(s);
  });
  document.getElementById('all').addEventListener('click',function(){
    document.querySelectorAll('.slot').forEach(function(s){
      s.querySelector('textarea').value=s.dataset.orig;paint(s);});render();});
  document.getElementById('copy').addEventListener('click',function(){
    var t=document.getElementById('out');t.select();
    var ok=false;
    try{ok=document.execCommand('copy');}catch(e){}
    if(!ok&&navigator.clipboard){navigator.clipboard.writeText(t.value);ok=true;}
    var m=document.getElementById('msg');
    m.textContent=ok?'복사했어요 ✓':'아래 칸을 직접 긁어 주세요';
    setTimeout(function(){m.textContent='';},2600);});
  render();
  // 🔴 웹폰트가 늦게 오면 첫 scrollHeight 측정이 어긋나 칸이 과하게 높아진다.
  //    폰트가 준비된 뒤 한 번 더 잰다 (2026-08-25 실측 — 한 줄짜리가 5줄 높이로 떴다).
  function refit(){document.querySelectorAll('textarea').forEach(function(t){
    if(t.id!=='out') fit(t);});}
  if(document.fonts&&document.fonts.ready) document.fonts.ready.then(refit);
  window.addEventListener('load',refit);
})();
</script>
"""

if __name__ == "__main__":
    main()
