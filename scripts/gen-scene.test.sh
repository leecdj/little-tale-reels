#!/usr/bin/env bash
# gen-scene.sh 의 «참조 안내문»(REFNOTE) 검증 — 굽지 않고 문자열만 본다.
#
# 🔴 왜 생겼나 (2026-09-04 · ADR-0273): 캐릭터 시트가 **격자**(4뷰 + 표정 4종)가 되면서
#    그 격자가 **구도로 샜다.** 실측: 2d 앵커를 시트 참조로 구웠더니 같은 장면이 위아래
#    두 칸으로 그려졌다. 방지선을 REFNOTE 에 심었는데, 그게 지워지면 다시 샌다 —
#    그리고 **아무것도 안 터진다.** 그림이 이상해질 뿐이라 사람이 봐야 안다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
has() { if grep -qF "$2" scripts/gen-scene.sh; then echo "  ✓ $1"; else echo "  ✗ $1 — 없다: '$2'"; FAIL=1; fi; }

echo "▶ 참조 안내문이 격자 시트를 «구도»로 읽지 말라고 말하나 (ADR-0273)"
has "모델 시트라는 걸 알려준다"        "MODEL SHEET"
has "격자는 구도가 아니라고 말한다"    "That grid is a reference layout, NOT a composition"
has "한 장면만 그리라고 말한다"        "Draw ONE single illustration of ONE moment"
has "칸으로 쪼개지 말라고 말한다"      "never split the"
has "같은 인물 반복을 막는다"          "never repeat the same"

echo "▶ 원래 있던 지시도 살아 있나 (덮어쓰기 사고 방지)"
has "포즈·배경을 베끼지 말라"          "Do NOT copy its pose, background or composition"
has "누끼 흰 테두리 경고"              "never draw a white outline"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
