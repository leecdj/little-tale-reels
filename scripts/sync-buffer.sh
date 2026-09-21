#!/usr/bin/env bash
# Little Tale — 이미 큐에 있는 Buffer 게시물의 «캡션 + 첫 댓글»만 갱신한다 (ADR-0154)
#
# 사용법:
#   ./scripts/sync-buffer.sh <post_id> <폴더>            # 갱신하고 되읽어 대조
#   ./scripts/sync-buffer.sh <post_id> <폴더> --dry-run  # 안 보내고 차이만 보여준다
#   ./scripts/sync-buffer.sh <post_id> <폴더> --media    # 그림·영상까지 새로 올려 갈아끼운다
#   ./scripts/sync-buffer.sh <post_id> <폴더> --media-only  # **미디어만** — 문안은 예약본 것을 그대로
#   ./scripts/sync-buffer.sh <post_id> <폴더> --fix-line    # **고정 꼬리의 «하는 일» 한 줄만** 현행 문구로
#   ./scripts/sync-buffer.sh --all                       # queued.log 전부, 차이 있는 것만
#
# 🔴 `--media-only` 는 왜 따로 있나 (2026-08-27 신설): 이 스크립트는 «폴더가 진실»을 전제한다.
#    그런데 **예약본이 폴더보다 앞서 있는** 경우가 있다 — 캡션을 다른 브랜치에서 고쳐
#    올렸거나(내사람 릴스: 연구 문단이 붙은 캡션이 예약본에만 있었다), 첫 댓글을 사람이
#    Buffer 에서 지운 경우다. 그때 `--media` 로 영상만 갈아끼우려 하면 **캡션이 폴더의
#    옛 문안으로 되돌아가고 첫 댓글이 되살아난다** — 미디어를 고치러 들어가서 문안을
#    조용히 되돌리는 것이 이 스크립트의 가장 비싼 실패 모드다.
#    `--media-only` 는 지금 올라가 있는 text·firstComment 를 **읽어서 그대로 되돌려 보낸다.**
#    (`--media` 없이 쓸 때 에셋을 되돌려 보내는 것과 정확히 대칭이다.)
#
# 🔴 `--fix-line` 은 왜 필요한가 (2026-09-02 신설 · ADR-0206): 서명 블록의 «하는 일» 한 줄이
#    바뀌면 **이미 큐에 있는 편 전부**가 옛 문구를 진 채로 나간다. 그런데 고칠 길이 둘 다 막혀
#    있었다 — ⓐ Buffer 화면에서 캡션만 고치면 `editPost` 가 병합이 아니라 교체라 **영상이
#    사라진다**(2026-08-20 실측: 릴스 2편) ⓑ 이 스크립트의 기본 경로는 «폴더가 진실»이라
#    예약본에만 있던 사람 손질까지 **폴더의 옛 문안으로 되돌린다**(실측: 예약본과 폴더가
#    498자↔1423자로 갈려 있었다). 그래서 옛 판은 사람에게 「예약 편마다 손으로 고치세요」로
#    넘겼고(USER-TASKS U19), 그 방법이 바로 ⓐ였다 — **시키는 대로 하면 영상이 날아간다.**
#    `--fix-line` 은 **예약본의 캡션을 읽어 그 한 줄만 갈고** 나머지는 글자 그대로 되돌린다.
#    현행 문구의 정본은 `_locale_ko.WHAT_WE_DO_HISTORY`(편 날짜로 고른다)이고 사본을 두지 않는다.
#
# 🔴 `--media` 는 왜 필요한가 (2026-08-26 신설): 그림 한 장을 다시 뽑으면 R2 키가 바뀐다
#    (`upload-r2.py` 가 내용 sha256 을 키에 넣는다). 그래서 예약본은 **옛 URL 을 계속
#    가리키고**, 캡션만 동기화하면 고친 그림이 영영 안 올라간다. 전에는 이럴 때 지우고
#    새로 만들었는데(2026-08-26 릴스 4건) 그러면 post_id 와 큐 자리를 잃는다.
#    `--media` 는 **같은 게시물의 에셋만 갈아끼운다** — id·예약 시각·첫 댓글이 그대로 산다.
#
# 🔴 왜 `publish-buffer.sh` 가 아니라 이건가: 저건 **새 게시물을 만든다**. 이미 예약된 편의
#    문안만 고치려고 다시 올리면 큐에 두 개가 생긴다.
#
# 🔴 **에셋을 반드시 같이 보낸다.** `editPost` 는 입력을 병합하지 않고 **갈아끼운다** —
#    2026-08-20 에 사용자가 Buffer UI 에서 캡션만 저장했더니 릴스 2편의 비디오가 둘 다
#    `assets: []` 이 됐다. 그래서 여기서는 지금 붙어 있는 에셋 URL 을 먼저 읽어서 되돌려 보낸다.
#    metadata 도 같다 — `type` 을 안 보내면 "Instagram posts require a type" 으로 거절된다.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
. "$ROOT/scripts/_retired-comment.sh"   # 폐기된 첫 댓글 판정 (ADR-0087)
API="https://api.buffer.com"

