#!/usr/bin/env python3
"""make-threads-copydesk.py — 스레드 편들을 copydesk 스펙으로 바꾼다.

왜: 사람이 56칸의 워딩을 터미널 출력으로는 못 고친다. 브라우저에서 칸만 고치고
    «고친 것만» 복사해 돌려주면 이쪽이 그대로 적용한다 (`~/.claude/skills/copydesk`).

사용법:
  python3 scripts/make-threads-copydesk.py <스펙 출력경로> [편이름 …]
  python3 scripts/make-threads-copydesk.py /tmp/threads-spec.json          # 전편
  python3 scripts/make-threads-copydesk.py /tmp/x.json 2026-08-18-깜깜한방  # 골라서

돌려받은 뒤: 「N.slot: …」 주소로 post.md 의 그 칸을 갈고,
🔴 **`check-threads-readable.py` 를 다시 돌린다.** 사람이 고친 워딩도 심판을 지난다.
   걸리면 **고치지 말고 알린다** — 사용자가 고른 워딩이다 (ADR-0061).
"""
import importlib.util, json, os, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_s = importlib.util.spec_from_file_location("pt", os.path.join(ROOT, "scripts", "publish-threads.py"))
pt = importlib.util.module_from_spec(_s); _s.loader.exec_module(pt)

BASE = os.path.join(ROOT, "output", "threads")
LIMIT = 500   # 스레드 글당 한도 (EXTERNAL-FACTS · publish-threads.py 가 강제)

# 🔴 자답 3 은 사용자 확정 고정 문안이다 — 뽑되 «14편이 같이 바뀐다»고 알린다.
NOTES = {
    "원글":  "아이 말(따옴표) → 부모 감정 → 왜 그런가 → 통찰 → **질문 한 줄**. "
             "9~12줄 · 질문은 지시어 금지(T4-c) · 질문만 떼어 읽어도 말이 돼야 함(T4-e)",
    "자답1": "«왜 그런가» — 연구나 기제. 🔴 논문 용어를 그대로 옮기지 않는다(T16): "
             "좌절감·소외감 같은 한자어는 부모가 입으로 내는 말로",
    "자답2": "«어떻게» — 따라 할 수 있는 대사를 통째로(T7). "
             "도입 문형은 5벌로 돌린다(T9) — 「그래서 …를 관뒀어요」는 5편 중 1편 상한",
    "자답3": "🔴 사용자 확정 고정 문안 — **14편 전부 같다.** 여기를 고치면 14편이 다 바뀐다",
}


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    out = sys.argv[1]
    only = sys.argv[2:]

    names = [n for n in sorted(os.listdir(BASE))
             if not n.startswith(".") and os.path.exists(os.path.join(BASE, n, "post.md"))]
    if only:
        names = [n for n in names if n in only]

    # 큐 순서(= 발행 순서)로 놓는다. 원장에 없는 편은 뒤로.
    order = {}
    led = os.path.join(BASE, ".queued.tsv")
    if os.path.exists(led):
        for i, ln in enumerate(open(led, encoding="utf-8")):
            if ln.startswith("#") or not ln.strip():
                continue
            order.setdefault(ln.split("\t")[0], i)
    names.sort(key=lambda n: order.get(n, 10_000))

    rows = []
    for i, n in enumerate(names, 1):
        topic, posts = pt.parse_post(os.path.join(BASE, n, "post.md"))
        img = os.path.join(BASE, n, "image.png")
        slots = ["원글"] + [f"자답{k}" for k in range(1, len(posts))]
        fields = []
        for slot, body in zip(slots, posts):
            fields.append({"key": slot, "value": body, "max": LIMIT, "min": None,
                           "note": NOTES.get(slot, "")})
        rows.append({
            "n": i, "kind": n, "img": img if os.path.exists(img) else "",
            "role": f"{n}  ·  태그 {topic or '(없음)'}",
            "why": ("사진 없음 — 화풍이 3D(은퇴)인 편은 텍스트만 나갑니다 (THREADS.md §5-1)"
                    if not os.path.exists(img) else "사진 1장 (원글에만 붙습니다)"),
            "fields": fields,
        })

    spec = {
        "slug": "threads-14",
        "title": "스레드 14편 — 워딩 고치기",
        "kicker": "@littletale_official · 원글 + 자답 3단",
        "hint": ("칸을 직접 고치세요. 고친 칸만 청록으로 표시되고, 맨 위/아래 «고친 것만 복사» 로 "
                 "한 덩어리로 나옵니다. 그대로 붙여 주시면 제가 적용하고 예약본까지 맞춥니다. "
                 "🔴 자답 3 은 14편이 같은 문안이라, 고치면 14편이 다 바뀝니다."),
        "design": [
            {"label": "골격", "value": "원글 + 자답 3단 (한 체인)",
             "why": "체인은 아래로 갈수록 반응이 급감한다 — 그래서 질문은 반드시 원글에 둔다"},
            {"label": "질문", "value": "원글 마지막 줄 (T4)",
             "why": "2026-09-11 에 되살렸다 — 7편이 ♡N·답글0 이었고 §9 가 미리 정한 조건이 발동했다"},
            {"label": "어투", "value": "해요체 하나 · 다듬지 않은 구어 (T12)",
             "why": "실측 표본은 반말·혼잣말이지만 절대룰 1 이 막는다. `~더라고요` 가 버티는 다리"},
            {"label": "길이", "value": "원글 9~12줄 (T11)",
             "why": "5~7줄로 줄였다가 「무슨 말인지 모르겠다」로 반려됐다 — 같은 날 되돌렸다"},
        ],
        "basis": [
            {"label": "실측 표본 (n=5 · 공개·로그아웃)",
             "value": "우리 글이 그 판에서 제일 길고 제일 다듬어져 있었다. 표본 1등은 2줄에 답글 7",
             "src": "data/trends/2026-09-11-threads-korean-register.md"},
            {"label": "연구 근거",
             "value": "자답1 의 «연구» 주장 10건은 릴스 원본 storyboard 의 research 카드에 저널·연도가 있다",
             "src": "output/drafts/<편>/storyboard.json"},
            {"label": "기계 심판",
             "value": "원글·자답·질문을 다른 모델이 읽는다. 적재 직전에 자동으로 걸린다",
             "src": "scripts/check-threads-readable.py"},
        ],
        "sources": [
            "https://www.threads.com/@benchmark_au/post/DW7wrZMiTM6",
            "https://www.threads.com/@benchmark_an/post/DZhhxu7CUqw",
            "https://www.threads.com/@benchmark_ah/post/Da4fMR7Eutv",
            "https://www.threads.com/@benchmark_av/post/DbgA_aoD_HL",
        ],
        "rows": rows,
    }
    os.makedirs(os.path.dirname(os.path.abspath(out)) or ".", exist_ok=True)
    with open(out, "w", encoding="utf-8") as f:
        json.dump(spec, f, ensure_ascii=False, indent=1)
    print(f"✅ {len(rows)}편 · {sum(len(r['fields']) for r in rows)}칸 → {out}")


if __name__ == "__main__":
    main()
