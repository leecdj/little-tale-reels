#!/usr/bin/env python3
"""편 폴더 → caption.txt — 릴스·카드뉴스 게시용 캡션 (v4 · 질문 한 줄).

왜 필요한가 (2026-08-17):
릴스 1호를 만들 때까지 **릴스에는 캡션이 없었다.** 카드뉴스에는 `caption.txt` 가 있는데
릴스 폴더에는 `clips · frames · reel.mp4 · reel.srt · scenes · storyboard.json` 뿐이었다.
인스타 릴스는 **기본 무음으로 재생**되고 우리 릴스는 아예 무음이다 — 캡션 첫 줄이
「무슨 말인지」를 전하는 유일한 문자 통로인데 그게 비어 있었다.

🔴 **v5 골격 — 훅부는 «부름표 + 질문»이다** (2026-09-02 사용자 확정):

    [같이 이야기해요 💬] 밤에 뭐가 보인다는 아이, 뭐라고 해주세요?
    └ 부름표(고정) + 질문(편마다 다르다) — 🔴 **한 줄**이다 (2026-09-02 사용자 확정)
    (빈 줄)
    —
    리틀테일 (@littletale.kids)
    해외 아동발달 연구를 기반으로, 아이의 속마음을 동화로 풀어내요.
    다음 편이 궁금하면 팔로우해 두세요.
    (빈 줄)
    {North Star 착지 — cta.soft}
    (빈 줄)
    #해시태그 3~5개

옛 골격(v2·v3)은 «장면 고백 → 실토 → 연구 → 질문» 넷이었다. 실측이 그걸 뒤집었다 —
첫 v3 편이 **조회 N · 댓글 N · 팔로우 N** 이었고, 인스타는 «더 보기» 위에 **두 줄**만
보여주므로 네 번째 덩어리인 질문은 **아무도 못 봤다.** 고백은 영상이 진다.

🔴 **질문은 지어내지 않는다 — `caption-question.json` 이 이긴다** (ADR-0144 Q1).
캡션이 질문 한 줄뿐이면 **그 줄이 곧 캡션**이라, 근거 파일과 한 글자라도 다르면
게이트가 반려한다. 그래서 여기서도 같은 파일을 읽는다:
    `mine-questions.py <편폴더>`                        → 후보
    `mine-questions.py <편폴더> --adopt N --line "…"`   → 채택
    `make-caption.py   <편폴더>`                        → 채택된 줄이 캡션이 된다
파일이 없으면 `meta.ask` 로 뼈대만 깔고 **채굴을 돌리라고 알린다.**

🔴 **`comment.txt` 는 만들지 않는다** (2026-08-27 · ADR-0087 — 첫 댓글 폐지).
파일이 없는 것이 정상이다. 옛 편에 남아 있는 것은 건드리지 않는다.

사용법:
  make-caption.py output/drafts/2026-09-01-슬러그
  make-caption.py <폴더> --stdout        # 파일로 안 쓰고 출력만

종료 코드: 0 = 성공 · 1 = 입력 오류
"""
import argparse
import json
import os
import re
import importlib.util
import sys

# 🔴 언어의 단일 진실은 `storyboard.meta.lang` 이다(없으면 ko) — `--lang` 은 덮어쓰기용.
#    이름이 `_locale.py` 가 아닌 이유는 `_locale_loader.py` 머리 주석 참고(CPython 빌트인).
#    🔴 T8 시점엔 이 스크립트의 캡션 문구가 **아직 전부 한국어 리터럴**이다(예: 「매일 밤
#    한 편, 리틀테일.」) — en 표에 그 문구의 짝이 없다. 그래서 지금 `--lang` 은 값을
#    검증만 한다(모르는 언어를 조용히 통과시키지 않는다 · 절대룰 7); 실제 en 카피
#    치환은 이 문안 자체를 영어로 쓰는 후속 태스크(Phase 2) 몫이다.
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _locale_loader as _locale  # noqa: E402

# `[[강조]]`·`==강조==`·`//`(줄바꿈) 은 렌더 템플릿용 마크업이다 — 캡션은 평문이다.
MARKUP = (("[[", ""), ("]]", ""), ("==", ""))


def plain(s):
    """템플릿 마크업을 벗겨 평문으로. `//` 는 줄바꿈이다."""
    out = str(s or "")
    for a, b in MARKUP:
        out = out.replace(a, b)
    return "\n".join(p.strip() for p in out.split("//") if p.strip())