if [ -f "$ROOT/.env" ] && [ -z "${LT_IGNORE_ENV_FILE:-}" ]; then
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in ''|'#'*) continue ;; esac
    case "$line" in *=*) ;; *) continue ;; esac
    k="${line%%=*}"; v="${line#*=}"
    case "$k" in ''|*[!A-Za-z0-9_]*) continue ;; esac
    v="${v%\"}"; v="${v#\"}"; v="${v%\'}"; v="${v#\'}"
    [ -n "${!k:-}" ] || export "$k=$v"
  done < "$ROOT/.env"
fi
[ -n "${BUFFER_API_KEY:-}" ] || { echo "❌ .env 에 BUFFER_API_KEY 가 없습니다"; exit 2; }

gql() {
  curl -sS -X POST "$API" -H "Content-Type: application/json" \
    -H "Authorization: Bearer $BUFFER_API_KEY" \
    --data "$(jq -n --arg q "$1" '{query:$q}')"
}
q() { printf '%s' "$1" | jq -Rs .; }

media_files() { # media_files <폴더> <kind> → 올릴 파일 경로를 한 줄씩
  # 🔴 «폴더에 reel.mp4 가 있으면 릴스»(publish-buffer.sh 규칙)를 여기서 쓰면 안 된다 —
  #    카드뉴스에서 구운 릴스는 **같은 폴더**에 slide-*.png 와 reel.mp4 가 같이 산다.
  #    그래서 카드뉴스 예약본을 갱신하는데 mp4 한 개를 올려 8장을 1개로 만들 뻔했다
  #    (2026-08-26 dry-run 에서 잡았다). 무엇을 올릴지는 **예약본의 에셋 종류**가 정한다.
  local dir="$1" kind="$2"
  if [ "$kind" = "VideoAsset" ]; then
    [ -f "$dir/reel.mp4" ] || return 0
    printf '%s\n' "$dir/reel.mp4"; return 0
  fi
  # slide-10 이 생기면 사전순이 뒤집힌다 → sort -V. 인스타 캐러셀 상한 10장.
  ls "$dir"/slide-*.png 2>/dev/null | sort -V | head -10
}

