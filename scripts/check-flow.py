#!/usr/bin/env python3
"""대본의 «흐름»을 잰다 — 줄이 앞으로 가나, 제자리에 서 있나.

  python3 scripts/check-flow.py output/drafts/<슬러그> [...]
  python3 scripts/check-flow.py --ledger          # 실측 편들과 나란히

🔴 왜 생겼나 (2026-09-20 · 사장님 「흐름이 대사 흐름이 너무 중복되고 별로야」 — 네 번째 반려).
   계약 검사에 규칙이 80개인데 **줄과 줄 사이를 보는 규칙이 하나도 없다.** 전부 한 줄 안의
   일(폭·화자·어미·금지 글자)이거나 한 필드의 일(판 겹침·CTA 고정 문구)이다. 제일 가까운
   `S67` 도 «같은 그림»을 보지 «같은 움직임»을 안 본다. 심판 둘(reel-referee·
   follow-reason-referee)도 «있나 없나»(변호 줄이 있나 · 제목 인용의 주인이 누구인가)를
   판정하지 «앞으로 가나»를 안 본다. 그래서 **상태 문장만 늘어놓은 대본이 전부 초록으로
   통과**했고, 네 번 반려되는 동안 기계는 한 번도 그 말을 못 했다.

🔴 무엇을 세나 — 실측에서 나온 것이다:
     그말이안나와(팔/도달 0.30%)  드라마 12줄 중 **사건 4**
     몰라만해     (0.65% · 1위)  드라마  8줄 중 **사건 3**
     반려된 내 판                 드라마  6줄 중 **사건 1**
   승자의 드라마는 «사건의 사슬»이다 — 했어 / 안 나왔어 / 앉았어 / 줬어. 무언가 **일어난다.**
   상태 줄(…같아 · …싶어 · …인데)은 그 사건에 **매달려** 있지 혼자 서지 않는다.
   내 판은 반대였다 — 상태만 늘어놔서, 줄이 여섯인데 **한 줄을 여섯 번 읽는 것처럼** 읽힌다.
   👉 그래서 «길이»가 아니라 «사건 수»가 자다. 반려된 판은 승자보다 **더 짧았는데 더 길게
      느껴졌다.**

🔴 이 검사는 계약(check-storyboard)에 **안 걸었다** — 제작 스프린트가 새 규칙 번호를 막는다
   (ADR-0348). 스프린트가 끝나면 규칙으로 올릴지 사람이 정한다. 지금은 **보고만** 한다.
"""
import json, os, re, sys, glob

EVENT = re.compile(r"(았어|었어|했어|줬어|왔어|갔어|봤어|놨어|섰어|졌어|렸어|겼어|았다|었다|았지|었지)$")
MIN_EVENT_RATIO = 0.33          # 실측 승자 = 0.33~0.38 · 반려된 판 = 0.17
MAX_STATE_RUN   = 2             # 상태 줄이 셋 연달으면 제자리다


def lines_of(sb):
    out = []
    for c in sb.get("cuts") or []:
        if c.get("rcard") or c.get("rpeek"):
            continue
        for t in c.get("vo") or []:
            t = (t or "").strip()
            if not t:
                continue
            if t.startswith('"') and t.endswith('"'):
                out.append((c.get("n"), "대사", t))
            elif EVENT.search(t.rstrip(".").strip()):
                out.append((c.get("n"), "사건", t))
            else:
                out.append((c.get("n"), "상태", t))
    return out


def judge(folder, verbose=True):
    p = os.path.join(folder, "storyboard.json")
    if not os.path.exists(p):
        return None
    rows = lines_of(json.load(open(p, encoding="utf-8")))
    body = [r for r in rows if r[1] != "대사"]
    ev = sum(1 for r in rows if r[1] == "사건")
    ratio = ev / len(body) if body else 0.0
    run = worst = 0
    where = None
    for n, k, t in rows:
        if k == "상태":
            run += 1
            if run > worst:
                worst, where = run, n
        else:
            run = 0
    bad = []
    if body and ratio < MIN_EVENT_RATIO:
        bad.append(f"사건이 {ev}/{len(body)} ({ratio:.0%}) — 승자는 33% 위다. "
                   f"줄이 앞으로 안 가고 같은 자리를 다시 말한다")
    # 🔴 상태가 연달으는 것 자체는 병이 아니다 — 승자(그말이안나와)의 「인사해야 되나 /
    #    다가가면 되나」가 그 편 제일 좋은 자리다. 그건 **사건 사이에 끼워 넣은 망설임**이다.
    #    병은 «사건이 없는 채로» 상태가 이어지는 것이라, 사건 비율이 이미 낮을 때만 센다.
    soft = []
    if worst > MAX_STATE_RUN:
        msg = f"상태 줄이 {worst}개 연달아 있다 (컷{where} 부근)"
        (bad if ratio < MIN_EVENT_RATIO else soft).append(
            msg + (" — 그 구간에서 아무 일도 안 일어난다" if ratio < MIN_EVENT_RATIO
                   else " — 사건이 받쳐 주고 있어 통과지만, 사람이 한 번 읽어라"))
    if verbose:
        print(f"\n── {os.path.basename(folder)}  ·  드라마 {len(body)}줄 · 사건 {ev} ({ratio:.0%})")
        prev = None
        for n, k, t in rows:
            flag = "🔴" if (k == "상태" and prev == "상태") else "  "
            print(f"  {flag} {n:>2}컷 [{k}] {t}")
            prev = k
        for b in bad:
            print(f"   ❌ {b}")
        for b in soft:
            print(f"   🔺 {b}")
        if not bad:
            print("   ✓ 흐름 통과")
    return ratio, ev, len(body), bad


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if a != "--ledger"]
    if "--ledger" in sys.argv or not args:
        args = sorted(glob.glob("output/drafts/2026-09-*"))
    rc = 0
    for f in args:
        r = judge(f)
        if r and r[3]:
            rc = 1
    sys.exit(rc)
