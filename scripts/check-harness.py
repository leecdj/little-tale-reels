#!/usr/bin/env python3
"""하네스 자체를 검사한다 — «안 터지고 조용히 틀리는» 자리를 기계로 잡는다.

🔴 왜 있나 (2026-08-25):
   이 레포의 게이트는 «터지는 것»은 잘 잡는다. 못 잡는 건 **침묵**이다.
   하루에 셋이 났고 셋 다 실패하지 않았다:

   ① `voice/.gaps.json` 을 **읽는 쪽만 남고 쓰는 쪽이 사라졌다.** `fit-to-voice.py` 가
      예외를 먹고 상수 GAP 으로 떨어졌다. 두 파일은 각각 멀쩡했다 — 깨진 건 «사이»다.
   ② `for f in $(git ls-files)` 가 한글 경로를 건너뛰고 「0건 ✓」이라고 **거짓 보고**했다.
   ③ 렌더가 아는 타입과 검사기가 아는 타입이 갈렸다(카드뉴스 `scene` · top5 포스터).
      검사기는 «실패»가 아니라 **헛돌았다.**

   셋의 공통 성질: **한쪽만 바뀌어도 아무도 안 죽는다.**

무엇을 보나:
  ① 파일 계약 — 중간 산출물마다 «쓰는 스크립트 ≥1 · 읽는 스크립트 ≥1»
  ② 목록 계약 — 렌더 템플릿이 아는 타입 ↔ 검사기가 아는 타입
  ③ 전수 검사 안전성 — `git ls-files` 를 그대로 루프에 쓰는 코드 (①의 원인)

무엇을 안 보나:
  · 산출물의 내용 — 그건 check-storyboard/check-render/check-slides 몫이다
  · «읽는 쪽 없는 결정» — 사용자 확정이 코드에 안 박히고 채팅에만 남는 것.
    ①의 거울상인데 기계로 만들 방법을 아직 못 찾았다. **알고 있는 구멍**이다.
"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _repo_files import repo_files, repo_root      # noqa: E402

# ══ ① 파일 계약 ═══════════════════════════════════════════════════════════
# 🔴 여기 적힌 것만 검사한다. 그리고 **안 적힌 것은 아래 ①-b 가 보고**한다 —
#    표가 낡으면 검사가 조용히 줄어들기 때문이다(그게 이 파일이 막으려는 병이다).
CONTRACTS = [
    {
        # 🔴 이름을 «prompt.txt» 로 둔다 — 실제 파일은 `cut{n}.prompt.txt` 이고,
        #    이 검사는 basename 을 스크립트에서 grep 하므로 glob(`*`)이나
        #    f-string 자리(`cutN`)를 쓰면 못 찾는다.
        "art": "scenes/prompt.txt",
        "writers": ["scene-prompt.py"],
        "readers": ["gen-scenes.sh", "check-prompts.py"],
        "why": "장면 그림 프롬프트. 2026-08-27 신설 — 대본을 고치고 scene-prompt.py 를 "
               "안 돌리면 **낡은 프롬프트로 굽는다**(P5 가 그걸 잡는다). 읽는 쪽이 둘인 "
               "이유는 관문(check-prompts.py)이 굽는 쪽과 같은 파일을 봐야 «굽기 전»이 "
               "성립하기 때문이다.",
    },
    {
        "art": "scenes/.cta-src",
        "writers": ["use-cta.sh"],
        "readers": ["ship-check.sh"],
        "why": "CTA 그림을 «어느 화풍으로» 꺼냈나. 2026-08-27 신설 — 3D 편에 은행의 평면 2D "
               "CTA 가 나갔는데 길이·자막·픽셀 게이트가 전부 통과했다. 화풍은 «틀린 픽셀»이 "
               "아니라 «다른 픽셀»이라 규격으로 안 걸린다. 쓰는 쪽이 사라지면 읽는 쪽이 "
               "«스탬프 없음»으로 하드 실패하므로 조용히 틀릴 자리는 없다.",
    },
    {
        "art": ".subtitle-plan.json",
        "writers": ["plan-scene-subtitle.py"],
        "readers": ["check-scene-subtitle.py"],
        "why": "장면 자막의 «자리·지면·크기» 계약. 쓰는 쪽이 그림을 재서 정하고 읽는 쪽이 "
               "렌더본에서 확인한다. 🔴 여기 `ground` 는 **계획**이지 렌더가 실제로 그린 "
               "색이 아니다 — 검사기가 그걸 믿고 그쪽 극단만 글자로 찾다가 «계획은 잉크인데 "
               "렌더는 흰 글자»를 통째로 못 봤다(ADR-0105). 쓰는 쪽이 사라지면 읽는 쪽은 "
               "«.subtitle-plan.json 없음» 으로 하드 실패한다.",
    },
    {
        "art": "voice/.gaps.json",
        "writers": ["gen-voice-onetake.py"],
        "readers": ["fit-to-voice.py"],
        "why": "ADR-0057 쉼=실측. 2026-08-25 병합에서 쓰는 쪽이 사라지자 "
               "fit-to-voice 가 예외를 먹고 상수로 조용히 떨어졌다 — 이 검사의 계기다.",
    },
    {
        "art": "voice/.lines.json",
        "writers": ["gen-voice-onetake.py", "gen-voice.sh"],
        "readers": ["ship-check.sh", "check-voice-align.py", "recompose-reel.sh"],
        "why": "음성 원장 — «어떤 문장으로 구웠는지». 없으면 자막↔음성 대조가 불가능하다.",
    },
    {
        "art": "frames/.manifest.json",
        "writers": ["render-reel-frames.sh"],
        "readers": ["ship-check.sh", "render-reel-frames.sh"],
        "why": "프레임 지문 — 다시 구울지 판단한다. 2026-08-25 에 «굽기 전에 쓰는» 버그로 "
               "안 구운 프레임을 «그대로»로 건너뛰어 옛 글귀가 그대로 나갔다.",
    },
    {
        "art": ".reel-plan.json",
        "writers": ["cardnews-to-reel.sh"],
        "readers": ["check-cardnews-reel.py"],
        "why": "카드뉴스→릴스의 컷 시작 시각 + 진행 바 규격. 검사기가 «어디를 몇 칸으로 "
               "구웠는지»를 추측하면 렌더와 검사가 갈려 조용히 헛돈다(§9 ③과 같은 병).",
    },
    {
        # 🔴 이름이 «.plan.json» 이 아니다 — `render-motion-card.sh` 가 이미
        #    `motion/.plan.json` 을 쓰고, 이 검사는 basename 만 grep 하므로
        #    같은 이름이면 두 무관한 산출물이 한 계약으로 뭉개진다.
        "art": "clips/.clip-plan.json",
        "writers": ["plan-clips.py"],
        "readers": ["gen-clips.sh", "check-storyboard.py", "ship-check.sh",
                    "stills-to-clips.sh"],
        "why": "컷마다 «몇 초를 굽나»의 계약 (ADR-0132). 2026-08-28 신설 — 전에는 "
               "`--duration 5` 하드코딩이라 구운 초의 53.4%를 버렸다. 쓰는 쪽이 "
               "사라지면 `gen-clips.sh` 가 «계획 없음»으로 크레딧을 안 태우고 죽으므로 "
               "조용히 틀릴 자리는 없다. 🔴 합성(compose-reel-v2.sh)은 **읽는 쪽이 "
               "아니다** — 창은 storyboard 와 클립 파일에서 나온다(ADR-0129, PR #94 가 "
               "그 경로를 이미 없앴다).",
    },
    {
        # 🔴 이름이 «.plan.json» 이 아니라 «motion/.plan.json» — 위 `clips/.clip-plan.json`
        #    항목 주석이 겹침을 피하려고 스스로 이름을 바꾼 바로 그 산출물이다.
        #    여기 등록 안 하면 basename 검사가 «표에 없다」로 매번 🔺 를 찍는다
        #    (2026-08-28 이 branch 가 그 경고를 냈다 — Task 8 몫으로 미뤄 뒀던 것).
        "art": "motion/.plan.json",
        "writers": ["render-motion-card.sh"],
        "readers": ["render-motion-card.sh"],
        "why": "모션판(top5 트랙) 프레임 계획 — 몇 장을 몇 초씩 보여줄지. 같은 스크립트가 "
               "①에서 쓰고 ②(작업본)를 거쳐 곧바로 다시 읽는다(자기완결형 계약). "
               "`clips/.clip-plan.json` 과 베이스네임만 다르지만 무관한 산출물이다.",
    },
]

WRITE_TOKENS = (r"\.write_text\(", r"json\.dump\(", r'open\([^)]*["\']w', r"^\s*mv\s",
                r">\s*\"?\$", r"\.write\(")
READ_TOKENS = (r"\.read_text\(", r"json\.load", r"\bopen\(", r"grep\s", r"-f\s+\"?\$",
               r"\bcat\s", r"\[\s*-f")
# 🔴 경로를 **변수에 담아 나중에 쓰는** 패턴을 반드시 본다 — 이 레포가 거의 다 그렇다:
#      ledger_p = out / ".lines.json"   …  ledger_p.write_text(...)   (파이썬)
#      LEDGER="$DIR/voice/.lines.json"  …  > "$LEDGER"                (셸)
#    파일 이름 «근처»만 보면 이런 코드를 «안 쓴다»고 오판한다(첫 판이 그랬다).
HANDLE_PY = re.compile(r"^\s*(\w+)\s*=\s*[^=].*")
HANDLE_SH = re.compile(r"^\s*(\w+)=")


def _handles(lines, base):
    """파일 이름 + 그 이름(또는 그 이름을 담은 변수)이 나온 줄에서 대입된 변수들.

    🔴 **전파시킨다.** 셸이 파이썬 히어독에 환경변수로 넘기는 패턴이 흔하다:
         LEDGER="$DIR/voice/.lines.json"  →  LEDGER="$LEDGER" python3 -c '
         p = os.environ["LEDGER"]         →  p.write_text(...)
       한 번만 보면 `p` 를 못 찾아 «안 쓴다»고 오판한다.
    """
    hs = {base}
    for _ in range(3):                      # 3단계면 이 레포의 모든 사례를 덮는다
        grew = False
        for l in lines:
            if not any(h in l for h in hs):
                continue
            for rx in (HANDLE_PY, HANDLE_SH):
                m = rx.match(l)
                if m and m.group(1) not in ("if", "for", "while", "return") \
                        and m.group(1) not in hs:
                    hs.add(m.group(1)); grew = True
        if not grew:
            break
    return hs


def _evidence(path, art, tokens):
    """이 파일이 `art` 를 그 역할로 실제로 다루면 «증거 줄 번호»를 준다.

    `tokens` 가 None 이면 «코드에서 언급하기만 해도» 증거로 친다.
    🔴 읽는 쪽을 느슨하게 두는 이유: 오늘 사라진 건 **쓰는 쪽**이었다. 읽는 쪽까지
       토큰으로 조이면 `newer "$F"` 같은 자기 함수마다 오탐이 나서 소음이 된다.
       읽는 쪽에서 정말 위험한 건 «아무도 안 읽는 죽은 산출물»이고, 그건 언급 0으로 잡힌다.
    """
    base = os.path.basename(art)
    try:
        lines = open(path, encoding="utf-8", errors="ignore").read().split("\n")
    except OSError:
        return None
    hs = _handles(lines, base)
    for i, l in enumerate(lines, 1):
        if l.lstrip().startswith("#"):      # 주석은 증거가 아니다 — 주석만 남고 코드가
            continue                        # 사라지는 게 정확히 오늘 난 사고다
        if not any(h in l for h in hs):
            continue
        if tokens is None:
            return i
        for t in tokens:
            if re.search(t, l):
                return i
    return None


def check_file_contracts(root, fails, notes):
    for c in CONTRACTS:
        art, base = c["art"], os.path.basename(c["art"])
        w_ok, r_ok = [], []
        for name in c["writers"]:
            p = os.path.join(root, "scripts", name)
            if not os.path.exists(p):
                fails.append(f"C1 {art}: 쓰는 스크립트 `{name}` 이 없어졌다 — "
                             f"표(CONTRACTS)를 고치거나 파일을 되살려라")
                continue
            ln = _evidence(p, art, WRITE_TOKENS)
            (w_ok if ln else fails).append(
                f"{name}:{ln}" if ln else
                f"C1 🔴 {art}: `{name}` 이 이 파일을 **더 이상 쓰지 않는다.** "
                f"읽는 쪽({', '.join(c['readers'])})은 그대로라 «조용히» 깨진다. — {c['why']}")
        for name in c["readers"]:
            p = os.path.join(root, "scripts", name)
            if not os.path.exists(p):
                fails.append(f"C1 {art}: 읽는 스크립트 `{name}` 이 없어졌다")
                continue
            ln = _evidence(p, art, None)
            (r_ok if ln else fails).append(
                f"{name}:{ln}" if ln else
                f"C1 🔴 {art}: `{name}` 이 이 파일을 **더 이상 읽지 않는다.** "
                f"쓰는 쪽만 남으면 죽은 산출물이다 — 지우든지 읽든지 정해라")
        if w_ok and r_ok:
            notes.append(f"  ✓ {art}  쓰기 {', '.join(w_ok)}  ·  읽기 {', '.join(r_ok)}")

    # ①-b 표에 없는 중간 산출물 — 표가 낡는 걸 막는다
    declared = {os.path.basename(c["art"]) for c in CONTRACTS}
    seen = {}
    for p in repo_files(under="scripts"):
        if not p.endswith((".py", ".sh")):
            continue
        txt = open(os.path.join(root, p), encoding="utf-8", errors="ignore").read()
        for m in re.findall(r"\.[a-z][a-z0-9-]*\.json", txt):
            if m not in declared and not m.endswith(".next.json"):
                seen.setdefault(m, set()).add(os.path.basename(p))
    for art, who in sorted(seen.items()):
        if len(who) > 1:      # 한 스크립트 안에서만 쓰면 «사이»가 없다 — 계약이 아니다
            notes.append(f"  🔺 {art} 가 표(CONTRACTS)에 없다 — {len(who)}개 스크립트가 "
                         f"주고받는다({', '.join(sorted(who))}). 계약이면 표에 적어라")


# ══ ② 목록 계약 ═══════════════════════════════════════════════════════════
# 렌더가 아는 «종류»와 검사기가 아는 «종류»가 갈리면, 검사기는 실패하지 않고 **헛돈다**.
LIST_CONTRACTS = [
    {"name": "릴스 착지(landing)",
     "a": ("scripts/check-storyboard.py", r"LANDINGS\s*=\s*\(([^)]*)\)"),
     "b": ("brand/templates/reel-frame.html", None),
     "why": "ADR-0055 가 research 를 더했을 때 한쪽만 알면 조용히 갈린다"},
]


def check_list_contracts(root, fails, notes):
    for lc in LIST_CONTRACTS:
        pa, ra = lc["a"]
        fa = os.path.join(root, pa)
        if not os.path.exists(fa):
            fails.append(f"C2 {lc['name']}: `{pa}` 이 없다")
            continue
        m = re.search(ra, open(fa, encoding="utf-8", errors="ignore").read())
        if not m:
            fails.append(f"C2 {lc['name']}: `{pa}` 에서 목록을 못 찾았다 "
                         f"(정규식 `{ra}` — 코드가 바뀌었으면 여기도 고쳐라)")
            continue
        kinds = [k.strip().strip('"\'') for k in m.group(1).split(",") if k.strip()]
        pb, _ = lc["b"]
        fb = os.path.join(root, pb)
        txt = open(fb, encoding="utf-8", errors="ignore").read() if os.path.exists(fb) else ""
        missing = [k for k in kinds if k and k not in txt]
        if missing:
            notes.append(f"  🔺 {lc['name']}: `{pb}` 에 안 보이는 종류 {missing} — "
                         f"렌더가 모르는 값이면 화면에서 조용히 빠진다. {lc['why']}")
        else:
            notes.append(f"  ✓ {lc['name']}  {kinds}")


# ══ ③ 전수 검사 안전성 ════════════════════════════════════════════════════
SWEEP_BAD = [
    (r"for\s+\w+\s+in\s+\$\(git\s+ls-files", "`for f in $(git ls-files)` — 한글 경로가 "
     "이스케이프돼 **조용히 건너뛴다.** `scripts/_repo_files.py` 를 쓰거나 `-z` + `xargs -0`"),
    (r"git\s+ls-files[^|\n]*\|\s*while\s+read", "`git ls-files | while read` — 같은 병이다. "
     "`-z` 와 `read -d ''` 를 쓰거나 `_repo_files.py`"),
]
# 🔴 자기 자신과 **자기 테스트**는 뺀다 — 테스트는 «나쁜 예»를 일부러 문자열로 들고 있다.
SWEEP_SKIP = ("scripts/check-harness.py", "scripts/_repo_files.py",
              "scripts/check-harness.test.sh")


def check_sweeps(root, fails, notes):
    hit = 0
    for p in repo_files():
        if p in SWEEP_SKIP or not p.endswith((".py", ".sh")):
            continue
        for i, line in enumerate(
                open(os.path.join(root, p), encoding="utf-8", errors="ignore").read().split("\n"), 1):
            if line.lstrip().startswith("#"):
                continue
            for pat, why in SWEEP_BAD:
                if re.search(pat, line):
                    fails.append(f"C3 {p}:{i} — {why}")
                    hit += 1
    if not hit:
        notes.append("  ✓ 전수 검사가 한글 경로를 건너뛰는 자리 없음")


# ══ ④ 이름 계약 — «호출은 있는데 정의가 없다» ═══════════════════════════
# 🔴 2026-08-25 에 **세 번** 났다. 전부 병합이 «쓰는 쪽»은 남기고 «정의»만 지운 형태다:
#    · `brTitle`      (reel-frame.html) → ReferenceError → **커버가 12KB 백지**로 나갔다
#    · `TTL_Y2_MAX`   (check-render.py) → NameError → 게이트가 통째로 죽었다
#    · R11-11 면제 블록 (check-render.py) → 연구 프레임 6장이 오반려됐다
#    셋 다 **문법 검사를 통과한다**(파싱은 멀쩡하다). 픽셀 게이트도 못 잡았다 —
#    커버는 `f-cover` 가 R11-1(불투명)만 받아서 **백지여도 통과**시킨다. 그런데 커버는
#    「영상 첫 1초 + 피드 그리드 썸네일」이라 사람에겐 제일 크게 보인다.
#    🔴 **게이트 사각지대 × 노출 최대**의 조합이고, 실제로 굽고 눈으로 봐야 나왔다.
#    제보: jueunlee-20 · 04
#
# 파이썬은 정적으로 잡힌다 — 모듈 레벨에서 «참조하는 이름 ⊆ 정의 ∪ import ∪ builtins».
# 템플릿 JS 는 `node --check` 로 **못 잡는다**(문법은 멀쩡하고 실행해야 난다) — 그래서
# 여기서는 «같은 파일 + 짝 .js 안에 정의가 있나»만 본다. 완전하진 않지만 오늘 셋 중
# 둘을 잡는다. 나머지 반쪽은 렌더가 콘솔 에러 0 을 확인하는 쪽이다(별건).
import ast
import builtins as _bi

PY_TARGETS = ("scripts/check-render.py", "scripts/check-storyboard.py",
              "scripts/check-slides.py", "scripts/gen-voice-onetake.py",
              "scripts/fit-to-voice.py", "scripts/scene-prompt.py",
              # 수사 표 — `check-storyboard.py`(S71)·`check-voice-align.py` 가 같이 쓴다 (ADR-0137)
              "scripts/_korean_num.py", "scripts/check-voice-align.py")
JS_PAIRS = [("brand/templates/reel-frame.html", "brand/reel-frame.js"),
            ("brand/templates/storyboard.html", "brand/reel-frame.js")]
JS_GLOBALS = {"document", "window", "console", "Math", "JSON", "Object", "Array", "String",
              "Number", "Boolean", "Date", "RegExp", "Promise", "Map", "Set", "parseInt",
              "parseFloat", "isNaN", "encodeURIComponent", "decodeURIComponent", "fetch",
              "setTimeout", "requestAnimationFrame", "getComputedStyle", "if", "for",
              "while", "switch", "catch", "function", "return", "typeof", "new"}

# CSS 함수 — 인라인 스타일을 템플릿 문자열로 조립할 때 `<script>` 안에 나타난다.
# JS 정의가 있을 리 없으므로 «호출»에서 뺀다 (위 C4 주석 참조).
CSS_FUNCS = {"rgba", "rgb", "hsl", "hsla", "var", "calc", "clamp",
             "translatex", "translatey", "translate", "scale", "rotate",
             "url", "blur", "inset", "repeat", "attr"}


def check_names(root, fails, notes):
    for rel in PY_TARGETS:
        p = os.path.join(root, rel)
        if not os.path.exists(p):
            continue
        try:
            tree = ast.parse(open(p, encoding="utf-8").read(), rel)
        except SyntaxError as e:
            fails.append(f"C4 {rel}:{e.lineno} 문법 오류 — {e.msg}")
            continue
        # 🔴 모듈 던더는 파이썬이 넣어 준다 — AST 에는 «정의»로 안 보인다
        defined = set(dir(_bi)) | {"__file__", "__name__", "__doc__", "__package__",
                                   "__spec__", "__loader__", "__builtins__", "__debug__"}
        for n in ast.walk(tree):
            if isinstance(n, (ast.FunctionDef, ast.AsyncFunctionDef, ast.ClassDef)):
                defined.add(n.name)
            elif isinstance(n, ast.Name) and isinstance(n.ctx, ast.Store):
                defined.add(n.id)
            elif isinstance(n, ast.arg):
                defined.add(n.arg)
            elif isinstance(n, (ast.Import, ast.ImportFrom)):
                for a in n.names:
                    defined.add((a.asname or a.name).split(".")[0])
            elif isinstance(n, ast.ExceptHandler) and n.name:
                defined.add(n.name)
            elif isinstance(n, (ast.comprehension,)):
                pass
        bad = {}
        for n in ast.walk(tree):
            if isinstance(n, ast.Name) and isinstance(n.ctx, ast.Load) and n.id not in defined:
                bad.setdefault(n.id, n.lineno)
        for name, ln in sorted(bad.items()):
            fails.append(f"C4 🔴 {rel}:{ln} — `{name}` 을 **쓰는데 정의가 없다.** "
                         f"문법 검사는 통과한다 — 그 줄이 실행될 때 NameError 로 죽는다. "
                         f"병합이 «쓰는 쪽»만 남기고 정의를 지웠는지 확인하라 (2026-08-25 에 두 번)")
        if not bad:
            notes.append(f"  ✓ {rel}  모듈 레벨 이름 전부 정의됨")

    for tpl, js in JS_PAIRS:
        pt = os.path.join(root, tpl)
        if not os.path.exists(pt):
            continue
        raw = open(pt, encoding="utf-8", errors="ignore").read()
        # 🔴 **`<script>` 안만 본다.** 옛 판이 `<style>` 까지 훑어 CSS 함수(`var()`·`rgba()`
        #    ·`repeat()`)를 「정의 없는 호출」로 잡았다 — 가드가 헛짖으면 사람이 가드를 끈다.
        src = "\n".join(re.findall(r"<script[^>]*>(.*?)</script>", raw, re.S | re.I))
        if not src.strip():
            continue
        pj = os.path.join(root, js)
        lib = open(pj, encoding="utf-8", errors="ignore").read() if os.path.exists(pj) else ""
        both = src + "\n" + lib
        # 🔴 **주석은 코드가 아니다** (2026-08-26 병합에서 실측). 이 레포 주석은 한글
        #    산문이라 「판정 기준은 cur(채움 상태)가 아니라」 같은 줄이 `cur()` 호출로
        #    잡혔다. 양쪽 부모는 각각 통과하는데 **병합본만** 실패해서, 병합이 정의를
        #    지운 줄 알고 한참 팠다. 바로 위 주석이 「가드가 헛짖으면 사람이 가드를
        #    끈다」고 적어 둔 바로 그 자리다 — `/* */` 와 줄 주석을 먼저 걷어낸다.
        #    (URL 의 `//` 를 자르지 않도록 줄 주석은 «줄이 //로 시작할 때»만 본다.)
        scan = re.sub(r"/\*.*?\*/", " ", src, flags=re.S)
        scan = "\n".join("" if l.lstrip().startswith("//") else l
                         for l in scan.split("\n"))
        # 🔴 **템플릿 문자열 안의 CSS 도 코드가 아니다** (2026-08-27 실측).
        #    위 주석이 «`<style>` 안만 본다» 로 CSS 를 걸렀는데, 이 템플릿은 CSS 를
        #    **JS 템플릿 문자열**로도 만든다: ` style="--cover-scrim:rgba(23,19,31,${_cs})"`.
        #    그러면 `rgba(` 가 `<script>` 안에 있으므로 「정의 없는 호출」로 잡힌다 —
        #    실제로 커버 스크림 손잡이를 넣자 C4 가 헛짖었다. 바로 위 주석이 「가드가
        #    헛짖으면 사람이 가드를 끈다」고 적어 둔 그 자리라 여기서 막는다.
        #    `style="…"` 안만 지운다 — 통째로 지우면 템플릿 안의 **진짜 호출**
        #    (`${esc(x)}`·`${brTitle(t)}`)을 못 봐서 가드가 죽는다.
        scan = re.sub(r'style="[^"]*"', ' ', scan)
        # 호출되는 이름 — `foo(` 꼴. 정의는 `function foo` · `const foo =` · `foo:` 를 본다
        called = set(re.findall(r"\b([a-z_]\w{2,})\s*\(", scan))
        # 🔴 **CSS 함수는 `<style>` 밖에도 있다** (2026-08-27 실측). 위 주석이 `<style>` 만
        #    걷어냈는데, 이 템플릿은 인라인 스타일을 **템플릿 문자열**로 조립한다:
        #      style="--cover-scrim:rgba(23,19,31,${_scrim})"
        #    그건 `<script>` 안이라 스캐너가 `rgba()` 를 「정의 없는 JS 호출」로 잡았다.
        #    같은 자리에 적힌 교훈이 그대로 적용된다 — 가드가 헛짖으면 사람이 가드를 끈다.
        called -= CSS_FUNCS
        bad = []
        for name in sorted(called):
            if name in JS_GLOBALS:
                continue
            if re.search(rf"(function\s+{name}\b|\b(const|let|var)\s+{name}\s*=|\b{name}\s*[:=]\s*(function|\()|\.{name}\s*\()", both):
                continue
            bad.append(name)
        for name in bad:
            ln = next((i for i, l in enumerate(src.split("\n"), 1) if name + "(" in l), 0)
            fails.append(f"C4 🔴 {tpl}:{ln} — `{name}()` 을 **부르는데 정의가 없다.** "
                         f"`node --check` 는 이걸 통과시킨다(문법은 멀쩡하다) — 실행해야 난다. "
                         f"2026-08-25 에 `brTitle` 이 이 모양으로 사라져 **커버가 백지**로 나갔다")
        if not bad:
            notes.append(f"  ✓ {tpl}  부르는 함수 전부 정의됨 ({js} 포함)")


def main():
    root = repo_root()
    fails, notes = [], []
    print("▶ ① 파일 계약 — 쓰는 쪽 ↔ 읽는 쪽")
    check_file_contracts(root, fails, notes)
    # 🔴 예전엔 여기가 `startswith(("  ✓ voice", "  ✓ frames", "  🔺"))` 로 좁게 걸러
    #    출력했다 — CONTRACTS 가 voice/frames 둘뿐이던 시절의 화이트리스트가 그대로
    #    남아, 그 뒤 늘어난 계약(scenes/prompt.txt · .subtitle-plan.json · .reel-plan.json ·
    #    clips/.clip-plan.json · motion/.plan.json)의 «✓» 성공 줄이 전부 조용히
    #    삼켜졌다(2026-08-29 실측 — 이 브랜치가 clips 계약을 새로 달았는데 그
    #    긍정 증거가 한 번도 안 찍혔다). notes 는 check_file_contracts() 가 만든
    #    ✓/🔺 줄만 담으므로 거를 이유가 없다 — 전부 찍는다.
    print("\n".join(notes) or "")
    notes.clear()
    print("▶ ② 목록 계약 — 렌더가 아는 종류 ↔ 검사기가 아는 종류")
    check_list_contracts(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ③ 전수 검사 안전성")
    check_sweeps(root, fails, notes)
    print("\n".join(notes)); notes.clear()
    print("▶ ④ 이름 계약 — 호출은 있는데 정의가 없는 자리")
    check_names(root, fails, notes)
    print("\n".join(notes))
    if fails:
        print("\n❌ 하네스 계약 실패:")
        for f in fails:
            print(f"   - {f}")
        return 1
    print("\n✅ 하네스 계약 통과")
    return 0


if __name__ == "__main__":
    sys.exit(main())