# ── 서명 블록 — 구분선 «—» 아래는 편마다 안 바뀌는 고정 꼬리다 (ADR-0031) ──────────
# 🔴 **정기성 약속을 뺐다** (2026-09-01 사용자 확정 · ADR-0162):
#    *「매일밤 한편 올리는게 어려울거같아서」*. 「매일 밤 한 편, 리틀테일」은 지킬 수
#    없는 약속이라 **깨질 때 정체성까지 같이 깨진다.** 계정 이름과 핸들만 남긴다.
IDENTITY = "리틀테일 (@littletale.kids)"
# 🔴 **팔로우 한 줄은 «사본»을 두지 않는다** (2026-09-02). 옛 판은 여기와
#    `check-comment.py` 에 같은 리터럴을 둘로 두고 「글자까지 같아야 한다」를 주석으로만
#    걸었다. 2026-09-02 에 문구가 바뀌자 그 주석이 못 막았다 — 검사기는 **편 날짜의
#    문구**를 기다리는데(`FOLLOW_HISTORY`) 생성기는 늘 최신값을 써서, 09-02 이전 편을
#    다시 뽑으면 **자기가 만든 캡션이 자기 게이트에 반려됐다**(make-caption.test.sh
#    「생성본이 게이트를 통과한다」가 잡았다). 그래서 읽는 쪽을 하나로 만든다.
_cc_spec = importlib.util.spec_from_file_location(
    "_check_comment", os.path.join(os.path.dirname(os.path.abspath(__file__)), "check-comment.py"))
_cc = importlib.util.module_from_spec(_cc_spec); _cc_spec.loader.exec_module(_cc)
FOLLOW = _cc.FOLLOW                 # 지금 값 — 날짜를 모르는 자리에서만 쓴다
follow_for = _cc.follow_for         # 🔴 편 날짜의 값 (이게 정본이다)
# 🔴 **«하는 일» 한 줄도 같은 길로 온다** (2026-09-02 · ADR-0206). 옛 판은 이 줄을
#    바로 위에 리터럴로 들고 있었고 **읽는 쪽이 없었다** — ADR-0157 D2 가 문구를 갈았을 때
#    `check-slides.py` 만 따라가고 여기는 옛 문구를 계속 찍었는데 아무도 안 막았다.
#    이제 정본은 `_locale_ko.WHAT_WE_DO_HISTORY` 하나고, A10 이 기계로 본다.
what_we_do_for = _cc.what_we_do_for
TALK_HEADER = _cc.TALK_HEADER

# 🔴 해시태그는 **캡션 맨 끝**이다 (ADR-0031 이 ADR-0014 를 뒤집었다) · 3~5개 · 한글.
#    ADR-0031 §4 는 「권위는 reach.json 하나 · 이 상수를 없앤다」였는데, `reach.json` 은
#    `make-reach.py` 를 **손으로 돌려야** 생기고 파이프라인 어디에서도 안 부른다.
#    상수를 그냥 지우면 캡션에 해시태그가 **한 줄도 안 들어가고**(B7 실패), 그게 지금
#    상태였다 — 이 상수는 정의만 돼 있고 아무도 안 썼다. 그래서:
#      · `reach.json` 이 있으면 **그게 이긴다** (ADR-0031 §4 의 권위는 살린다)
#      · 없으면 아래 자리표시자를 깔고 **편별로 바꾸라고 찍는다**
DEFAULT_HASHTAGS = ["#육아", "#훈육", "#엄마마음", "#아이마음", "#리틀테일"]


def hashtags_of(folder):
    """(태그 한 줄, 자리표시자인가). 권위는 `reach.json` 이다 (ADR-0031 §4)."""
    p = os.path.join(folder or "", "reach.json")
    if os.path.exists(p):
        try:
            tags = (json.load(open(p, encoding="utf-8")) or {}).get("hashtags") or []
        except (OSError, ValueError):
            tags = []
        tags = [str(t).strip() for t in tags if str(t).strip()]
        if tags:
            return " ".join(tags), False
    return " ".join(DEFAULT_HASHTAGS), True


def question_of(folder, meta):
    """(착지 질문 한 줄, 근거가 있나) — `caption-question.json` 이 `meta.ask` 를 이긴다.

    🔴 순서가 규격이다: 채굴(`mine-questions.py`) → 사람이 택1(`--adopt`) → 여기.
    반대로 하면 캡션과 근거가 갈리고 게이트 Q1 이 잡는다 (ADR-0144).
    """
    p = os.path.join(folder or "", "caption-question.json")
    if os.path.exists(p):
        try:
            d = json.load(open(p, encoding="utf-8"))
            line = str(((d or {}).get("chosen") or {}).get("line") or "").strip()
        except (OSError, ValueError, AttributeError):
            line = ""
        if line:
            return line, True
    return plain(meta.get("ask")).strip(), False


