#!/usr/bin/env bash
# 한국어 편에서 영문 폴더를 판다 — 그림엔 애초에 텍스트가 없다(브랜드 설계)
# 그래서 scenes·clips·bgm.mp3·ambience.mp3 는 언어 무관이라 원본을 상대 심볼릭 링크로
# 그대로 잇는다. 새로 만드는 건 **텍스트 레이어**뿐이다 — storyboard.json 은 구조만
# 남기고 문구를 지운 뼈대로 다시 쓴다(Pass B 영문 작가가 여기 영어를 채운다).
#
# 🔴 뼈대에 한국어가 한 글자도 남으면 안 된다 — en-writer 는 한국어 원본에 접근
#    금지가 이 파이프라인의 존재 이유다. Pass B 가 한국어를 보면 직역이 나온다.
#    그래서 구조 필드(n·kind·seg·sec·rank·img·voSec, meta 의 format·speaker·voiced·
#    listKind·landing·hookFormula)만 남기고 나머지는 지운다. `meta.lang = "en"` 이
#    이 폴더가 영문임을 밝히는 단일 진실이다(scripts/_locale_loader.py 가 여기를 본다).
#
# 🔴 실제 편(2026-08-25 기준 8/8) 을 전수로 보니 브리프가 "구조"로 분류했던 셋이
#    실은 **한국어 낱말/경로였다** — 픽스처엔 없던 필드라 처음엔 안 잡혔다:
#    · `emotion` — enum 코드가 아니라 "좌절"·"전개" 같은 한국어 낱말이다(gen-voice.py·
#      gen-bgm.py·scene-prompt.py·brand/acting-map.json 이 이 문자열을 키로 쓴다).
#      **뺀다.** 영문판 감정 박자는 Pass B 가 `brand/acting-map.json` 의 열거값에서
#      새로 골라 채운다 — 원본 감정을 물려주면 한국어가 새는 동시에 영문 작가가
#      바꿀 수 있어야 할 박자를 미리 못박는 셈이다.
#    · `pillar` — "P1 발달·이해"처럼 한국어가 섞인 편성 메타다. **뺀다.** 영문판은
#      어차피 편성을 다시 정한다.
#    · `refExtra` — `output/drafts/<한글슬러그>/scenes/...` 같은, 한국어 폴더로 가는
#      경로를 통째로 담는다. **뺀다.** 영문 쪽 장면 참조는 T4 브리프가 주는
#      `scene_png` 로 따로 푼다.
#
# 쓰는 법:
#   ./scripts/derive-en.sh <ko 편 폴더>            # output/en/<슬러그>/ 를 판다
#   ./scripts/derive-en.sh <ko 편 폴더> --force     # 링크·source.json·뼈대만 다시 판다
#
# 🔴 --force 는 이 스크립트가 만든 것만 갈아끼운다. 뒤 단계(Pass B~렌더)가 같은
#    폴더에 쌓는 voice/·frames/·reel.mp4·caption.txt·brief.en.md 중 하나라도 있으면
#    --force 라도 거절한다 — 그건 이 스크립트 소관이 아니라 되돌릴 수 없는 손실이다.
#
# 환경변수: LT_OUTPUT_ROOT (기본 <레포>/output) — 테스트가 임시 폴더로 갈아끼운다.
#
# 산출: <LT_OUTPUT_ROOT>/en/<슬러그>/
#   scenes · clips · bgm.mp3 · ambience.mp3  — 원본으로 가는 상대 심볼릭 링크
#   source.json    — {"ko_folder","derived_at","clips_sha","en_title":null}
#   storyboard.json — 텍스트를 비운 구조 뼈대 (meta.lang = "en")
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

KO="${1:?ko 편 폴더 경로가 필요합니다}"; shift || true
FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --force) FORCE=1; shift ;;
    *) echo "❌ 모르는 인자: $1" >&2; exit 1 ;;
  esac
done

[ -d "$KO" ] || { echo "❌ 폴더가 없습니다: $KO"; exit 1; }
KO="$(cd "$KO" && pwd)"   # 절대경로 — 한글 폴더에서 상대경로는 조용히 어긋난다 (CLAUDE.md §9)
SLUG="$(basename "$KO")"
SB_KO="$KO/storyboard.json"
[ -f "$SB_KO" ] || { echo "❌ storyboard.json 이 없습니다: $SB_KO"; exit 1; }

