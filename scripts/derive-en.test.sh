#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# 한글 슬러그로 만든다 — 이 레포는 편 폴더가 전부 한글이다 (CLAUDE.md §9)
KO="$TMP/output/drafts/2026-01-01-테스트편"
mkdir -p "$KO/scenes" "$KO/clips"
# 🔴 클립 파일 이름은 `_clip_path.py` 가 정한다 (ADR-0135) — 픽스처도 손으로 조립하지
#    않는다. ①`cut{n}.mp4` 가 «새로 만드는» 이름이고 `v-{n}.mp4` 는 **재고 전용**이라
#    새로 만들면 안 된다(그 파일 머리말). 이름을 물어서 쓰면 CLIP_NAMES 가 바뀌어도
#    픽스처가 저절로 따라오고, `_clip_path.test.sh` ⑦(직접 조립 금지)과 같은 말을 한다.
#    derive-en 은 clips/ 를 «통째로» 링크하고 지문만 뜨므로 이름 자체엔 안 걸린다.
CLIP0="$(python3 -c "import sys; sys.path.insert(0, 'scripts'); from _clip_path import clip_names; print(clip_names(0)[0])")"
[ -n "$CLIP0" ] || { echo "  ✗ _clip_path 에서 클립 이름을 못 받았다"; exit 1; }
: > "$KO/scenes/cut0.png"; : > "$KO/clips/$CLIP0"
printf 'bgm' > "$KO/bgm.mp3"; printf 'amb' > "$KO/ambience.mp3"
# 🔴 F2 — emotion·pillar·refExtra 를 픽스처에도 넣는다. 브리프의 픽스처엔 이 셋이
#    없어서 "한국어가 한 글자도 없다"가 아무것도 증명하지 못했다(실제 편은 27자 샜다).
#    값도 실제 편(output/drafts/2026-08-25-잘크는신호 등)에서 그대로 가져왔다.
python3 - "$KO" <<'PY'
import json, sys
json.dump({"meta": {"title": "말썽인 줄 알았던//행동", "format": "F3", "speaker": "parent",
                    "insight": "성장일 수 있어요", "voiced": True, "pillar": "P1 발달·이해"},
           "cuts": [{"n": 0, "kind": "scene", "seg": "H", "sec": 4.0, "vo": ["가", "나"],
                     "scene": "저녁 거실", "img": "cut0.png", "emotion": "좌절",
                     "refExtra": "output/drafts/2026-01-01-테스트편/scenes/cut0.png"}],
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

# 🔴 F3 — 뒤 단계(voice·frames·완성본)가 쌓인 뒤엔 --force 라도 거절해야 한다.
#    안 그러면 되돌릴 수 없는 손실이 --force 한 번에 난다.
mkdir -p "$EN/voice"
t "완성본이 있으면 --force 도 거절"  "$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$KO" --force 2>&1)" "voice"
rm -rf "$EN/voice"

# 🔴 F4 — 링크는 "../../drafts/<슬러그>/..." 로 고정 구성된다. 원본이 drafts/ 가
#    아닌 다른 곳(_archive 등)에 있으면 이 상대경로는 조용히 깨진다 — 실패해야 한다.
echo "▶ derive-en.sh — drafts 밖 원본"
KO2="$TMP/output/_archive/2026-01-02-보관편"
mkdir -p "$KO2/scenes"
: > "$KO2/scenes/cut0.png"
python3 - "$KO2" <<'PY'
import json, sys
json.dump({"meta": {"format": "F1"}, "cuts": [{"n": 0, "kind": "scene", "seg": "H", "sec": 2.0, "vo": ["가"]}]},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
OUT2="$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$KO2" 2>&1)"
t "drafts 밖 원본은 깨진 링크를 거절한다" "$OUT2" "닿지 않습니다"

# 🔴 F5 — scenes 디렉터리가 있고 링크도 원본에 닿아도, 그 안에 그림(.png)이 하나도
#    없으면 실패해야 한다. "디렉터리가 있다"만 보고 통과시키는 게 바로 워크트리에서
#    (output/**/*.png 가 gitignore 라) 그림이 통째로 빠진 채 조용히 넘어갔던 자리다.
#    같은 증상(그림 0개)이 "진짜 미렌더"에서도 나므로, 메시지가 둘 중 **지금 이
#    체크아웃에 맞는 원인**을 짚는지까지 본다 — 기계로 가른 값과 같은 값이어야 한다.
echo "▶ derive-en.sh — scenes 에 그림이 없으면 거절하고 원인을 짚는다"
KO3="$TMP/output/drafts/2026-01-03-그림없음"
mkdir -p "$KO3/scenes"
: > "$KO3/scenes/.gitkeep"   # 디렉터리는 있다 — 그림(.png)만 없다
python3 - "$KO3" <<'PY'
import json, sys
json.dump({"meta": {"format": "F1"}, "cuts": [{"n": 0, "kind": "scene", "seg": "H", "sec": 2.0, "vo": ["가"]}]},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
OUT3="$(LT_OUTPUT_ROOT="$TMP/output" ./scripts/derive-en.sh "$KO3" 2>&1)"; RC3=$?
t "그림 없는 scenes 는 실패한다"     "$RC3" "^1$"
t "그림이 없다고 짚는다"            "$OUT3" "그림.*없습니다"
GIT_COMMON="$(git rev-parse --git-common-dir 2>/dev/null || echo "")"
GIT_DIR="$(git rev-parse --git-dir 2>/dev/null || echo "")"
if [ -n "$GIT_COMMON" ] && [ "$GIT_COMMON" != "$GIT_DIR" ]; then
  t "이 체크아웃(워크트리)에선 메시지가 워크트리를 짚는다" "$OUT3" "git worktree"
else
  t "이 체크아웃(본 레포)에선 메시지가 미렌더를 짚는다"   "$OUT3" "아직 없는 것 같습니다"
fi

# 🔴 F2 — 픽스처만으론 증거가 안 된다. 레포의 실제 편을 찾아서(이름을 박지 않는다 —
#    편은 사라진다) 임시 위치에 파생하고 같은 불변식을 본다. 하나도 못 찾으면
#    건너뛰지 말고 실패한다(CLAUDE.md §9 ②의 "가만히 통과" 방지).
echo "▶ derive-en.sh — 실제 편 전수 확인 (한국어 누출 회귀)"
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
  KOCNT="$(grep -c '[가-힣]' "$REN/storyboard.json" 2>/dev/null || echo ERR)"
  t "실제 편($RSLUG)도 한국어가 0" "$KOCNT" "^0$"
fi

[ "$FAIL" -eq 0 ] && echo "✅ derive-en" || echo "❌ derive-en"
exit "$FAIL"
