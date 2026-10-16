#!/usr/bin/env bash
# buffer-delete-post.sh 짝 시험 — 네트워크 없이(--dry-run · --assume-status) 거부·페이로드·인자만 본다.
#
# 🔴 왜 (2026-10-16 · EP.34): 재업로드가 옛 글을 안 지워 같은 편이 큐에 둘 있었고 사람이 둘 다 눌렀다.
#    옛 글을 지우는 기계가 생기면 그 기계가 **이미 나간 글**을 지우려 들 때가 제일 위험하다 —
#    Buffer 에서 지워도 인스타 글은 안 지워지고, 사고의 증거(sentAt·sharedNow)만 사라진다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
te() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 종료코드 기대 $3 실제 $2"; FAIL=1; fi; }

OUT="$(./scripts/buffer-delete-post.sh X1 --dry-run --assume-status scheduled 2>&1)"; RC=$?
te "scheduled 글 · dry-run 은 종료 0" "$RC" "0"
t  "deletePost 페이로드가 찍힌다" "$OUT" 'deletePost\(input: \{ ?id: "X1" ?\}\)'

OUT="$(./scripts/buffer-delete-post.sh X2 --dry-run --assume-status draft 2>&1)"; RC=$?
te "draft 도 지울 수 있다" "$RC" "0"

OUT="$(./scripts/buffer-delete-post.sh X3 --dry-run --assume-status sent 2>&1)"; RC=$?
te "sent 글은 거부 · 종료 3" "$RC" "3"
t  "거부 이유 — 인스타 앱에서 직접" "$OUT" "인스타 앱에서 직접"

OUT="$(./scripts/buffer-delete-post.sh X4 --dry-run --assume-status sending 2>&1)"; RC=$?
te "sending 도 거부 · 종료 3" "$RC" "3"

OUT="$(./scripts/buffer-delete-post.sh 2>&1)"; RC=$?
te "인자 없으면 종료 2" "$RC" "2"

# 🔴 리뷰 I4 — --assume-status 는 시험용이다. --dry-run 없이 주면 거짓 상태로 실제 삭제가 되므로 거부한다
OUT="$(LT_IGNORE_ENV_FILE=1 ./scripts/buffer-delete-post.sh X5 --assume-status scheduled 2>&1)"; RC=$?
te "--assume-status 를 --dry-run 없이 주면 종료 2" "$RC" "2"
t  "이유 — --dry-run 과만" "$OUT" "\-\-dry-run 과만"

[ "$FAIL" -eq 0 ] && echo "PASS" || { echo "FAIL"; exit 1; }
