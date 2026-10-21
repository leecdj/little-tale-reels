#!/usr/bin/env bash
# Buffer 글 하나를 지운다 — 재업로드 뒤 «옛 글»을 치우는 자리. `publish-buffer.sh --replace` 가 부른다.
#
# 🔴 왜 생겼나 (2026-10-16 · EP.34 「아빠죽어」): 붉은 간판 판을 **새 글**로 올리면서 옛 글을 안 지웠다.
#    같은 편이 큐에 둘 있으니 사람이 둘 다 눌렀고, 예약일 하루 전에 두 번 나갔다.
#    `REEL-MASTER.md` §7 「새로 잡고 → Buffer 에 물어 확인 → 옛것 삭제」는 규칙만 있고 기계가 없었다.
# 🔴 **이미 나간 글(sent · sending)은 거부한다(종료 3).** Buffer 에서 지워도 인스타 글은 안 지워지고,
#    사고의 증거(sentAt · sharedNow)만 사라진다. 인스타 글은 사람이 앱에서 지운다.
# 🔴 지운 뒤 **되읽어** 정말 없어졌는지 본다 — 「지웠다」는 응답만 믿지 않는다(ADR-0553 의 교훈).
#
# 사용법:
#   ./scripts/buffer-delete-post.sh <post_id>                          # 상태 읽기 → 지우기 → 되읽기
#   ./scripts/buffer-delete-post.sh <post_id> --dry-run                # 보낼 mutation 만 찍는다
#   ./scripts/buffer-delete-post.sh <post_id> --dry-run --assume-status scheduled   # 시험용 상태 주입
# 종료코드: 0 지움(또는 이미 없음) · 1 거절/아직 읽힘 · 2 인자 오류 · 3 나간 글이라 거부 · 9 정지 신호(halt)
set -euo pipefail
ROOT="${LT_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
# 🔴 종료 9 — publish-buffer.sh 는 halt 를 3 으로 말하지만 여기선 3 이 «나간 글 거부»라 겹친다.
"$ROOT/scripts/halt.sh" check publish || exit 9

PID=""; DRY=0; ASSUME=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1; shift ;;
    --assume-status) ASSUME="${2:?--assume-status 에는 상태가 필요합니다}"; shift 2 ;;
    -*) echo "❌ 모르는 옵션: $1" >&2; exit 2 ;;
    *) PID="$1"; shift ;;
  esac
done
[ -n "$PID" ] || { sed -n '10,14p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }
# 🔴 리뷰 I4 — --assume-status 는 시험용 주입이다. --dry-run 없이 받으면 거짓 상태로 실제 삭제가 된다(나간 글 거부가 우회된다).
if [ -n "$ASSUME" ] && [ "$DRY" -ne 1 ]; then
  echo "❌ --assume-status 는 --dry-run 과만 씁니다 — 실제 삭제는 Buffer 에서 상태를 읽어야 합니다" >&2; exit 2
fi

API="https://api.buffer.com"
# .env 는 «비어 있는 값만» 채운다 — 셸 값이 이긴다 (publish-buffer.sh 와 같은 규칙). 시험은 LT_IGNORE_ENV_FILE=1.
if [ -z "${LT_IGNORE_ENV_FILE:-}" ] && [ -f "$ROOT/.env" ]; then
  while IFS= read -r line; do
    case "$line" in BUFFER_API_KEY=*) [ -n "${BUFFER_API_KEY:-}" ] || export BUFFER_API_KEY="${line#BUFFER_API_KEY=}" ;; esac
  done < "$ROOT/.env"
fi
gql() { curl -sS "$API" -H "Content-Type: application/json" -H "Authorization: Bearer ${BUFFER_API_KEY}" \
        --data "$(jq -n --arg q "$1" '{query:$q}')"; }

# ── 1) 상태 ─────────────────────────────────────────────────────────────────
if [ -n "$ASSUME" ]; then
  STATUS="$ASSUME"
else
  [ -n "${BUFFER_API_KEY:-}" ] || { echo "❌ BUFFER_API_KEY 가 없습니다 (.env)" >&2; exit 2; }
  RES="$(gql "{ post(input: {id: \"$PID\"}) { id status dueAt } }")"
  STATUS="$(printf '%s' "$RES" | jq -r '.data.post.status // empty')"
  if [ -z "$STATUS" ]; then
    echo "🔺 글 $PID 을(를) Buffer 에서 못 찾았어요 — 이미 없는 글로 봅니다"; exit 0
  fi
fi

case "$STATUS" in
  sent|sending)
    echo "❌ 글 $PID 은(는) 이미 나갔어요(status=$STATUS). Buffer 에서 지워도 인스타 글은 안 지워져요 —"
    echo "   인스타 앱에서 직접 지우세요. 이 글은 사고의 증거라 Buffer 에 그대로 둡니다."
    exit 3 ;;
esac

# ── 2) 지우기 ───────────────────────────────────────────────────────────────
MUT="mutation { deletePost(input: {id: \"$PID\"}) { __typename ... on MutationError { message } } }"
if [ "$DRY" -eq 1 ]; then
  echo "── dry-run · 보낼 페이로드 (status=$STATUS) ──"
  echo "$MUT"
  exit 0
fi
RES="$(gql "$MUT")"
TN="$(printf '%s' "$RES" | jq -r '.data.deletePost.__typename // empty')"
if [ "$TN" != "DeletePostSuccess" ]; then
  echo "❌ 삭제 거절: $(printf '%s' "$RES" | jq -r '.data.deletePost.message // .errors[0].message // .' 2>/dev/null | head -c 200)"
  exit 1
fi

# ── 3) 되읽기 — 정말 없어졌나 ──────────────────────────────────────────────
CHK="$(gql "{ post(input: {id: \"$PID\"}) { id } }" 2>/dev/null || true)"
if printf '%s' "$CHK" | jq -e '.data.post.id' >/dev/null 2>&1; then
  echo "❌ 지웠다는 답을 받았는데 글이 아직 읽혀요: $PID — Buffer 화면에서 확인하세요"; exit 1
fi
echo "✅ Buffer 글 $PID 삭제 (지우기 전 상태: $STATUS)"
