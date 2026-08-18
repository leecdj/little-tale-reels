#!/usr/bin/env python3
"""storyboard.json → caption.txt + comment.txt — 릴스 게시용 문안.

왜 필요한가 (2026-08-17):
릴스 1호를 만들 때까지 **릴스에는 캡션이 없었다.** 카드뉴스에는 `caption.txt` 가 있는데
릴스 폴더에는 `clips · frames · reel.mp4 · reel.srt · scenes · storyboard.json` 뿐이었다.
인스타 릴스는 **기본 무음으로 재생**되고 우리 릴스는 아예 무음이다 — 캡션 첫 줄이
「무슨 말인지」를 전하는 유일한 문자 통로인데 그게 비어 있었다.

집 문법은 카드뉴스 캡션과 같다 (`output/drafts/*/caption.txt` 실측):
    훅 한 줄
    —
    매일 밤 한 장, 리틀테일.
    정기성 약속
    (빈 줄)
    제품 예고 2줄
릴스가 다른 점 하나: **첫 덩어리가 「한마디」다.** 무음 시청자에게 이게 먼저 닿는다.

첫 댓글을 따로 내는 이유: 캡션에 질문까지 넣으면 CTA 가 셋이 된다(절대룰 3 — 최대 2개).
질문은 첫 댓글로 내려 **댓글 신호**만 노린다.

사용법:
  make-caption.py output/drafts/2026-08-16-슬러그
  make-caption.py <폴더> --stdout        # 파일로 안 쓰고 출력만

종료 코드: 0 = 성공 · 2 = 입력 오류
"""
import argparse
import json
import os
import sys

# `[[강조]]`·`==강조==`·`//`(줄바꿈) 은 렌더 템플릿용 마크업이다 — 캡션은 평문이다.
MARKUP = (("[[", ""), ("]]", ""), ("==", ""))


def plain(s):
    """템플릿 마크업을 벗겨 평문으로. `//` 는 줄바꿈이다."""
    out = str(s or "")
    for a, b in MARKUP:
        out = out.replace(a, b)
    return "\n".join(p.strip() for p in out.split("//") if p.strip())


# 🔴 해시태그는 **첫 댓글**이다 (ADR-0014) · 3~5개 상한 (K16 이 10개 믹스를 기각했다).
HASHTAGS = "#육아 #훈육 #엄마마음 #아이마음 #리틀테일"


