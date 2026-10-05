#!/usr/bin/env python3
"""판정표 셋을 사장님 검토 화면 하나로 — 체크를 끄면 그 줄은 남는다.

🔴 왜 아티팩트인가 (ADR-0634 D5): 사람 관문은 하나다. 290행을 챗에 쏟으면 아무도 안 읽는다.
   체크박스는 **보관 쪽이 기본**이고, 끈 것만 모아 사장님이 복사해 챗에 붙인다 —
   샌드박스가 다운로드를 막으므로 파일로 받지 않는다.
사용법: python3 docs/audits/2026-10-05-doc-diet/make-review.py
"""
import csv
import html
import os

D = os.path.dirname(os.path.abspath(__file__))
TABS = [("ADR", "verdicts.tsv"), ("문서", "docs.tsv"), ("감사", "audits.tsv")]
WHY = {"keep": "남는다", "absorbed": "흡수", "superseded": "갈음", "incident": "사고 기록"}

CSS = """<style>
:root{--bg:#fdfdfc;--fg:#1a1a1a;--mute:#6b6b6b;--line:#e6e4e0;--keep:#1f7a5a;--arch:#b45309;--acc:#2563eb}
@media (prefers-color-scheme:dark){:root:not([data-theme=light]){--bg:#15161a;--fg:#e8e8e6;--mute:#9b9b99;--line:#2e3038;--keep:#4ade80;--arch:#fbbf24;--acc:#60a5fa}}
:root[data-theme=dark]{--bg:#15161a;--fg:#e8e8e6;--mute:#9b9b99;--line:#2e3038;--keep:#4ade80;--arch:#fbbf24;--acc:#60a5fa}
*{box-sizing:border-box}
body{background:var(--bg);color:var(--fg);font:15px/1.6 -apple-system,BlinkMacSystemFont,"Pretendard","Apple SD Gothic Neo",system-ui,sans-serif;margin:0;padding:20px 16px 80px;max-width:1200px;margin-inline:auto}
h1{font-size:1.5rem;margin:0 0 4px;letter-spacing:-.02em}
.sub{color:var(--mute);font-size:.9rem;margin:0 0 20px}
.how{border:1px solid var(--line);border-left:3px solid var(--acc);border-radius:6px;padding:12px 14px;margin:0 0 20px;font-size:.92rem}
.how b{color:var(--acc)}
nav{display:flex;gap:6px;flex-wrap:wrap;margin:0 0 14px;border-bottom:1px solid var(--line);padding-bottom:10px}
nav button{font:inherit;font-size:.9rem;padding:7px 14px;border:1px solid var(--line);background:transparent;color:var(--fg);border-radius:999px;cursor:pointer}
nav button[aria-current=true]{background:var(--fg);color:var(--bg);border-color:var(--fg)}
.wrap{overflow-x:auto;-webkit-overflow-scrolling:touch}
table{border-collapse:collapse;width:100%;font-size:.88rem}
th{text-align:left;font-weight:600;color:var(--mute);font-size:.78rem;text-transform:uppercase;letter-spacing:.04em;padding:6px 8px;border-bottom:1px solid var(--line);white-space:nowrap}
td{padding:8px;border-bottom:1px solid var(--line);vertical-align:top}
tr.off{opacity:.42}
td.id{font-variant-numeric:tabular-nums;font-weight:600;white-space:nowrap}
td.v{white-space:nowrap;font-size:.82rem}
.v-keep{color:var(--keep)}.v-absorbed,.v-superseded,.v-incident{color:var(--arch)}
td.where{color:var(--mute);font-size:.82rem;word-break:break-all;max-width:220px}
td.ev{color:var(--mute);font-size:.75rem;word-break:break-all;max-width:200px}
input[type=checkbox]{width:17px;height:17px;accent-color:var(--arch);cursor:pointer}
.out{position:sticky;bottom:0;background:var(--bg);border-top:2px solid var(--line);padding:12px 0 0;margin-top:20px}
textarea{width:100%;min-height:4.5em;font:13px/1.5 ui-monospace,SFMono-Regular,Menlo,monospace;background:transparent;color:var(--fg);border:1px solid var(--line);border-radius:6px;padding:9px}
.tally{font-size:.85rem;color:var(--mute);margin:6px 0 0}
.tally b{color:var(--fg)}
</style>"""