def _cite_line(research):
    """연구 카드의 `src` → 「📎 저자, 저널, 연도」 한 줄 (A16).

    🔴 **best-effort 다.** `src` 는 사람이 쓴 자유 서식이라 늘 맞게 쪼개지지 않는다 —
       못 쪼개면 빈 줄을 돌려주고 호출부가 «사람이 적으세요» 로 알린다. 지어내지 않는다
       (절대룰 7). 잘못 쪼갠 줄을 조용히 내보내면 출처가 틀린 채 나간다.
    """
    src = str((research or {}).get("src") or "").strip()
    if not src:
        return ""
    head = re.split(r"[「『]", src)[0].strip().rstrip(",")
    names = [a.strip() for a in head.split(",") if a.strip()]
    surnames = [n.split()[0] for n in names if n.split()]
    if not surnames:
        return ""
    who = surnames[0] + " et al." if len(surnames) >= 3 else " & ".join(surnames)
    tail = src.split("\n")[-1] if "\n" in src else src
    ym = re.search(r"(19|20)\d{2}", tail)
    if not ym:
        return ""
    year = ym.group(0)
    journal = tail[:ym.start()].strip()
    journal = re.sub(r"[\s,·]*\d+(\(\d+\))?[\s,]*$", "", journal).strip(" ,·")
    if not journal:
        return ""
    return f"\U0001F4CE {who}, {journal}, {year}"


def build_v7_story(d, folder=None):
    """v7 이야기형 뼈대 — 🙋 알아주기 → 🧠 아이 마음 → 💡 해볼 말 → 💬 질문 → 💾 저장 → ❤️ 공유.

    🔴 사장님 확정 2026-10-02(ADR-0604). 규격·근거는 `docs/CAPTION-COMMENT.md` §v7 이고
       판정은 `check-comment.check_caption_v7_story`(A29~A33)가 진다. 여기에 사본을 두지 않는다.

    🔴 **🙋·🧠 칸은 자리표시자로 둔다 — 사람(Claude)이 채운다.** 사장님 지시 그대로다.
       이 둘은 «부모가 겪는 장면»과 «아이 마음»이라 대본에서 뽑아낼 값이 아니다. 뽑는 척하면
       기계가 지어낸 문장이 그대로 나간다(절대룰 7). 자리표시자가 남으면 A29 가 반려한다.
    🔴 **💡 의 큰따옴표 한 줄은 자동이다** — 화면에서 엄마 목소리로 나가는 줄(`meta.parentLine`)
       이 정본이다. 캡션이 다른 문장을 새로 지으면 **저장해 둔 부모가 오늘 저녁에 엉뚱한 말을
       한다** (v6 A18 이 못 박은 자리와 같다 · 영상과 캡션은 한 가지를 말한다).
    """
    m = d.get("meta") or {}
    notes = []

    # ① 첫 줄 — 아이가 하는 행동 한 줄 + 이모지 하나
    # 🔴 **회차 번호(`[EP.NN]`)는 걷었다** (2026-10-02 사장님 「ep.25 이거 번호는 캡션에서
    #    이제 없애는거야」 · ADR-0610). 화면에서 번호를 뗀 ADR-0607 과 같은 자리다 —
    #    간판은 「속마음 동화」 하나다. `meta.ep` 는 원장·파일 이름에서 계속 쓰므로 안 지운다.
    # 🔴 `epTitle` 이 «"대사"//서브» 꼴이면 뒷줄(서브)이 «행동 한 줄»에 가장 가깝다.
    # 🔴 **따로 서던 훅 줄은 없앴다** (2026-10-21 · ADR-0730). 사장님 발행본 두 편이
    #    **🙋 로 시작한다** — 그 앞에 줄을 하나 더 깔면 사장님 판과 다른 글이 나온다.
    quote = _cc._flat_quote(m.get("coverQuote"))

    # ② 🙋 — 상황 두 줄 + 부모가 든 생각 두 줄 (쉼표에서 줄을 끊는다)
    ask_block = "\n".join([
        f'🙋 [상황 한 줄 · 쉼표에서 끊으세요]\n"{quote}"라고 하는 아이.' if quote
        else "🙋 [상황 두 줄 · 언제, 어디서, 아이가 뭐라고 했는지 · 쉼표에서 줄을 끊으세요]",
        "",
        "[그때 부모가 한 말이나 속으로 든 생각 한 줄]",
        # 🔴 자리표시자 안에서도 꺾쇠(«»)를 쓰지 않는다 — A30 이 캡션 전체를 본다.
        #    실측(2026-10-02): 뼈대가 자기 게이트의 A30 에 걸렸다.
        "[그래서 든 감정 한 줄 · ~하셨을 거예요 꼴로]",
    ])

    # ③ 🧠 — 아이 마음 2~4줄 (육아 컨설턴트가 설명하듯)
    mind_block = "\n".join([
        "🧠 그런데 아이가 [미워하는/서러운] 건",
        "[겉으로 보이는 그것]이 아닐 수 있어요.",
        "",
        # 🔴 자리표시자 안에 **줄표(—)를 쓰지 않는다** — A31 이 캡션 전체를 본다.
        #    뼈대가 자기 게이트에 걸린 전례가 있다(2026-10-02 · A30).
        "[이 나이 아이는 일반적으로 어떤지 · 짧은 덩어리로, 빈 줄로 띄우세요]",
        "",
        "[그래서 이 장면에서 이 행동이 나온다 · 두세 줄]",
    ])
    # 대본의 속마음 컷 대사는 **힌트**로만 넘긴다 — 캡션 문장으로 그대로 쓰면 영상과 겹친다.
    for c in (d.get("cuts") or []):
        vo = c.get("vo")
        lines = vo if isinstance(vo, list) else ([vo] if vo else [])
        txt = " ".join(plain(x) for x in lines).strip()
        if txt and not txt.startswith('"'):
            notes.append(f"💡 🧠 칸 힌트 — 대본의 속마음 줄: «{txt[:40]}». "
                         f"**그대로 베끼지 말고** 왜 그런지를 설명으로 풀어 쓰세요")
            break

    # ④ 💡 — 부모가 그대로 따라 할 말 한 줄 + 왜 효과적인지
    # 🔴 `//` 는 **카드의 줄바꿈 지시**다 — 먼저 공백으로 바꾼 뒤 마크업을 벗긴다.
    #    `plain()` 을 먼저 부르면 `//` 가 줄바꿈이 되어 캡션의 큰따옴표 한 줄이 두 줄로
    #    쪼개진다(실측: EP.27 「"혼자 해도\n엄마 안 가."」). 순서가 규격이다.
    _pl = plain(str(m.get("parentLine") or "").replace("//", " ")).strip()
    if not _pl:
        for st in ((m.get("research") or {}).get("steps") or []):
            if st.get("hi"):
                _pl = plain(str(st.get("t") or "").replace("//", " ")).strip()
                break
    # 🔴 **1️⃣2️⃣3️⃣ 단계다** (ADR-0730). 사장님 발행본 둘 다 💡 아래에 단계를 셋 두고
    #    단계마다 «그대로 할 말» 한 줄을 큰따옴표로 단다. `parentLine` 은 그중 하나다.
    say_block = "\n".join([
        "💡 이럴 때는 이렇게 말해 보세요.",
        "",
        "1️⃣ 먼저 아이의 마음을 읽어 주세요.",
        '"[아이 마음을 그대로 말해 주는 한 줄]"',
        "",
        "2️⃣ [두 번째 단계 한 줄]",
        f'"{_pl}"' if _pl else '"[부모가 그대로 따라 할 말 한 줄]"',
        "",
        "3️⃣ [세 번째 단계 한 줄]",
        '"[그대로 할 말 한 줄]"',
        "",
        "[마무리 한 줄 · 왜 이게 되는지]",
    ])
    if not _pl:
        notes.append("⚠️  `meta.parentLine` 이 없습니다 — 💡 의 큰따옴표 한 줄은 **화면에서 "
                     "나가는 그 말**이어야 합니다 (영상과 캡션이 두 가지를 말하면 안 됩니다)")

    # ⑤ 🌱 💬 💾 — 꼬리. 🌱 는 **이 자를 고르는 손잡이**이기도 하다(check-comment `_v7s_is_v2`).
    #    💾 는 있어도 되고 없어도 된다 — 사장님 EP.34 는 달고 EP.35 는 안 단다.
    tail_block = "\n".join([
        "🌱 [이 편을 한 줄로 정리 · 아이 편에서]",
        "💬 [부모가 자기 아이 이야기를 꺼낼 수 있는 열린 질문]?",
        "💾 [언제 다시 볼지] 다시 볼 수 있도록 저장해 두세요.",
    ])

    notes.append("👤 🙋·🧠 칸과 대괄호 자리는 **사람이 채웁니다** — 남아 있으면 A29 가 "
                 "반려합니다. 화자는 Little Tale 팀이고 부모인 척하지 않습니다 "
                 "(docs/CAPTION-COMMENT.md §v7-2)")
    parts = [ask_block, mind_block, say_block, tail_block]
    return "\n\n".join(parts) + "\n", notes


