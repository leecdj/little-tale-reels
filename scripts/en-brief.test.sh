#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

EN="$TMP/output/en/2026-01-01-테스트편"; mkdir -p "$EN/scenes"
: > "$EN/scenes/cut0.png"
python3 - "$EN" <<'PY'
import json, sys
json.dump({"meta": {"lang": "en", "format": "F3", "speaker": "parent", "voiced": True},
           "cuts": [{"n": 0, "kind": "scene", "seg": "H", "sec": 4.0, "vo": ["", ""],
                     "voSec": [1.13, 2.87], "img": "cut0.png"},
                    {"n": 1, "kind": "rcard", "seg": "B", "sec": 3.0, "vo": [""]}],
           "cta": {"sec": 5, "img": "cta.png"}},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
json.dump({"ko_folder": "output/drafts/2026-01-01-테스트편"},
          open(sys.argv[1] + "/source.json", "w", encoding="utf-8"), ensure_ascii=False)
PY

echo "▶ en-brief.py"
OUT="$(python3 scripts/en-brief.py "$EN" 2>&1)"
B="$EN/brief.skeleton.json"
j() { python3 -c "import json;b=json.load(open('$B'));print($1)"; }

t "파일이 생긴다"        "$([ -f "$B" ] && echo ok)"                  "^ok$"
t "언어가 en"           "$(j "b['lang']")"                           "^en$"
t "컷 수가 같다"         "$(j "len(b['cuts'])")"                      "^2$"
t "줄마다 초 예산"       "$(j "b['cuts'][0]['lines'][1]['sec_budget']")" "^2\.87$"
t "voSec 없으면 균등분할" "$(j "b['cuts'][1]['lines'][0]['sec_budget']")" "^3\.0$"
t "장면 그림 경로"       "$(j "b['cuts'][0]['scene_png']")"            "scenes/cut0.png"
# 🔴 클립 5초 상한 — 이걸 브리프가 안 들면 작가가 5초 넘는 줄을 쓴다 (설계 §2-3)
t "장면 컷에 5초 상한"    "$(j "b['cuts'][0]['clip_sec_max']")"         "^5\.0$"
t "연구 카드엔 클립 상한 없음" "$(j "b['cuts'][1].get('clip_sec_max')")" "^None$"
# 🔴 브리프에 한국어가 한 글자라도 들어가면 Pass B 가 오염된다
t "한국어가 한 글자도 없다" "$(grep -c '[가-힣]' "$B")"                 "^0$"
t "brief 없는 폴더는 거절" "$(python3 scripts/en-brief.py "$TMP/없음" 2>&1)" "storyboard.json 없음"

# 🔴 T3 의 교훈 — 픽스처는 실측 데이터가 새는 필드를 놓쳤었다(27자 누출, task-3-report.md
#    F2). 픽스처만 보는 "한국어 0" 단언은 증거가 아니다. 그래서 여기서도 실제 편을
#    전수 대상으로 삼는다 — 이름을 박지 않는다(편은 사라진다). 하나도 못 찾으면
#    건너뛰지 말고 실패한다(CLAUDE.md §9 ②의 "가만히 통과" 방지). derive-en.test.sh 의
#    같은 블록과 같은 모양이다.
echo "▶ en-brief.py — 실제 편 전수 확인 (한국어 누출 회귀)"
REAL_KO=""
for d in output/drafts/*/; do
  [ -f "${d}storyboard.json" ] || continue
  REAL_KO="${d%/}"
  break
done
if [ -z "$REAL_KO" ]; then
  echo "  ✗ 실제 편을 못 찾았습니다 — output/drafts/ 밑에 storyboard.json 있는 폴더가 없습니다"
  FAIL=1
else
  RSLUG="$(basename "$REAL_KO")"
  RKO="$TMP/real/output/drafts/$RSLUG"
  mkdir -p "$RKO"
  cp "$REAL_KO/storyboard.json" "$RKO/storyboard.json"
  LT_OUTPUT_ROOT="$TMP/real/output" ./scripts/derive-en.sh "$RKO" >/dev/null 2>&1
  REN="$TMP/real/output/en/$RSLUG"
  BRIEF_OUT="$(python3 scripts/en-brief.py "$REN" 2>&1)"
  KOCNT="$(grep -c '[가-힣]' "$REN/brief.skeleton.json" 2>/dev/null || echo ERR)"
  t "실제 편($RSLUG)도 한국어가 0" "$KOCNT" "^0$"
fi

[ "$FAIL" -eq 0 ] && echo "✅ en-brief" || echo "❌ en-brief"
exit "$FAIL"
