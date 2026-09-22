#!/usr/bin/env python3
"""<편 폴더>/cards.html → <편 폴더>/artifact.html 을 «통째로» 다시 짓는다.

사장님이 1화 리뉴얼(`why1-renewal.zip`)로 확정한 디자인 시스템 전용이다.
카드 9~10장은 `cards.html` 하나에 `<section class="card" id="cN">` 로 들어 있고,
이 스크립트는 그 머리(토큰·컴포넌트 CSS)를 그대로 아티팩트 스코프로 옮긴다.

🔴 폰트가 두 갈래다:
   · 렌더(`render.py`)   — jsDelivr 의 Pretendard CSS
   · 아티팩트            — 같은 woff2 를 **아티팩트 파일로 같이 올린다**
     (CSP 가 스타일시트를 fonts.googleapis.com 만 허용해서 jsDelivr 이 막힌다.
      같은 origin 파일은 통과한다.)
   그래서 발행할 때 `files` 에 `fonts/Pretendard-*.woff2` 다섯 벌을 꼭 같이 넘긴다.

사용법:
  python3 make-why-artifact.py ep3 --title "육아 미스터리 <em>WHY?</em> — 3화 산만함" \
      --name "산만한 건 아이일까 방일까" \
      --source "Fisher AV, Godwin KE, Seltman H. <i>Psychological Science</i> 25(7), 2014 · 유치원생 24명"
"""
import argparse, hashlib, pathlib, re, sys

# 🔴 v3.1(2026-09-21 사장님 확정) — 9장 → 10장. 2·3장이 «슈퍼 훅»으로 새로 생겼고
#    퀴즈가 4장, 정답이 6장으로 밀렸다. 구 9장 편은 ROLE9 로 떨어진다.
ROLE = ["훅 · 커버", "맥락 · 슈퍼 훅 ①", "뒤집기 · 슈퍼 훅 ②", "퀴즈", "실험 · 근거",
        "정답 · 데이터", "반전 · 뉘앙스", "판정", "오늘 쓸 대사", "저장 · 예고"]
ROLE9 = ["훅 · 커버", "공감 · 장면", "퀴즈", "실험 · 방법", "결과 · 정답",
         "반전", "판정", "행동 · 대사", "저장 · 예고"]

WEIGHTS = ((500, 'Medium'), (600, 'SemiBold'), (700, 'Bold'),
           (800, 'ExtraBold'), (900, 'Black'))


def build(ep: pathlib.Path, title: str, name: str, source: str, lead: str) -> str:
    src = (ep / "cards.html").read_text(encoding="utf-8")

    css = re.search(r"<style>(.*?)</style>", src, re.S).group(1)

    # 🔴 폰트는 이 스크립트가 다시 건다 — 카드 쪽 @font-face 는 CDN(렌더용)을 가리킨다
    css = re.sub(r"@font-face\{font-family:[PQ](?:retendard)?;[^}]*\}\s*", "", css)

    # 🔴 `body{}` 룰은 아티팩트 셸의 body 를 덮어쓴다 — 카드 스코프로 옮긴다
    body = re.search(r"(?m)^body\{([^}]*)\}", css)
    if not body:
        sys.exit("🔴 cards.html 에서 body 룰을 못 찾았습니다 — 카드 스코프를 못 만듭니다")
    inherit = ";".join(d for d in body.group(1).split(";")
                       if d.strip() and not d.strip().startswith("background"))
    css = css[:body.start()] + css[body.end():]

    css = css.replace("*{box-sizing:border-box;margin:0;padding:0}",
                      ".card,.card *{box-sizing:border-box;margin:0;padding:0}")
    if not re.search(r"(?m)^\.card\{", css):
        sys.exit("🔴 cards.html 에서 .card 룰을 못 찾았습니다")
    css = re.sub(r"(?m)^\.card\{", ".card{" + inherit + ";", css, count=1)

    cards = re.findall(r'(<section class="card.*?</section>)', src, re.S)
    if len(cards) not in (9, 10):
        sys.exit(f"🔴 카드가 9장도 10장도 아닙니다: {len(cards)}장")
    role = ROLE if len(cards) == 10 else ROLE9

    face = "".join(
        f"@font-face{{font-family:{fam};font-weight:{w};"
        f"src:url(fonts/Pretendard-{n}.woff2) format('woff2');font-display:block}}"
        for fam in ("Pretendard", "P") for w, n in WEIGHTS)
    face += ("@font-face{font-family:Q;src:url(fonts/Pretendard-Black.woff2) format('woff2');"
             "unicode-range:U+0022,U+0027,U+2018-201D}")

    figs = "".join(
        f'<figure><figcaption><b>{i+1}</b><span>{role[i]}</span></figcaption>'
        f'<div class="stage">{c}</div>'
        f'<div class="memo" data-n="{i+1}" data-ph="이 장에서 고칠 것 · 뺄 것"></div></figure>'
        for i, c in enumerate(cards))

    key = "why-" + hashlib.sha1("".join(cards).encode()).hexdigest()[:10]
    out = TEMPLATE.format(name=name, face=face, css=css, title=title,
                          lead=lead, figs=figs, source=source, key=key, n=len(cards))
    (ep / "artifact.html").write_text(out, encoding="utf-8")
    return f"{ep.name}/artifact.html {len(out):,}바이트 · 카드 {len(cards)}장 · 키 {key}"


