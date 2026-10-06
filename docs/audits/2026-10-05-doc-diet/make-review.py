#!/usr/bin/env python3
"""판정표 셋을 사장님 검토 화면 하나로 — 체크를 끄면 그 줄은 남는다.

🔴 왜 아티팩트인가 (ADR-0634 D5): 사람 관문은 하나다. 247행을 챗에 쏟으면 아무도 안 읽는다.

🔴 **낱줄로 세우는 것은 «결정이 걸린 줄»뿐이다** (2026-10-06 사장님 두 번 지적 —
   「같은 게 엄청 많은데」·「이것도 뭔지 모르겠어」). 첫 판은 247줄을 전부 낱줄로 세웠는데
   그중 **92줄이 글자까지 똑같은 «남는다»** 였다. 체크박스도 없어 결정할 것이 없는데
   표의 절반을 먹었다. 그래서 셋으로 가른다:
     ① 먼저 볼 것 — 최근 결정인데 보관 제안(🆕) · 판정자가 흔들린 자리(🔺). 낱줄.
     ② 묶음      — 나머지 보관 제안을 «지금 어디에 사나»로 묶고 **묶음 하나에 체크 하나**.
                    펼치면 안에서 한 편만 뺄 수 있다.
     ③ 그대로 남는 것 — 같은 이유로 남는 줄은 한 줄로 접는다.
사용법: python3 docs/audits/2026-10-05-doc-diet/make-review.py
"""
import csv
import html
import os
import re

D = os.path.dirname(os.path.abspath(__file__))
TABS = [("ADR", "verdicts.tsv"), ("문서", "docs.tsv"), ("감사", "audits.tsv")]
WHY = {"keep": "남는다", "absorbed": "흡수", "superseded": "갈음", "incident": "사고 기록"}
RECENT = "2026-10-01"
PATH_RE = re.compile(r"[A-Za-z0-9_./-]+\.(?:json|html|mjs|css|md|py|sh|ts|js)(?![A-Za-z0-9])")

