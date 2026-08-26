#!/usr/bin/env python3
"""부모 노트 01 → slides.json (PDF·PNG 용 9장).

왜 스크립트인가 (2026-08-25 · ADR-0058 이행):
    ADR-0058 은 「15문장은 세 편 카드뉴스의 `items[]` 가 진실이다」라고 적어놨는데,
    정작 **PDF 쪽 `slides.json` 은 손으로 적힌 정적 파일이었다.** 웹 아티팩트만
    `build-note-artifact.py` 로 굽고 있었다. 그래서 두 판이 갈렸다 —

      · 웹은 said → why → alt **세 칸**을 싣고, PDF 는 alt **한 칸**만 실었다.
        부모가 PDF 를 여는 이유(«내가 방금 한 말이 왜 문제였나»)가 PDF 에만 없었다.
      · 웹은 합니다체, PDF 는 해요체로 어투가 갈렸다 (절대룰 1).

    이제 둘 다 같은 원본에서 굽는다. 문장이 바뀌면 두 명령만 다시 돌리면 된다.

      ./scripts/build-note-slides.py     →  output/drafts/2026-08-24-부모노트01/slides.json
      ./scripts/build-note-artifact.py   →  output/drafts/2026-08-24-부모노트01/note.html

그림 (2026-08-25 신설):
    논문 도판은 못 가져오지만 **수치에는 저작권이 없다.** 그래서 값만 옮겨 다시 그린다.
    🔴 수치가 없는 그림(논문이 말로만 서술한 것)에는 **눈금을 그리지 않는다.**
       눈금은 «쟀다»는 뜻이라, 없는 측정을 지어낸 것이 된다 (절대룰 7).
    인용문·수치의 출처는 전부 docs/EXTERNAL-FACTS.md 2026-08-24 행이고 원문 직접 확인이다.
"""
import io
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "output/drafts/2026-08-24-부모노트01/slides.json")
CARDS = {
    "anger": "2026-08-23-화났을때하는말5",
    "cry":   "2026-08-23-울때하는말5",
    "fit":   "2026-08-23-떼쓸때하는말5",
}

# 브랜드 토큰의 실측값 — SVG 안에서는 var() 가 안 먹는 렌더러가 있어 리터럴로 박는다.
INK9, INK7, INK5, CORAL = "#3B332B", "#5F5349", "#8A7F75", "#EC7051"


def rows(key):
    """카드뉴스 원본의 said/why/alt 를 그대로 떠 온다. 손으로 옮기지 않는다."""
    p = os.path.join(ROOT, "output/drafts", CARDS[key], "slides.json")
    with io.open(p, encoding="utf-8") as fh:
        top = next(s for s in json.load(fh) if s.get("type") == "top5")
    out = []
    for it in top["items"]:
        out.append({k: strip(it[k]) for k in ("said", "why", "alt")})
    return out


def strip(t):
    """카드뉴스 인라인 표기(==형광==·[[코랄]]·**파랑**)는 이 문서에서 안 쓴다."""
    for a in ("==", "[[", "]]", "**"):
        t = t.replace(a, "")
    return t


