#!/usr/bin/env bash
# approve-scenes.sh 검증 (2026-09-21 신설 — 심자마자 뚫린 자리가 있어서)
#
# 못 박는 것:
#   ① 그림이 그대로면 통과한다
#   ② 그림이 바뀌면 막는다 (이 게이트의 존재 이유)
#   ③ 🔴 **폴더를 어떻게 적었는지는 결과를 안 바꾼다** — 상대경로로 승인하고
#      절대경로로 검사해도 통과한다. 옛 판은 `sha256sum` 출력의 «파일경로»까지
#      해시에 먹어서, `gen-clips.sh:54` 가 DIR 을 정규화하는 순간 **그림이 한 장도
#      안 바뀌었는데** 「승인이 깨졌다」로 굽기가 통째로 막혔다(실측).
#   ④ 파일 «이름»이 바뀌면 잡는다 — 경로를 뺐다고 이름까지 놓치면 안 된다
#   ⑤ 승인이 아예 없으면 막는다
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-approve-$$-XXXXXX")"   # 🔴 고정 이름 금지 (CLAUDE.md §4)
trap 'rm -rf "$TMP"' EXIT
ok() { echo "  ✓ $1"; }
no() { echo "  ✗ $1"; FAIL=1; }

echo "▶ approve-scenes.sh — 승인은 «그 그림들»에 붙고, 경로 표기는 안 먹는다"
EP="$TMP/ep"; mkdir -p "$EP/scenes"
printf 'aaa' > "$EP/scenes/cut0.png"; printf 'bbb' > "$EP/scenes/cut1.png"

./scripts/approve-scenes.sh "$EP" >/dev/null 2>&1 || no "승인 기록이 안 된다"
./scripts/approve-scenes.sh "$EP" --check >/dev/null 2>&1 && ok "① 그림이 그대로면 통과" || no "① 그림이 그대로인데 막는다"

printf 'ccc' > "$EP/scenes/cut1.png"
./scripts/approve-scenes.sh "$EP" --check >/dev/null 2>&1 && no "② 그림이 바뀌었는데 통과한다" || ok "② 그림이 바뀌면 막는다"
printf 'bbb' > "$EP/scenes/cut1.png"

# ③ 같은 폴더, 다른 표기 — 이게 이 시험이 생긴 이유다
REL="$(python3 -c "import os,sys; print(os.path.relpath(sys.argv[1]))" "$EP")"
ABS="$(cd "$EP" && pwd)"
./scripts/approve-scenes.sh "$REL" >/dev/null 2>&1
./scripts/approve-scenes.sh "$ABS" --check >/dev/null 2>&1 \
  && ok "③ 상대경로로 승인 → 절대경로로 검사해도 통과" || no "③ 폴더 표기가 다르면 승인이 깨진다"
# 🔴 거울상도 본다 — 반대 방향으로 갈려도 같은 사고다
./scripts/approve-scenes.sh "$ABS" >/dev/null 2>&1
./scripts/approve-scenes.sh "$REL" --check >/dev/null 2>&1 \
  && ok "③-2 절대경로로 승인 → 상대경로로 검사해도 통과" || no "③-2 반대 방향에서 깨진다"
# 🔴 «$TMPDIR 의 겹슬래시» — 실제로 이 꼴에서 처음 드러났다
./scripts/approve-scenes.sh "$TMP//ep" --check >/dev/null 2>&1 \
  && ok "③-3 겹슬래시 표기도 같은 폴더로 본다" || no "③-3 겹슬래시면 깨진다"

# ④ 이름이 바뀌면 잡는다 (내용 합은 같고 이름만 다른 경우)
mv "$EP/scenes/cut1.png" "$EP/scenes/cut2.png"
./scripts/approve-scenes.sh "$EP" --check >/dev/null 2>&1 && no "④ 이름이 바뀌었는데 통과한다" || ok "④ 파일 이름이 바뀌면 잡는다"

# ⑤ 승인이 없으면 막는다
EP2="$TMP/ep2"; mkdir -p "$EP2/scenes"; printf 'z' > "$EP2/scenes/cut0.png"
./scripts/approve-scenes.sh "$EP2" --check >/dev/null 2>&1 && no "⑤ 승인이 없는데 통과한다" || ok "⑤ 승인이 없으면 막는다"

[ "$FAIL" = 0 ] && { echo "✅ approve-scenes.sh 전부 통과"; exit 0; }
echo "❌ 실패한 항목이 있습니다"; exit 1
