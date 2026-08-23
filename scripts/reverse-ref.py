#!/usr/bin/env python3
"""벤치마크 한 편을 «이식할 구조»로 접는다 — meta.json (+report.txt) → analysis.md.

    python3 scripts/reverse-ref.py data/inbox/ref/RefPost0006 --target reel
    python3 scripts/reverse-ref.py data/inbox/ref/RefPost0006 --target cardnews

🔴 «칸»은 입력이 뭐냐가 아니라 뭘 만들래다. --target 이 출력 포맷이고, meta.json 의
   kind 가 입력 형태다. 둘이 어긋나면 교차 변환(펴기·접기)이 붙는다.

🔴 못 재는 건 안 잰다 (check-comment.py 와 같은 철학). 여기서 재는 건 개수·비율·산수뿐이고,
   훅 유형과 North Star 판정은 **빈 칸으로 남긴다** — 그림을 봐야 하는 판단이라
   기계가 채우면 그럴듯한 거짓말이 된다. 사람 또는 hook.png 를 본 AI 가 채운다.

🔴 참여율은 «적기만 하고 판정하지 않는다». 계정 평균이 없으면 0.02 가 높은지 낮은지
   말할 수 없다. 표본이 쌓이면 기준선을 정하고 그때 판정을 연다.
"""
from __future__ import annotations
import argparse, json, os, re, sys

# ── 우리 규격 (문서가 진실, 여기는 그 사본이다) ──────────────────────────────
REEL_CUT_MIN, REEL_CUT_MAX = 5, 8      # .claude/skills/make-reel — 5~8컷
CARD_BODY_MIN, CARD_BODY_MAX = 5, 7    # DESIGN-STANDARD.md:40 — 1장·8장 고정, 2~7장 변형
CARD_BODY_TARGET = 6                   # 8장 기본에서 본문 여섯 칸
OUR_CUT_DENSITY = 0.309                # 실측 기준선 — analyze-reel.sh 헤더의 아카이브 대조값

RE_DUR     = re.compile(r"^\s*길이\s*:\s*([\d.]+)s", re.M)
RE_CUTS    = re.compile(r"^\s*컷 수\s*:\s*(\d+)", re.M)
RE_DENSITY = re.compile(r"^\s*컷 밀도\s*:\s*([\d.]+)", re.M)


def clamp(n: int, lo: int, hi: int) -> int:
    return max(lo, min(hi, n))


def unfold(slides: int) -> dict:
    """캐러셀 N장 → 릴스 컷. 첫 장은 훅 컷, 마지막 장(대개 CTA·브랜드)은 버린다."""
    body = max(slides - 2, 1)          # 훅·CTA 제외한 본문 장수
    want = body + 1                    # 훅 컷 하나를 더한다
    target = clamp(want, REEL_CUT_MIN, REEL_CUT_MAX)
    if want > target:
        return {"source": slides, "target": target, "action": "병합", "count": want - target}
    if want < target:
        return {"source": slides, "target": target, "action": "분할", "count": target - want}
    return {"source": slides, "target": target, "action": "그대로", "count": 0}


def fold(cuts: int) -> dict:
    """릴스 M컷 → 카드뉴스 본문 장. 훅 컷은 1장으로 빠지고, 8장은 우리 CTA다."""
    body = max(cuts - 1, 1)
    target = clamp(body, CARD_BODY_MIN, CARD_BODY_MAX)
    if body > target:
        return {"source": cuts, "target": target, "action": "병합", "count": body - target}
    if body < target:
        return {"source": cuts, "target": target, "action": "분할", "count": target - body}
    return {"source": cuts, "target": target, "action": "그대로", "count": 0}


def read_report(path: str) -> dict:
    if not os.path.exists(path):
        return {}
    txt = open(path, encoding="utf-8").read()
    out = {}
    for key, rx, cast in (("duration", RE_DUR, float), ("cuts", RE_CUTS, int),
                          ("density", RE_DENSITY, float)):
        m = rx.search(txt)
        if m:
            out[key] = cast(m.group(1))
    return out


# ── 말투 — 셀 수 있는 것만 센다 ──────────────────────────────────────────────
# 🔴 «글 톤을 이식한다»는 사용자 확정 요구다(2026-08-23). 다만 톤의 «느낌»은 못 잰다.
#    여기서 재는 건 형태뿐이다 — 종결어미·문장 길이·질문 비율·호칭. 느낌은 사람이 읽는다.
RE_SENT = re.compile(r"[^.!?…\n]+[.!?…]?")
ENDINGS = {
    "해요체": re.compile(r"(요|죠|네요|까요|세요)\s*[.!?…]?\s*$"),
    "합니다체": re.compile(r"(습니다|합니다|입니다|됩니다|십시오)\s*[.!?…]?\s*$"),
    "반말": re.compile(r"(다|야|어|지|네|자|까|래)\s*[.!?…]?\s*$"),
    "명사형": re.compile(r"[가-힣]{2,}\s*[.!?…]?\s*$"),
}
RE_EMOJI = re.compile("[\U0001F300-\U0001FAFF☀-➿]")
ADDRESS = ("엄마", "아빠", "부모", "여러분", "우리 아이", "아이가", "너", "당신")