# ─────────────────────────────────────────────────────────────────────────
# 그림 1 — 떼가 얼마나 긴가 (측정값 · 눈금 있음)
#   출처: Potegal 2003 — "Modal tantrum durations were 0.5 to 1 minute;
#         75% of the tantrums lasted 5 minutes or less."
#   그리는 값은 이 두 개뿐이다. 분포 «모양»은 논문에 없으므로 곡선을 그리지 않는다.
# ─────────────────────────────────────────────────────────────────────────
def fig_duration():
    x0, x1 = 62.0, 742.0           # 0분 → 10분
    per = (x1 - x0) / 10.0         # 1분당 픽셀
    def X(m):
        return x0 + per * m
    bt, bh = 74, 46                # 막대 위치·높이
    return f"""<svg viewBox="0 0 780 196" xmlns="http://www.w3.org/2000/svg" role="img"
     aria-label="떼 지속시간: 가장 흔한 길이 30초~1분, 75%가 5분 이내">
  <rect x="{X(0):.0f}" y="{bt}" width="{X(5)-X(0):.0f}" height="{bh}"
        fill="{CORAL}" opacity=".17" rx="4"/>
  <rect x="{X(5):.0f}" y="{bt}" width="{X(10)-X(5):.0f}" height="{bh}"
        fill="{INK9}" opacity=".06" rx="4"/>
  <rect x="{X(0.5):.1f}" y="{bt}" width="{X(1)-X(0.5):.1f}" height="{bh}" fill="{CORAL}"/>

  <text x="{X(2.5):.0f}" y="{bt+29}" text-anchor="middle" font-size="21" font-weight="700"
        fill="{CORAL}">75% 가 여기까지</text>

  <path d="M {X(0.75):.1f} {bt-8} L {X(0.75):.1f} 40 L {X(1.9):.0f} 40"
        stroke="{CORAL}" stroke-width="1.6" fill="none"/>
  <text x="{X(2.1):.0f}" y="46" font-size="21" font-weight="700" fill="{INK9}"
        >가장 흔한 길이 · 30초~1분</text>

  <line x1="{x0}" y1="{bt+bh+13}" x2="{x1}" y2="{bt+bh+13}"
        stroke="{INK9}" stroke-opacity=".28" stroke-width="1.4"/>
  {"".join(f'<line x1="{X(m):.1f}" y1="{bt+bh+13}" x2="{X(m):.1f}" y2="{bt+bh+21}" stroke="{INK9}" stroke-opacity=".28" stroke-width="1.4"/>' for m in (0, 1, 5, 10))}
  {"".join(f'<text x="{X(m):.1f}" y="{bt+bh+45}" text-anchor="middle" font-size="19" fill="{INK5}">{lab}</text>' for m, lab in ((0, "0"), (1, "1분"), (5, "5분"), (10, "10분")))}
</svg>"""


# ─────────────────────────────────────────────────────────────────────────
# 그림 2 — 떼가 어떤 순서로 가나 (논문 서술 · 🔴 세로축 눈금 없음)
#   출처: Potegal 2003 — "Anger rises quickly, has its peak at or near the
#         beginning of the tantrum, and declines thereafter. Crying and
#         comfort-seeking ... slowly increase in probability across the tantrum."
#   논문에 수치가 없다. 그래서 세로축에 눈금을 안 그리고, 캡션에도 그렇게 적는다.
# ─────────────────────────────────────────────────────────────────────────
def fig_shape():
    return f"""<svg viewBox="0 0 780 214" xmlns="http://www.w3.org/2000/svg" role="img"
     aria-label="떼의 시간 구조: 화는 시작에서 정점 뒤 하강, 울음과 안아달라기는 뒤로 갈수록 증가">
  <line x1="62" y1="26" x2="104" y2="26" stroke="{CORAL}" stroke-width="3.4"
        stroke-linecap="round"/>
  <text x="114" y="32" font-size="20" font-weight="700" fill="{CORAL}">화</text>
  <line x1="168" y1="26" x2="210" y2="26" stroke="{INK7}" stroke-width="3.4"
        stroke-linecap="round" stroke-dasharray="9 7"/>
  <text x="220" y="32" font-size="20" font-weight="700" fill="{INK7}">울음 · 안아달라기</text>

  <path d="M 62 152 C 78 150 92 78 128 70 C 176 60 236 98 320 124
           C 424 154 560 161 742 163" stroke="{CORAL}" stroke-width="3.4" fill="none"
        stroke-linecap="round"/>
  <path d="M 62 169 C 190 168 300 162 402 148 C 520 131 620 106 742 84"
        stroke="{INK7}" stroke-width="3.4" fill="none" stroke-linecap="round"
        stroke-dasharray="9 7"/>

  <circle cx="128" cy="70" r="5.5" fill="{CORAL}"/>
  <text x="142" y="60" font-size="20" font-weight="700" fill="{CORAL}">정점</text>

  <line x1="62" y1="180" x2="742" y2="180" stroke="{INK9}" stroke-opacity=".28"
        stroke-width="1.4"/>
  <text x="62" y="204" font-size="19" fill="{INK5}">떼의 시작</text>
  <text x="742" y="204" text-anchor="end" font-size="19" fill="{INK5}">떼의 끝</text>
</svg>"""


