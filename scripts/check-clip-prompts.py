#!/usr/bin/env python3
"""클립 프롬프트가 «자기와 싸우나» — 크레딧 태우기 **전**에 본다 (ADR-0196).

    python3 scripts/check-clip-prompts.py output/drafts/{슬러그} [--cut N]

🔴 왜 생겼나 (2026-09-02 · 두 세션 실측)

`check-prompts.py` 의 P8 은 **장면 프롬프트**만 본다. 클립 프롬프트는 `clip-prompt.py` 가
`gen-clips.sh` 안에서 즉석 조립해 바로 Kling 에 보내므로 **아무도 안 읽는다.**
그런데 그 프롬프트는 «잠금 문장(고정 규격)» + «감독 노트(대본 motion)» 두 층이라
서로 부정하는 조합이 나온다. 그러면 Kling 이 **사유 없이 `failed`** 를 준다:

  · 5c 세션 — 같은 컷이 **4연속 실패.** 사유가 안 오고 크레딧도 안 빠진다. 같은 배치의
    다른 컷 넷은 전부 성공했으므로 서비스 문제가 아니라 **그 프롬프트 특정**이었다.
  · ce 세션 — **2연속 실패.** 원인을 찾았다: `_frag`(어른은 조각) 판정이 문서 전체에서
    «얼굴»과 «없다»를 찾아, 서로 다른 문장에 있던 둘을 합쳐 그 절을 켰다. 그 절이
    감독 노트(「엄마가 고개를 돌린다」)와 정면 충돌했다. 판정을 같은 문장으로 좁히니
    **한 번에 통과**했다(평균 움직임 6.26).

👉 로그로는 절대 안 나온다. **사람이 프롬프트를 눈으로 읽어야** 보이는 자리라 기계를 둔다.

🔴 «못 찾았다»와 «검사가 죽었다»를 구분한다 (ce 실측 · 2026-09-02)
   ce 가 커버 검사를 두 번 잘못 짰다: 1차는 검사가 죽으면서 «커버 없다»로 **거짓 반려**,
   2차는 스텝이 통째로 죽었는데 ship-check 가 **통과**. 여기서 같은 실패를 안 하려고
   ① 프롬프트를 못 만들면 **실패**(조용히 통과 금지) ② 예외는 삼키지 않고 그대로 낸다.
"""
import argparse
import importlib.util
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def _load(name, path):
    spec = importlib.util.spec_from_file_location(name, os.path.join(ROOT, path))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


# ── 모순 사전 ────────────────────────────────────────────────────────────────
# 각 항목: (이름, 잠금 문장 표지, 감독 노트에서 그 잠금을 깨는 표지, 설명)
# 🔴 **실측이 있는 것만 넣는다.** 「있을 법한 모순」을 넣으면 오탐이 늘고, 오탐이 늘면
#    사람이 관문을 끄고 돈다 — 이 레포가 `check-scene.py` 에서 이미 겪었다.
CONTRADICTIONS = (
    (
        "C1 어른은 조각",
        ("stays a FRAGMENT", "whatever part of them the first frame shows"),
        ("엄마가", "아빠가", "선생님이", "엄마는", "아빠는"),
        "«어른은 조각으로만 보인다» 잠금이 켜졌는데 감독 노트가 그 어른의 몸 동작을 시킨다. "
        "모델이 둘을 동시에 만족시킬 수 없다 (ce 세션 2연속 실패의 원인)",
    ),
    (
        "C2 들고남 금지",
        ("NOBODY AND NOTHING ENTERS OR LEAVES",),
        ("들어온다", "들어와", "나간다", "나가고", "나가며", "빠져나", "사라진다", "등장"),
        "«아무도 들어오거나 나가지 않는다» 잠금이 켜졌는데 감독 노트가 등장·퇴장을 시킨다",
    ),
    (
        "C3 카메라 고정",
        ("camera is locked off",),
        ("카메라가 따라", "카메라가 이동", "줌인", "줌아웃", "확대되며", "멀어지며"),
        "«카메라 고정» 잠금이 켜졌는데 감독 노트가 카메라를 움직인다",
    ),
)

DIRECTOR = "Director's note (Korean, follow it):"


