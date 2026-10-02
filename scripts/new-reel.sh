#!/usr/bin/env bash
# 릴스 한 편의 **뼈대**를 만든다 — 정본 칸이 다 박힌 채로.
#
# 사용법: ./scripts/new-reel.sh 2026-10-25-슬러그 "제목//두 줄"
#
# 🔴 **왜 생겼나** (2026-10-01 · 사장님 지적 여섯).
#    여섯 중 다섯의 뿌리가 하나였다 — **칸이 비면 «실패»가 아니라 «옛 기본값»이 된다.**
#    그리고 전수로 보니 더 나빴다: 이 레포에 **대본 뼈대를 만드는 자리가 아예 없었다.**
#    `make-storyboard.sh` 는 이름과 달리 **미리보기 렌더러**다(만드는 게 아니라 보여 준다).
#    그래서 모두가 «옛 편을 베껴» 시작했고, 베낀 편이 낡으면 그대로 옮았다.
#
# 🔴 결정적인 실측: `ctaSpec` 과 `coverImg` 는 **docs 0건 · 스킬 0건**이다.
#    `reel-frame.html` 주석에만 있다. 새 세션은 그 칸의 존재를 **배울 길이 없었다** —
#    「어떤 세션에서 시작해도 같은 시스템을 쓴다」가 여기서 끊겼다.
#
# 👉 그래서 이 스크립트가 정본(`brand/reel-defaults.json`)을 읽어 **박아 낸다.**
#    사람이 채울 칸은 `TODO` 로 남긴다 — 비워 두면 `check-storyboard` **S123** 이 막는다.
#    옛 편을 베끼는 길을 막지는 않는다. 다만 베끼면 S123 이 잡는다.
set -euo pipefail

SLUG="${1:?슬러그가 필요합니다 — 예: 2026-10-25-안아줘}"
TITLE="${2:-}"

case "$SLUG" in
  [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*) : ;;
  *) echo "❌ 슬러그는 YYYY-MM-DD-이름 꼴이어야 합니다 — 파이프라인 전체가 이 날짜를 식별자로 씁니다" >&2; exit 2 ;;
esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DIR="$ROOT/output/drafts/$SLUG"
[ -e "$DIR" ] && { echo "❌ 이미 있습니다: output/drafts/$SLUG" >&2; exit 2; }

mkdir -p "$DIR"
TITLE="$TITLE" python3 - "$ROOT" "$DIR" <<'PY'
import json, os, sys, importlib.util
root, out = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("_rd", os.path.join(root, "scripts", "_reel_defaults.py"))
rd = importlib.util.module_from_spec(spec); spec.loader.exec_module(rd)
if not rd.load():
    sys.exit("❌ brand/reel-defaults.json 이 없습니다 — 정본 없이는 뼈대를 못 냅니다")

