#!/usr/bin/env python3
"""제목·훅·대사 후보를 Gemini 로 뽑는다 (ADR-0115 · 2026-08-27 사용자 확정
«제목을 gemini api를 활용하여 매번 대사나 제목도 훅하도록» + «대사 뽑는 것도 gemini api»).

사용:
  python3 scripts/gen-copy.py --topic "등원 거부" \\
      --insight "유치원이 싫은 게 아니라 엄마와 끊기는 순간이 무서운 것" \\
      [--question "오늘은 안 가면 안 돼?"] [--n 6] [--avoid "진짜 이유,머릿속"]

🔴 **stdout 전용이다** — 파일을 만들지 않는다(중간 산출물이면 CONTRACTS 표에 져야 한다 ·
CLAUDE.md §9). 후보는 «재료»다: 사람이 게이트 ⓪/① 에서 고르고, 고른 것만
storyboard.json 에 들어가 정상 계약(check-storyboard)을 진다.

🔴 후보마다 계약 사전검사를 같이 찍는다 — 상한·금지 문자는 `check-storyboard.py` 의
**같은 함수·상수를 임포트**해 잰다(같은 값을 두 곳에 두면 어긋난다). 통과 표시가
있어도 최종 판정은 계약이 한다.

기본 회피 어구: «진짜 이유»·«머릿속» — 승자 문형의 표면 어구다. 문형(프레임)은 지키되
어구를 반복하면 피드가 비슷해져 loose 해진다(2026-08-27 사용자 확정). 탐색 편이면
--avoid "" 로 끌 수 있다.
"""
import argparse
import contextlib
import importlib.util
import io
import json
import os
import re
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# 계약의 자(尺)를 그대로 쓴다 — check-storyboard.py 는 __main__ 가드가 있어 안전하다.
# (모듈 레벨 경고 print 가 있어 임포트 동안만 stdout 을 삼킨다)
_spec = importlib.util.spec_from_file_location(
    "checksb", os.path.join(ROOT, "scripts", "check-storyboard.py"))
_sb = importlib.util.module_from_spec(_spec)
with contextlib.redirect_stdout(io.StringIO()):
    _spec.loader.exec_module(_sb)

# 🔴 큰따옴표는 2026-08-28(ADR-0129)부터 제목에 허용 — 렌더러가 “…” 로 바꿔 .qg(Gowun)로
#    그린다. 사용자 확정 제목(「"유치원 가기 싫어!"」)이 계기. «» 는 여전히 화면 밖 기호다.
QUOTE_BAD = re.compile(r'[«»]')          # S68 — 제목의 «» 금지 (작은따옴표는 검사기가 본다)
CAP_MAX_WIDTH = 18                            # 자막 한 줄 상한 (REEL-GRAMMAR §5 · T11)


def _env_key():
    k = os.environ.get("GEMINI_API_KEY", "").strip()
    if k:
        return k
    envp = os.path.join(ROOT, ".env")
    if os.path.exists(envp):
        for ln in open(envp, encoding="utf-8"):
            if ln.strip().startswith("GEMINI_API_KEY="):
                return ln.split("=", 1)[1].strip().strip('"').strip("'")
    sys.exit("❌ GEMINI_API_KEY 가 없다 — .env 를 확인해라 (워크트리면 링크가 있어야 한다)")


def call_gemini(prompt, model):
    body = {
        "contents": [{"parts": [{"text": prompt}]}],
        "generationConfig": {"temperature": 1.0, "responseMimeType": "application/json"},
    }
    url = (f"https://generativelanguage.googleapis.com/v1beta/models/"
           f"{model}:generateContent?key={_env_key()}")
    req = urllib.request.Request(url, data=json.dumps(body).encode(),
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=90) as r:
        out = json.load(r)
    return out["candidates"][0]["content"]["parts"][0]["text"]