def build_v6(d, folder=None):
    """v6 캡션 뼈대 — 훅 → 속마음 → 연구 → 오늘의 한마디 → CTA·출처·해시태그.

    🔴 **채울 수 있는 칸만 채운다.** 훅의 «오해 뒤집기»와 연구 한두 줄은 사람의 문장이라
       뼈대로만 깔고 알린다 — 이 파일의 주인은 사람이다(`main()` 의 «안 덮는다» 주석).
       규격의 출처는 2026-09-21 사장님 지시와 원고 아홉 개
       (`tests/fixtures/caption/*v6*`)이고, 판정은 `check-comment.check_caption_v6` 이 진다.
    """
    m = d.get("meta") or {}
    r = m.get("research") or {}
    notes = []

    hook = _cc._flat_quote(m.get("coverQuote"))
    if not hook:
        hook = plain(m.get("title")).split("\n")[0].strip().strip('"\u201c\u201d')
    if not hook:
        return "", notes
    # 훅은 두 줄이다 — 첫 줄이 대사, 둘째 줄이 «그래서 뭐가 궁금한가».
    # 🔴 **회차가 맨 앞에 선다** (2026-09-22 사장님 지시 「캡션에도 [EP.13] 이렇게 캡션
    #    시작하거나 해야 하는데」). 인스타는 «더 보기» 위에 **두 줄**만 보여 주므로
    #    회차를 따로 한 줄 쓰면 훅이 접힌 아래로 밀린다 — 대사와 **같은 줄**에 붙인다.
    #    🔴 `meta.ep` 가 없으면 아무것도 안 붙는다(재고 캡션은 한 글자도 안 바뀐다).
    _ep = str(m.get("ep") or "").strip()
    _tag = f"[{_ep}] " if _ep else ""
    # 🔴 훅 둘째 줄은 이 포맷에 **이미 있다** — 좌상단 간판의 셋째 줄(`meta.epTitle`)이
    #    바로 「…가 아니에요」다 (2026-09-22). 알림이 사람에게 요구하던 문장을 우리가
    #    영상에 이미 써 놨으므로, 캡션에 다른 문장을 새로 지으면 **간판과 캡션이 갈린다.**
    # 🔴 **`epTitle` 이 «"대사"//서브» 두 줄이 되면서 대사가 캡션에 두 번 나온다**
    #    (2026-09-23 실물). 훅 첫 줄이 이미 그 대사라, 여기서는 **뒷줄(서브)만** 쓴다.
    _et = plain(m.get("epTitle") or "").strip()
    if "//" in str(m.get("epTitle") or ""):
        _et = plain(str(m.get("epTitle")).split("//", 1)[1]).strip()
    hook_block = (f'{_tag}"{hook}"\n{_et}' if _et
                  else f'{_tag}"{hook}"\n[둘째 줄 — 부모가 멈출 한 줄을 적으세요]')
    if not _et:
        notes.append("⚠️  훅 **둘째 줄**은 사람이 씁니다 — 대사를 받아 「…왜 …할까요?」 나 "
                     "「…가 아니에요」 로 엽니다 (A14 · 첫 줄 25자 안팎)")

    # 속마음 — 대본의 속마음 컷 대사를 그대로 가져온다
    inner = ""
    for c in (d.get("cuts") or []):
        vo = c.get("vo")
        lines = vo if isinstance(vo, list) else ([vo] if vo else [])
        txt = " ".join(plain(x) for x in lines).strip()
        if txt and not txt.startswith('"'):
            inner = txt
            break
    inner_block = (f'아이 마음속에서는 이래요.\n"{inner}"' if inner
                   else '아이 마음속에서는 이래요.\n"[속마음 컷 대사를 적으세요]"')

    # 연구 — 카드의 «연구 결과는» 칸을 깐다 (카드 밖 숫자를 넣지 않는다 · A17)
    # 🔴 태그 문구가 편마다 다르다 — 「연구 결과는」·「연구에서는」 둘 다 쓴다. 어휘로
    #    가르면 한쪽을 놓치므로(오분만이 그랬다) **`hi` 가 아닌 마지막 칸**으로 받는다.
    res = ""
    for st in (r.get("steps") or []):
        if not st.get("hi"):
            res = plain(st.get("t")).strip()
    # 🔴 타일은 **숫자가 든 것만** 쓴다. 「엄마·선생님」·「눈이 머문 곳」 같은 서술 타일까지
    #    이어 붙이면 「… 눈이 머문 곳 을 본 연구에서」 같은 비문이 나간다(실측).
    tiles = [str(t.get("v")).strip() for t in (r.get("tiles") or [])
             if t.get("v") and re.search(r"\d", str(t.get("v")))]
    res_block = (f"{' '.join(tiles)} 아이를 본 연구에서, {res}" if (res and tiles)
                 else res) or "[연구 한두 줄 — 카드의 나이·인원·결과만 옮기세요]"
    # 🔴 **연구 없는 편에는 연구 덩어리가 없다** (2026-09-22 · `meta.noResearch` · ADR-0334 C형).
    #    이 포맷은 아이 대사 · 엄마 대사 · 속마음 세 줄로만 서므로 카드가 애초에 없다.
    #    자리표시자를 깔아 두면 A13 이 「채우세요」라고 하는데 **채울 카드가 없어서**
    #    사람이 지우는 수밖에 없다 — 기계가 사람에게 시키는 헛일이다.
    _no_res = bool(m.get("noResearch"))
    if _no_res:
        res_block = ""
    if not res and not _no_res:
        notes.append("⚠️  연구 줄을 못 찾았습니다 — 카드의 «연구 결과는» 칸을 한두 줄로 "
                     "옮기세요. **카드에 없는 숫자·일반화는 쓰지 않습니다** (A16·A17)")

    # 오늘의 한마디 — 카드의 «그래서 할 말» 을 글자 그대로 (A18)
    say = ""
    for st in (r.get("steps") or []):
        if st.get("hi"):
            say = plain(st.get("t")).strip()
            break
    # 🔴 연구 없는 편에서 «그래서 할 말» 의 자리는 **커튼 위 한마디**다 (ADR-0474).
    #    영상에서 엄마 목소리로 나가는 그 줄이 곧 부모가 가져가는 말이라, 캡션에 다른
    #    문장을 새로 지으면 영상과 캡션이 두 가지를 말하게 된다.
    # 🔴 **`parentLine` 이 있으면 그것이 이긴다** (2026-09-23 실물 지적).
    #    옛 판은 «연구 없는 편에서만» 썼는데, 연구가 있는 편은 카드의 옛 문장이 이겨서
    #    **영상은 「하나씩 차근차근 해보자」라고 말하는데 캡션엔 「한 문제만 풀어보자」**가
    #    나갔다. 화면에 실제로 나가는 줄이 정본이다 — 사장님이 고쳐 확정한 것도 그쪽이다.
    #    🔴 `//` 는 카드의 줄바꿈 지시라 캡션에서는 글자로 나가면 안 된다
    #    (소리 쪽은 `tts_clean` 이 이미 벗긴다 · 같은 병의 세 번째 자리다).
    _pl = plain(m.get("parentLine") or "").replace("//", " ").strip()
    if _pl:
        say = _pl
    say_block = (f"오늘은 이렇게 말해 보세요.\n{say}" if say
                 else "오늘은 이렇게 말해 보세요.\n[카드의 «그래서 할 말» 을 그대로]")
    if not say:
        notes.append("⚠️  카드에 «그래서 할 말»(`research.steps[].hi`)이 없습니다 — "
                     "A18 은 그 말을 **글자 그대로** 요구합니다")

    # CTA(하나) + 출처
    tail_lines = ["저장해 두세요."]
    cite = _cite_line(r)
    if cite:
        tail_lines.append(cite)
    elif r:
        notes.append("⚠️  출처 줄(📎)을 `research.src` 에서 못 쪼갰습니다 — "
                     "「📎 저자, 저널, 연도」 한 줄을 손으로 적으세요 (A16)")

    tags, placeholder = hashtags_of(folder)
    tg = tags.split()
    # 🔴 고정 태그는 **편 날짜**가 고른다 (2026-09-29 · ADR-0531 D1 — 시리즈 개명).
    #    상수를 직접 읽으면 10-12 이후 편에 옛 이름이 붙고 A22 가 반려한다.
    _fixed = _cc._fixed_tag(folder) if hasattr(_cc, "_fixed_tag") else _cc._V6_TAG_FIXED
    if _fixed not in tg:
        tg = [_fixed] + [t for t in tg if t != "#리틀테일"]
    tg = tg[:_cc._V6_TAGS_N]
    if len(tg) < _cc._V6_TAGS_N or placeholder:
        notes.append(f"⚠️  해시태그를 편의 주제로 바꾸세요 — **{_cc._V6_TAGS_N}개** · "
                     f"«{_fixed}» 고정 + 주제·일반 {_cc._V6_TAGS_N - 1}개 (A22)")

    parts = [p for p in (hook_block, inner_block, res_block, say_block,
                         "\n".join(tail_lines), " ".join(tg)) if p]
    return "\n\n".join(parts) + "\n", notes