# 🔴 **구분선 «—» 아래에서만 바꾼다.** 훅부에 같은 낱말이 있어도 건드리지 않는다 —
#    이 스크립트가 고치는 건 «편마다 안 바뀌는 고정 꼬리»뿐이다.
# 🔴 캡션은 **인자로** 준다 — `python3 - <<HEREDOC` 는 stdin 으로 «프로그램»을 받으므로
#    파이프로 준 캡션을 인터프리터가 먹는다. 초판이 그래서 캡션을 0자로 만들었다
#    (dry-run 이 「498자 → 0자」로 잡았다 — 보냈으면 큐 전체가 빈 캡션이 됐다).
fix_tail_line() { # fix_tail_line <슬러그> <캡션> → stdout=고친 캡션
  python3 - "$1" "$ROOT" "$2" <<'FIXPY'
import importlib.util, os, sys
slug, root = sys.argv[1], sys.argv[2]
sp = importlib.util.spec_from_file_location("_cc", os.path.join(root, "scripts", "check-comment.py"))
cc = importlib.util.module_from_spec(sp); sp.loader.exec_module(cc)
want = cc.what_we_do_for(slug)
text = sys.argv[3]
lines = text.split("\n")
sep = next((i for i, l in enumerate(lines) if l.strip() == "\u2014"), None)
if want and sep is not None:
    for i in range(sep + 1, len(lines)):
        if lines[i].strip().startswith("해외 아동발달 연구를 기반으로"):
            lines[i] = want
sys.stdout.write("\n".join(lines))
FIXPY
}

