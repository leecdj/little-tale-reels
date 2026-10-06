#!/usr/bin/env python3
"""커널 축약 지도를 사장님 검토 화면 하나로 — 체크를 끄면 그 덩어리는 «본문»으로 남는다.

🔴 자가 바뀌었다 (2026-10-06 · v2 릴스 세션 증언): 「서사냐 결론이냐」가 아니라
   **「검사기가 없는데 세션을 구하는 줄인가」**다. 그 세션이 오늘 구해진 셋을 짚었다 —
   §세션 6·8(브랜치·워크트리) · §커밋위생 1(`git add -A` 금지) · §5(먼저 심은 쪽을 살린다).
   앞의 둘은 기계가 있는데도 걸리고, §2·§5 는 **기계가 아예 없다.** 그래서 본문으로 남는다.
사용법: python3 docs/audits/2026-10-05-doc-diet/make-kernel-map.py
"""
import csv
import html
import os

D = os.path.dirname(os.path.abspath(__file__))
FATE = {"남긴다": "keep", "포인터": "ptr", "지운다": "del"}

CSS = """<style>
:root{--bg:#fdfcfa;--fg:#191817;--mute:#6a6763;--faint:#9a9792;--line:#e7e3dc;--keep:#1d6f52;--ptr:#9a5b12;--del:#a3312f;--acc:#2558c7;--sink:#f5f2ec}
@media (prefers-color-scheme:dark){:root:not([data-theme=light]){--bg:#141513;--fg:#e9e7e3;--mute:#9b9892;--faint:#6d6a66;--line:#2d2f2c;--keep:#54d495;--ptr:#e0a53c;--del:#f2807e;--acc:#7aa2f7;--sink:#1b1d1a}}
:root[data-theme=dark]{--bg:#141513;--fg:#e9e7e3;--mute:#9b9892;--faint:#6d6a66;--line:#2d2f2c;--keep:#54d495;--ptr:#e0a53c;--del:#f2807e;--acc:#7aa2f7;--sink:#1b1d1a}
*{box-sizing:border-box}
body{background:var(--bg);color:var(--fg);font:15px/1.65 -apple-system,BlinkMacSystemFont,"Pretendard","Apple SD Gothic Neo",system-ui,sans-serif;margin:0;padding:22px 16px 96px;max-width:1080px;margin-inline:auto}
h1{font-size:1.5rem;margin:0 0 4px;letter-spacing:-.02em}
h2{font-size:.76rem;text-transform:uppercase;letter-spacing:.07em;color:var(--mute);margin:28px 0 10px;font-weight:600}
h2 .n{color:var(--faint);font-weight:400;text-transform:none;letter-spacing:0}
.sub{color:var(--mute);font-size:.9rem;margin:0 0 16px}
.ruler{border:1px solid var(--line);border-left:3px solid var(--acc);border-radius:6px;padding:13px 15px;margin:0 0 12px;font-size:.92rem}
.ruler b{color:var(--acc)}
.how{border:1px solid var(--line);border-radius:6px;padding:12px 15px;margin:0 0 18px;font-size:.9rem;color:var(--mute)}
.how b{color:var(--fg)}
.meter{display:flex;gap:2px;height:28px;border-radius:5px;overflow:hidden;margin:0 0 6px;border:1px solid var(--line)}
.meter i{display:block;font-style:normal;font-size:.68rem;line-height:28px;text-align:center;color:#fff;white-space:nowrap;overflow:hidden}
.m-keep{background:var(--keep)}.m-ptr{background:var(--ptr)}.m-del{background:var(--del)}
.mlab{font-size:.82rem;color:var(--mute);margin:0 0 20px}.mlab b{color:var(--fg);font-variant-numeric:tabular-nums}
.row{border:1px solid var(--line);border-radius:7px;margin:0 0 9px;overflow:hidden}
.row.keep{background:var(--sink)}
.hd{display:grid;grid-template-columns:22px 1fr auto;gap:11px;align-items:start;padding:11px 13px}
.hd input{width:17px;height:17px;accent-color:var(--ptr);cursor:pointer;margin-top:3px}
.ttl{font-weight:600;font-size:.94rem}
.meta{font-size:.78rem;color:var(--mute);margin-top:3px}
.meta code{font-size:.92em}
.badge{font-size:.72rem;font-weight:600;padding:3px 8px;border-radius:5px;white-space:nowrap}
.b-keep{background:color-mix(in srgb,var(--keep) 15%,transparent);color:var(--keep)}
.b-ptr{background:color-mix(in srgb,var(--ptr) 15%,transparent);color:var(--ptr)}
.b-del{background:color-mix(in srgb,var(--del) 15%,transparent);color:var(--del)}
.lines{font-variant-numeric:tabular-nums;font-size:.78rem;color:var(--faint);white-space:nowrap}
.body{padding:0 13px 12px 46px;font-size:.88rem}
.why{color:var(--mute);margin:0 0 7px}
.ev{color:var(--faint);font-size:.78rem;margin:0 0 9px}
.repl{background:var(--bg);border:1px solid var(--line);border-left:3px solid var(--ptr);border-radius:5px;padding:9px 11px;font-size:.85rem;white-space:pre-wrap}
.repl .lbl{display:block;font-size:.7rem;text-transform:uppercase;letter-spacing:.05em;color:var(--faint);margin-bottom:5px}
.row.off{opacity:.45}
summary{cursor:pointer;list-style:none;padding:11px 13px;font-size:.9rem;color:var(--mute)}
summary::-webkit-details-marker{display:none}
summary::before{content:'▸ ';color:var(--faint)}
details[open]>summary::before{content:'▾ '}
.out{position:sticky;bottom:0;background:var(--bg);border-top:2px solid var(--line);padding:12px 0 0;margin-top:22px}
textarea{width:100%;min-height:3.6em;font:13px/1.5 ui-monospace,SFMono-Regular,Menlo,monospace;background:transparent;color:var(--fg);border:1px solid var(--line);border-radius:6px;padding:9px}
:where(button,input,textarea,summary):focus-visible{outline:2px solid var(--acc);outline-offset:2px}
</style>"""


