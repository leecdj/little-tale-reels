#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# 한글 슬러그로 만든다 — 이 레포는 편 폴더가 전부 한글이다 (CLAUDE.md §9)
KO="$TMP/output/drafts/2026-01-01-테스트편"
mkdir -p "$KO/scenes" "$KO/clips"
: > "$KO/scenes/cut0.png"; : > "$KO/clips/v-0.mp4"
printf 'bgm' > "$KO/bgm.mp3"; printf 'amb' > "$KO/ambience.mp3"
python3 - "$KO" <<'PY'
import json, sys
json.dump({"meta": {"title": "말썽인 줄 알았던//행동", "format": "F3", "speaker": "parent",
                    "insight": "성장일 수 있어요", "voiced": True},
           "cuts": [{"n": 0, "kind": "scene", "seg": "H", "sec": 4.0, "vo": ["가", "나"],
                     "scene": "저녁 거실", "img": "cut0.png"}],
           "cta": {"sec": 5, "img": "cta.png"}},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY

echo "▶ derive-en.sh"
OUT="$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$KO" 2>&1)"
EN="$TMP/output/en/2026-01-01-테스트편"

t "폴더를 만든다"            "$([ -d "$EN" ] && echo ok)"                       "^ok$"
t "scenes 가 심볼릭 링크다"   "$([ -L "$EN/scenes" ] && echo ok)"                "^ok$"
t "clips 가 심볼릭 링크다"    "$([ -L "$EN/clips" ] && echo ok)"                 "^ok$"
t "링크가 원본을 가리킨다"    "$(cat "$EN/scenes/cut0.png" >/dev/null 2>&1 && echo ok)" "^ok$"
t "bgm 이 이어진다"          "$(cat "$EN/bgm.mp3")"                             "^bgm$"
t "ambience 가 이어진다"      "$(cat "$EN/ambience.mp3")"                        "^amb$"
# 🔴 상대 링크여야 한다 — 절대 경로면 레포를 옮기거나 워크트리에서 깨진다
t "상대 링크다"              "$(readlink "$EN/scenes")"                          "^\.\./\.\./drafts/"

t "source.json 이 원본을 적는다" "$(python3 -c "import json;print(json.load(open('$EN/source.json'))['ko_folder'])")" "테스트편"
t "clips 지문을 남긴다"       "$(python3 -c "import json;print(len(json.load(open('$EN/source.json'))['clips_sha']))")" "^[0-9]+$"

t "대본의 lang 이 en"        "$(python3 -c "import json;print(json.load(open('$EN/storyboard.json'))['meta']['lang'])")" "^en$"
t "컷 수가 같다"             "$(python3 -c "import json;print(len(json.load(open('$EN/storyboard.json'))['cuts']))")"    "^1$"
# 🔴 뼈대다 — 한국어 문장이 한 줄도 넘어오면 안 된다 (Pass B 가 한국어를 보면 직역이 된다)
t "한국어가 한 글자도 없다"   "$(grep -c '[가-힣]' "$EN/storyboard.json")"        "^0$"
t "구조 필드는 남는다"        "$(python3 -c "import json;c=json.load(open('$EN/storyboard.json'))['cuts'][0];print(c['seg'], c['kind'], len(c['vo']))")" "^H scene 2$"

t "같은 폴더에 두 번 돌리면 거절" "$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$KO" 2>&1)" "이미 있습니다"
t "--force 면 다시 판다"      "$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$KO" --force 2>&1)" "✅"
t "없는 폴더는 거절"          "$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$TMP/없음" 2>&1)"   "폴더가 없습니다"

[ "$FAIL" -eq 0 ] && echo "✅ derive-en" || echo "❌ derive-en"
exit "$FAIL"