CSS = """<style>
:root{--bg:#fdfdfc;--fg:#1a1a1a;--mute:#6b6b6b;--faint:#9a9894;--line:#e6e4e0;--keep:#1f7a5a;--arch:#b45309;--acc:#2563eb;--warn:#be123c;--sink:#f6f4f1}
@media (prefers-color-scheme:dark){:root:not([data-theme=light]){--bg:#15161a;--fg:#e8e8e6;--mute:#9b9b99;--faint:#6e6e6c;--line:#2e3038;--keep:#4ade80;--arch:#fbbf24;--acc:#60a5fa;--warn:#fb7185;--sink:#1b1d22}}
:root[data-theme=dark]{--bg:#15161a;--fg:#e8e8e6;--mute:#9b9b99;--faint:#6e6e6c;--line:#2e3038;--keep:#4ade80;--arch:#fbbf24;--acc:#60a5fa;--warn:#fb7185;--sink:#1b1d22}
*{box-sizing:border-box}
body{background:var(--bg);color:var(--fg);font:15px/1.6 -apple-system,BlinkMacSystemFont,"Pretendard","Apple SD Gothic Neo",system-ui,sans-serif;margin:0;padding:20px 16px 96px;max-width:1180px;margin-inline:auto}
h1{font-size:1.5rem;margin:0 0 4px;letter-spacing:-.02em}
h2{font-size:.78rem;text-transform:uppercase;letter-spacing:.06em;color:var(--mute);margin:26px 0 8px;font-weight:600}
h2:first-of-type{margin-top:6px}
h2 .n{color:var(--faint);font-weight:400;text-transform:none;letter-spacing:0}
.sub{color:var(--mute);font-size:.9rem;margin:0 0 18px}
.how,.first{border:1px solid var(--line);border-radius:6px;padding:12px 14px;font-size:.92rem}
.how{border-left:3px solid var(--acc);margin:0 0 10px}.how b{color:var(--acc)}
.first{border-left:3px solid var(--warn);margin:0 0 20px}.first b{color:var(--warn)}
nav{display:flex;gap:6px;flex-wrap:wrap;margin:0 0 16px;border-bottom:1px solid var(--line);padding-bottom:10px}
nav button{font:inherit;font-size:.9rem;padding:7px 14px;border:1px solid var(--line);background:transparent;color:var(--fg);border-radius:999px;cursor:pointer}
nav button[aria-current=true]{background:var(--fg);color:var(--bg);border-color:var(--fg)}
.wrap{overflow-x:auto;-webkit-overflow-scrolling:touch}
table{border-collapse:collapse;width:100%;font-size:.88rem}
th{text-align:left;font-weight:600;color:var(--faint);font-size:.73rem;text-transform:uppercase;letter-spacing:.04em;padding:5px 8px;border-bottom:1px solid var(--line);white-space:nowrap}
td{padding:8px;border-bottom:1px solid var(--line);vertical-align:top}
tr.off>td{opacity:.4}
td.id{font-variant-numeric:tabular-nums;font-weight:600;white-space:nowrap}
td.d{color:var(--mute);font-size:.78rem;white-space:nowrap;font-variant-numeric:tabular-nums}
td.v{white-space:nowrap;font-size:.82rem}
.v-keep{color:var(--keep)}.v-absorbed,.v-superseded,.v-incident{color:var(--arch)}
td.where{color:var(--mute);font-size:.8rem;word-break:break-all;max-width:210px}
td.why{min-width:28ch}
td.ev{color:var(--faint);font-size:.73rem;word-break:break-all;max-width:160px}
.tag{display:inline-block;margin-left:5px;font-size:.68rem;font-weight:600;padding:1px 5px;border-radius:4px;white-space:nowrap}
.tag.new{background:color-mix(in srgb,var(--warn) 16%,transparent);color:var(--warn)}
.tag.low{background:color-mix(in srgb,var(--arch) 16%,transparent);color:var(--arch)}
input[type=checkbox]{width:17px;height:17px;accent-color:var(--arch);cursor:pointer;margin:0}
:where(button,input,textarea,summary):focus-visible{outline:2px solid var(--acc);outline-offset:2px}
tr.grp>td{background:var(--sink)}
summary{cursor:pointer;list-style:none}
summary::-webkit-details-marker{display:none}
summary::before{content:'▸';display:inline-block;width:1.1em;color:var(--faint)}
details[open]>summary::before{content:'▾'}
.gname{font-weight:600}
.gmeta{color:var(--mute);font-size:.82rem;font-weight:400}
.mem{margin:10px 0 2px;display:grid;gap:7px}
.mem label{display:grid;grid-template-columns:20px 4.5em 1fr;gap:9px;align-items:start;font-size:.84rem;cursor:pointer}
.mem .mid{font-variant-numeric:tabular-nums;color:var(--mute)}
.ids{margin-top:8px;font:12px/1.95 ui-monospace,SFMono-Regular,Menlo,monospace;color:var(--mute);word-break:break-all}
.out{position:sticky;bottom:0;background:var(--bg);border-top:2px solid var(--line);padding:12px 0 0;margin-top:22px}
textarea{width:100%;min-height:4.4em;font:13px/1.5 ui-monospace,SFMono-Regular,Menlo,monospace;background:transparent;color:var(--fg);border:1px solid var(--line);border-radius:6px;padding:9px}
.tally{font-size:.85rem;color:var(--mute);margin:6px 0 0}.tally b{color:var(--fg)}
</style>"""

HEAD = ('<thead><tr><th>보관</th><th>id</th><th>날짜</th><th>판정</th>'
        '<th>지금 어디에 사나</th><th>무엇이었나</th><th>근거</th></tr></thead><tbody>')


def read_tsv(name):
    f = os.path.join(D, name)
    if not os.path.exists(f):
        return []
    with open(f, encoding="utf-8", newline="") as fh:
        return list(csv.DictReader(fh, delimiter="\t"))


def meta():
    date = {r["id"]: r.get("date", "") for r in read_tsv("inventory.tsv")}
    f = os.path.join(D, "low-confidence.txt")
    low = set(open(f, encoding="utf-8").read().split()) if os.path.exists(f) else set()
    return date, low


def target(r):
    """«지금 어디에 사나» — 묶음의 이름이 된다."""
    if r["verdict"] == "superseded" and r.get("superseded_by"):
        return f'ADR-{r["superseded_by"]} 가 갈음한다'
    p = PATH_RE.findall(re.sub(r"\([^)]*\)", " ", r.get("lives_in", "")))
    return p[0] if p else "(가는 곳이 안 적힘)"


def row_html(r, i, DATE, LOW, cb=True):
    v, d = r["verdict"], DATE.get(r["id"], "")
    box = (f'<input type="checkbox" checked data-id="{html.escape(r["id"])}" data-tab="{i}">'
           if cb and v != "keep" else "")
    tag = ('<span class="tag new">🆕 최근</span>' if (v != "keep" and d >= RECENT)
           else '<span class="tag low">🔺 흔들림</span>' if r["id"] in LOW else "")
    where = r.get("lives_in") or (f'ADR-{r["superseded_by"]}'
                                  if v == "superseded" and r.get("superseded_by") else "")
    return (f'<tr><td>{box}</td><td class="id">{html.escape(r["id"])}{tag}</td>'
            f'<td class="d">{html.escape(d)}</td><td class="v v-{v}">{WHY.get(v, v)}</td>'
            f'<td class="where">{html.escape(where)}</td>'
            f'<td class="why">{html.escape(r.get("one_line", ""))}</td>'
            f'<td class="ev">{html.escape(r.get("evidence", ""))}</td></tr>')


