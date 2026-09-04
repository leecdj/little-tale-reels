#!/usr/bin/env bash
# build-brief.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 컴파일러의 «죽는 자리»를 여기서 못박는다. 조용히 기본값으로 떨어지는 오타는
#    화면을 틀리게 만들고 아무 게이트도 안 잡는다 (CLAUDE.md §9).
#
# 🔴 붙박이는 **계약(E1~E22)을 통과하는 온전한 편**이어야 한다. build-brief 는
#    check-brief 를 먼저 돌리고 실패하면 굽지 않으므로(ADR-0255 D2), 최소 붙박이로는
#    컴파일러 자체를 시험할 수가 없다.
#    🔴 2026-09-04 에 이 붙박이가 **E18·E21·E22 로 통째로 빨개졌다** — 첫 판이 정확히
#    ADR-0289 가 반려하기로 한 꼴(사진 없는 표지 · 한 칸에 「1위 · 69%」 · 콜럼명
#    「앞으로 오르는 폭」)로 쓰여 있었다. 붙박이는 «지금 옳은 편»이라 규칙이 바뀌면 같이
#    옮긴다. 안 옮기면 컴파일러 시험 넷이 전부 계약 실패에 가려 아무것도 안 잰다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}
nt() { # nt <설명> <실제> <없어야 할 패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — '$3' 가 있으면 안 된다"; FAIL=1
  else echo "  ✓ $1"; fi
}

# 🔴 붙박이마다 **자기 drafts 폴더**를 준다. E12(훅 3연속)는 «같은 drafts 안의 앞선
#    편»을 읽으므로, 한 폴더에 나란히 두면 시험끼리 서로의 «최근 2편»이 되어
#    세 번째 시험이 저 혼자 반려된다(2026-09-04 실측 — 처음 둘만 통과했다).
mk() { # mk <이름> [axis 값] — 계약을 통과하는 8장 편을 만들고 그 폴더를 찍는다
  python3 - "$TMP/$1/$1" "$1" "${2-}" <<'PY'
import json, os, sys
d, slug, axis = sys.argv[1], sys.argv[2], sys.argv[3]
os.makedirs(d, exist_ok=True)
beats = {"t": "beats", "fact": "F-0001", "kicker": "같은 보고서, 다른 두 표",
         "title": "지금 필요한 힘과\n[[앞으로 크는 힘]]은 달라요",
         # 🔴 콜럼명은 «순증»이지 «증가량»이 아니다 (E22) — 한 칸엔 값 하나다 (E21)
         "colL": "지금 순위", "colR": "더 중요해진다는 답",
         "rows": [{"label": "분석적 사고", "old": "1위", "new": "55"}],
         "foot": "※ 재는 단위가 서로 달라요."}
if axis:
    beats["axis"] = axis
paper = lambda k, ti: {
    "t": "paper", "fact": "F-0001", "kicker": k, "title": ti,
    "lead": ["기업 10곳 중 7곳이 꼭 필요하다고 답했어요."],
    "limit": "이 조사가 말하지 않은 것 — 아이 교육을 시험한 게 아니에요."}
json.dump({
  "slug": slug, "track": "brief", "byline": "작가 주은 · 전 AI 컨설턴트",
  "facts": ["F-0001"], "meta": {"runhead": "Little Tale · AI 시대 교육"},
  "slides": [
    # 🔴 표지는 사진 판이고 밀리는 안 선다 (E18 · ADR-0289 D1)
    {"t": "cover", "hook_type": "N", "fact": "F-0001",
     "title": "학교가 보는 자리가\n[[옮겨]] 가고 있어요",
     "sub": "세계경제포럼이 2025년에 기업들에게 물어본 결과예요.",
     "photo": {"img": "/assets/evidence/x.jpg",
               "rights": "우리가 생성한 이미지 — 제3자 권리 없음"},
     "guide": False,
     "notes": [{"text": "기술 다음이\n좀 뜻밖이에요", "right": 96, "top": 430,
                "arrow": "dl", "tilt": "r"}]},
    {"t": "alarm", "kicker": "지금 흔들리는 전제",
     "title": "AI 시대니까\n[[코딩부터]] 시켜야 하나 싶었죠",
     "lead": ["우리도 정답을 빨리 맞히는 힘으로 자랐으니까요."]},
    paper("2030년까지", "기술 셋 바로 뒤는\n[[사람 쪽]] 역량이었어요"),
    paper("그럼 지금은요", "지금 1위는\n여전히 [[분석적 사고]]예요"),
    beats,
    {"t": "bridge", "kicker": "어른을 잰 조사인데, 왜 여섯 살이냐면요",
     "title": "[[호기심]]은 여섯 살이\n이미 쓰는 힘이에요",
     "lead": ["적힌 건 자격증이 아니라 나이를 안 타는 태도예요."], "guide": False},
    {"t": "today", "kicker": "오늘 저녁", "title": "답을 아는 순간,\n[[한 번만]] 되물어요",
     "line": "“그러게, 왜 그럴까?”",
     "how": ["답을 알아도 아이 생각부터 물어보기", "엉뚱한 대답도 그대로 들어주기"]},
    {"t": "cta", "title": "[[AI 시대]]에 자랄 우리 아이,\n집에서 할 수 있는 걸 모아요"},
  ]}, open(f"{d}/brief.json", "w", encoding="utf-8"), ensure_ascii=False, indent=2)
print(d)
PY
}

echo "── axis 기본값(change): 화살표가 선다"
d="$(mk 기본)"
out=$(python3 scripts/build-brief.py "$d/brief.json" 2>&1); code=$?
t "종료 코드 0" "$code" "^0$"
nt "slides.json 에 axis 를 안 심는다" "$(cat "$d/slides.json" 2>/dev/null)" '"axis"'

echo "── axis: compare — 화살표를 뺀다"
# 🔴 두 칸이 서로 다른 자로 잰 값일 때. 화살표를 세우면 원장에 없는 변화를 지어낸다
#    (파일럿의 `34→68시간` 이 그 사고였다 · docs/BRIEF.md §9-2).
d="$(mk 비교 compare)"
python3 scripts/build-brief.py "$d/brief.json" >/dev/null 2>&1
t "compare 가 slides.json 까지 간다" "$(cat "$d/slides.json" 2>/dev/null)" '"axis": "compare"'

echo "── 모르는 axis 는 조용히 기본값으로 안 떨어진다"
d="$(mk 오타 comapre)"
out=$(python3 scripts/build-brief.py "$d/brief.json" 2>&1); code=$?
t  "종료 코드가 0이 아니다"        "$code" "^[1-9]"
t  "몇 장인지 알려준다"            "$out"  "5장"
t  "받은 값을 그대로 보여준다"     "$out"  "comapre"
t  "쓸 수 있는 값을 알려준다"      "$out"  "change.*compare|compare.*change"
nt "틀린 입력으로 굽지 않는다"     "$([ -f "$d/slides.json" ] && echo yes)" "yes"

[ "$FAIL" = 0 ] && echo "전부 통과" || echo "실패 있음"
exit "$FAIL"