def main():
    with open(os.path.join(D, "kernel-map.tsv"), encoding="utf-8", newline="") as f:
        rows = list(csv.DictReader(f, delimiter="\t"))
    tot = sum(int(r["n"]) for r in rows)
    keep = sum(int(r["n"]) for r in rows if r["fate"] == "남긴다")
    ptr = sum(int(r["n"]) for r in rows if r["fate"] == "포인터")
    dele = sum(int(r["n"]) for r in rows if r["fate"] == "지운다")
    ptr_out = sum(len([l for l in r["replacement"].split("\n") if l.strip()])
                  for r in rows if r["fate"] == "포인터")
    after = keep + ptr_out + 20

    o = ["<title>커널 축약 지도</title>", CSS,
         "<h1>커널 축약 — 문단별 운명 지도</h1>",
         f'<p class="sub"><code>CLAUDE.md</code> 512줄 · 매 세션 로딩되는 유일한 파일 · 2026-10-06</p>',
         '<div class="ruler"><b>자는 하나입니다 — 「검사기가 없는데 세션을 구하는 줄인가」.</b> '
         'v2 릴스 세션이 오늘 「나를 구한 건 서사가 아니라 기계가 강제 안 하는 포인터였다」며 셋을 짚어 줬고, '
         '그걸 자로 삼았습니다. 그래서 <b>기계가 아예 없는 §2(남의 미커밋)·§5(먼저 심은 쪽)는 본문으로 남습니다.</b> '
         '반대로 사고 경위·실측 날짜는 ADR·LESSONS 로 옮기고 결론 한 줄만 남깁니다.</div>',
         '<div class="meter">'
         f'<i class="m-keep" style="flex:{keep}">남긴다 {keep}</i>'
         f'<i class="m-ptr" style="flex:{ptr}">포인터로 접는다 {ptr}</i>'
         f'<i class="m-del" style="flex:{max(dele,8)}">지움 {dele}</i></div>',
         f'<p class="mlab">접히는 <b>{ptr}줄</b>이 실제 포인터 <b>{ptr_out}줄</b>이 됩니다 → '
         f'커널은 <b>512줄 → 약 {after}줄</b>. 본문으로 남는 <b>{keep}줄</b>이 바닥입니다.</p>',
         '<div class="how"><b>체크가 켜진 것은 접힙니다.</b> 본문 그대로 두고 싶은 덩어리는 '
         '<b>체크를 끄세요</b> — 맨 아래 칸에 모입니다. 각 덩어리를 눌러 펼치면 '
         '<b>그 자리를 대신할 실제 문장</b>과 「목적지에 정말 있나」 실측 근거가 보입니다. '
         '전부 괜찮으면 「그대로」 한 마디면 됩니다.</div>']

    act = [r for r in rows if r["fate"] != "남긴다"]
    act.sort(key=lambda r: -int(r["n"]))
    o.append(f'<h2>접히는 덩어리 <span class="n">— {len(act)}개 · {ptr + dele}줄</span></h2>')
    for r in act:
        f_, cls = r["fate"], FATE[r["fate"]]
        o.append(f'<div class="row" data-id="{html.escape(r["id"])}">'
                 f'<div class="hd"><input type="checkbox" checked data-id="{html.escape(r["id"])}">'
                 f'<div><div class="ttl">{html.escape(r["block"])}</div>'
                 f'<div class="meta">{html.escape(r["lines"])}행'
                 + (f' · → <code>{html.escape(r["dest"])}</code>' if r["dest"] else "")
                 + f'</div></div>'
                 f'<div style="text-align:right"><span class="badge b-{cls}">{f_}</span>'
                 f'<div class="lines">{r["n"]}줄</div></div></div>'
                 f'<div class="body"><p class="why">{html.escape(r["why"])}</p>'
                 + (f'<p class="ev">근거 — {html.escape(r["evidence"])}</p>' if r["evidence"] != "—" else "")
                 + (f'<div class="repl"><span class="lbl">이 자리를 대신할 문장</span>'
                    f'{html.escape(r["replacement"])}</div>' if r["replacement"] else "")
                 + '</div></div>')

    kp = [r for r in rows if r["fate"] == "남긴다"]
    o.append(f'<h2>본문으로 남는 것 <span class="n">— {len(kp)}개 · {keep}줄 · 결정할 것 없음</span></h2>'
             '<div class="row keep"><details><summary>'
             f'<b>{len(kp)}개 덩어리</b>가 그대로 남습니다 — 눌러서 이유 보기</summary><div class="body">')
    for r in kp:
        o.append(f'<p class="why"><b>{html.escape(r["block"])}</b> '
                 f'<span class="lines">({r["lines"]} · {r["n"]}줄)</span><br>{html.escape(r["why"])}</p>')
    o.append("</div></details></div>")

    o.append("""<div class="out"><label for="out" style="font-size:.85rem;color:var(--mute)">본문으로 남길 것 (체크를 끈 것)</label>
<textarea id="out" readonly></textarea></div>
<script>
function refresh(){
  const off=[];
  document.querySelectorAll('input[data-id]').forEach(c=>{
    c.closest('.row').classList.toggle('off',!c.checked);
    if(!c.checked) off.push(c.dataset.id+' '+c.closest('.row').querySelector('.ttl').textContent);
  });
  document.getElementById('out').value = off.length ? off.join('\\n') : '(전부 지도대로 — 붙일 것 없습니다)';
}
document.addEventListener('change',refresh);refresh();
</script>""")
    p = os.path.join(D, "kernel-map.html")
    with open(p, "w", encoding="utf-8") as f:
        f.write("\n".join(o))
    print(f"→ {os.path.relpath(p)} · 512 → 약 {after}줄 (남긴다 {keep} · 접는다 {ptr+dele} → {ptr_out})")


if __name__ == "__main__":
    main()
