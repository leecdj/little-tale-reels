#!/usr/bin/env bash
# gen-scenes.sh 의 `sheet_of()` 검증 — 어느 편이 어느 시트를 집나.
#
# 🔴 왜 생겼나 (2026-09-04 · ADR-0273): 턴어라운드 시트를 우선 층으로 얹었다. 이 배선이
#    틀리면 **아무것도 안 터진다** — 그냥 옛 시트로 구워지고, 각도가 도는 컷에서 배우가
#    흔들린다. 사람이 완성본을 봐야 알 수 있는 자리라 기계로 잡는다.
# 🔴 사본을 시험하지 않는다 — `gen-scenes.sh` 에서 **실제 함수 본문을 떼어내** 돌린다.
#    복사해 두면 원본이 바뀌어도 시험은 계속 초록이다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 기대 '$3' 받음 '$2'"; FAIL=1; fi; }

probe() {  # probe <cast> <배역> → "<상대경로>|<화풍>"
  CAST_IN="$1" WHO="$2" python3 - <<'PY'
import io, os, re, sys
src = io.open("scripts/gen-scenes.sh", encoding="utf-8").read()
i = src.index("CAST = str(")
j = src.index("return None, None", i) + len("return None, None")
block = src[i:j]
# 원본은 storyboard 에서 cast 를 읽는다 — 시험에서는 그 줄만 갈아 끼운다
block = re.sub(r'^CAST = str\(.*$', 'CAST = os.environ["CAST_IN"]', block, count=1, flags=re.M)
ns = {"os": os, "ROOT": os.getcwd()}
exec(block, ns)
sh, st = ns["sheet_of"](os.environ["WHO"])
print("%s|%s" % (sh, st))
PY
}

echo "▶ 턴어라운드 시트 배선 (ADR-0273)"
t "cast=2d 밀리 → 2D 턴어라운드"   "$(probe 2d 밀리)"    "sheets/2d/milli.png|2D"
t "cast=3d 밀리 → 3D 턴어라운드"   "$(probe 3d 밀리)"    "sheets/3d/milli.png|3D"
t "cast=2d 엄마 → 2D 턴어라운드"   "$(probe 2d 엄마)"    "sheets/2d/mom.png|2D"
t "cast=3d 아빠 → 3D 턴어라운드"   "$(probe 3d 아빠)"    "sheets/3d/dad.png|3D"

echo "▶ 턴어라운드가 없는 배역은 옛 시트로 떨어진다"
t "cast=3d 토리 → 옛 3D 시트"      "$(probe 3d 토리)"    "3d/tori.png|3D"
t "cast=2d 오냐 → 옛 2D 시트"      "$(probe 2d 오냐)"    "onya-cut.png|2D"
t "cast=3d 선생님 → 옛 3D 시트"    "$(probe 3d 선생님)"  "3d/teacher.png|3D"

echo "▶ 🔴 재고는 안 건드린다 — 승인된 편의 참조를 갈면 재렌더에서 배우가 흔들린다"
t "cast=flat 밀리 → 옛 3D 시트"    "$(probe flat 밀리)"  "3d/milli.png|3D"
t "cast=paint 밀리 → 옛 2D 시트"   "$(probe paint 밀리)" "milli-cut.png|2D"
t "cast 미기재 밀리 → 옛 3D 시트"  "$(probe '' 밀리)"    "3d/milli.png|3D"

echo "▶ 등록 안 된 배역은 None"
t "모르는 배역 → None"             "$(probe 3d 없는사람)" "None|None"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
