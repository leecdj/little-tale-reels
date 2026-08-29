#!/usr/bin/env bash
# 한국어 편에서 영문 폴더를 판다 — 그림엔 애초에 텍스트가 없다(브랜드 설계)
# 그래서 scenes·clips·bgm.mp3·ambience.mp3 는 언어 무관이라 원본을 상대 심볼릭 링크로
# 그대로 잇는다. 새로 만드는 건 **텍스트 레이어**뿐이다 — storyboard.json 은 구조만
# 남기고 문구를 지운 뼈대로 다시 쓴다(Pass B 영문 작가가 여기 영어를 채운다).
#
# 🔴 뼈대에 한국어가 한 글자도 남으면 안 된다. Pass B 가 한국어를 보면 직역이 나온다
#    (요구사항 원문). 그래서 텍스트 필드는 지우고, 구조 필드(n·kind·seg·sec·rank·
#    emotion·img·voSec·refExtra, meta 의 format·pillar·speaker·voiced·listKind·
#    landing·hookFormula)만 남긴다. `meta.lang = "en"` 이 이 폴더가 영문임을 밝히는
#    단일 진실이다(scripts/_locale_loader.py 가 여기를 본다).
#
# 쓰는 법:
#   ./scripts/derive-en.sh <ko 편 폴더>            # output/en/<슬러그>/ 를 판다
#   ./scripts/derive-en.sh <ko 편 폴더> --force     # 이미 있어도 지우고 다시 판다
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

if [ -e "$EN" ]; then
  if [ "$FORCE" != "1" ]; then
    echo "❌ 이미 있습니다: $EN — 다시 파려면 --force"
    exit 1
  fi
  rm -rf "$EN"
fi
mkdir -p "$EN"

# ── 언어중립 자산 = 상대 심볼릭 링크 ────────────────────────────────
# 🔴 절대경로로 링크를 걸지 않는다 — 워크트리나 레포 경로가 옮겨지면 깨진다.
#    en/<슬러그>/ 와 drafts/<슬러그>/ 는 항상 같은 LT_OUTPUT_ROOT 밑의 형제 폴더라
#    상대경로는 늘 "../../drafts/<슬러그>/<이름>" 로 고정된다.
for name in scenes clips bgm.mp3 ambience.mp3; do
  [ -e "$KO/$name" ] || continue
  ln -s "../../drafts/$SLUG/$name" "$EN/$name"
done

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

# 컷 하나에 남기는 구조 필드 (요구사항 원문 그대로).
CUT_KEEP = {"n", "kind", "seg", "sec", "rank", "emotion", "img", "voSec", "refExtra"}
# meta 에 남기는 필드 — title·insight·ask·concept·sideWhy·note·take 는 지운다.
META_KEEP = {"format", "pillar", "speaker", "voiced", "listKind", "landing", "hookFormula"}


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