def note_of(prompt):
    """감독 노트 부분만 — 잠금 문장과 섞어서 보면 잠금 자기 자신이 걸린다."""
    i = prompt.find(DIRECTOR)
    return prompt[i + len(DIRECTOR):] if i >= 0 else ""


def check_one(n, prompt, motion=None):
    """모순 목록. `motion` 을 주면 «노트가 없어야 정상인 컷»을 가른다.

    🔴 «지시가 없다»와 «조립이 깨졌다»는 다르다 (2026-09-02 · 짝 시험이 잡았다).
       `cuts[].motion` 이 비면 `clip-prompt.py` 는 감독 노트를 **원래 안 붙인다** —
       모순할 대상이 없으므로 조용한 게 맞다. 그런데 첫 판은 그것도 «판정 불가»로
       실패시켜서 `gen-clips.test.sh` 를 깼다.
       반대로 **motion 이 있는데 노트가 없으면** 조립이 깨진 것이다 — 그때는 실패다
       (조용히 통과하면 이 관문이 헛도는 걸 아무도 모른다).
    """
    errs = []
    note = note_of(prompt)
    if not note.strip():
        if not str(motion or "").strip():
            return []                    # 시킨 동작이 없다 — 모순할 대상이 없다
        return [f"컷{n}: 감독 노트를 못 찾았다 — 대본에 motion 이 있는데 프롬프트에 안 실렸다. "
                f"조립이 깨졌거나 프롬프트 구조가 바뀌었다 "
                f"(«못 찾았다»와 «없다»는 다르므로 통과시키지 않는다)"]
    for name, locks, breaks, why in CONTRADICTIONS:
        if not any(l in prompt for l in locks):
            continue
        hit = [b for b in breaks if b in note]
        if hit:
            errs.append(f"컷{n}: {name} — 잠금과 감독 노트가 싸운다 (노트의 «{hit[0]}»). {why}")
    return errs


def main():
    ap = argparse.ArgumentParser(description="클립 프롬프트 모순 관문 (크레딧 전)")
    ap.add_argument("folder")
    ap.add_argument("--cut", type=int, default=None)
    a = ap.parse_args()

    sb = os.path.join(a.folder, "storyboard.json")
    if not os.path.exists(sb):
        print(f"❌ storyboard.json 이 없다: {sb}", file=sys.stderr)
        return 1
    d = json.load(open(sb, encoding="utf-8"))
    cp = _load("cp", "scripts/clip-prompt.py")

    errs, seen = [], 0
    for c in d.get("cuts") or []:
        n = c.get("n")
        if a.cut is not None and n != a.cut:
            continue
        if c.get("rcard") or c.get("still"):
            continue                     # 클립을 안 굽는 컷 — 볼 게 없다
        try:
            p = cp.build(d, c) if hasattr(cp, "build") else None
        except Exception as e:            # 🔴 삼키지 않는다 — 죽은 검사가 통과로 보이면 안 된다
            errs.append(f"컷{n}: 프롬프트 조립이 예외로 죽었다 — {type(e).__name__}: {e}")
            continue
        if p is None:
            import subprocess
            r = subprocess.run([sys.executable, os.path.join(ROOT, "scripts/clip-prompt.py"),
                                a.folder, "--cut", str(n)], capture_output=True, text=True)
            p = r.stdout
            if r.returncode != 0 or not p.strip():
                errs.append(f"컷{n}: 프롬프트가 비었다 (clip-prompt.py rc={r.returncode}) "
                            f"{(r.stderr or '').strip()[:120]}")
                continue
        seen += 1
        errs.extend(check_one(n, p, c.get("motion")))

    if errs:
        print("❌ 클립 프롬프트 관문 실패:")
        for e in errs:
            print(f"   - {e}")
        print("   🔴 여기서 막는 이유: 이 뒤가 **크레딧**이다. 모순된 프롬프트는 Kling 이")
        print("      **사유 없이** failed 를 준다 — 로그를 봐도 원인이 안 나온다.")
        return 1
    print(f"✓ 클립 프롬프트 관문 통과 · 컷 {seen}개")
    return 0


if __name__ == "__main__":
    sys.exit(main())
