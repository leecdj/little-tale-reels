#!/usr/bin/env python3
"""릴스 원고 심판 — **자막만** 이어붙여 장면 없이 읽는다.

🔴 왜 생겼나 (2026-08-18 사용자 판정):
  깜깜한방 F2 초판을 놓고 사용자가 *"대사가 무슨 상황인지 모르겠어 · 공감이입이 안 돼 ·
  그래서 무서운 이유가 뭔데 답을 안 해"* 라고 했다. 계약(S1~S36)은 전부 통과한 대본이었다.
  기계가 못 보는 게 아니라 **내가 장면을 보면서 대사를 읽었기 때문**이다 —
  그림이 상황을 채워주니 대사만으로 안 읽히는 걸 못 느낀다.

  🔴 시청자는 장면과 함께 보지만, **소리를 끄고 스크롤하는 사람은 글자만 읽는다.**
  그리고 대본을 고치는 우리는 항상 장면을 이미 알고 있다. 그래서 «장면을 떼고 읽는 자리»가
  절차에 있어야 한다. 카드뉴스의 `manuscript-referee`(장 경계를 벗겨 산문으로 읽기)와 같은 이유다.

**할 수 있는 것:** 판정을 빠뜨렸는지는 완벽하게 본다. 근거가 무내용어면 반려한다.
**할 수 없는 것:** 판정이 맞는지는 못 본다 — `check-layer2.py` 와 같은 철학이다.

사용법:
  python3 scripts/reel-manuscript.py <폴더>            # 원고를 찍고 판정 파일을 검사
  python3 scripts/reel-manuscript.py <폴더> --init     # 빈 판정 파일을 만든다

종료 코드: 0 = 통과 · 1 = 실패 · 2 = 입력 오류
"""
import argparse
import json
import os
import re
import sys

# 근거로 안 쳐주는 말 — 「좋다」로 때우는 것을 막는다 (check-layer2.py 와 같은 목록 성격).
# 🔴 **부분 문자열로 보면 안 된다** (2026-08-18 실측): 「…괜찮아졌다가 순서대로 선다」처럼
#    멀쩡한 근거 안에 그 낱말이 들어간다. 근거 **전체가** 그 말뿐일 때만 반려한다.
EMPTY_ONLY = re.compile(r"^[\s·.!]*(ok|좋음|좋다|좋습니다|괜찮음|괜찮다|문제없음|문제 없음|"
                        r"통과|무난|무난함|적절|적절함)[\s·.!]*$", re.I)

QUESTIONS = [
    ("상황", "장면을 안 보고도 **무슨 일이 벌어지는지** 잡히나 — 누가 어디서 무엇을 하나"),
    ("아이말", "여섯 살이 **실제로 할 법한 말**인가 — 어른의 해설이 아이 입에 들어가 있지 않나"),
    ("답", "제목이 건 약속에 **답이 있나** — 없으면 착지 카드가 그 답을 말하나"),
    ("결론", "마지막 줄에서 아이의 **상태가 바뀌나** — 사건으로 끝나면 남는 게 없다"),
]


def manuscript(d):
    """자막만. 컷 번호도 장면도 안 붙인다 — 붙이면 또 구조를 보고 읽는다."""
    out = []
    for c in d.get("cuts", []):
        for line in c.get("vo") or []:
            out.append(str(line).strip())
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--init", action="store_true")
    a = ap.parse_args()

    src = os.path.join(a.folder, "storyboard.json")
    if not os.path.exists(src):
        print(f"❌ storyboard.json 없음: {src}")
        return 2
    d = json.load(open(src, encoding="utf-8"))
    meta = d.get("meta") or {}
    lines = manuscript(d)
    path = os.path.join(a.folder, "manuscript.md")

    print(f"\n📄 제목: {meta.get('title','')}")
    print("   ── 여기서부터 **자막만** 이어 읽는다 (장면을 보지 않는다) ──\n")
    for t in lines:
        print(f"     {t}")
    print(f"\n   ── 착지 카드 ──")
    print(f"     {meta.get('insight','(없음)')}")
    print(f"     {meta.get('landQ','(없음)')}  [{'] ['.join(meta.get('landChoices') or [])}]\n")

    if a.init or not os.path.exists(path):
        if not a.init and os.path.exists(path):
            pass
        body = ["# 원고 심판 — 자막만 읽고 내린 판정", "",
                "> 🔴 **장면을 보지 않고** 위 원고만 읽고 적는다. 판정: ✅ · 🔺 · 🔴",
                "> 근거는 «원고의 어느 줄을 보고 그렇게 판단했나»다 — 「좋음」은 반려된다.", "",
                "| 항목 | 판정 | 근거 |", "|---|---|---|"]
        body += [f"| {k} | ? |  |" for k, _ in QUESTIONS]
        body += ["", "## 묻는 것", ""] + [f"- **{k}** — {q}" for k, q in QUESTIONS]
        open(path, "w", encoding="utf-8").write("\n".join(body) + "\n")
        print(f"✅ {path} · 항목 {len(QUESTIONS)}개 — 채워 넣으세요")
        return 1 if not a.init else 0

    txt = open(path, encoding="utf-8").read()
    fail = []
    for key, _ in QUESTIONS:
        m = re.search(rf"^\|\s*{key}\s*\|\s*(\S+)\s*\|(.*)\|\s*$", txt, re.M)
        if not m:
            fail.append(f"«{key}» 줄이 없다")
            continue
        verdict, why = m.group(1).strip(), m.group(2).strip()
        if verdict not in ("✅", "🔺", "🔴"):
            fail.append(f"«{key}» 판정이 비었다 ({verdict!r})")
        elif verdict == "🔴":
            fail.append(f"«{key}» 🔴 — 고치기 전에는 다음 단계로 못 간다: {why[:60]}")
        if len(why) < 12 or EMPTY_ONLY.match(why):
            fail.append(f"«{key}» 근거가 무내용이다: {why[:40]!r}")

    if fail:
        print("❌ 원고 심판 미완:")
        for f in fail:
            print(f"   - {f}")
        return 1
    print(f"✅ 원고 심판 완료 · 항목 {len(QUESTIONS)}개")
    print("   👤 이 파일은 «장면 없이 읽었다»만 증명한다 — 판정이 맞았는지는 사용자가 본다")
    return 0


if __name__ == "__main__":
    sys.exit(main())