OUT_ROOT="${LT_OUTPUT_ROOT:-$ROOT/output}"
EN="$OUT_ROOT/en/$SLUG"

# 🔴 --force 라도 뒤 단계 산출물은 안 건드린다 — 이것들은 이 스크립트 소관이 아니고
#    되돌릴 수 없다(링크·source.json·뼈대는 몇 초면 다시 파지만 이건 아니다).
PROTECTED="voice frames reel.mp4 caption.txt brief.en.md"
# 이 스크립트가 만들고, --force 가 갈아끼워도 되는 것들만.
MANAGED="scenes clips bgm.mp3 ambience.mp3 source.json storyboard.json"

if [ -e "$EN" ]; then
  if [ "$FORCE" != "1" ]; then
    echo "❌ 이미 있습니다: $EN — 다시 파려면 --force"
    exit 1
  fi
  FOUND=""
  for p in $PROTECTED; do
    [ -e "$EN/$p" ] && FOUND="$FOUND $p"
  done
  if [ -n "$FOUND" ]; then
    echo "❌ 뒤 단계 산출물이 있어 --force 를 거절합니다:$FOUND (지우려면 손으로 지워라)"
    exit 1
  fi
  for m in $MANAGED; do
    if [ -e "$EN/$m" ] || [ -L "$EN/$m" ]; then rm -rf "$EN/$m"; fi
  done
fi
mkdir -p "$EN"

# ── 언어중립 자산 = 상대 심볼릭 링크 ────────────────────────────────
# 🔴 절대경로로 링크를 걸지 않는다 — 워크트리나 레포 경로가 옮겨지면 깨진다.
#    en/<슬러그>/ 와 drafts/<슬러그>/ 는 항상 같은 LT_OUTPUT_ROOT 밑의 형제 폴더라
#    상대경로는 늘 "../../drafts/<슬러그>/<이름>" 로 고정된다.
# 🔴 원본이 실제로 drafts/<슬러그>/ 가 아닌 곳(_archive 등)에 있으면 이 상대경로는
#    조용히 깨진다 — 링크를 건 뒤 실제로 닿는지 확인하고, 안 닿으면 실패한다.
for name in scenes clips bgm.mp3 ambience.mp3; do
  [ -e "$KO/$name" ] || continue
  ln -s "../../drafts/$SLUG/$name" "$EN/$name"
  [ -e "$EN/$name" ] || {
    echo "❌ 링크가 원본에 닿지 않습니다: $EN/$name → ../../drafts/$SLUG/$name"
    echo "   원본이 output/drafts/ 가 아닌 다른 곳(예: _archive/)에 있는 것 같습니다."
    exit 1
  }
done

# ── 그림 존재 확인 — 디렉터리 존재는 증거가 아니다 ──────────────────
# 🔴 2026-08-29 실측: scenes 심볼릭 링크는 위에서 "닿는다"까지만 확인했다 — 링크가
#    닿아도 가리키는 폴더가 텅 비어 있을 수 있다. output/**/*.png 는 .gitignore 라
#    `git worktree add` 는 이 워크트리에 그림을 아예 안 물려준다(실측: 본 체크아웃
#    scenes 84개 vs 이 워크트리 70개, git 추적 71개 — 빠진 건 전부 그림이다). 그런데
#    "그림이 아직 안 나왔다"(진짜 미렌더)도 겉보기 증상이 똑같다 — CLAUDE.md §8 이
#    `.env` 로 적어둔 그 병("키 없음과 모델 거부가 구분이 안 됐다")과 같은 자리다.
#    그래서 원인을 짐작하지 않고 `--git-common-dir`/`--git-dir` 로 기계로 가른다.
if [ -e "$EN/scenes" ] && ! ls "$EN/scenes"/*.png >/dev/null 2>&1; then
  GIT_COMMON="$(git -C "$ROOT" rev-parse --git-common-dir 2>/dev/null || echo "")"
  GIT_DIR="$(git -C "$ROOT" rev-parse --git-dir 2>/dev/null || echo "")"
  echo "❌ 장면 그림(.png)이 하나도 없습니다: $EN/scenes"
  if [ -n "$GIT_COMMON" ] && [ "$GIT_COMMON" != "$GIT_DIR" ]; then
    echo "   이 체크아웃은 git worktree 입니다 — output/**/*.png 는 .gitignore 라"
    echo "   git worktree add 가 그림을 안 물려줍니다. 그림이 있는 체크아웃(본 레포)에서"
    echo "   돌리거나, scripts/_link-worktree.sh 로 산출물부터 이으세요."
  else
    echo "   워크트리가 아닙니다 — 이 편은 장면 렌더가 아직 없는 것 같습니다"
    echo "   (scripts/gen-scene.sh 로 먼저 렌더하세요)."
  fi
  exit 1
