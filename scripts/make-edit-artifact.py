#!/usr/bin/env python3
"""카드뉴스 워딩 편집기 — 렌더된 8장을 보면서 글자를 고치는 한 장짜리 HTML.

왜 생겼나 (2026-08-18 · 사용자 지시):
  `texts.edit.txt` 시트는 정확하지만 **글자만 보인다.** 사용자는 「PNG 를 보면서 그 자리의
  글자를 고치고 싶다」고 했고, 그게 맞다 — 이 레포가 이미 여러 번 확인한 사실이 그거다:
  «글자만 보고 승인» 보다 «완성본을 보고 고치기» 가 정확하다 (LESSONS · recompose-reel.sh).

  그래서 시트를 **없애는 게 아니라 눈으로 보는 얼굴을 하나 더 붙인다.**
  이 HTML 은 되박기 형식(`KEY = 값`)을 그대로 내보내므로, 뒤쪽 파이프라인
  (`edit-slides.py --apply` → `rerender-cardnews.sh`)은 아무것도 안 바뀐다.

무엇이 들어가나: 장마다 **렌더된 PNG + 그 장의 글자 칸**. 칸마다 한계(줄 수·글자 수)를
실시간으로 재고, 넘으면 빨개진다. 다 고치면 «시트 복사» 가 되박기 형식을 클립보드에 넣는다.

🔴 시트와 **같은 필드만** 뽑는다 — `edit-slides.py` 의 `fields()` 를 그대로 부른다.
   두 곳에서 각각 «무엇을 보여줄지» 정하면 어긋나는 순간 한쪽이 거짓말을 한다.

사용법:
  python3 scripts/make-edit-artifact.py output/drafts/{슬러그}
  → {슬러그}/edit.html  (Artifact 로 올리면 브라우저에서 바로 고칠 수 있다)
"""
import base64
import html
import importlib.util
import io
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
THUMB_W = 560          # 미리보기 폭. 8장이 base64 로 들어가므로 원본(1080)을 그대로 안 쓴다


def load_mod(name, fname):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, fname))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def thumb(path):
    """PNG → 폭 THUMB_W JPEG data URI. CSP 가 외부 요청을 막으므로 그림은 문서 안에 넣는다."""
    from PIL import Image
    im = Image.open(path).convert("RGB")
    im.thumbnail((THUMB_W, THUMB_W * 4), Image.LANCZOS)
    buf = io.BytesIO()
    im.save(buf, "JPEG", quality=82, optimize=True)
    return "data:image/jpeg;base64," + base64.b64encode(buf.getvalue()).decode()


def limits(key, cs, recipe=""):
    """칸마다 «무엇을 재나». 판정 기준은 check-slides.py 상수에서 그대로 가져온다.

    recipe — 착지 검사(규칙 35)가 토론형(R7)에는 안 걸리기 때문에 필요하다.
    R7 은 `fork` 가 착지라 `foot` 이 질문일 의무가 없다.
    """
    field = key.split(".")[-1] if "." in key else key
    if field.isdigit():                       # items.0 · lines.0
        field = key.split(".")[-2]
    if key == "caption":
        return {"kind": "caption", "max": cs.CAPTION_MAX, "label": f"{cs.CAPTION_MAX}자 · 물음표 하나"}
    if key == "comment":
        return {"kind": "comment", "min": 20, "label": "20자 이상 · 우리 답"}
    if field in ("a", "b"):
        return {"kind": "fork", "max": cs.FORK_MAX, "label": f"{cs.FORK_MAX}자 · 두 갈래 차 {cs.FORK_DIFF}자 이내"}
    if field in ("aTag", "bTag"):
        return {"kind": "chars", "max": cs.FORK_TAG_MAX, "label": f"{cs.FORK_TAG_MAX}자"}
    if field == "badge":
        return {"kind": "chars", "max": 2, "label": "번호 배지 1~2자"}
    if field == "headline":
        return {"kind": "headline", "lines": 2, "width": 912, "label": "2줄 · 폭 912"}
    if field in cs.TITLE_KEYS:
        return {"kind": "lines", "lines": 2, "label": "제목 2줄"}
    # 🔴 착지 되묻기 (규칙 35) — 2026-08-18 신설.
    #   사용자가 편집기에서 착지 질문을 **평서문으로 바꿨는데 편집기가 줄 수만 재서 아무 표시가
    #   없었다.** 되박고 나서야 check-slides 가 잡는다 — 그때는 이미 한 바퀴 돌았다.
    #   여기서 재면 **타이핑하는 순간** 빨개진다. 토론형(R7)은 fork 가 착지라 제외한다.
    if field == "foot" and str(recipe).upper() != "R7":
        return {"kind": "landing", "lines": 3,
                "label": "본문 3줄 · 물음표로 닫고 «까요» 2회"}
    if field in cs.BODY_KEYS:
        return {"kind": "lines", "lines": 3, "label": "본문 3줄"}
    return {"kind": "free", "label": ""}