def tone(caption: str) -> dict:
    """캡션의 형태적 말투 지표. 뜻이 아니라 형태만 본다."""
    sents = [s.strip() for s in RE_SENT.findall(caption) if s.strip()]
    if not sents:
        return {"sentences": 0}

    counts = {k: 0 for k in ENDINGS}
    for s in sents:
        for name, rx in ENDINGS.items():          # 순서가 곧 우선순위 — 해요체가 반말보다 먼저다
            if rx.search(s):
                counts[name] += 1
                break

    lens = [len(s) for s in sents]
    return {
        "sentences": len(sents),
        "avg_len": round(sum(lens) / len(lens), 1),
        "max_len": max(lens),
        "endings": counts,
        "questions": sum(1 for s in sents if s.rstrip().endswith("?")),
        "emoji": len(RE_EMOJI.findall(caption)),
        "address": [w for w in ADDRESS if w in caption],
    }


def cell(v) -> str:
    """마크다운 표 칸 — 값에 든 `|` 가 칸을 쪼개지 못하게 막는다.

    🔴 실측(2026-08-23): 계정 표시명이 «벤치마크 계정 표시명 | 육아 정보 계정» 였고,
       그대로 넣으니 표 한 줄이 칸 세 개로 갈려 렌더가 무너졌다. 남의 캡션·계정명은
       우리가 고른 문자가 아니다 — 항상 막는다.
    """
    return str(v).replace("|", "\\|")