# ─────────────────────────────────────────────────────────────────────────
# 그림 3 — 감정 코칭 다섯 요소 ⓐ~ⓔ 가 이 노트의 세 단계로 접힌 자리
#   출처: Gottman, Katz & Hooven 1996, p.244 의 다섯 요소 원문 (EXTERNAL-FACTS 확인)
#   수치가 없는 구조도다. ⓑ 는 선을 안 긋는다 — 우리가 안 썼기 때문이고, 그걸 밝힌다.
# ─────────────────────────────────────────────────────────────────────────
# 다섯 요소 — PDF 는 그림 3 으로, 웹은 목록으로 같은 값을 쓴다.
# 끝의 숫자는 «이 노트의 몇 단계가 됐나»이고 0 은 «안 썼다» 다.
FIVE = [
    ("ⓐ", "자기와 아이 안의 옅은 감정까지 알아차리기", 1),
    ("ⓑ", "아이의 부정적 감정을 가까워질 기회로 보기", 0),
    ("ⓒ", "아이의 감정을 인정하기", 2),
    ("ⓓ", "아이가 감정에 말로 이름 붙이게 돕기", 2),
    ("ⓔ", "아이와 함께 문제 풀고 행동의 한계 정하기", 3),
]
# 🔴 단계 이름 앞에 «나 · 아이 · 선» 을 박는다 — 03장 제목이 그 세 낱말이라,
#    그림이 제목과 같은 말을 하지 않으면 제목이 어디서 왔는지 알 수 없다.
STEP_BOX = {1: ("①", "나 · 내 화를\n아이 탓으로 안 해요"),
            2: ("②", "아이 · 인정하고\n이름을 붙이게 도와요"),
            3: ("③", "선 · 받아주되\n행동의 선은 둬요")}


def fig_map():
    els = FIVE
    steps = STEP_BOX
    # 🔴 이 그림은 판에서 가장 키가 큰 요소다. 03장이 두 번 넘쳤고 그때마다
    #    아래의 «한계»가 잘렸다 — 한계가 잘리는 건 이 문서에서 제일 나쁜 잘림이다.
    top, gap, lw = 40, 56, 452       # 왼쪽 칸 폭
    sy = {1: top, 2: top + gap + 31, 3: top + gap * 4}
    parts = [f'<text x="0" y="22" font-size="19" font-weight="700" fill="{INK5}"'
             f'>감정 코칭 다섯 요소 (Gottman 1996, p.244)</text>',
             f'<text x="{lw+96}" y="22" font-size="19" font-weight="700" fill="{CORAL}"'
             f'>이 노트의 세 단계</text>']
    for i, (mark, label, step) in enumerate(els):
        y = top + gap * i
        dim = ' opacity=".42"' if step == 0 else ""
        parts.append(f'<text x="0" y="{y+26}" font-size="26" font-weight="700" '
                     f'fill="{CORAL}"{dim}>{mark}</text>')
        parts.append(f'<text x="38" y="{y+25}" font-size="21" fill="{INK9}"{dim}>{label}</text>')
        if step:
            ty = sy[step] + 30
            parts.append(f'<path d="M {lw} {y+19} C {lw+42} {y+19} {lw+52} {ty} '
                         f'{lw+92} {ty}" stroke="{CORAL}" stroke-opacity=".55" '
                         f'stroke-width="2" fill="none"/>')
    for step, (mark, label) in steps.items():
        y = sy[step]
        h = 92 if step == 2 else 60
        parts.append(f'<rect x="{lw+96}" y="{y}" width="232" height="{h}" rx="10" '
                     f'fill="{CORAL}" opacity=".10"/>')
        parts.append(f'<text x="{lw+114}" y="{y+34}" font-size="25" font-weight="700" '
                     f'fill="{CORAL}">{mark}</text>')
        for j, ln in enumerate(label.split("\n")):
            parts.append(f'<text x="{lw+144}" y="{y+30+j*25}" font-size="19" '
                         f'fill="{INK9}">{ln}</text>')
    body = "\n  ".join(parts)
    return (f'<svg viewBox="0 0 780 {top+gap*4+70}" xmlns="http://www.w3.org/2000/svg" '
            f'role="img" aria-label="감정 코칭 다섯 요소가 이 노트의 세 단계로 접힌 자리">\n'
            f'  {body}\n</svg>')