meta = dict(rd.meta_defaults())
meta.update({
    "title": os.environ.get("TITLE") or "TODO 제목//두 줄",
    "coverTitle": "TODO 제목//두 줄",
    "coverQuote": "TODO 인용//두 줄",
    "ep": "TODO EP.n",
    # 🔴 커버 그림은 **편마다 다르다** — 정본에 둘 수 없다. 표정이 센 편이면 그
    #    클로즈업 컷 번호, 자리가 센 편이면 그 넓은 컷 번호. 비우면 첫 컷이 된다.
    "coverImg": "TODO 컷 번호",
    "coverImgWhy": "TODO 왜 그 컷이 제일 후킹한가",
    "format": "F2", "hook_type": "M", "speaker": "child", "casting": "엄마",
    "cast": "3d", "voiced": True, "landing": "resolved",
    # 🔴 **화면은 훅 박스 v2 다 — 비우면 말없이 옛 화면으로 떨어진다**
    #    (2026-10-02 · ADR-0607 · 0575 「빈 칸은 «실패»가 아니라 «옛 설계»가 된다」).
    #    실측: 이 뼈대에 `layout` 이 없어서 새 편 셋이 v1 로 떨어질 뻔했다. 아무것도
    #    실패하지 않고 **화면만 옛것**이 된다 — 커널이 말하는 그 사고다.
    "layout": "hookbox-v2",
    # 🔴 **띠 맨 윗줄** (S126): 「장소·장면 + 아이가 + 부모 말로 된 행동 + 할 때」 두 줄,
    #    한 줄 11자 이하, `==` 한 쌍. 0.0초에 «무슨 이야기인지»가 선다.
    "hook": "TODO 장소에서 아이가//==부모 말로 된 행동== 할 때",
    # 🔴 **그리드 썸네일 자리** (S127 · ms). v2 는 앞 커버가 없어서 안 정하면 인스타가
    #    아무 프레임이나 쓴다. 얼굴이 제일 큰 컷의 한가운데를 고른다.
    "thumbAt": "TODO 밀리초",
    "theme": "TODO", "place": "TODO", "topic": "TODO 부모의 상황 한 줄",
    "stage": "TODO 모든 컷이 일어나는 한 자리 — 소품 배치까지",
    "lighting": "TODO 컷마다 «어디가 환한가»",
    "props": "TODO",
    # S103 — 4주 뒤에 «어느 변수가 움직였나»를 묻기 위한 칸
    "label": "TODO 부모가 붙이는 이름표", "role": "save",
    "hypothesis": "TODO 이 편으로 확인할 것", "test_variable": "none",
    "insight": "TODO 착지 카드 한 줄(부모 목소리)",
    "payoff": 0,
    # 🔴 **속마음 골격(ADR-0570)은 연구 구간이 없다** — 그걸 말해 주지 않으면
    #    S59(「착지는 연구 구간이 겸한다」)와 S101(「선생님 컷은 **항상** 선다」)이
    #    뼈대를 그대로 막는다. 실측으로 확인했다: 이 두 칸이 없는 뼈대는 둘 다 걸린다.
    #    S101 의 면제 조건은 «연구를 뺐다»가 아니라 **«뺐고, 대신 한마디가 있다»**다
    #    (ADR-0474) — 부모가 가져갈 것이 0 이면 안 되기 때문이다. 그래서 둘을 같이 낸다.
    "noResearch": "1번 속마음 · 대사 2~3번 · 4~6줄 골격(ADR-0570)이라 연구 보드가 없다.",
    "parentLine": "TODO 커튼 위 엄마 한마디//두 줄",
})
cta = dict(rd.cta_defaults())
cta.update({"img": "TODO cutN.png", "variant": "TODO R1~R4"})

sb = {"meta": meta,
      # 🔴 1번 속마음 · 대사 2~3번 · 4~6줄 (ADR-0570)
      "cuts": [{"n": 1, "kind": "scene", "seg": "H", "shot": "close",
                "vo": ["TODO 첫 줄 — 여기서 스크롤이 멈춘다"],
                "emotion": "전개",
                "cam": {"move": "dolly-in", "angle": "eye",
                        "note": "속마음 컷 — 얼굴로 천천히 다가간다"},
                "light": "TODO 20자 안",
                "motion": "TODO 큰 몸 동작",
                "scene": "TODO 이 화면에 사람은 N명이다 …",
                "face": {"밀리": "TODO 감정별 끝 얼굴 + 입은 닫힌 채"}}],
      "cta": cta}
with open(os.path.join(out, "storyboard.json"), "w", encoding="utf-8") as f:
    f.write(json.dumps(sb, ensure_ascii=False, indent=2) + "\n")
PY

echo "✅ output/drafts/$SLUG/storyboard.json — 정본 칸이 박힌 뼈대"
echo "   📌 TODO 를 채우세요. 안 채우면 check-storyboard 가 막습니다"
echo "   👤 다음: python3 scripts/check-storyboard.py output/drafts/$SLUG"