def render(m: dict, rep: dict, target: str) -> str:
    kind = m["kind"]
    L = []
    a = L.append

    a(f"# 역설계 — {m['shortcode']} → {'릴스' if target == 'reel' else '카드뉴스'}")
    a("")
    a(f"> 원본 {m['url']}")
    a(f"> 받은 날 {m['fetched']} · 이 문서는 **구조 분석**이다. 원문 문장·이미지는 이식하지 않는다 (ADR-0012 §2).")
    a("")

    # ── 원본 ────────────────────────────────────────────────────────────────
    a("## 원본")
    a("")
    a("| | |")
    a("|---|---|")
    a(f"| 계정 | @{cell(m['account'])} ({cell(m['account_name'])}) |")
    a(f"| 게시 | {m['posted']} |")
    a(f"| 형태 | {kind} · 미디어 {m['media_count']}개 |")
    if kind == "video" and m.get("duration"):
        a(f"| 길이 | {m['duration']}s ({m.get('width')}×{m.get('height')}) |")
    a(f"| 좋아요 | {m['likes']} |")
    a(f"| 댓글 | {m['comments']} |")
    a(f"| 참여율 | {m['engagement']} (댓글÷좋아요) |")
    a("")
    a("🔴 참여율은 **적기만 하고 판정하지 않는다.** 이 계정의 평소 값을 모르면 높은지 낮은지"
      " 말할 수 없다. 그리고 애초에 판정할 일이 아니다 — **사용자가 «터진 것»만 골라 넣는다**"
      " (2026-08-23 확정). 수요 판정은 URL 을 고른 순간 이미 끝났다.")
    a("")

    # ── 말투 ────────────────────────────────────────────────────────────────
    tn = tone(m["caption"])
    a("## 말투 — 형태 지표")
    a("")
    if not tn["sentences"]:
        a("- 캡션이 비어 있다. 말투는 `subs-*.png` 의 자막에서 읽어야 한다")
    else:
        end = tn["endings"]
        top = max(end, key=end.get) if any(end.values()) else "판별 불가"
        a(f"- 문장 **{tn['sentences']}개** · 평균 **{tn['avg_len']}자** · 최장 {tn['max_len']}자")
        a(f"- 종결어미: " + " · ".join(f"{k} {v}" for k, v in end.items() if v) + f" → **{top}** 우세")
        a(f"- 질문 문장 {tn['questions']}개 · 이모지 {tn['emoji']}개")
        a(f"- 호칭: {', '.join(tn['address']) if tn['address'] else '없음'}")
        a("")
        # 🔴 «해요체가 아니면 전부 이식 금지»로 가른다. 예전엔 합니다체·반말만 막고 나머지를
        #    «맞는다»로 흘렸는데, 실측에서 **명사형 우세**인 캡션에 「어미가 우리 규격과 맞는다」가
        #    찍혔다(2026-08-23). 해시태그·명사 나열이 많으면 명사형이 이긴다 — 그건 우리 어미가 아니다.
        if top == "해요체":
            a("- 어미가 우리 규격(해요체)과 맞는다. 문장 길이·리듬·호칭까지 이식 가능하다")
        else:
            a(f"🔴 **원본은 «{top}» 우세다. 어미는 이식하지 않는다.** 절대룰 1(해요체 하나로)이"
              " 벤치마크를 이긴다. 가져올 건 문장 «길이·리듬·호칭·문형»이지 어미가 아니다.")
    a("")
    a(f"🔴 **대사 원문은 `subs-*.png` 에서 읽는다** (릴스) 또는 받은 슬라이드 이미지에서 읽는다"
      f" (캐러셀). 읽어서 **문형 뼈대**를 가져오고, 문장은 새로 쓴다 (ADR-0012 §2).")
    a("")

    # ── 구조 ────────────────────────────────────────────────────────────────
    a("## 구조")
    a("")
    if rep.get("cuts"):
        d = rep.get("density")
        a(f"- 컷 **{rep['cuts']}개** · 길이 {rep.get('duration')}s")
        if d is not None:
            ratio = round(OUR_CUT_DENSITY / d, 1) if d else None
            a(f"- 컷 밀도 **{d} 컷/초** — 우리 아카이브 기준선 {OUR_CUT_DENSITY} 대비 "
              + (f"**{ratio}배 느리다**" if ratio and ratio >= 1 else f"**{round(1/ratio,1)}배 빠르다**" if ratio else "비교 불가"))
        a("- 훅 첫 3초는 `hook.png` 1~3번 칸에서 읽는다 (0.2초 간격 타일)")
    else:
        a(f"- 장 **{m['media_count']}개** — 파일 이름 순서가 장 순서다")
        a("- 카드뉴스는 장 순서 자체가 흐름 레시피다. `docs/RECIPES.md` 의 어느 흐름에 가까운지 대조한다")
    a("")

    # ── 교차 변환 ───────────────────────────────────────────────────────────
    a("## 이 칸으로 옮기기")
    a("")
    if target == "reel" and kind != "video":
        c = unfold(m["media_count"])
        a(f"**펴기** — 캐러셀 {c['source']}장 → 릴스 **{c['target']}컷**")
        a("")
        a("- 첫 장 → 훅 컷. 마지막 장(원본 CTA·브랜드)은 **버린다** — 우리 CTA 는 엔드카드가 따로다")
        a(f"- 본문 {max(c['source']-2,1)}장을 컷으로 편다 → **{c['action']} {c['count']}건**"
          if c["action"] != "그대로" else "- 본문 장수가 그대로 컷 수에 맞는다")
        a("- 장 하나에 문장이 둘이면 컷 둘로 쪼갠다. 컷 길이는 기존 읽기속도 규칙이 정한다")
    elif target == "cardnews" and kind == "video":
        c = fold(rep.get("cuts") or 1)
        a(f"**접기** — 릴스 {c['source']}컷 → 카드뉴스 본문 **{c['target']}장** (총 {c['target']+2}장)")
        a("")
        a("- **1장은 훅, 마지막 장은 우리 CTA 로 못 박혀 있다** (DESIGN-STANDARD.md). 원본과 무관하다")
        a(f"- 훅 컷 → 1장. 나머지 {max(c['source']-1,1)}컷을 본문에 접는다 → **{c['action']} {c['count']}건**"
          if c["action"] != "그대로" else "- 훅 컷 → 1장. 나머지 컷이 본문 칸에 그대로 맞는다")
        a("- 컷을 다 살리지 않는다. **훅 · 전환점 · 착지**만 남기고 중간은 병합한다")
    else:
        a("**직결** — 입력 형태와 출력 칸이 같다. 구조를 **그대로** 옮긴다.")
        a("")
        a("- 순서와 낙차 위치만 이식하고, 문장·그림은 새로 쓴다")
    a("")

    # ── 최고 신호 3개 (P4 · 2026-08-23) ─────────────────────────────────────
    # 🔴 남의 프롬프트 마지막 줄: "Finish with the three highest-signal observations and
    #    **cite timestamps for each**." 맨 앞에 둔다 — 대본 쓰는 사람이 제일 먼저 볼 것이다.
    a("## 🔴 최고 신호 3개 — 여기부터 읽는다")
    a("")
    a("초를 **반드시** 인용한다. 인용 없는 줄은 관찰이 아니라 인상이다.")
    a("")
    a("| # | 관찰 | 초 | 라벨 |")
    a("|---|------|-----|------|")
    for _i in (1, 2, 3):
        a(f"| {_i} | ⬜ 미판정 | `0.0s` | `[본 것]` / `[추론]` |")
    a("")
    a("🔴 `beats.md` 를 먼저 보고 채운다 — 꺾이는 자리·변화량이 거기 숫자로 있다.")
    a("")

    # ── 판정란 (기계가 못 채운다) ────────────────────────────────────────────
    a("## 판정 — 여기는 사람/AI 가 채운다")
    a("")
    a("기계는 개수와 비율만 안다. 아래는 그림과 문장을 **봐야** 채워진다. 근거 인용 없이 채우지 않는다.")
    a("")
    # 🔴 **관찰과 추론을 가른다** (P2 · 2026-08-23). 남의 프롬프트:
    #    "marking anything inferred as inference". 라벨이 없으면 추론이 관찰의 신뢰를 빌려 쓴다 —
    #    이 레포가 카드뉴스에서 이미 쓰는 장치(사실/관찰/해석 3분)를 릴스 분석에 옮긴 것이다.
    a("**라벨을 반드시 적는다** — `[본 것]` 은 프레임·전사에 실제로 있는 것, "
      "`[추론]` 은 그걸로 미루어 짐작한 것. 섞으면 추론이 관찰의 신뢰를 빌려 쓴다.")
    a("")
    a("| 항목 | 라벨 | 판정 | 근거 (초를 인용한다) |")
    a("|------|------|------|------|")
    a("| **훅 유형** (`docs/HOOKS.md` 3극) | ⬜ | ⬜ 미판정 | `hook.png` 1~3번 칸 = 0.0~0.4s |")
    a("| **훅 문형 뼈대** | ⬜ | ⬜ 미판정 | 훅 한 줄을 «○○이 △△할 때» 꼴로 골라내 적는다 |")
    a("| **기획 각도** — 무엇을 약속하고 무엇으로 갚나 | ⬜ | ⬜ 미판정 | 첫 줄의 약속 ↔ 착지의 회수 |")
    a("| **대사 리듬** — 한 컷/장에 몇 문장, 몇 자 | ⬜ | ⬜ 미판정 | `subs-*.png` 또는 슬라이드 이미지 |")
    a("| **어디서 꺾이나** (낙차 지점) | ⬜ | ⬜ 미판정 | 🔴 `beats.md` 가 **숫자로** 준다 — 그 초를 적는다 |")
    a("| **North Star** — 소비↔창작 | ⬜ | ⬜ 미판정 | 버릴 이유가 있나. 있으면 **여기서 죽인다** |")
    a("| **이식할 것** (구조·톤) | ⬜ | ⬜ 미판정 | 훅 유형·컷 순서·감정 곡선·문형 뼈대·문장 리듬 |")
    a("| **버릴 것** | ⬜ | ⬜ 미판정 | 문장·이미지·클립 원문은 **무조건** 버린다. 어미가 우리 규격과 다르면 어미도 |")
    a("")
    a("🔴 **못 본 것도 적는다.** `beats.md`·`transcript.md` 의 «못 본 구간»을 여기로 옮긴다 — "
      "안 옮기면 «다 봤다»로 읽힌다.")
    a("")
    a("🔴 North Star 는 «만들 이유»가 아니라 «버릴 이유»다. 여기가 **비용 0원 지점**이다 —"
      " 버릴 편은 대본을 쓰기 전에 버린다.")
    a("")

    a("## 원본 캡션 (참고 · 이식 금지)")
    a("")
    a("```")
    a(m["caption"].strip() or "(없음)")
    a("```")
    a("")
    return "\n".join(L)


def main() -> int:
    ap = argparse.ArgumentParser(description="벤치마크 한 편 → 이식할 구조")
    ap.add_argument("refdir", help="fetch-ref.sh 가 만든 디렉터리")
    ap.add_argument("--target", required=True, choices=["reel", "cardnews"],
                    help="어느 칸에 넣었나 — 만들 포맷")
    a = ap.parse_args()

    meta_path = os.path.join(a.refdir, "meta.json")
    if not os.path.exists(meta_path):
        print(f"❌ meta.json 이 없다: {meta_path} — fetch-ref.sh 를 먼저 돌려라", file=sys.stderr)
        return 1

    m = json.load(open(meta_path, encoding="utf-8"))
    rep = read_report(os.path.join(a.refdir, "report.txt"))

    out = os.path.join(a.refdir, "analysis.md")
    with open(out, "w", encoding="utf-8") as f:
        f.write(render(m, rep, a.target))

    print(f"✅ {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