def rows(p):
    f = os.path.join(D, p)
    if not os.path.exists(f):
        return []
    with open(f, encoding="utf-8", newline="") as fh:
        return list(csv.DictReader(fh, delimiter="\t"))


def main():
    out = ["<title>문서 다이어트 판정표</title>", CSS,
           "<h1>문서 다이어트 — 보관 판정표</h1>"]
    data = [(n, rows(p)) for n, p in TABS]
    tot = sum(len(r) for _, r in data)
    arch = sum(1 for _, r in data for x in r if x["verdict"] != "keep")
    out.append(f'<p class="sub">전체 {tot}개 중 <b>{arch}개를 보관함으로</b> 내리자는 제안입니다 · 2026-10-05</p>')
    out.append('<div class="how">체크가 켜진 줄은 <b>보관함으로 내려갑니다</b>(지우는 게 아니라 옮기는 것 — 번호와 인용은 그대로 닿습니다). '
               '<b>남기고 싶은 줄은 체크를 끄세요.</b> 맨 아래 칸에 끈 것들이 모이니 그걸 복사해 챗에 붙여 주시면 됩니다. '
               '<code>남는다</code>로 적힌 줄은 애초에 체크가 없습니다.</div>')
    out.append("<nav>" + "".join(
        f'<button data-tab="{i}"{" aria-current=true" if i == 0 else ""}>{html.escape(n)} '
        f'<span style="opacity:.6">{sum(1 for x in r if x["verdict"] != "keep")}/{len(r)}</span></button>'
        for i, (n, r) in enumerate(data)) + "</nav>")
    for i, (n, rs) in enumerate(data):
        out.append(f'<section data-tab="{i}"{"" if i == 0 else " hidden"}><div class="wrap"><table>'
                   '<thead><tr><th>보관</th><th>id</th><th>판정</th><th>지금 어디에 사나</th><th>무엇이었나</th><th>근거</th></tr></thead><tbody>')
        for r in rs:
            v = r["verdict"]
            cb = ("" if v == "keep" else
                  f'<input type="checkbox" checked data-id="{html.escape(r["id"])}" data-tab="{i}">')
            where = r.get("lives_in") or (("ADR-" + r["superseded_by"]) if v == "superseded" and r.get("superseded_by") else "")
            out.append(f'<tr><td>{cb}</td><td class="id">{html.escape(r["id"])}</td>'
                       f'<td class="v v-{v}">{WHY.get(v, v)}</td>'
                       f'<td class="where">{html.escape(where)}</td>'
                       f'<td>{html.escape(r.get("one_line", ""))}</td>'
                       f'<td class="ev">{html.escape(r.get("evidence", ""))}</td></tr>')
        out.append("</tbody></table></div></section>")
    out.append("""<div class="out"><label for="o" style="font-size:.85rem;color:var(--mute)">남길 것 (체크를 끈 줄)</label>
<textarea id="o" readonly></textarea><p class="tally" id="t"></p></div>
<script>
const secs=[...document.querySelectorAll('section')],btns=[...document.querySelectorAll('nav button')];
btns.forEach(b=>b.onclick=()=>{secs.forEach(s=>s.hidden=s.dataset.tab!==b.dataset.tab);btns.forEach(x=>x.setAttribute('aria-current',x===b))});
const NAMES=['ADR','문서','감사'];
function refresh(){
  const by={};let on=0;
  document.querySelectorAll('input[type=checkbox]').forEach(c=>{
    c.closest('tr').classList.toggle('off',!c.checked);
    if(c.checked){on++}else{(by[c.dataset.tab]??=[]).push(c.dataset.id)}
  });
  const t=Object.entries(by).map(([k,v])=>NAMES[k]+': '+v.join(' ')).join('\\n');
  document.getElementById('o').value=t||'(전부 판정대로 — 붙일 것 없습니다)';
  document.getElementById('t').innerHTML='보관 <b>'+on+'</b>개 · 남김 <b>'+Object.values(by).flat().length+'</b>개';
}
document.addEventListener('change',refresh);refresh();
</script>""")
    p = os.path.join(D, "review.html")
    with open(p, "w", encoding="utf-8") as f:
        f.write("\n".join(out))
    print(f"→ {os.path.relpath(p)} (보관 제안 {arch} / 전체 {tot})")


if __name__ == "__main__":
    main()
