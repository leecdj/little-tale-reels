#!/usr/bin/env bash
# 🔴 첫 댓글은 **폐지됐다** — 그런데 파일은 남아 있고, 파일은 인스타까지 간다.
#    권위: ADR-0087 (docs/decisions/0087-first-comment-abolished-caption-carries-it.md,
#    2026-08-27). 7층 고백은 죽지 않았고 **캡션 안으로 자리를 옮겼다**
#    (docs/CAPTION-COMMENT.md §v2 골격).
#
# 왜 생겼나 (2026-08-31 실측):
#   ADR-0087 은 「`publish-buffer.sh` 는 comment.txt 가 없으면 그냥 안 보낸다 —
#   **고칠 게 없었다**」로 닫혔다. 전제가 틀렸다. 없을 때가 아니라 **있을 때**가 문제였다.
#   `make-caption.py` 는 폐지 뒤에도 comment.txt 를 «뼈대만» 깔아 놓는데(120~130행),
#   publish 는 `[ -f ] && [ -s ]` 만 보고 그 뼈대를 `metadata.instagram.firstComment`
#   로 실어 보낸다. 2026-08-29-부부싸움 의 comment.txt 는 **안 채운 골격 그대로**였다 —
#   「(B1 · 장면 — 언제·어디서. 1인칭으로 두 줄)」이 인스타 첫 댓글로 나갈 상태였고,
#   파이프라인에서 그걸 막는 것이 **하나도 없었다.** 사람이 손으로 열어 보고 잡았다.
#   `check-comment.py` 는 통과시켰다 — ADR-0087 이후로 comment.txt 를 아예 안 요구한다.
#
# 🔴 게이트가 «실패»가 아니라 **헛돈** 자리다 (CLAUDE.md §9). 그래서 기계로 심는다.
#
# 쓰는 법:
#   . "$ROOT/scripts/_retired-comment.sh"
#   lt_comment_guard "$DIR" "$SLUG"     # 실을 자격이 없으면 메시지 찍고 1 을 돌려준다
#
# 🔴 여기서 «통과»는 «보내도 된다»가 아니다 — publish 는 폐지 뒤로 firstComment 를
#    **아예 안 싣는다.** 이 가드는 «폐기된 산출물이 폴더에 남아 있는가»를 본다.

# 첫 댓글이 폐지된 날 (ADR-0087). 이 날짜 이후 편에 comment.txt 가 있으면 그건 이력이
# 아니라 **찌꺼기**다 — ADR-0087 §3 이 「옛 편의 comment.txt 는 그대로 둔다」고 한 것은
# 그 전에 그 규격으로 승인된 편에만 해당한다.
LT_COMMENT_ABOLISHED_ON="2026-08-27"

# 안 채운 골격의 흔적. `make-caption.py` 가 까는 뼈대는 B1·B2·B3 과 B4·B5 의 대체문이
# 전부 «(B<숫자> · …» 로 시작한다 — 한 줄만 남아 있어도 잡는다. 대괄호·꺾쇠·{{}} 는
# 다른 손 템플릿의 자리표시자다. 실측: output/ 의 comment.txt 30개 중 이 넷에 걸리는
# 것은 0개다(전부 사람이 채운 문안) — 오탐이 아니라 미탐만 걱정하면 되는 규칙이다.
LT_COMMENT_TEMPLATE_RE='\(B[0-9]|\[[^]]*\]|\{\{|<[^>]*>'

lt_comment_is_template() { # <파일> → 자리표시자가 남아 있으면 0
  [ -f "$1" ] || return 1
  grep -qE "$LT_COMMENT_TEMPLATE_RE" "$1"
}

lt_comment_episode_date() { # <슬러그> → 앞머리 YYYY-MM-DD (없으면 빈 문자열)
  case "$1" in
    [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]*) printf '%s' "${1:0:10}" ;;
    *) printf '' ;;
  esac
}

lt_comment_guard() { # <폴더> <슬러그> → 실격이면 메시지 + 1
  local dir="$1" slug="$2" f="$1/comment.txt" d
  [ -f "$f" ] && [ -s "$f" ] || return 0

  # ① 안 채운 골격은 **날짜와 무관하게** 거절한다. 옛 편의 이력이라도 자리표시자는
  #    이력이 아니다 — 사람이 손으로 붙여넣을 수 있는 자리에 두면 안 된다.
  if lt_comment_is_template "$f"; then
    echo "❌ $slug · comment.txt 가 **안 채운 골격**입니다 — 이대로 인스타에 나가면 안 됩니다."
    echo "   걸린 줄:"
    grep -nE "$LT_COMMENT_TEMPLATE_RE" "$f" | head -5 | sed 's/^/     /'
    echo "   → 첫 댓글은 폐지됐습니다 (ADR-0087). 이 파일을 지우세요:"
    echo "       rm $f"
    echo "     고백은 caption.txt 안에 있어야 합니다 (docs/CAPTION-COMMENT.md §v2 골격)."
    return 1
  fi

  # ② 폐지일 **이후** 편에 남아 있으면 찌꺼기다. 날짜를 못 읽는 슬러그도 여기로 온다 —
  #    새로 만든 편은 전부 날짜가 붙으므로, 날짜가 없다는 건 옛 편이라는 뜻이 아니다.
  d="$(lt_comment_episode_date "$slug")"
  if [ -z "$d" ] || [ "$d" \> "$LT_COMMENT_ABOLISHED_ON" ] || [ "$d" = "$LT_COMMENT_ABOLISHED_ON" ]; then
    echo "❌ $slug · 첫 댓글은 ${LT_COMMENT_ABOLISHED_ON} 에 폐지됐는데 comment.txt 가 남아 있습니다 (ADR-0087)."
    [ -n "$d" ] || echo "   (슬러그에서 편 날짜를 못 읽었습니다 — 폐지 이후로 봅니다)"
    echo "   → 고백은 caption.txt 가 집니다. 이 파일을 지우세요:"
    echo "       rm $f"
    return 1
  fi

  # ③ 폐지 **전** 편. 그 규격으로 승인된 이력이므로 지우지 않는다 (ADR-0087 §3).
  #    다만 실어 보내지는 않는다 — 말해 두지 않으면 「왜 첫 댓글이 안 올라갔지」가 된다.
  echo "⚠️  $slug · comment.txt 가 있지만 **안 보냅니다** — 첫 댓글은 폐지됐습니다 (ADR-0087)."
  echo "    폐지일(${LT_COMMENT_ABOLISHED_ON}) 이전 편이라 이력으로 그대로 둡니다."
  return 0
}