def build_v5(d, folder=None):
    """v5 캡션 — **훅 한 줄 + 간판 + 해시태그**. 2026-09-13 부터 이게 규격이다.

    🔴 규격의 출처는 문서가 아니라 «실제로 나간 글»이다. 사장님이 인스타에서 직접 바꿨고
       (2026-09-14 「캡션다는시스템이 바꼇을꺼야 확인해봐 앞으로 이걸 규칙으로 하는거거든」),
       Buffer 의 sent 게시물 다섯 편이 2026-09-13 12:39 부터 전부 이 형태였다.
       근거·판정은 `check-comment.py` 의 `check_caption_v5` 주석이 진다(사본을 안 만든다).

    v4 에서 빠진 셋 — 되살리지 않는다: 질문 한 줄(+부름표) · 팔로우 유도 · 제품 줄(cta.soft).
    """
    m = d.get("meta") or {}
    notes = []
    hook = _cc._flat_quote(m.get("coverQuote"))
    if not hook:
        # 커버 인용이 없는 편 — 제목 앞줄이 대개 그 말이다. 없으면 사람이 적는다.
        hook = plain(m.get("title")).split("\n")[0].strip().strip('"\u201c\u201d')
        notes.append("⚠️  `meta.coverQuote` 가 없어 제목 앞줄을 훅으로 깔았습니다 — "
                     "캡션 첫 줄은 **영상에서 그 사람이 한 말**이어야 합니다 (V3)")
    if not hook:
        return "", notes
    tags, placeholder = hashtags_of(folder)
    if placeholder:
        notes.append("⚠️  해시태그가 **기본 자리표시자**입니다 — 편의 주제로 바꾸세요 "
                     "(3~5개 · 한글 · 니치 5만~50만 · ADR-0014/0031)")
    # 🔴 간판 둘째 줄은 편 날짜가 고른다 — 2026-09-21 부터 배우 이름이 선다 (ADR-0442).
    #    🔴 **검사기와 «같은 함수»를 쓴다.** 여기서 문장을 따로 적으면 생성기와 검사기가
    #    각자의 정답을 갖게 되고, 그때 검사기는 자기 자신을 검사한다 — `_flat_quote` 주석이
    #    적어 둔 그 «헛도는 게이트»가 이 줄에서 그대로 재발한다.
    parts = [hook, "—\n" + "\n".join([_cc.V5_SIG1, _cc._sig2_allowed(folder or "")[0]]), tags]
    return "\n\n".join(parts) + "\n", notes


