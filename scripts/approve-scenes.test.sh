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


# ── 그림 0장 ── (2026-10-01 신설 · ADR-0589)
#
# 🔴 **이 경우가 이 파일에 없었다.** 그래서 2026-10-01 에 **그림 0장인 폴더가
#    승인을 받았다** — 기록 파일에 「그림 0장 — 사람이 보고 승인」이라고 적혔다.
#    옛 가드는 `[ -n "$H" ]`(해시가 비었나)였는데 **빈 입력도 해시는 나온다**:
#      printf '' | sha256sum  →  e3b0c442…
#    즉 **절대 실패할 수 없는 가드**였다. 크레딧은 gen-clips 의 파일 확인이 막았다 —
#    승인 게이트가 아니라 **그 뒤의 자**가. 그래서 장수로 세도록 고쳤다.
echo "▶ 그림 0장은 승인할 것이 없다"
EMPTY="$TMP/empty"; mkdir -p "$EMPTY/scenes"
./scripts/approve-scenes.sh "$EMPTY" >/dev/null 2>&1
if [ "$?" = 1 ]; then ok "🔴 그림 0장이면 exit 1"; else no "그림 0장인데 통과했다"; fi
if [ -f "$EMPTY/scenes/.approved" ]; then no "그림 0장인데 승인 파일을 남겼다"; else ok "승인 파일도 안 남긴다"; fi
# 🔴 왜 옛 가드가 못 잡았는지를 **값으로** 못 박는다 — 이 값이 바뀌면 설명이 틀린 것이다
_E="$(printf '' | sha256sum | cut -d' ' -f1)"
if [ "$_E" = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" ]; then
  ok "빈 입력도 해시는 나온다 (옛 가드가 못 잡은 이유)"
else no "빈 입력 해시가 예상과 다르다 — $_E"; fi
# 기록에 장수가 적히는가 (0장이 적히던 자리)
if grep -q "그림 2장" "$EP/scenes/.approved" 2>/dev/null; then ok "기록에 실제 장수를 적는다"
else no "기록의 장수가 틀렸다 — $(tail -1 "$EP/scenes/.approved" 2>/dev/null)"; fi

[ "$FAIL" = 0 ] && { echo "✅ approve-scenes.sh 전부 통과"; exit 0; }
echo "❌ 실패한 항목이 있습니다"; exit 1