def build_prompt(a):
    avoid = [w.strip() for w in a.avoid.split(",") if w.strip()]
    return f"""너는 4~8세 자녀를 둔 한국 부모 대상 인스타 릴스 카피라이터다.
계정 정체성: «아동발달 논문을 기반으로 아이 말 읽는 법을 알려준다». 톤은 안도로 착지한다 —
부모를 겁주거나 혼내지 않는다.

주제: {a.topic}
아이의 말(있으면 훅 재료): {a.question or "—"}
속마음 번역(부모가 가져갈 한 줄): {a.insight}

서로 **다른 각도**의 후보 {a.n}세트를 JSON 배열로만 내라. 각 세트:
{{"title_lead": 커버 제목 앞줄, "title_main": 커버 제목 뒷줄, "hook_sub": 첫 컷 자막 1줄, "lines": [본문 대사 후보 2~3줄]}}

규칙 (어기면 그 세트는 버려진다):
- title_lead ≤ 16자 · title_main ≤ 10자 (공백 포함). 뒷줄이 큰 글씨라 **짧을수록 세다**
- 인용이 필요하면 큰따옴표(")만 쓴다 (« » 금지) — 강조는 ==낱말== 로 감싼다 (코랄색으로 뜬다)
- 다음 어구를 제목에 쓰지 마라: {', '.join(avoid) if avoid else '(없음)'} — 이미 쓴 문형이라 반복하면 피드가 비슷해진다
- 프레임은 유지하라: 부모가 아는 장면 → 몰랐던 아이 관점. 호기심 격차가 있어야 한다
- hook_sub 와 lines 는 각각 한 줄 ≤ 18자. 아이의 말은 아이답게(반말), 해설은 해요체
- 정보 나열·훈계 금지. 장면이 말하게 하라
- 수치·연구 결과를 지어내지 마라 — 카피에는 숫자를 넣지 않는다"""


def width_ok(t):
    return _sb.cap_width(t) <= CAP_MAX_WIDTH


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--topic", required=True)
    ap.add_argument("--insight", required=True)
    ap.add_argument("--question", default="")
    ap.add_argument("--n", type=int, default=6)
    ap.add_argument("--avoid", default="진짜 이유,머릿속")
    # 🔴 2.5-flash 는 이 키(신규 사용자)에 404 다 — ListModels 에 떠 있어도 못 쓴다 (2026-08-27 실측)
    ap.add_argument("--model", default=os.environ.get("GEMINI_COPY_MODEL", "gemini-3.6-flash"))
    a = ap.parse_args()

    raw = call_gemini(build_prompt(a), a.model)
    try:
        cands = json.loads(raw)
    except json.JSONDecodeError:
        raw = call_gemini(build_prompt(a), a.model)     # 1회 재시도
        cands = json.loads(raw)

    print(f"카피 후보 {len(cands)}세트 — {a.model} · 주제 «{a.topic}»")
    print("(✓/✗ 는 사전검사다 — 최종 판정은 check-storyboard 계약이 한다)\n")
    for i, c in enumerate(cands, 1):
        lead, mainl = str(c.get("title_lead", "")), str(c.get("title_main", ""))
        hook = str(c.get("hook_sub", ""))
        lines = [str(x) for x in (c.get("lines") or [])]
        marks = []
        if len(lead) > _sb.TITLE_LEAD_MAX:
            marks.append(f"✗ 앞줄 {len(lead)}자 > {_sb.TITLE_LEAD_MAX}")
        if len(mainl) > _sb.TITLE_MAIN_MAX:
            marks.append(f"✗ 뒷줄 {len(mainl)}자 > {_sb.TITLE_MAIN_MAX}")
        if QUOTE_BAD.search(lead + mainl):
            marks.append("✗ 제목에 따옴표(S68)")
        for ln in [hook] + lines:
            if not width_ok(ln):
                marks.append(f"✗ 폭 초과: {ln[:14]}…")
                break
        ok = "✓" if not marks else " ".join(marks)
        print(f"[{i}] {lead} // {mainl}   {ok}")
        print(f"    훅: {hook}")
        for ln in lines:
            print(f"    대사: {ln}")
        print()


if __name__ == "__main__":
    main()
