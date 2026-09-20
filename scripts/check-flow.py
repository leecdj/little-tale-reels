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

# 🔴 **첫 판은 화자 하나만 알아봤다** (2026-09-20 · 자기 반증).
#    어미 목록(…했어·…봤어)으로 잡았더니 **아이 반말만** 걸렸다. 그래서 부모가 나레이션하는
#    `친구랑싸웠대`(팔/도달 0.34% · 실측 2위)가 **사건 0%로 떨어졌다** — 「문자를 **썼어요**」
#    「화가 **났거든요**」 「탑을 쌓고 **있었어요**」가 전부 사건인데 해요체라 목록에 없었다.
#    자가 승자를 떨어뜨리면 자가 틀린 것이다.
#    👉 어미를 세지 말고 **과거 표지 «ㅆ 받침»** 을 본다 — 했·썼·봤·줬·왔·갔·놨·났·됐·렸·졌…
#    이 전부 «어간 + 았/었» 의 줄임이라 받침이 ㅆ 이다. 어투(반말·해요체·합니다체)와 무관하다.
#    예외는 `있` 하나 — 「있어」는 현재다(「있었어」는 뒤의 `었` 이 ㅆ 이라 그대로 잡힌다).
def _is_event(t):
    tail = re.sub(r"[^가-힣]", "", t)[-4:]          # 끝 네 음절만 본다 — 「있는」 같은 중간 ㅆ 오탐 방지
    for ch in tail:
        if ch == "있":
            continue
        code = ord(ch) - 0xAC00
        if 0 <= code <= 11171 and (code % 28) == 20:   # 종성 ㅆ
            return True
    return False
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
            elif _is_event(t):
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
    # 🔴 **이 자는 «이야기가 있는 편»에만 댄다** (2026-09-20 · 두 번째 자기 반증).
    #    도달 1위 `물먹고싶어`(N)가 사건 25% 로 떨어졌는데, 그 편은 **3컷 7.8초**이고
    #    드라마 컷이 둘뿐이다 — 인용 → 「…인 줄 알았죠?」 → 「사실은 …예요」. **앞으로 갈
    #    이야기가 애초에 없다.** 그건 흐름이 죽은 게 아니라 **다른 형식**(밝힘)이다.
    #    자가 그걸 못 가르면 「짧고 센 편」을 전부 반려하게 된다.
    #    👉 드라마 **컷**이 넷 미만이면 이 검사를 건너뛴다(줄이 아니라 컷으로 센다 —
    #       한 컷에 두 줄인 편이 많아 줄로 세면 밝힘형이 걸린다).
    drama_cuts = len({n for n, k, _ in rows if k != "대사"})
    bad = []
    if drama_cuts < 4:
        if verbose:
            print(f"\n── {os.path.basename(folder)}  ·  드라마 컷 {drama_cuts}개 — "
                  f"**밝힘형이라 흐름 검사 밖이다** (이야기가 없는 형식 · 물먹고싶어 꼴)")
        return ratio, ev, len(body), []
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


def winners(n=3):
    """원장이 «이겼다»고 말한 편의 폴더를 돌려준다.

    🔴 비율 계산을 **다시 쓰지 않는다** — `rank-performance.py` 의 `latest()` 를 그대로
       부른다. 같은 값을 두 곳에서 계산하면 반드시 갈린다(CLAUDE.md §9). 실제로 팔/도달은
       «캡처 분자 ÷ Buffer 분모»로 6~26배 부풀었던 전력이 있다 — 그 고친 자리가 거기다.
    """
    import importlib.util
    _p = os.path.join(os.path.dirname(os.path.abspath(__file__)), "rank-performance.py")
    _s = importlib.util.spec_from_file_location("_rp", _p)
    _m = importlib.util.module_from_spec(_s)
    _s.loader.exec_module(_m)
    rows = []
    for d in _m.load():
        b = _m.latest(d)
        f, r = (b.get("_ratio") or (None, None))
        slug = d.get("slug")
        if not slug or not os.path.isdir(os.path.join("output", "drafts", slug)):
            continue
        rows.append((slug, (f / r) if (f and r) else None, _m.num(b.get("views")) or 0))
    fol = sorted([x for x in rows if x[1] is not None], key=lambda x: -x[1])[:n]
    rea = sorted(rows, key=lambda x: -x[2])[:1]
    out, seen = [], set()
    for slug, ratio, views in fol + rea:
        if slug in seen:
            continue
        seen.add(slug)
        tag = f"팔/도달 {ratio:.2%}" if ratio is not None else f"조회 {views:,}"
        out.append((os.path.join("output", "drafts", slug), tag))
    return out


if __name__ == "__main__":
    if "--winners" in sys.argv:
        print("🔴 원장이 이겼다고 말한 편이다. **쓰기 전에 자기 줄을 이 줄들 옆에 놓아라.**")
        print("   보는 것: 몇 줄 중 몇 개가 «사건»인가 · 상태 줄이 무엇에 매달려 있나.")
        for folder, tag in winners():
            print(f"\n════ {os.path.basename(folder)}  ({tag})")
            judge(folder)
        sys.exit(0)
    args = [a for a in sys.argv[1:] if a != "--ledger"]
    if "--ledger" in sys.argv or not args:
        args = sorted(glob.glob("output/drafts/2026-09-*"))
    rc = 0
    for f in args:
        r = judge(f)
        if r and r[3]:
            rc = 1
    sys.exit(rc)