def build(folder):
    cs = load_mod("cs", "check-slides.py")
    es = load_mod("es", "edit-slides.py")
    slides = json.load(open(os.path.join(folder, "slides.json"), encoding="utf-8"))
    fields = es.fields(folder, slides, cs)
    meta = {}
    mp = os.path.join(folder, "meta.json")
    if os.path.exists(mp):
        meta = json.load(open(mp, encoding="utf-8"))
    slug = os.path.basename(folder.rstrip("/"))

    rows = []
    for i, s in enumerate(slides):
        n = i + 1
        keys = [k for k in fields if k.startswith(f"s{n}.")]
        png = os.path.join(folder, f"slide-{i}.png")
        rows.append({
            "n": n, "type": s.get("type", "?"),
            "img": thumb(png) if os.path.exists(png) else None,
            "fields": [{"key": k, "value": fields[k][0], "lim": limits(k, cs, meta.get("recipe", ""))} for k in keys],
        })
    tail = [{"key": k, "value": fields[k][0], "lim": limits(k, cs, meta.get("recipe", ""))}
            for k in ("caption", "comment") if k in fields]

    payload = json.dumps({"slug": slug, "meta": meta, "rows": rows, "tail": tail},
                         ensure_ascii=False)
    out = os.path.join(folder, "edit.html")
    open(out, "w", encoding="utf-8").write(TEMPLATE.replace("/*__DATA__*/null", payload)
                                           .replace("__SLUG__", html.escape(slug)))
    kb = os.path.getsize(out) // 1024
    print(f"✅ {out} · {len(rows)}장 · {sum(len(r['fields']) for r in rows) + len(tail)}칸 · {kb}KB")
    return out