Q_DUR = {
    "en": "Modal tantrum durations were 0.5 to 1 minute; 75% of the tantrums "
          "lasted 5 minutes or less.",
    "ko": "가장 흔한 떼의 길이는 30초~1분이었고, 75%는 5분 이내에 끝났어요.",
    "src": "Potegal, Kosorok & Davidson (2003). J Dev Behav Pediatr 24(3), 148–154 · "
           "부모 서술 335명 · 18~60개월",
}
Q_SHAPE = {
    "en": "Anger rises quickly, has its peak at or near the beginning of the tantrum, "
          "and declines thereafter. Crying and comfort-seeking, components of Distress, "
          "slowly increase in probability across the tantrum.",
    "ko": "화는 빠르게 올라 시작 지점에서 정점을 찍고 그 뒤로 내려가요. 울음과 안아달라는 "
          "요구는 떼가 진행될수록 천천히 늘어나요.",
    "src": "Potegal, Kosorok & Davidson (2003). J Dev Behav Pediatr 24(3), 148–154",
}
Q_FIVE = {
    "en": "parents (a) said that they were aware of low intensity emotions in themselves "
          "and in their children; (b) viewed the child's negative emotion as an opportunity "
          "for intimacy or teaching; (c) validated their child's emotion; (d) assisted the "
          "child in verbally labeling the child's emotions; and (e) problem solved with the "
          "child, setting behavioral limits, and discussing goals and strategies",
    # 🔴 우리말은 그림 3 의 라벨이 이미 다섯 줄로 다 옮겨놨다. 여기서 또 풀면
    #    같은 말이 한 장에 두 번 나오고, 실측으로 03장이 넘쳐 한계·꼬리가 잘렸다.
    "ko": "다섯 요소의 우리말은 위 그림에 그대로 옮겨놨어요.",
    "src": "Gottman, Katz & Hooven (1996). Journal of Family Psychology 10(3), p.244 · "
           "56가족 · 아이 5세에 시작해 8세에 종료",
}

STEPS = [
    {"no": "04", "key": "anger", "kicker": "1단계 «나» · 다섯 요소 중 ⓐ",
     "title": "내가 화났다는 걸\n[[아이 탓으로 말하지 않아요]]",
     "lead": ["「너 때문에 화나잖아」와 「엄마가 지금 화가 났어」는 같은 상황인데 주어가 "
              "달라요. 앞은 아이가 내 감정을 만들었다고 말하고, 뒤는 내 감정을 내가 "
              "설명해요. 아이는 두 문장에서 서로 다른 걸 들어요."],
     "foot": "화가 났다고 말하는 것과 화를 내는 것은 달라요. 앞은 정보를 주는 것이고 "
             "뒤는 행동이에요."},
    {"no": "05", "key": "cry", "kicker": "2단계 «아이» · 다섯 요소 중 ⓒ·ⓓ",
     "title": "감정을 인정하고,\n[[이름을 붙이게 도와요]]",
     "lead": ["아이가 울 때 부모가 가장 자주 하는 일은 울음을 빨리 멈추게 하는 거예요. "
              "「울지 마」도, 「괜찮아, 별일 아니야」도, 「울어도 소용없어」도 목적이 같아요. "
              "ⓒ·ⓓ 는 그 반대를 말해요. 「많이 속상했구나」 한 문장에 인정과 이름 붙이기가 "
              "같이 들어 있어요."],
     "foot": "감정을 인정하는 것과 행동을 허락하는 것은 달라요."},
    {"no": "06", "key": "fit", "kicker": "3단계 «선» · 다섯 요소 중 ⓔ",
     "title": "감정은 받아주되,\n[[행동의 선은 그대로 둬요]]",
     "lead": ["2단계만 하면 「그럼 다 받아주라는 거냐」는 질문이 남아요. ⓔ 가 그 답이에요. "
              "아이와 함께 문제를 푸는 것과 행동의 한계를 정하는 것이 같은 항목 안에 들어 "
              "있어요. 그래서 이 단계의 문장은 두 부분이에요. 앞이 마음을 받고 뒤가 선을 "
              "유지해요."],
     "foot": "이유를 설명하는 건 가라앉은 뒤가 나아요. 02장에서 본 순서 때문이에요."},
]