def build(d, folder=None):
    """(캡션, 알림 목록). 편 날짜가 고른다 — v6 → v5 → v4. 소급하지 않는다.

    🔴 생성기는 **날짜만** 본다. 검사기(`caption_is_v6`)는 «날짜 + 간판의 유무» 를 보는데,
       새로 뽑는 캡션에는 간판이 애초에 없으므로 둘의 판정이 같다. 검사기 쪽에 간판 조항이
       있는 이유는 **이미 간판을 달고 쓰인 옛 글**을 그 시대의 자로 재기 위해서다.
    """
    from datetime import date as _date
    _d = _cc._ep_date(folder or "")
    # 🔴 **v7 이야기형이 지금 정본이다** (2026-10-02 사장님 확정 · ADR-0604).
    #    소급하지 않는다 — 09-21~10-01 편은 그대로 v6 뼈대를 받는다(그 시대의 자다).
    if _d and _d >= _cc.CAPTION_V7S_SINCE:
        return build_v7_story(d, folder)
    if _d and _d >= _cc.CAPTION_V6_SINCE:
        return build_v6(d, folder)
    if _cc.caption_is_v5(folder or ""):
        return build_v5(d, folder)
    m = d.get("meta") or {}
    cta = d.get("cta") or {}
    notes = []

    q, sourced = question_of(folder, m)
    if not q:
        return "", notes
    if not sourced:
        notes.append("⚠️  `caption-question.json` 이 없어 `meta.ask` 를 깔았습니다 — "
                     "캡션이 질문 한 줄뿐이라 **그 줄이 곧 캡션**입니다. "
                     "`python3 scripts/mine-questions.py <편폴더>` 로 맘카페 실측 후보를 "
                     "뽑고 `--adopt <번호> --line \"<그 줄>\"` 로 근거를 남기세요 (ADR-0144 Q1)")

    tags, placeholder = hashtags_of(folder)
    if placeholder:
        notes.append("⚠️  해시태그가 **기본 자리표시자**입니다 — 편의 주제로 바꾸세요 "
                     "(3~5개 · 한글 · 니치 5만~50만 · ADR-0014/0031)")

    _ep = os.path.basename((folder or "").rstrip("/"))
    _fl = follow_for(_ep)
    _wwd = what_we_do_for(_ep)
    # 🔴 **부름표와 질문은 «한 줄»이다** (2026-09-02 사용자 확정 — 「질문을 다음 줄로
    #    넘기는 게 아니라 같은 줄에 있어야 해」). 인스타는 «더 보기» 위에 **두 줄**만
    #    보여준다 — 부름표가 한 줄을 통째로 먹으면 질문에 남는 자리가 한 줄뿐이고,
    #    질문이 길면 잘린 채 나간다. 붙이면 부름표가 «초대»로 읽히면서 질문이 온전히 산다.
    parts = [TALK_HEADER + " " + q, "—\n" + "\n".join([IDENTITY, _wwd, _fl])]
    # 🔴 North Star 착지는 `cta.soft` 를 **그대로** 깐다 — 문구의 정본은
    #    `check-storyboard.py` 의 `SOFT_HISTORY` 다(날짜로 갈린다 · ADR-0088).
    #    여기서 리터럴로 베끼면 사본이 둘이 되고 한쪽만 고치는 사고가 난다.
    if cta.get("soft"):
        parts.append(plain(cta["soft"]))
    parts.append(tags)
    return "\n\n".join(p for p in parts if p) + "\n", notes


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--stdout", action="store_true", help="파일로 쓰지 않고 출력만")
    ap.add_argument("--force", action="store_true",
                    help="이미 있는 caption.txt 를 **덮어쓴다** (기본은 안 덮는다)")
    # 🔴 기본값 `None` — 기본은 언제나 storyboard.meta.lang(없으면 ko)이고 이 플래그는
    #    덮어쓰기다(check-storyboard.py 와 같은 관용구).
    ap.add_argument("--lang", choices=["ko", "en"], default=None,
                    help="기본값은 storyboard.meta.lang (없으면 ko)")
    a = ap.parse_args()

    src = os.path.join(a.folder, "storyboard.json")
    if not os.path.exists(src):
        sys.exit(f"❌ storyboard.json 없음: {src}")
    try:
        d = json.load(open(src, encoding="utf-8"))
    except ValueError as e:
        sys.exit(f"❌ storyboard.json 파싱 실패: {e}")
    try:
        lang = _locale.resolve(d.get("meta"), a.lang)
    except ValueError as e:
        sys.exit(f"❌ {e}")

    caption, notes = build(d, a.folder)
    if not caption:
        sys.exit("❌ 착지 질문이 없습니다 — v4 캡션은 **질문 한 줄**이 전부입니다 "
                 "(ADR-0162). `python3 scripts/mine-questions.py <편폴더>` 로 후보를 뽑아 "
                 "`--adopt` 로 기록하거나, 대본에 `meta.ask` 를 넣으세요")

    if a.stdout:
        print("── caption.txt ──\n" + caption, end="")
        for n in notes:
            print(n)
        return

    # 🔴 **이미 있으면 덮지 않는다** (2026-08-24 사용자 지시 — «처음부터 그냥 생성하고
    #    나서 지워지지 않도록»). 2026-08-24 하루에 이 파일이 **다섯 번** 덮였다:
    #    `recompose-reel.sh` 가 매번 이 스크립트를 부르는데, 캡션은 애초에 «뼈대만 깔고
    #    사람이 채운다»라 덮으면 사람이 쓴 문안이 자리표시자로 되돌아간다.
    #    🔴 더 나쁜 사례: 사용자가 **Buffer 에서 고친 문안**을 파일이 이겨서 되밀어버렸다.
    #    파일이 «기계가 만든 것»이라고 가정한 게 틀렸다 — 이 파일의 주인은 사람이다.
    #    다시 뽑고 싶으면 `--force` 를 준다 (옛 판은 `_versions/` 에 남긴다).
    import shutil
    from datetime import datetime
    # 🔴 **`comment.txt` 는 더 이상 만들지 않는다** (ADR-0087 — 첫 댓글 폐지 · 머리 주석).
    #    en 축이 두 파일을 함께 쓰던 루프를 들고 있었는데, 폐지로 `comment` 자체가
    #    사라졌다 — 언어축이 이 루프에 걸던 것은 «몇 개 파일을 쓰나»가 아니라 아래
    #    en 알림 한 줄이라, 그 줄만 살려 옮긴다.
    dst = os.path.join(a.folder, "caption.txt")
    if os.path.exists(dst) and os.path.getsize(dst) > 0 and not a.force:
        print(f"· caption.txt 는 그대로 둡니다 — **사람이 쓰는 파일**입니다. "
              f"다시 뽑으려면 --force (옛 판은 _versions/ 에 남습니다)")
        return
    if os.path.exists(dst) and a.force:
        vd = os.path.join(a.folder, "_versions")
        os.makedirs(vd, exist_ok=True)
        shutil.copy2(dst, os.path.join(vd, f"caption.txt.{datetime.now():%Y%m%d-%H%M%S}.bak"))
    # BOM 없이 쓴다 — 인스타 붙여넣기에서 첫 글자가 깨진다
    with open(dst, "w", encoding="utf-8") as f:
        f.write(caption)
    lines = len([x for x in caption.splitlines() if x.strip()])
    print(f"✅ {dst} (캡션 {len(caption)}자 · {lines}줄)")
    for n in notes:
        print("   " + n)
    print("   👤 게시할 때 캡션 **첫 줄**이 «더 보기» 위에 오는지 확인 — 거기가 질문 자리다")
    # 🔴 이 골격의 고정 문구(부름표·서명·해시태그)는 아직 전부 한국어 리터럴이다 — en 편이면
    #    알린다. ko 는(지금 재고 전부) 이 줄이 아예 안 찍힌다 — 회귀 0.
    if lang == "en":
        print("   🌐 lang=en — 이 골격의 고정 문구(부름표 «[같이 이야기해요 💬]» · 서명 ·"
              " 해시태그)는 아직 한국어다. caption.txt 를 손으로 영어로 옮겨 쓴다")
    # 🔴 첫 댓글은 폐지됐다 (ADR-0087). 옛 편에 남아 있으면 알리되 지우지 않는다 —
    #    지우는 건 P8(되돌리기 비용) 이고, 그 파일의 주인도 사람이다.
    old = os.path.join(a.folder, "comment.txt")
    if os.path.exists(old) and os.path.getsize(old) > 0:
        print("   · comment.txt 가 있습니다 — 첫 댓글은 2026-08-27 에 폐지됐습니다 "
              "(ADR-0087). 옛 편이면 그대로 두세요")


if __name__ == "__main__":
    main()