sync_one() { # sync_one <post_id> <폴더> <dry:0|1> [media:0|1] [media_only:0|1] [fix_line:0|1]
  local pid="$1" dir="$2" dry="$3" media="${4:-0}" mediaonly="${5:-0}" fixline="${6:-0}" slug
  slug="$(basename "$dir")"
  [ "$mediaonly" -eq 0 ] || media=1
  [ -d "$dir" ] || { echo "❌ 폴더 없음: $dir"; return 1; }

  local cap com; cap=""; com=""
  # 🔴 `--fix-line` 도 «예약본이 진실»이다 — 폴더의 caption.txt 를 안 읽는다.
  if [ "$mediaonly" -eq 0 ] && [ "$fixline" -eq 0 ]; then
    [ -f "$dir/caption.txt" ] || { echo "❌ caption.txt 없음: $dir"; return 1; }
    cap="$(cat "$dir/caption.txt")"
    # 🔴 안 채운 골격이 예약본에 실리는 것을 막는다 (ADR-0087 · 2026-08-31).
    #    `publish-buffer.sh` 만 막으면 반쪽이다 — 이쪽도 `firstComment` 로 가는 문이고,
    #    `--all` 은 queued.log 전부를 훑으므로 **사람이 안 보는 사이**에 지나간다.
    #    여기서는 «안 보낸다»로 바꾸지 않는다 — editPost 는 병합이 아니라 교체라
    #    비우면 이미 승인돼 올라가 있는 옛 편의 첫 댓글이 **지워진다**(위 --media-only 주석).
    #    폐기 판정은 사람 몫으로 두고, 골격만 거절한다.
    if lt_comment_is_template "$dir/comment.txt"; then
      echo "❌ $slug · comment.txt 가 **안 채운 골격**입니다 — 예약본에 실을 수 없습니다."
      grep -nE "$LT_COMMENT_TEMPLATE_RE" "$dir/comment.txt" | head -5 | sed 's/^/     /'
      echo "   → 첫 댓글은 폐지됐습니다 (ADR-0087). 지우세요:  rm $dir/comment.txt"
      return 1
    fi
    [ -s "$dir/comment.txt" ] && com="$(cat "$dir/comment.txt")"
  fi

  # ── 현재 상태 — 에셋 URL 과 인스타 type 을 그대로 되돌려 보내려고 읽는다 ──────
  local cur
  cur="$(gql "query { post(input:{id:\"$pid\"}) {
      text status dueAt
      metadata { ... on InstagramPostMetadata { type shouldShareToFeed firstComment } }
      assets { __typename ... on ImageAsset { source } ... on VideoAsset { source } }
    } }")"
  local msg; msg="$(printf '%s' "$cur" | jq -r '.errors[0].message // empty')"
  [ -z "$msg" ] || { echo "❌ $slug 조회 실패: $msg"; return 1; }

  # 🔴 2026-09-21 사고 — 예약(9/23)이던 1화가 «편집 도중» 오늘 20:53 에 발행됐다.
  #    Buffer 는 editPost 를 받으면 큐 순서를 다시 셈하면서 슬롯을 앞으로 당길 수 있다
  #    (릴스 「오분만」은 19분 뒤 나갔다 · LESSONS §2). 그래서 둘을 본다:
  #    ⓐ 손대기 «전»에 예약 상태인가  ⓑ 손댄 «뒤»에 슬롯이 그대로인가
  local was_status was_due
  was_status="$(printf '%s' "$cur" | jq -r '.data.post.status // ""')"
  was_due="$(printf '%s' "$cur" | jq -r '.data.post.dueAt // ""')"
  if [ "$was_status" != "scheduled" ]; then
    echo "🔴 $slug 은 예약본이 아닙니다 (status=$was_status) — 고칠 수 없습니다."
    echo "   이미 나간 글은 Buffer 로 못 고칩니다. 캡션은 인스타 앱에서, 그림은 교체 불가입니다."
    echo "   다시 내보내려면: 인스타에서 지우고 ./scripts/publish-buffer.sh 로 새로 적재하세요."
    return 1
  fi

  local n_assets kind ig_type
  n_assets="$(printf '%s' "$cur" | jq '.data.post.assets | length')"
  kind="$(printf '%s' "$cur" | jq -r '.data.post.assets[0].__typename // "NONE"')"
  ig_type="$(printf '%s' "$cur" | jq -r '.data.post.metadata.type // empty')"
  [ -n "$ig_type" ] || { echo "❌ $slug 인스타 type 을 못 읽었습니다"; return 1; }
  [ "$n_assets" -gt 0 ] || {
    echo "❌ $slug 에 에셋이 0개입니다 — 갱신하면 빈 채로 굳습니다."
    echo "   먼저 미디어를 복구하세요 (upload-r2.py → editPost assets)."; return 1; }

  local cur_urls; cur_urls="$(printf '%s' "$cur" | jq -r '.data.post.assets[].source')"

  # ── --media 일 때만 파일을 다시 올려 URL 을 새로 받는다 ───────────────────────
  # 🔴 R2 키에 내용 해시가 들어가므로 **안 바뀐 파일은 같은 URL 이 나온다** — 그래서
  #    아래 비교가 「그림 한 장만 바뀌었다」를 정확히 잡는다. dry-run 이면 안 올리고 URL 만 센다.
  local new_urls="" n_new=0 media_same=1
  if [ "$media" -eq 1 ]; then
    local files=()
    while IFS= read -r f; do [ -n "$f" ] && files+=("$f"); done < <(media_files "$dir" "$kind")
    [ "${#files[@]}" -gt 0 ] || { echo "❌ $slug 에 올릴 미디어가 없습니다"; return 1; }
    local up_flag=""; [ "$dry" -eq 1 ] && up_flag="--dry-run"
    new_urls="$(python3 "$ROOT/scripts/upload-r2.py" "$slug" "${files[@]}" ${up_flag:+"$up_flag"} | cut -f2)"
    n_new="$(printf '%s\n' "$new_urls" | grep -c . || true)"
    [ "$n_new" -eq "${#files[@]}" ] || {
      echo "❌ $slug 업로드 결과 수가 안 맞습니다 ($n_new/${#files[@]})"; return 1; }
    [ "$new_urls" = "$cur_urls" ] || media_same=0
  fi

  # 차이 없으면 건너뛴다 — mtime 이 아니라 **내용**으로 본다 (파일이 늘 더 새롭다)
  local cur_cap cur_com
  cur_cap="$(printf '%s' "$cur" | jq -r '.data.post.text // ""')"
  cur_com="$(printf '%s' "$cur" | jq -r '.data.post.metadata.firstComment // ""')"
  # 🔴 `--media-only` — 문안은 **예약본이 진실**이다. 읽은 것을 그대로 되돌려 보낸다.
  #    아래 되읽기 대조(`got_cap = cap`)도 이 값으로 걸리므로 «안 바뀌었나»를 실제로 잰다.
  if [ "$mediaonly" -eq 1 ]; then cap="$cur_cap"; com="$cur_com"; fi
  # 🔴 `--fix-line` — 예약본을 읽어 **고정 꼬리의 한 줄만** 갈고 나머지는 글자 그대로 되돌린다.
  if [ "$fixline" -eq 1 ]; then
    cap="$(fix_tail_line "$slug" "$cur_cap")"; com="$cur_com"
  fi
  if [ "$cur_cap" = "$cap" ] && [ "$cur_com" = "$com" ] && [ "$media_same" -eq 1 ]; then
    echo "⏭  $slug — 이미 같습니다"; return 0
  fi

  echo "▶ $slug · $kind ${n_assets}개 · type=$ig_type"
  [ "$cur_cap" = "$cap" ] || echo "   캡션 ${#cur_cap}자 → ${#cap}자"
  [ "$cur_com" = "$com" ] || echo "   첫댓글 ${#cur_com}자 → ${#com}자"
  if [ "$media_same" -eq 0 ]; then
    local changed=0 i=1
    while IFS= read -r u; do
      # 🔴 `${i}` 의 중괄호는 장식이 아니다 — bash 3.2 는 `$i번` 에서 «번»의 첫 바이트(0xEB)를
      #    변수 이름에 삼켜 `set -u` 아래 「i<0xEB>: unbound variable」로 죽는다. 그런데
      #    **로케일을 타서** 손으로 돌릴 땐 안 난다: LC_CTYPE=C 면 0xEB 가 alnum 이 아니라
      #    멀쩡히 지나가고, **파이썬이 부를 때만** 터진다(PEP 538 이 자식에게 LC_CTYPE=UTF-8 을
      #    물려준다). 2026-09-08 실측 — `retitle-queued.py` 에서 예약 4편이 여기서 떨어졌는데
      #    같은 명령을 셸에서 치면 통과했다. `ship-check.sh:938` 이 이미 겪고 적어 둔 함정이다.
      printf '%s\n' "$cur_urls" | grep -qxF "$u" || { changed=$((changed+1)); echo "   미디어 ${i}번 교체"; }
      i=$((i+1))
    done <<< "$new_urls"
    echo "   미디어 ${n_new}개 중 ${changed}개가 새 파일입니다"
  fi
  [ "$dry" -eq 0 ] || { echo "   (dry-run — 안 보냅니다)"; return 0; }

  # ── 에셋 — --media 면 새 URL, 아니면 지금 붙어 있는 것을 그대로 되돌린다 ───────
  local assets="" src_urls exp_n
  if [ "$media" -eq 1 ]; then src_urls="$new_urls"; exp_n="$n_new"
  else                        src_urls="$cur_urls"; exp_n="$n_assets"; fi
  if [ "$kind" = "VideoAsset" ]; then
    local u; u="$(printf '%s\n' "$src_urls" | head -1)"
    assets="{ video: { url: $(q "$u"), metadata: { thumbnailOffset: ${BUFFER_THUMBNAIL_MS:-0} } } }"
  else
    while IFS= read -r u; do
      [ -n "$u" ] || continue
      [ -n "$assets" ] && assets="$assets, "
      assets="$assets{ image: { url: $(q "$u") } }"
    done <<< "$src_urls"
  fi

  local fc=""; [ -n "$com" ] && fc="
        firstComment: $(q "$com")"
  local share; share="$(printf '%s' "$cur" | jq -r '.data.post.metadata.shouldShareToFeed // true')"

  local res
  res="$(gql "mutation {
    editPost(input: {
      id: $(q "$pid")
      text: $(q "$cap")
      metadata: { instagram: { type: $ig_type, shouldShareToFeed: $share$fc } }
      assets: [$assets]
    }) {
      ... on PostActionSuccess { post { id text
          assets { __typename ... on ImageAsset { source } ... on VideoAsset { source } }
          metadata { ... on InstagramPostMetadata { firstComment } } } }
      ... on MutationError { message }
    } }")"
  msg="$(printf '%s' "$res" | jq -r '.errors[0].message // .data.editPost.message // empty')"
  [ -z "$msg" ] || { echo "   ❌ 거절: $msg"; return 1; }

  # ── 되읽어 대조 — «보냈다»가 아니라 «올라간 문자열»을 본다 ────────────────────
  local got_cap got_com got_n
  got_cap="$(printf '%s' "$res" | jq -r '.data.editPost.post.text // ""')"
  got_com="$(printf '%s' "$res" | jq -r '.data.editPost.post.metadata.firstComment // ""')"
  got_n="$(printf '%s' "$res" | jq '.data.editPost.post.assets | length')"
  local ok=1
  [ "$got_cap" = "$cap" ] || { echo "   ❌ 캡션이 다르게 저장됐습니다"; ok=0; }
  [ "$got_com" = "$com" ] || { echo "   ❌ 첫 댓글이 다르게 저장됐습니다"; ok=0; }
  [ "$got_n" = "$exp_n" ] || { echo "   ❌ 에셋이 ${exp_n}개여야 하는데 ${got_n}개입니다"; ok=0; }
  # 🔴 개수만 세면 «옛 URL 이 그대로»인 것을 못 잡는다 — 미디어 교체의 실패 모드가 바로 그거다
  local got_urls; got_urls="$(printf '%s' "$res" | jq -r '.data.editPost.post.assets[].source')"
  [ "$got_urls" = "$src_urls" ] || { echo "   ❌ 에셋 URL 이 보낸 것과 다릅니다"; ok=0; }
  [ "$ok" -eq 1 ] && echo "   ✅ 반영 확인 (캡션·첫댓글·에셋 ${got_n}개)" || return 1

  # 🔴 슬롯 감시 — editPost 가 돌려준 값이 아니라 «다시 물어서» 본다
  local after now_status now_due after_err
  after="$(gql "query { post(input:{id:\"$pid\"}) { status dueAt } }")"
  after_err="$(printf '%s' "$after" | jq -r '.errors[0].message // empty')"
  now_status="$(printf '%s' "$after" | jq -r '.data.post.status // ""')"
  now_due="$(printf '%s' "$after" | jq -r '.data.post.dueAt // ""')"
  # 🔴 «못 읽음»을 «나갔음»으로 읽지 않는다 — 2026-09-21 에 rate limit 으로 status 가
  #    빈 문자열이 왔고, 가드가 「나갔습니다」라고 거짓 경보를 울렸다.
  #    조회가 실패한 것과 상태가 바뀐 것은 다른 사실이다.
  if [ -n "$after_err" ] || [ -z "$now_status" ]; then
    echo "   ⚠️  적재 뒤 상태를 못 읽었습니다${after_err:+ — $after_err}"
    echo "      «나갔다»는 뜻이 아닙니다. 잠시 뒤 직접 확인하세요."
  elif [ "$now_status" != "scheduled" ]; then
    echo "🔴🔴 $slug 이 «나갔습니다» — status=$now_status (고치는 사이에 발행됐습니다)"
    echo "     이미지는 인스타에서 교체할 수 없습니다. 사람이 판단해야 합니다."
  elif [ "$now_due" != "$was_due" ]; then
    echo "🔴 $slug 의 예약이 옮겨졌습니다: $was_due → $now_due"
    echo "   Buffer 가 큐를 다시 셈했습니다. 원하던 자리면 두고, 아니면 다시 잡으세요."
  else
    echo "   ⏰ 예약 그대로: $now_due"
  fi

  # ── 보관함 — **영상을 갈아끼웠으면 보관본도 갈아끼운다** (2026-09-02 신설 · ADR-0167) ──
  # 🔴 왜 생겼나: 사용자 지시(2026-09-01)는 「buffer에 영상을 넣은 후에는 **항상**
  #    marketing영상 폴더에 넣도록」이었는데, 기계는 `publish-buffer.sh`(새 게시물)에만
  #    걸려 있었다. 영상 **교체**는 이쪽 경로라 보관함이 조용히 옛 판을 들고 남는다 —
  #    그 폴더는 «나간 것»의 목록 노릇을 하는 곳이라, 틀린 채로 남으면 다음 사람이
  #    옛 판을 «나간 판»으로 읽는다. 사용자가 물어서 드러났다:
  #    「영상 대체하면 항상 marketing영상폴더에 영상을 올려야하는건데 이것도 시스템상으로
  #     잘 견고하게 너한테 가이드시키는지도봐」 — 안 시키고 있었다.
  # 🔴 **문안만 고친 호출에서는 안 돈다** — `media_same` 이 0일 때, 즉 파일이 실제로
  #    바뀐 교체에서만 복사한다. 캡션 동기화가 보관함 mtime 을 흔들면 안 된다.
  # 🔴 `publish-buffer.sh` 4-b 와 **같은 규칙·같은 스크립트**다(이름 규칙은 거기 한 곳).
  #    복사 실패가 교체를 되돌리지는 않는다 — 이미 올라갔고 못 무른다. 소리내어 알린다.
  if [ "$media" -eq 1 ] && [ "$media_same" -eq 0 ] && [ "$kind" = "VideoAsset" ]; then
    "$ROOT/scripts/archive-reel.sh" "$dir" || {
      echo "   ⚠️  보관함 복사가 안 됐습니다 — 교체는 됐습니다. 손으로 돌리세요:" >&2
      echo "      ./scripts/archive-reel.sh \"$dir\"" >&2
    }
  fi
}

DRY=0; MEDIA=0; MEDIAONLY=0; FIXLINE=0; ARGS=()
for a in "$@"; do
  case "$a" in
    --dry-run)   DRY=1 ;;
    --media)     MEDIA=1 ;;
    --media-only) MEDIAONLY=1; MEDIA=1 ;;
    --fix-line)  FIXLINE=1 ;;
    --all)     ARGS+=("$a") ;;
    -*)        echo "❌ 모르는 옵션: $a"; exit 1 ;;
    *)         ARGS+=("$a") ;;
  esac