fi

# ── clips 지문 ──────────────────────────────────────────────────────
CLIPS_SHA=""
if [ -d "$KO/clips" ]; then
  CLIPS_SHA="$(find "$KO/clips" -type f | LC_ALL=C sort | xargs shasum | shasum | cut -c1-12)"
fi

DERIVED_AT="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

python3 - "$EN" "$SLUG" "$DERIVED_AT" "$CLIPS_SHA" "$SB_KO" <<'PY'
import json
import sys

en_dir, slug, derived_at, clips_sha, sb_ko_path = sys.argv[1:6]

# source.json — 원본 폴더·파생 시각·클립 지문을 남긴다.
# 🔴 ko_folder 는 슬러그(폴더명)다 — 절대경로를 적으면 워크트리·레포 이동에서 못 쓴다.
json.dump(
    {"ko_folder": slug, "derived_at": derived_at, "clips_sha": clips_sha, "en_title": None},
    open(f"{en_dir}/source.json", "w", encoding="utf-8"),
    ensure_ascii=False, indent=2,
)

# storyboard.json 뼈대 — 구조만 남기고 텍스트는 지운다.
sb = json.load(open(sb_ko_path, encoding="utf-8"))

# 컷 하나에 남기는 구조 필드.
# 🔴 브리프 원문은 emotion·refExtra 도 "구조"로 남기라 했지만, 실제 편 전수(8/8)로
#    보니 emotion 은 한국어 낱말("좌절" 등)이고 refExtra 는 한국어 폴더로 가는
#    경로였다 — 둘 다 뺀다(스크립트 머리 주석 참고).
# 🔴 `rcard`(연구 카드 여부 · bool)는 2026-08-29 T4b 에서 추가했다 — 언어와 무관한
#    순수 구조 플래그(값은 `true`/`false`뿐, 한국어 낱말이 아니다)인데 처음엔 빠져
#    있었다. `check-storyboard.py` 의 실제 관용구는 `kind == "scene" and not rcard`
#    로 "진짜 촬영 장면"과 "정지 연구 카드"를 가른다(둘 다 kind="scene") — 이 플래그가
#    없으면 `en-brief.py` 가 연구 카드에도 장면 그림을 요구하게 된다(전수: 6편 13컷
#    전부가 이 자리에서 걸렸다 — task-4b-report.md).
CUT_KEEP = {"n", "kind", "seg", "sec", "rank", "img", "voSec", "rcard"}
# meta 에 남기는 필드 — title·insight·ask·concept·sideWhy·note·take 는 지운다.
# 🔴 pillar 도 브리프는 "구조"였지만 "P1 발달·이해"처럼 한국어가 섞여 있어 뺀다.
META_KEEP = {"format", "speaker", "voiced", "listKind", "landing", "hookFormula"}


def strip_cut(c):
    out = {k: v for k, v in c.items() if k in CUT_KEEP}
    # vo 는 길이만 유지하고 문구는 비운다 — 컷당 대사 줄 수(구조)는 Pass B 에 필요하다.
    out["vo"] = ["" for _ in (c.get("vo") or [])]
    return out


meta = {k: v for k, v in (sb.get("meta") or {}).items() if k in META_KEEP}
meta["lang"] = "en"
# 🔴 meta.source 에 ko 슬러그를 넣지 않는다 — 이 레포 편 폴더명은 전부 한글이라
#    (CLAUDE.md §9) 그걸 넣으면 "한국어가 한 글자도 없다" 불변식이 깨진다. 원본
#    식별은 이미 source.json.ko_folder 가 단일 진실로 들고 있으므로 중복도 아니다.

out = {"meta": meta, "cuts": [strip_cut(c) for c in sb.get("cuts", [])]}
if "cta" in sb:
    out["cta"] = {k: v for k, v in sb["cta"].items() if k in CUT_KEEP}

json.dump(out, open(f"{en_dir}/storyboard.json", "w", encoding="utf-8"),
          ensure_ascii=False, indent=2)
PY

echo "✅ $EN 을 팠습니다 (원본: $SLUG)"