def main():
    DATE, LOW = meta()
    data = [(n, read_tsv(p)) for n, p in TABS]
    tot = sum(len(r) for _, r in data)
    arch = sum(1 for _, r in data for x in r if x["verdict"] != "keep")
    new_n = sum(1 for _, r in data for x in r
                if x["verdict"] != "keep" and DATE.get(x["id"], "") >= RECENT)

    o = ["<title>문서 다이어트 판정표</title>", CSS, "<h1>문서 다이어트 — 보관 판정표</h1>",
         f'<p class="sub">전체 {tot}개 중 <b>{arch}개를 보관함으로</b> 내리자는 제안입니다 · 2026-10-05</p>',
         '<div class="how">체크가 켜진 것은 <b>보관함으로 내려갑니다</b> — 지우는 게 아니라 옮기는 것이고, '
         '번호와 인용은 그대로 닿습니다. <b>남기고 싶으면 체크를 끄세요.</b> 맨 아래 칸에 끈 것이 모이니 '
         '복사해 붙여 주시면 됩니다. 전부 괜찮으면 「그대로」 한 마디면 됩니다.</div>',
         f'<div class="first"><b>먼저 볼 것만 낱줄로 세웠습니다.</b> '
         f'🆕 <b>{new_n}개</b>는 10월 1일 이후에 정한 것인데 보관 제안입니다 — '
         f'10월 2일에 바로 이 모양으로 «그날 만든 결정»을 묻을 뻔했기 때문입니다. '
         f'🔺는 읽은 판정자가 스스로 흔들린다고 적은 자리입니다. '
         f'나머지는 <b>«지금 어디에 사나»로 묶었고 묶음 하나에 체크 하나</b>입니다 — 펼치면 한 편만 뺄 수 있습니다.</div>',
         "<nav>" + "".join(
             f'<button data-tab="{i}"{" aria-current=true" if i == 0 else ""}>{html.escape(n)} '
             f'<span style="opacity:.6">{sum(1 for x in r if x["verdict"] != "keep")}/{len(r)}</span></button>'
             for i, (n, r) in enumerate(data)) + "</nav>"]

    for i, (n, rs) in enumerate(data):
        o.append(f'<section data-tab="{i}"{"" if i == 0 else " hidden"}>')
        arch_rows = [r for r in rs if r["verdict"] != "keep"]
        first = [r for r in arch_rows if DATE.get(r["id"], "") >= RECENT or r["id"] in LOW]
        rest = [r for r in arch_rows if r not in first]
        first.sort(key=lambda r: (0 if DATE.get(r["id"], "") >= RECENT else 1, r["id"]))

        # ① 먼저 볼 것
        if first:
            o.append(f'<h2>먼저 볼 것 <span class="n">— {len(first)}개</span></h2>'
                     f'<div class="wrap"><table>{HEAD}')
            o += [row_html(r, i, DATE, LOW) for r in first]
            o.append("</tbody></table></div>")

        # ② 묶음 — 어디로 가나로 묶고 묶음 하나에 체크 하나
        groups = {}
        for r in rest:
            groups.setdefault(target(r), []).append(r)
        # 🔴 한 편짜리 묶음은 묶음이 아니다 — 꼬리가 42곳에 하나씩 흩어져 묶음 수가 45개까지
        #    불었다. 하나뿐인 곳은 한 바구니로 모으고, 그 안에서는 각 줄이 제 목적지를 들고 선다.
        strays = [r for k, g in list(groups.items()) if len(g) == 1 for r in g]
        for k, g in list(groups.items()):
            if len(g) == 1:
                del groups[k]
        if strays:
            groups[f"여러 곳에 하나씩 — {len(strays)}곳"] = strays
        if groups:
            o.append(f'<h2>묶어서 보기 <span class="n">— {len(rest)}개를 {len(groups)}묶음으로 · '
                     f'묶음 체크 하나가 그 안 전부를 켭니다</span></h2><div class="wrap"><table><tbody>')
            for name, grp in sorted(groups.items(), key=lambda kv: (kv[0].startswith("여러 곳에"), -len(kv[1]), kv[0])):
                ids = ",".join(x["id"] for x in grp)
                o.append(f'<tr class="grp"><td><input type="checkbox" checked class="master" '
                         f'data-members="{html.escape(ids)}" data-tab="{i}"></td><td colspan="6">'
                         f'<details><summary><span class="gname">{html.escape(name)}</span> '
                         f'<span class="gmeta">— {len(grp)}개가 여기로 흡수됩니다</span></summary>'
                         f'<div class="mem">')
                for x in sorted(grp, key=lambda r: r["id"]):
                    wh = (f'<span style="color:var(--mute)"> → {html.escape(target(x))}</span>'
                          if name.startswith("여러 곳에") else "")
                    o.append(f'<label><input type="checkbox" checked data-id="{html.escape(x["id"])}" '
                             f'data-tab="{i}"><span class="mid">{html.escape(x["id"])}</span>'
                             f'<span>{html.escape(x.get("one_line", ""))}{wh}</span></label>')
                o.append("</div></details></td></tr>")
            o.append("</tbody></table></div>")

        # ③ 그대로 남는 것 — 같은 이유끼리 접는다
        folds, singles = {}, []
        for r in rs:
            if r["verdict"] == "keep":
                folds.setdefault(r["one_line"], []).append(r)
        for why, grp in list(folds.items()):
            if len(grp) < 3:
                singles += grp
                del folds[why]
        keep_n = sum(len(g) for g in folds.values()) + len(singles)
        if keep_n:
            o.append(f'<h2>그대로 남는 것 <span class="n">— {keep_n}개 · 결정할 것 없음</span></h2>'
                     f'<div class="wrap"><table><tbody>')
            for why, grp in sorted(folds.items(), key=lambda kv: -len(kv[1])):
                o.append(f'<tr class="grp"><td></td><td colspan="6"><details><summary>'
                         f'<span class="gname">{len(grp)}개</span> '
                         f'<span class="gmeta">— {html.escape(why)}</span></summary>'
                         f'<div class="ids">{html.escape(" ".join(x["id"] for x in grp))}</div>'
                         f'</details></td></tr>')
            for r in sorted(singles, key=lambda r: r["id"]):
                o.append(f'<tr><td></td><td class="id">{html.escape(r["id"])}</td>'
                         f'<td class="d">{html.escape(DATE.get(r["id"], ""))}</td>'
                         f'<td class="v v-keep">남는다</td><td class="where"></td>'
                         f'<td class="why">{html.escape(r.get("one_line", ""))}</td>'
                         f'<td class="ev">{html.escape(r.get("evidence", ""))}</td></tr>')
            o.append("</tbody></table></div>")
        o.append("</section>")

    o.append("""<div class="out"><label for="out" style="font-size:.85rem;color:var(--mute)">남길 것 (체크를 끈 것)</label>
<textarea id="out" readonly></textarea><p class="tally" id="t"></p></div>
<script>
const secs=[...document.querySelectorAll('section')],btns=[...document.querySelectorAll('nav button')];
btns.forEach(b=>b.onclick=()=>{secs.forEach(s=>s.hidden=s.dataset.tab!==b.dataset.tab);btns.forEach(x=>x.setAttribute('aria-current',x===b))});
const NAMES=['ADR','문서','감사'];
const box=id=>document.querySelector('input[data-id="'+CSS.escape(id)+'"]');
document.querySelectorAll('.master').forEach(m=>m.addEventListener('change',()=>{
  m.dataset.members.split(',').forEach(id=>{const b=box(id);if(b)b.checked=m.checked});
}));
function syncMasters(){
  document.querySelectorAll('.master').forEach(m=>{
    const ids=m.dataset.members.split(','),on=ids.filter(id=>box(id)&&box(id).checked).length;
    m.checked=on>0;m.indeterminate=on>0&&on<ids.length;
    m.closest('tr').classList.toggle('off',on===0);
  });
}
function refresh(){
  const by={};let on=0;
  document.querySelectorAll('input[data-id]').forEach(c=>{
    const row=c.closest('tr');if(row&&!c.closest('.mem'))row.classList.toggle('off',!c.checked);
    if(c.closest('.mem'))c.parentElement.style.opacity=c.checked?'':'.45';
    if(c.checked){on++}else{(by[c.dataset.tab]??=[]).push(c.dataset.id)}
  });
  syncMasters();
  document.getElementById('out').value=Object.entries(by).map(([k,v])=>NAMES[k]+': '+v.join(' ')).join('\\n')
    ||'(전부 판정대로 — 붙일 것 없습니다)';
  document.getElementById('t').innerHTML='보관 <b>'+on+'</b>개 · 남김 <b>'+Object.values(by).flat().length+'</b>개';
}
document.addEventListener('change',refresh);refresh();
</script>""")
    p = os.path.join(D, "review.html")
    with open(p, "w", encoding="utf-8") as f:
        f.write("\n".join(o))
    print(f"→ {os.path.relpath(p)} (보관 제안 {arch}/{tot} · 🆕 {new_n})")


if __name__ == "__main__":
    main()