done

if [ "${ARGS[0]:-}" = "--all" ]; then
  fail=0
  while IFS=$'\t' read -r _d slug _kind pid _at; do
    # 🔴 `|| true` 가 있어야 한다 — 셋 중 둘은 늘 없으므로 `ls` 가 실패하고,
    #    `pipefail` 때문에 파이프 전체가 실패로 잡혀 `set -e` 가 여기서 조용히 죽는다.
    dir="$(ls -d "$ROOT"/output/drafts/"$slug" "$ROOT"/output/approved/"$slug" \
              "$ROOT"/output/_archive/"$slug" 2>/dev/null | head -1 || true)"
    [ -n "$dir" ] || { echo "❌ $slug 폴더를 못 찾았습니다"; fail=$((fail+1)); continue; }
    sync_one "$pid" "$dir" "$DRY" "$MEDIA" "$MEDIAONLY" "$FIXLINE" || fail=$((fail+1))
  done < "$ROOT/output/queued.log"
  echo; [ "$fail" -eq 0 ] && echo "✅ 전부 반영" || { echo "❌ 실패 $fail 건"; exit 1; }
else
  PID="${ARGS[0]:?post_id 가 필요합니다}"; DIR="${ARGS[1]:?폴더가 필요합니다}"
  sync_one "$PID" "$DIR" "$DRY" "$MEDIA" "$MEDIAONLY" "$FIXLINE"
fi