TEMPLATE = r"""<title>__SLUG__ — 워딩 고치기</title>
<style>
:root{
  --ground:hsl(40 30% 97%); --card:#fff; --edge:hsl(38 22% 88%);
  --ink:hsl(28 16% 20%); --ink-2:hsl(28 14% 38%); --ink-3:hsl(30 12% 56%);
  --accent:hsl(12 80% 62%); --accent-deep:hsl(12 72% 48%); --accent-soft:hsl(12 80% 96%);
  --warn:hsl(2 68% 50%); --warn-soft:hsl(2 70% 96%); --ok:hsl(150 40% 40%);
  --shadow:0 1px 2px hsl(28 20% 20% / .05), 0 8px 24px hsl(28 20% 20% / .06);
}
@media (prefers-color-scheme:dark){ :root:not([data-theme="light"]){
  --ground:hsl(28 14% 11%); --card:hsl(28 12% 16%); --edge:hsl(28 10% 26%);
  --ink:hsl(40 24% 92%); --ink-2:hsl(38 14% 74%); --ink-3:hsl(36 10% 58%);
  --accent:hsl(12 78% 66%); --accent-deep:hsl(12 80% 72%); --accent-soft:hsl(12 30% 22%);
  --warn:hsl(2 75% 68%); --warn-soft:hsl(2 30% 22%); --ok:hsl(150 35% 60%);
  --shadow:0 1px 2px hsl(0 0% 0% / .3), 0 8px 24px hsl(0 0% 0% / .28);
}}
:root[data-theme="dark"]{
  --ground:hsl(28 14% 11%); --card:hsl(28 12% 16%); --edge:hsl(28 10% 26%);
  --ink:hsl(40 24% 92%); --ink-2:hsl(38 14% 74%); --ink-3:hsl(36 10% 58%);
  --accent:hsl(12 78% 66%); --accent-deep:hsl(12 80% 72%); --accent-soft:hsl(12 30% 22%);
  --warn:hsl(2 75% 68%); --warn-soft:hsl(2 30% 22%); --ok:hsl(150 35% 60%);
  --shadow:0 1px 2px hsl(0 0% 0% / .3), 0 8px 24px hsl(0 0% 0% / .28);
}
*{box-sizing:border-box}
body{margin:0;background:var(--ground);color:var(--ink);
  font-family:Pretendard,"Apple SD Gothic Neo","Noto Sans KR",system-ui,sans-serif;
  font-size:15px;line-height:1.6;-webkit-font-smoothing:antialiased}
.wrap{max-width:1140px;margin:0 auto;padding:0 20px 96px}

/* ── 머리 ─────────────────────────────────────────── */
header{position:sticky;top:0;z-index:20;background:color-mix(in srgb,var(--ground) 88%,transparent);
  backdrop-filter:blur(12px);border-bottom:1px solid var(--edge);margin-bottom:28px}
.bar{max-width:1140px;margin:0 auto;padding:14px 20px;display:flex;align-items:center;
  gap:16px;flex-wrap:wrap}
h1{margin:0;font-size:17px;font-weight:700;letter-spacing:-.02em;flex:1;min-width:200px}
h1 small{display:block;font-weight:500;font-size:12px;color:var(--ink-3);letter-spacing:.04em;
  text-transform:uppercase;margin-bottom:2px}
.count{font-variant-numeric:tabular-nums;font-size:13px;color:var(--ink-2)}
.count b{color:var(--accent-deep)}
button{font:inherit;font-weight:650;border-radius:9px;border:1px solid transparent;
  padding:9px 16px;cursor:pointer;transition:transform .08s,background .15s}
button:active{transform:translateY(1px)}
button:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
.primary{background:var(--accent);color:#fff}
.primary:hover{background:var(--accent-deep)}
.ghost{background:transparent;color:var(--ink-2);border-color:var(--edge)}
.ghost:hover{color:var(--ink);border-color:var(--ink-3)}

/* ── 장 ───────────────────────────────────────────── */
.slide{background:var(--card);border:1px solid var(--edge);border-radius:16px;
  box-shadow:var(--shadow);margin-bottom:20px;overflow:hidden}
.slide > .grid{display:grid;grid-template-columns:300px 1fr;gap:0}
@media (max-width:820px){ .slide > .grid{grid-template-columns:1fr} }
.pane{padding:20px;border-right:1px solid var(--edge);background:var(--ground)}
@media (max-width:820px){ .pane{border-right:0;border-bottom:1px solid var(--edge)} }
.pane img{width:100%;height:auto;display:block;border-radius:9px;border:1px solid var(--edge)}
.pane .tag{display:flex;align-items:baseline;gap:8px;margin-bottom:12px}
.pane .num{font-size:22px;font-weight:800;font-variant-numeric:tabular-nums;
  letter-spacing:-.03em;line-height:1}
.pane .kind{font-size:11px;letter-spacing:.1em;text-transform:uppercase;color:var(--ink-3);
  font-weight:700}
.fields{padding:18px 20px;display:flex;flex-direction:column;gap:16px}

/* ── 칸 ───────────────────────────────────────────── */
.f{display:flex;flex-direction:column;gap:6px}
.f .head{display:flex;align-items:baseline;gap:10px;flex-wrap:wrap}
.f .key{font-size:11.5px;font-weight:700;letter-spacing:.03em;color:var(--ink-3);
  font-family:ui-monospace,SFMono-Regular,Menlo,monospace}
.f .lim{font-size:11.5px;color:var(--ink-3);margin-left:auto;font-variant-numeric:tabular-nums}
.f.over .lim{color:var(--warn);font-weight:700}
.f.edited .key{color:var(--accent-deep)}
textarea{width:100%;font:inherit;font-size:15px;line-height:1.55;color:var(--ink);
  background:var(--ground);border:1.5px solid var(--edge);border-radius:9px;padding:9px 11px;
  resize:none;overflow:hidden;transition:border-color .15s,background .15s}
textarea:focus{outline:none;border-color:var(--accent);background:var(--card)}
.f.over textarea{border-color:var(--warn);background:var(--warn-soft)}
.f.edited textarea{background:var(--accent-soft)}
.f.edited:not(.over) textarea:focus{background:var(--card)}
.was{font-size:12.5px;color:var(--ink-3);padding-left:2px}
.was s{opacity:.72}

/* ── 꼬리 ─────────────────────────────────────────── */
.tail{background:var(--card);border:1px solid var(--edge);border-radius:16px;
  box-shadow:var(--shadow);padding:18px 20px;display:flex;flex-direction:column;gap:16px}
.tail h2{margin:0 0 2px;font-size:14px;letter-spacing:.02em}
.tail p{margin:0;font-size:12.5px;color:var(--ink-3)}
.note{border-left:3px solid var(--accent);padding-left:12px;font-size:12.5px;color:var(--ink-2);
  margin:0 0 20px}
footer{position:fixed;left:0;right:0;bottom:0;z-index:20;
  background:color-mix(in srgb,var(--ground) 92%,transparent);backdrop-filter:blur(12px);
  border-top:1px solid var(--edge)}
footer .bar{padding:12px 20px;justify-content:flex-end}
#toast{position:fixed;left:50%;bottom:74px;transform:translateX(-50%) translateY(8px);
  background:var(--ink);color:var(--ground);padding:10px 18px;border-radius:999px;
  font-size:13px;font-weight:600;opacity:0;pointer-events:none;transition:opacity .2s,transform .2s}
#toast.on{opacity:1;transform:translateX(-50%) translateY(0)}
@media (prefers-reduced-motion:reduce){*{transition:none!important;animation:none!important}}
</style>

<header><div class="bar">
  <h1><small>워딩 고치기</small>__SLUG__</h1>
  <span class="count"><b id="nEdit">0</b>칸 고침</span>
  <button class="ghost" id="reset">되돌리기</button>
  <button class="primary" id="copyTop">시트 복사</button>
</div></header>

<div class="wrap">
  <p class="note">칸을 직접 고치세요. 줄바꿈은 <b>엔터</b>로 넣으면 됩니다 —
  복사할 때 시트 형식(<code>//</code>)으로 알아서 바뀝니다.
  한계를 넘으면 칸이 빨개져요. 다 고쳤으면 <b>시트 복사</b> 를 누르고 그대로 붙여넣어 주세요.</p>
  <div id="app"></div>
</div>

<footer><div class="bar">
  <span class="count" id="overMsg"></span>
  <button class="primary" id="copyBot">시트 복사</button>
</div></footer>
<div id="toast"></div>

<script>
const DATA = /*__DATA__*/null;
const app = document.getElementById("app");
const state = new Map();          // key → {el, orig, lim, wrap, wasEl}

const W = s => [...s].reduce((a,c)=> a + (/[가-힣]/.test(c) ? 70 : c===" " ? 23 : 35), 0);
const esc = s => s.replace(/[&<>]/g, c => ({"&":"&amp;","<":"&lt;",">":"&gt;"}[c]));

function measure(v, lim){
  const lines = v.split("\n").filter(x=>x.trim()).length || 1;
  const chars = [...v.replace(/\n/g,"")].length;
  switch(lim.kind){
    case "headline": {
      const w = Math.max(0, ...v.split("\n").map(W));
      return {over: lines > lim.lines || w > lim.width, text: `${lines}/2줄 · 폭 ${w}/${lim.width}`};
    }
    case "lines":   return {over: lines > lim.lines, text: `${lines}/${lim.lines}줄`};
    case "chars":   return {over: chars > lim.max,   text: `${chars}/${lim.max}자`};
    case "fork":    return {over: chars > lim.max,   text: `${chars}/${lim.max}자`};
    case "caption": {
      const q = (v.replace(/[“"'‘][^”"'’]*[”"'’]/g,"").match(/\?/g)||[]).length;
      return {over: chars > lim.max || !v.trim().endsWith("?") || q > 1,
              text: `${chars}/${lim.max}자 · 물음표 ${q}`};
    }
    case "landing": {
      const lines = v.split("\n").filter(x=>x.trim()).length || 1;
      const q = v.trim().endsWith("?");
      const k = (v.match(/까요/g)||[]).length;
      return {over: lines > lim.lines || !q || k < 2,
              text: `${lines}/${lim.lines}줄 · 물음표 ${q?"⭕":"❌"} · 까요 ${k}/2`};
    }
    case "comment": return {over: chars < lim.min, text: `${chars}자 (20자 이상)`};
    default:        return {over:false, text: `${chars}자`};
  }
}

function field(f){
  const wrap = document.createElement("div");
  wrap.className = "f";
  wrap.innerHTML = `<div class="head"><span class="key">${esc(f.key)}</span>
      <span class="lim"></span></div>
    <textarea rows="1" spellcheck="false"></textarea>
    <div class="was"></div>`;
  const ta = wrap.querySelector("textarea");
  ta.value = f.value;
  const rec = {el: ta, orig: f.value, lim: f.lim, wrap, limEl: wrap.querySelector(".lim"),
               wasEl: wrap.querySelector(".was")};
  state.set(f.key, rec);
  const sync = () => {
    ta.style.height = "auto"; ta.style.height = ta.scrollHeight + "px";
    const m = measure(ta.value, f.lim);
    rec.limEl.textContent = (f.lim.label ? f.lim.label + " · " : "") + m.text;
    wrap.classList.toggle("over", m.over);
    const changed = ta.value !== rec.orig;
    wrap.classList.toggle("edited", changed);
    rec.wasEl.innerHTML = changed ? `<s>${esc(rec.orig.replace(/\n/g," // "))}</s>` : "";
    tally();
  };
  ta.addEventListener("input", sync);
  requestAnimationFrame(sync);
  return wrap;
}

function tally(){
  let edited = 0, over = 0;
  state.forEach(r => {
    if (r.el.value !== r.orig) edited++;
    if (r.wrap.classList.contains("over")) over++;
  });
  document.getElementById("nEdit").textContent = edited;
  document.getElementById("overMsg").textContent = over ? `한계를 넘은 칸 ${over}개` : "";
  document.getElementById("overMsg").style.color = over ? "var(--warn)" : "";
}

DATA.rows.forEach(r => {
  const sec = document.createElement("section");
  sec.className = "slide";
  sec.innerHTML = `<div class="grid"><div class="pane">
      <div class="tag"><span class="num">${r.n}</span><span class="kind">${esc(r.type)}</span></div>
      ${r.img ? `<img src="${r.img}" alt="${r.n}장 렌더">` : `<p class="was">렌더 없음</p>`}
    </div><div class="fields"></div></div>`;
  const box = sec.querySelector(".fields");
  r.fields.forEach(f => box.appendChild(field(f)));
  app.appendChild(sec);
});

if (DATA.tail.length){
  const t = document.createElement("section");
  t.className = "tail";
  t.innerHTML = `<div><h2>화면 밖</h2><p>캡션은 게시물 본문, 첫 댓글은 게시 직후 우리가 답니다.</p></div>`;
  DATA.tail.forEach(f => t.appendChild(field(f)));
  app.appendChild(t);
}

function sheet(){
  const L = ["# 카드뉴스에 나가는 글자 전부 — 오른쪽 값만 바꾼다.",
             "# 왼쪽 KEY 를 바꾸거나 줄을 지우면 되박기가 거부한다.", ""];
  let slide = null;
  DATA.rows.forEach(r => {
    if (!r.fields.length) return;
    L.push(`## ${r.n}장 · ${r.type}`);
    r.fields.forEach(f => L.push(`${f.key.padEnd(16)} = ${state.get(f.key).el.value.replace(/\n/g," // ")}`));
    L.push("");
  });
  DATA.tail.forEach(f => {
    L.push(`${f.key.padEnd(16)} = ${state.get(f.key).el.value.replace(/\n/g," // ")}`);
  });
  return L.join("\n");
}

function toast(msg){
  const t = document.getElementById("toast");
  t.textContent = msg; t.classList.add("on");
  clearTimeout(t._h); t._h = setTimeout(()=>t.classList.remove("on"), 1900);
}
async function copy(){
  const txt = sheet();
  try { await navigator.clipboard.writeText(txt); toast("시트를 복사했어요 — 그대로 붙여넣어 주세요"); }
  catch { const ta=document.createElement("textarea"); ta.value=txt; document.body.appendChild(ta);
          ta.select(); document.execCommand("copy"); ta.remove(); toast("시트를 복사했어요"); }
}
document.getElementById("copyTop").addEventListener("click", copy);
document.getElementById("copyBot").addEventListener("click", copy);
document.getElementById("reset").addEventListener("click", ()=>{
  state.forEach(r => { r.el.value = r.orig; r.el.dispatchEvent(new Event("input")); });
  toast("원래 글자로 되돌렸어요");
});
</script>
"""

if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("사용법: make-edit-artifact.py output/drafts/{슬러그}")
    if not os.path.isdir(sys.argv[1]):
        sys.exit(f"❌ 폴더 없음: {sys.argv[1]}")
    build(sys.argv[1])
