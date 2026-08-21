#!/usr/bin/env bash
# 릴스 장면 전수 생성 — **캐릭터 참조를 자동으로 붙인다**
#
# 🔴 왜 생겼나 (2026-08-20 사고):
#   `gen-scene.sh` 는 참조를 **3번째 인자**로 받는데, 그걸 부르는 쪽이 매번 손으로 넣고 있었다.
#   그래서 재고 4편 58장 중 **40장(69%)이 참조 없이** 그려졌고, 마트편은 16장 중 10장이
#   참조 0이라 밀리와 엄마가 **다른 배우로 바뀌었다** — 선 굵기·머리색·복장이 전부 갈렸다.
#   프롬프트에는 CAST 가 «글로» 적혀 있었지만, 모델에게 설명을 주는 것과 그림을 주는 것은
#   결과가 다르다(같은 프롬프트에 참조만 붙여 실측 확인).
#
#   👉 참조를 «부르는 사람의 기억»에 두지 않는다. 컷에 등장하는 배우를 대본에서 읽어
#      시트를 자동으로 붙인다. 잊을 자리를 없앤다.
#
# 🔴 순서가 고정이다 (make-reel Phase 4):
#      ① cutN.png   (끝 = 사건 후) ← 캐릭터 시트를 참조
#      ② cutN-a.png (시작 = 사건 전) ← **끝 그림**을 참조해 배경·조명을 잇는다
#
# 사용법:
#   ./scripts/gen-scenes.sh output/drafts/{슬러그}              # 전 컷
#   ./scripts/gen-scenes.sh output/drafts/{슬러그} --cut 4      # 한 컷만 (되돌릴 수 있는 순서)
#   ./scripts/gen-scenes.sh output/drafts/{슬러그} --end-only   # 끝 그림만
set -euo pipefail

DIR="${1:?릴스 폴더가 필요합니다}"; shift || true
ONLY=""; ENDONLY=0; STARTONLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --cut) ONLY="${2:?}"; shift 2 ;;
    --end-only) ENDONLY=1; shift ;;
    --start-only) STARTONLY=1; shift ;;   # -a(시작)만 다시 — 통과한 끝 그림을 보존한다 (2026-08-21)
    *) echo "모르는 옵션: $1"; exit 2 ;;
  esac
done
[ -f "$DIR/storyboard.json" ] || { echo "❌ storyboard.json 없음: $DIR"; exit 1; }

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
PY="${LT_PY:-python3}"
command -v "$PY" >/dev/null || PY=python3

# 컷마다 «누가 나오나»를 대본에서 읽어 시트 경로로 바꾼다.
# 배우→시트는 brand/assets/character/README.md 가 정본이다.
MAP="$($PY - "$DIR" <<'PYEOF'
import importlib.util, json, os, sys
ROOT = os.getcwd()
spec = importlib.util.spec_from_file_location("ad", os.path.join(ROOT, "scripts", "acting-direction.py"))
ad = importlib.util.module_from_spec(spec); spec.loader.exec_module(ad)
vmap = json.load(open(os.path.join(ROOT, "brand/acting-map.json"), encoding="utf-8"))
d = json.load(open(os.path.join(sys.argv[1], "storyboard.json"), encoding="utf-8"))
SHEET = {"밀리": "milli-cut.png", "엄마": "mom-cut.png", "아빠": "dad-cut.png",
         "토리": "tori-cut.png", "오냐": "onya-cut.png", "선생님": "teacher-cut.png"}
for c in d.get("cuts", []):
    if c.get("kind") != "scene":
        continue
    try:
        who = list((ad.faces(vmap, d, c) or {}).keys())
    except Exception:
        who = ["밀리"]
    refs = [f"brand/assets/character/{SHEET[w]}" for w in who
            if w in SHEET and os.path.exists(os.path.join(ROOT, "brand/assets/character", SHEET[w]))]
    # 🔴 참조가 하나도 없으면 밀리라도 붙인다 — «참조 없음»이 이 스크립트가 막는 사고다
    if not refs:
        refs = ["brand/assets/character/milli-cut.png"]
    # 🔴 `cuts[].refExtra` — **표류한 컷의 구제책**. 캐릭터 시트는 «인물»만 잡는데,
    #    와이드 컷은 시트를 붙여도 눈 스타일·색이 갈린다(마트편 컷7 실측). 그럴 때
    #    **같은 편에서 잘 나온 컷**을 참조에 더하면 그 편의 확정된 화풍이 앵커가 된다.
    extra = str(c.get("refExtra") or "").strip()
    if extra and os.path.exists(os.path.join(ROOT, extra)):
        refs.append(extra)
    print(f"{c['n']}\t{','.join(refs)}\t{'·'.join(who)}")
PYEOF
)"

echo "▶ 장면 생성 · $(basename "$DIR")"
N=0
while IFS=$'\t' read -r n refs who; do
  [ -z "$n" ] && continue
  [ -n "$ONLY" ] && [ "$n" != "$ONLY" ] && continue
  for kind in "" "-a"; do
    [ "$ENDONLY" = "1" ] && [ "$kind" = "-a" ] && continue
    [ "$STARTONLY" = "1" ] && [ "$kind" != "-a" ] && continue
    out="$DIR/scenes/cut${n}${kind}.png"
    pf="$DIR/scenes/cut${n}${kind}.prompt.txt"
    [ -f "$pf" ] || { echo "  ⚠️ 프롬프트 없음: $(basename "$pf") — scene-prompt.py 를 먼저 돌리세요"; continue; }
    # 🔴 시작 그림은 **끝 그림**을 참조한다 (배경·조명 연결 · Phase 4)
    if [ "$kind" = "-a" ]; then
      use="$DIR/scenes/cut${n}.png"
      [ -f "$use" ] || { echo "  ⚠️ 컷$n 끝 그림이 없어 시작을 건너뜁니다"; continue; }
    else
      use="$refs"
    fi
    printf "  컷%s%s  ← %s  " "$n" "$kind" "$([ "$kind" = "-a" ] && echo "끝 그림" || echo "$who")"
    prompt="$(sed '/^--- 참조/,$d' "$pf")"
    if ./scripts/gen-scene.sh "$out" "$prompt" "$use" 9:16 scene >/dev/null 2>&1; then
      echo "✓"; N=$((N+1))
    else
      echo "❌"
    fi
  done
done <<< "$MAP"

echo "✅ $N 장 · $DIR/scenes/"
echo "   👤 다음: python3 scripts/check-scene.py $DIR  →  눈으로 층2 검수  →  gate-clips.sh"
