#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
# 🔴 task-4b 픽스처(스틸 추출)가 진짜 클립을 구우므로 ffmpeg 가 있어야 돈다
#    (_clip_path.test.sh 와 같은 관용구).
command -v ffmpeg >/dev/null || { echo "❌ ffmpeg 이 없다 — 테스트를 돌릴 수 없습니다"; exit 1; }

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

# 🔴 F1 리뷰(심판) — 실제 편 12편 중 7편에서 장면 컷의 `img` 가 조용히 빠져 있었다
#    (task-4-report.md F1). Pass B 는 그림을 보고 쓰므로 그림이 없으면 아무것도
#    못 보고 쓴다 — 조용한 생략은 안 되고, ①관례로 유도 ②실제 존재 확인
#    ③못 찾으면 컷 번호를 찍어 큰 소리로 실패, 셋을 기계로 강제한다.
echo "▶ en-brief.py — img 없으면 관례(cut{n}.png)로 유도한다"
EN2="$TMP/output/en/2026-01-02-관례편"; mkdir -p "$EN2/scenes"
: > "$EN2/scenes/cut0.png"   # img 를 명시로 준 컷
: > "$EN2/scenes/cut1.png"   # img 없음 — 관례로 유도돼야 찾는다
python3 - "$EN2" <<'PY'
import json, sys
json.dump({"meta": {"lang": "en", "format": "F1", "speaker": "parent", "voiced": True},
           "cuts": [{"n": 0, "kind": "scene", "seg": "H", "sec": 2.0, "vo": ["a"], "img": "cut0.png"},
                    {"n": 1, "kind": "scene", "seg": "B", "sec": 2.0, "vo": ["b"]}]},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
python3 scripts/en-brief.py "$EN2" >/dev/null 2>&1
B2="$EN2/brief.skeleton.json"
j2() { python3 -c "import json;b=json.load(open('$B2'));print($1)"; }
t "img 없어도 관례(cut1.png)로 찾는다" "$(j2 "b['cuts'][1]['scene_png']")" "^scenes/cut1\.png$"

echo "▶ en-brief.py — 장면 그림을 끝내 못 찾으면 큰 소리로 실패한다"
EN3="$TMP/output/en/2026-01-03-누락편"; mkdir -p "$EN3/scenes"
python3 - "$EN3" <<'PY'
import json, sys
json.dump({"meta": {"lang": "en", "format": "F1", "speaker": "parent", "voiced": True},
           "cuts": [{"n": 0, "kind": "scene", "seg": "H", "sec": 2.0, "vo": ["a"]}]},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
OUT3="$(python3 scripts/en-brief.py "$EN3" 2>&1)"; RC3=$?
t "장면 그림 없으면 종료코드 1"   "$RC3"  "^1$"
t "실패 메시지에 컷 번호가 찍힌다" "$OUT3" "컷 0"
t "이럴 땐 브리프 파일을 안 만든다" "$([ -f "$EN3/brief.skeleton.json" ] && echo yes || echo no)" "^no$"

# 🔴 2026-08-29 — "그림이 없다"가 왜 없는지까지 말해야 한다. "진짜 미렌더"와
#    "워크트리라 gitignore 산출물이 애초에 안 왔다"는 겉보기 증상(파일 없음)이
#    똑같다(CLAUDE.md §8 이 `.env` 로 적어둔 병과 같다). `en-brief.py` 는 **이
#    스크립트가 도는 체크아웃**(`en_dir` 이 아니라)을 보고 가르므로, 여기서도 같은
#    기준(이 레포 체크아웃)으로 기대값을 정한다 — 이 워크트리 안이면 "워크트리"를,
#    본 체크아웃이면 "미렌더"를 말해야 맞다.
GIT_COMMON="$(git rev-parse --git-common-dir 2>/dev/null || echo "")"
GIT_DIR="$(git rev-parse --git-dir 2>/dev/null || echo "")"
if [ -n "$GIT_COMMON" ] && [ "$GIT_COMMON" != "$GIT_DIR" ]; then
  t "이 체크아웃(워크트리)에선 메시지가 워크트리 가능성을 짚는다" "$OUT3" "git worktree"
else
  t "이 체크아웃(본 레포)에선 메시지가 미렌더를 짚는다"         "$OUT3" "실제 렌더가 아직 없는 것 같습니다"
fi

# 🔴 task-4b(2026-08-29) — F1 게이트가 너무 넓었다. rcard(연구 카드) 컷은 kind 가
#    여전히 "scene" 인데 그림이 필요 없다(렌더러가 정지 카드를 통째로 그린다). 전수
#    6편 13컷이 전부 img=None 인 정상 컷이었는데 옛 게이트는 이 컷이 있는 편은 전부
#    반려했다 — 결함편이 하나도 아닌데 막혔다.
echo "▶ en-brief.py — rcard 컷은 그림이 없어도 통과한다(면제)"
EN4="$TMP/output/en/2026-01-04-연구카드편"; mkdir -p "$EN4"
python3 - "$EN4" <<'PY'
import json, sys
json.dump({"meta": {"lang": "en", "format": "F1", "speaker": "parent", "voiced": True},
           "cuts": [{"n": 0, "kind": "scene", "seg": "B", "sec": 4.0, "rcard": True,
                     "vo": ["a", "b"]}]},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
OUT4="$(python3 scripts/en-brief.py "$EN4" 2>&1)"; RC4=$?
B4="$EN4/brief.skeleton.json"
t "rcard 컷은 그림 없어도 통과한다(exit 0)" "$RC4" "^0$"
t "rcard 컷엔 scene_png 가 없다"   "$(python3 -c "import json;c=json.load(open('$B4'))['cuts'][0];print('scene_png' in c)" 2>/dev/null)"   "^False$"
t "rcard 컷엔 clip_sec_max 도 없다" "$(python3 -c "import json;c=json.load(open('$B4'))['cuts'][0];print('clip_sec_max' in c)" 2>/dev/null)" "^False$"

# 🔴 task-4b — PNG 가 한 번도 안 구워진 컷도 있다(2026-08-24-친구가안놀아준대 컷5:
#    img="cut5.png" 는 있는데 파일이 없다). 그런데 clips/ 에 클립은 실재하고 한국어
#    마스터가 그 클립을 실제로 썼다 — 그림이 "없는" 게 아니라 정지 이미지로만 안
#    구워진 것이다. PNG 대신 클립 중간 프레임을 무료로 뽑아 쓴다.
echo "▶ en-brief.py — PNG 없어도 클립이 있으면 스틸을 뽑는다"
EN5="$TMP/output/en/2026-01-05-스틸편"; mkdir -p "$EN5/scenes" "$EN5/clips"
CLIP5_NAME="$(python3 -c "import sys; sys.path.insert(0, 'scripts'); from _clip_path import clip_names; print(clip_names(5)[0])")"
ffmpeg -v error -y -f lavfi -i "color=c=navy:s=240x426:d=2" -c:v libx264 -pix_fmt yuv420p \
  "$EN5/clips/$CLIP5_NAME" 2>/dev/null
python3 - "$EN5" <<'PY'
import json, sys
json.dump({"meta": {"lang": "en", "format": "F1", "speaker": "parent", "voiced": True},
           "cuts": [{"n": 5, "kind": "scene", "seg": "B", "sec": 2.0, "vo": ["a"],
                     "img": "cut5.png"}]},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
OUT5="$(python3 scripts/en-brief.py "$EN5" 2>&1)"; RC5=$?
B5="$EN5/brief.skeleton.json"
SCENE_PNG5="$(python3 -c "import json;print(json.load(open('$B5'))['cuts'][0]['scene_png'])" 2>/dev/null)"
t "PNG 없고 클립만 있어도 통과한다(exit 0)"     "$RC5"       "^0$"
t "scene_png 가 scenes/ 아니라 뽑은 스틸을 가리킨다" "$SCENE_PNG5" "^stills/"
t "가리키는 스틸 파일이 실제로 있다"            "$([ -n "$SCENE_PNG5" ] && [ -f "$EN5/$SCENE_PNG5" ] && echo ok)" "^ok$"

# 🔴 task-4b — 셋 다 없을 때만 실패해야 한다. 이 실패는 줄이면 안 된다(2026-08-29
#    지시 "do not weaken the loud failure in case 4").
echo "▶ en-brief.py — PNG 도 클립도 없으면 여전히 큰 소리로 실패한다"
EN6="$TMP/output/en/2026-01-06-둘다없음편"; mkdir -p "$EN6/scenes"
python3 - "$EN6" <<'PY'
import json, sys
json.dump({"meta": {"lang": "en", "format": "F1", "speaker": "parent", "voiced": True},
           "cuts": [{"n": 2, "kind": "scene", "seg": "B", "sec": 2.0, "vo": ["a"]}]},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
OUT6="$(python3 scripts/en-brief.py "$EN6" 2>&1)"; RC6=$?
t "PNG 도 클립도 없으면 종료코드 1"    "$RC6"  "^1$"
t "실패 메시지에 컷 번호(2)가 찍힌다"  "$OUT6" "컷 2"
t "이럴 때도 브리프 파일을 안 만든다"  "$([ -f "$EN6/brief.skeleton.json" ] && echo yes || echo no)" "^no$"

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
  mkdir -p "$RKO/scenes"
  cp "$REAL_KO/storyboard.json" "$RKO/storyboard.json"
  # 🔴 F1 리뷰 이후 en-brief.py 는 장면 그림이 실제로 있는지 확인한다. 그런데 이
  #    워크트리엔 실물 PNG 가 하나도 없다 — `output/**/*.png` 는 gitignore 라
  #    `git worktree add` 가 untracked 산출물을 안 물려받는다(CLAUDE.md §8 실측:
  #    「산출물도 같이 격리된다」). 그래서 실제 편의 **구조**(컷 수·img 유무 패턴·
  #    누락 자리)는 그대로 쓰되, 그 구조가 요구하는 자리마다 빈 자리표시 파일을
  #    만들어 파일-존재 확인을 통과시킨다 — 이 블록의 목적은 «한국어 누출 회귀»이지
  #    «자산이 실제로 있나»가 아니다(그건 바로 위 두 블록이 통제된 데이터로 잡는다).
  python3 - "$RKO" <<'PY'
import json, os, sys
rko = sys.argv[1]
sb = json.load(open(os.path.join(rko, "storyboard.json"), encoding="utf-8"))
for c in sb.get("cuts", []):
    if c.get("kind") != "scene":
        continue
    img = c.get("img") or f"cut{c.get('n')}.png"
    open(os.path.join(rko, "scenes", img), "a").close()
PY
  LT_OUTPUT_ROOT="$TMP/real/output" ./scripts/derive-en.sh "$RKO" >/dev/null 2>&1
  REN="$TMP/real/output/en/$RSLUG"
  BRIEF_OUT="$(python3 scripts/en-brief.py "$REN" 2>&1)"
  # 🔴 F3 리뷰 — `grep -c … || echo ERR` 는 매치가 0건이어도 grep 의 종료코드가 1이라
  #    `||` 가 같이 발동해 `KOCNT` 가 "0\nERR" 두 줄이 됐다. `t()` 가 줄 단위로 맞아
  #    지금까지는 통과했지만 값이 두 줄인 검사는 언제든 사람을 속인다. 파일이 없을 때만
  #    (빈 출력일 때만) ERR 로 친다.
  KOCNT="$(grep -c '[가-힣]' "$REN/brief.skeleton.json" 2>/dev/null)"
  [ -z "$KOCNT" ] && KOCNT="ERR: brief.skeleton.json 이 안 생겼다 — $BRIEF_OUT"
  t "실제 편($RSLUG)도 한국어가 0" "$KOCNT" "^0$"
fi

[ "$FAIL" -eq 0 ] && echo "✅ en-brief" || echo "❌ en-brief"
exit "$FAIL"