SITUATION = {"anger": "아이한테 화가 났을 때",
             "cry": "아이가 울 때",
             "fit": "아이가 떼를 쓸 때"}
RULE = {"anger": "다섯 요소 중 ⓐ · 부모가 자기 감정을 알아차리기",
        "cry": "ⓒ 인정하기 + ⓓ 말로 이름 붙이도록 돕기",
        "fit": "ⓔ 함께 문제 풀기 + 행동의 한계 정하기"}
STEPMARK = {"anger": "①", "cry": "②", "fit": "③"}


def build():
    slides = [
        {"type": "paper", "cover": True, "bg": "cream",
         # 🔴 옛 제목은 「아이가 무너질 때 하는 말」이었다. 한국어에서 이 문장은
         #    **아이가** 하는 말로 읽힌다 — 주어가 내용과 반대다. 그리고 「무너질 때」는
         #    울다·화내다·떼쓰다 중 무엇인지 안 알려준다. 상황을 이름으로 부르고
         #    말하는 사람을 제목에 박는다.
         "kicker": "Little Tale · 부모 노트 [[01]]",
         "title": "울 때 · 화날 때 · 떼쓸 때\n[[부모가 하는 말 15개]]",
         "lead": ["부모가 자주 쓰는 말 15개를 골라, 그 말이 아이에게 어떻게 들리는지 "
                  "한 줄씩 적었어요.",
                  "그리고 같은 상황에서 [[대신 할 말]]을 하나씩 짝지어놨어요. 근거는 "
                  "연구 두 편이에요."],
         "foot": "4~8세 아이를 키우는 부모님께"},

        {"type": "paper", "bg": "cream", "no": "01", "kicker": "먼저 알아야 할 것",
         "title": "떼는 생각보다\n[[짧게 끝나요]]",
         "lead": ["아이가 떼를 부리기 시작하면 이게 언제 끝나나 싶은데, 부모 335명을 "
                  "연구해보니 대부분 짧았어요. 가장 흔한 길이는 30초에서 1분 사이였고, "
                  "넷 중 셋은 5분 안에 끝났어요."],
         "fig": {"no": "그림 1", "svg": fig_duration(),
                 "cap": "떼 하나가 이어진 시간. 두 값(가장 흔한 길이 · 5분 지점의 75%)만 "
                        "옮겨 그렸어요. Potegal 외 (2003)."},
         "quote": Q_DUR,
         "foot": "그리고 첫 30초에 바닥에 드러누운 떼는 오히려 더 짧게 끝나는 편이었어요."},

        {"type": "paper", "bg": "cream", "no": "02", "kicker": "먼저 알아야 할 것",
         "title": "떼는 갈수록\n[[심해지지 않아요]]",
         "lead": ["떼가 길어지면 점점 심해진다고 느끼기 쉬운데, 같은 연구는 반대를 봤어요. "
                  "아이의 화는 시작하고 얼마 안 돼 가장 세고, 그 뒤로는 내려가요.",
                  "뒤에 오는 건 화가 아니라 울음과 안아달라는 요구예요. 소리가 계속 커도 "
                  "제일 센 구간은 이미 지나간 거예요."],
         "fig": {"no": "그림 2", "svg": fig_shape(),
                 "cap": "떼 안에서 화와 울음이 놓이는 순서. **논문이 말로 서술한 순서를 "
                        "옮긴 것이고 측정된 곡선이 아니에요.** 그래서 세로축에 눈금을 "
                        "안 그렸어요. Potegal 외 (2003)."},
         "quote": Q_SHAPE,
         "foot": "그래서 한창일 때 이유를 설명하면 잘 안 들려요. 그 자리는 3단계에 있어요."},

        # 🔴 옛 제목은 「세 단계는 어디서 왔나요」였다. 독자는 그 세 단계가 «무엇인지»
        #    아직 모르는데 출처부터 들었다 — 출처는 쓴 사람 관심사지 읽는 사람 관심사가
        #    아니다. 제목이 세 단계를 세 낱말로 말하고, 근거는 그다음에 온다.
        {"type": "paper", "bg": "cream", "no": "03", "kicker": "말을 바꾸는 순서",
         "title": "먼저 나, 그다음 아이,\n[[마지막이 선이에요]]",
         "lead": ["이 노트가 말을 바꾸는 순서예요. ① 내 화를 아이 탓으로 말하지 않고, "
                  "② 아이 감정에 이름을 붙여주고, ③ 그다음에 행동의 선을 지켜요. 셋으로 "
                  "압축하였지만 실제로는 연구가 다섯 요소를 나열한 순서 그대로를 "
                  "지키고 있어요."],
         "fig": {"no": "그림 3", "svg": fig_map(),
                 "cap": "다섯 요소와 이 노트의 세 단계가 이어지는 자리. ⓑ 에는 선이 없어요. "
                        "태도에 대한 항목이라 「무슨 말을 할까」로 옮기기 어려워서 "
                        "넷만 썼어요. Gottman 외 (1996), p.244."},
         "quote": Q_FIVE,
         # 🔴 꼬리를 안 단다. «다음 세 장이 각 단계예요» 는 내용이 아니라 예고였고,
         #    그 91px 때문에 한계가 판 밖으로 밀렸다. 한계가 꼬리보다 먼저다.
         },
    ]

    for st in STEPS:
        slides.append({
            "type": "paper", "bg": "cream", "no": st["no"], "kicker": st["kicker"],
            "title": st["title"], "lead": st["lead"],
            "swapL": "자주 하는 말", "swapR": "대신 이렇게",
            "swap": rows(st["key"]),
            "foot": st["foot"],
        })

    slides.append({
        "type": "sheet", "bg": "cream",
        "kicker": "냉장고에 붙여두는 한 장",
        "title": "세 단계와 15문장\n[[요약]]",
        "groups": [{"step": STEPMARK[k], "name": n, "rule": RULE[k],
                    "lines": [r["alt"] for r in rows(k)]}
                   for k, n in (("anger", "내가 화났다는 걸 아이 탓으로 말하지 않아요"),
                                ("cry", "감정을 인정하고, 이름을 붙이게 도와요"),
                                ("fit", "감정은 받아주되, 행동의 선은 그대로 둬요"))],
        "foot": "왜 그 말이 문제인지와 한계는 앞의 01~06장에 있어요.",
    })

    slides.append({
        "type": "paper", "bg": "cream", "no": "07", "kicker": "직접 확인하실 수 있게",
        "title": "이 노트가 쓴 연구",
        "lead": [
            "**Gottman, J. M., Katz, L. F., & Hooven, C. (1996).** Parental Meta-Emotion "
            "Philosophy and the Emotional Life of Families: Theoretical Models and "
            "Preliminary Data. Journal of Family Psychology, 10(3), 243–268.\n"
            "표본 56가족 · 아이가 5세일 때 시작해 8세에 종료 · 추적 시점 평균 96.9개월"
            "(82~110개월) · 다섯 요소 원문은 p.244",
            "**Potegal, M., Kosorok, M. R., & Davidson, R. J. (2003).** Temper tantrums in "
            "young children: 2. Tantrum duration and temporal organization. Journal of "
            "Developmental and Behavioral Pediatrics, 24(3), 148–154.\n"
            "부모 서술 335명 · 18~60개월 · 그림 1과 그림 2가 여기서 나왔어요",
        ],
        "close": {
            "follow": "아이에게 할 말을 이렇게 한 장씩 정리해서 올려요.\n"
                      "[[팔로우하고 다음 편 받아보세요.]]",
            "soft": "아이가 직접 만드는 동화책, 곧 나와요. 프로필 링크에서 먼저 알려드려요.",
        },
        "foot": "인용한 문장은 모두 논문 원문에서 그대로 옮겼고, 쪽수를 같이 적었어요.",
    })
    return slides


if __name__ == "__main__":
    data = build()
    with io.open(OUT, "w", encoding="utf-8") as fh:
        json.dump(data, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    n_swap = sum(len(s.get("swap", [])) for s in data)
    n_fig = sum(1 for s in data if s.get("fig"))
    print(f"✅ {os.path.relpath(OUT, ROOT)} — {len(data)}장 · 그림 {n_fig} · "
          f"대조 {n_swap}행 (원본 3편에서 떠 옴)")