TEMPLATE = """<title>{name}</title>
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Black+Han+Sans&family=Gaegu:wght@700&family=Noto+Sans+KR:wght@400;500;600;700;800;900&display=swap">
<style>
{face}
:root{{--bg:#F4EFE6;--fg:#1A1512;--dim:#7A6C5E;--edge:#E2D7C6;--accent:#FF4A26;--card:#FFFFFF}}
@media (prefers-color-scheme:dark){{:root:not([data-theme="light"]){{--bg:#17130F;--fg:#F3EADC;--dim:#9C8C7C;--edge:#332A22;--accent:#FF7A5C;--card:#201A15}}}}
:root[data-theme="dark"]{{--bg:#17130F;--fg:#F3EADC;--dim:#9C8C7C;--edge:#332A22;--accent:#FF7A5C;--card:#201A15}}
html{{background:var(--bg)}}
body{{margin:0;background:var(--bg);color:var(--fg);
     font-family:Pretendard,'Noto Sans KR',-apple-system,sans-serif;-webkit-text-size-adjust:100%}}
.wrap{{max-width:1180px;margin:0 auto;padding:44px 22px 120px}}
header h1{{font-size:clamp(28px,5vw,42px);font-weight:900;letter-spacing:-1px;margin:0 0 10px;text-wrap:balance}}
header h1 em{{font-style:normal;color:var(--accent)}}
header p{{margin:0;color:var(--dim);font-size:16px;line-height:1.65;font-weight:500}}
.bar{{display:flex;flex-wrap:wrap;gap:10px;margin:26px 0 8px;align-items:center}}
button{{font:inherit;font-weight:800;font-size:14px;padding:11px 18px;border-radius:999px;
       border:2px solid var(--fg);background:transparent;color:var(--fg);cursor:pointer}}
button.go{{background:var(--fg);color:var(--bg)}}
button:focus-visible{{outline:3px solid var(--accent);outline-offset:2px}}
.hint{{color:var(--dim);font-size:13.5px;font-weight:600}}
figure{{margin:52px 0 0}}
figcaption{{display:flex;align-items:center;gap:12px;margin:0 0 14px}}
figcaption b{{width:34px;height:34px;border-radius:50%;background:var(--fg);color:var(--bg);
             display:grid;place-items:center;font-size:15px;font-weight:900;flex:none}}
figcaption span{{font-size:15px;font-weight:800;color:var(--dim);letter-spacing:.02em}}
.stage{{width:100%;aspect-ratio:1080/1350;position:relative;overflow:hidden;
       border:2px solid var(--edge);border-radius:14px;background:#FFF4E4}}
.stage .card{{position:absolute;top:0;left:0;transform-origin:0 0}}
.memo{{margin-top:12px;min-height:46px;border:2px dashed var(--edge);border-radius:12px;
      padding:12px 14px;font-size:15px;font-weight:600;line-height:1.6;color:var(--fg);background:var(--card)}}
.memo:empty:before{{content:attr(data-ph);color:var(--dim);font-weight:500}}
.memo:focus,[contenteditable]:focus{{outline:2px solid var(--accent);outline-offset:1px}}
.card [contenteditable]:hover{{outline:1px dashed rgba(255,74,38,.55)}}
footer{{margin-top:60px;border-top:2px solid var(--edge);padding-top:22px;color:var(--dim);
       font-size:13.5px;line-height:1.75;font-weight:500}}
{css}
</style>
<div class="wrap">
<header>
  <h1>{title}</h1>
  <p>{lead}</p>
</header>
<div class="bar">
  <button class="go" id="copy">원고 복사</button>
  <button id="reset">원래대로</button>
  <span class="hint" id="stat"></span>
</div>
{figs}
<footer>
근거 — {source}<br>
발행 예정 — 인스타그램 캐러셀 {n}장 · 1080×1350 · @littletale.kids
</footer>
</div>
<script>
(function(){{
  var KEY = '{key}';
  function fit(){{
    document.querySelectorAll('.stage').forEach(function(st){{
      var c = st.querySelector('.card'); if(!c) return;
      c.style.transform = 'scale(' + (st.clientWidth/1080) + ')';
    }});
  }}
  window.addEventListener('resize', fit);
  if (document.fonts && document.fonts.ready) document.fonts.ready.then(fit);
  fit();

  var INLINE = {{SPAN:1,B:1,I:1,EM:1,S:1,SMALL:1,BR:1,U:1,STRONG:1}};
  var spots = [];
  document.querySelectorAll('.card *').forEach(function(el){{
    if (el.tagName === 'IMG' || el.tagName === 'STYLE') return;
    if (!el.textContent.trim()) return;
    // 🔴 조상이 이미 편집 대상이면 건너뛴다 — 중첩되면 「원고 복사」가 같은 줄을
    //    두 번 뱉고, 자식에 속성이 붙으면서 부모 innerHTML 이 변해 저장 판정이 헛돈다
    if (el.parentElement && el.parentElement.closest('[contenteditable="true"]')) return;
    for (var i=0;i<el.children.length;i++) if (!INLINE[el.children[i].tagName]) return;
    el.contentEditable = 'true';
    el.setAttribute('data-k', spots.length);
    spots.push(el);
  }});
  var memos = [].slice.call(document.querySelectorAll('.memo'));
  memos.forEach(function(m){{ m.contentEditable = 'true'; }});

  var orig = spots.map(function(el){{ return el.innerHTML; }});
  var stat = document.getElementById('stat');

  function load(){{
    try {{
      var raw = localStorage.getItem(KEY); if(!raw) return 0;
      var d = JSON.parse(raw), n = 0;
      Object.keys(d.t||{{}}).forEach(function(k){{ if(spots[k]){{ spots[k].innerHTML = d.t[k]; n++; }} }});
      Object.keys(d.m||{{}}).forEach(function(k){{ if(memos[k]){{ memos[k].innerHTML = d.m[k]; n++; }} }});
      return n;
    }} catch(e){{ return 0; }}
  }}
  function save(){{
    try {{
      var t = {{}}, m = {{}};
      spots.forEach(function(el,i){{ if(el.innerHTML !== orig[i]) t[i] = el.innerHTML; }});
      memos.forEach(function(el,i){{ if(el.innerHTML.trim()) m[i] = el.innerHTML; }});
      localStorage.setItem(KEY, JSON.stringify({{t:t,m:m}}));
      var n = Object.keys(t).length;
      stat.textContent = n ? ('고친 곳 ' + n + '군데 · 저장됨') : '';
    }} catch(e){{ stat.textContent = '이 브라우저에선 저장이 안 돼요'; }}
  }}
  if (load()) stat.textContent = '지난번 고친 내용을 불러왔어요';
  fit();

  var timer;
  document.addEventListener('input', function(e){{
    if (!e.target.closest('.card') && !e.target.classList.contains('memo')) return;
    clearTimeout(timer); timer = setTimeout(save, 400);
  }});
  document.addEventListener('paste', function(e){{
    var t = e.target;
    if (!t.closest || (!t.closest('.card') && !t.classList.contains('memo'))) return;
    e.preventDefault();
    document.execCommand('insertText', false, (e.clipboardData||window.clipboardData).getData('text'));
  }});

  document.getElementById('reset').addEventListener('click', function(){{
    if (!confirm('고친 내용을 모두 버리고 처음 상태로 돌릴까요?')) return;
    try {{ localStorage.removeItem(KEY); }} catch(e){{}}
    spots.forEach(function(el,i){{ el.innerHTML = orig[i]; }});
    memos.forEach(function(el){{ el.innerHTML = ''; }});
    stat.textContent = '처음 상태로 돌렸어요'; fit();
  }});

  document.getElementById('copy').addEventListener('click', function(){{
    var out = [];
    document.querySelectorAll('figure').forEach(function(f, i){{
      var card = f.querySelector('.card'), memo = f.querySelector('.memo'), lines = [];
      card.querySelectorAll('[data-k]').forEach(function(el){{
        var s = el.innerText.replace(/\\s*\\n\\s*/g, ' / ').trim();
        if (s) lines.push(s);
      }});
      out.push('── ' + (i+1) + '장 · ' + f.querySelector('figcaption span').textContent + ' ──');
      out.push(lines.join('\\n'));
      if (memo.innerText.trim()) out.push('[메모] ' + memo.innerText.trim());
      out.push('');
    }});
    var txt = out.join('\\n');
    var done = function(){{ stat.textContent = '원고를 복사했어요'; }};
    if (navigator.clipboard) navigator.clipboard.writeText(txt).then(done, function(){{ alert(txt); }});
    else alert(txt);
  }});
}})();
</script>"""


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("ep", help="편 폴더 (ep2 · ep3 …)")
    ap.add_argument("--title", required=True, help="머리글 (HTML 허용)")
    ap.add_argument("--name", required=True, help="<title> — 갤러리·탭에 뜨는 이름")
    ap.add_argument("--source", required=True, help="바닥의 근거 한 줄 (HTML 허용)")
    ap.add_argument("--lead", default="1화 리뉴얼 디자인 시스템을 그대로 입혔어요. "
                                      "카드 위 글자를 눌러 바로 고치실 수 있고, 고친 건 이 브라우저에 저장돼요.")
    a = ap.parse_args()
    ep = pathlib.Path(__file__).parent / a.ep
    if not (ep / "cards.html").exists():
        sys.exit(f"🔴 {ep}/cards.html 이 없습니다")
    print(build(ep, a.title, a.name, a.source, a.lead))


if __name__ == "__main__":
    main()