def build(d):
    """(캡션, 첫 댓글). storyboard.json 하나에서 전부 나온다 — 손으로 쓰는 부분이 없다."""
    m = d.get("meta") or {}
    cta = d.get("cta") or {}

    # ── 캡션 ──────────────────────────────────────────────
    # 🔴 첫 덩어리 = 한마디. 착지 카드와 **같은 줄**이다.
    #    화면에서 놓친 사람도 캡션에서 같은 말을 받는다.
    #
    # 🔴 열린 착지는 캡션도 안 닫는다 (2026-08-18). 화면이 묻고 캡션이 답하면
    #    같은 게시물 안에서 판정이 나버려서 부모가 말할 자리가 사라진다 —
    #    그래서 takeaway 가 아니라 **질문 + 선택 두 칸**이 그대로 내려온다.
    if (m.get("landing") or "resolved") == "open":
        ch = [str(x).strip() for x in (m.get("landChoices") or []) if str(x).strip()]
        head = [x for x in (m.get("insight"), m.get("landQ")) if x]
        if ch:
            head.append(" · ".join(ch))
    else:
        head = [x for x in (m.get("insight"), m.get("takeaway")) if x]
    body = ["매일 밤 한 장, 리틀테일."]
    if cta.get("promise"):
        body.append(plain(cta["promise"]))

    parts = ["\n".join(head), "—", "\n".join(body)]
    if cta.get("soft"):
        parts.append(plain(cta["soft"]))
    caption = "\n\n".join(p for p in parts if p) + "\n"

    # ── 첫 댓글 ───────────────────────────────────────────
    ask = str(m.get("ask") or "").strip()
    # 🔴 첫 댓글 골격 — **4덩어리 고정** (2026-08-18 사용자 주문으로 재설계).
    #
    # 왜 바꿨나: 앞 판은 「질문 한 줄 + A? B? 댓글로 알려주세요.」였다. 사용자 판정이
    # *"댓글을 좀 더 자극적으로, 가독성 있게, 부모들의 댓글을 유도하도록"* 이었다.
    # 앞 판이 안 먹히는 이유가 셋이고 전부 고칠 수 있는 것이었다:
    #   ① **답하려면 문장을 써야 한다** — 「댓글로 알려주세요」는 자유서술을 요구한다.
    #      번호를 붙이면 답이 **한 글자**가 된다(「2」). 진입 장벽이 제일 큰 변수다
    #   ② **갈림이 무르다** — 「어떻게 하세요?」류는 대립이 없어서 밝힐 «편»이 없다.
    #      사람은 답을 알려주려고 쓰는 게 아니라 **자기 쪽을 밝히려고** 쓴다
    #   ③ **우리가 먼저 안 밝힌다** — 상호성이 없다. 우리 쪽을 먼저 말해야 남도 말한다
    #      (ADR-0022 「우리 답은 첫 댓글에 단다」와 같은 근거)
    #
    # 골격:
    #     {도발 질문}          ← meta.ask · 둘 다 그럴듯한데 **대가가 다르다**를 드러낸다
    #     (빈 줄)
    #     1️⃣ {선택 A}  2️⃣ {선택 B}   ← 착지 카드와 **같은 두 칸** (영상과 이어진다)
    #     (빈 줄)
    #     저희는 N번이에요. {한 줄 이유}   ← meta.side · meta.sideWhy
    #     숫자만 남겨주셔도 돼요.
    #
    # 🔴 부모를 고치지 않는다(절대룰) — 어느 쪽도 틀렸다고 쓰지 않는다. 우리 쪽을 «밝힐» 뿐이다.
    # 🔺 ADR-0031 이 이 주석을 뒤집었다 — 해시태그는 이제 **캡션 맨 끝**에 붙는다.
    #    아직 구현 전이다(재고 편들이 옛 규격). 고칠 때 규칙 12·29 도 같이 본다.
    ch = [str(x).strip() for x in (m.get("landChoices") or [])]
    comment = ""
    if ask and len(ch) == 2:
        side, why = m.get("side"), str(m.get("sideWhy") or "").strip()
        comment = f"{ask}\n\n1️⃣ {ch[0]}\n2️⃣ {ch[1]}\n"
        if side in (0, 1) and why:
            comment += f"\n저희는 {side + 1}번이에요. {why}\n숫자만 남겨주셔도 돼요.\n"
        else:
            comment += "\n숫자만 남겨주셔도 돼요.\n"
    elif ask:
        comment = ask + "\n"
    return caption, comment


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--stdout", action="store_true", help="파일로 쓰지 않고 출력만")
    a = ap.parse_args()

    src = os.path.join(a.folder, "storyboard.json")
    if not os.path.exists(src):
        sys.exit(f"❌ storyboard.json 없음: {src}")
    try:
        d = json.load(open(src, encoding="utf-8"))
    except ValueError as e:
        sys.exit(f"❌ storyboard.json 파싱 실패: {e}")

    caption, comment = build(d)
    if not comment:
        sys.exit("❌ meta.ask 가 없습니다 — 첫 댓글로 낼 질문 한 줄이 필요합니다 "
                 "(계약 S23). 캡션에 질문까지 넣으면 CTA 가 셋이 됩니다(절대룰 3)")

    if a.stdout:
        print("── caption.txt ──\n" + caption + "\n── comment.txt ──\n" + comment, end="")
        return

    # BOM 없이 쓴다 — 인스타 붙여넣기에서 첫 글자가 깨진다
    for name, text in (("caption.txt", caption), ("comment.txt", comment)):
        with open(os.path.join(a.folder, name), "w", encoding="utf-8") as f:
            f.write(text)
    lines = len([x for x in caption.splitlines() if x.strip()])
    print(f"✅ {a.folder}/caption.txt ({len(caption)}자 · {lines}줄) + comment.txt")
    print("   👤 게시할 때 캡션 첫 두 줄이 «더 보기» 위에 오는지 확인 — 거기가 한마디 자리다")


if __name__ == "__main__":
    main()
