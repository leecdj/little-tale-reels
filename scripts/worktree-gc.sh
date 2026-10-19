#!/usr/bin/env bash
# 워크트리를 «지워도 되는가» 판정하고, 되는 것만 치운다.
#
# 🔴 왜 생겼나 (2026-09-02 실측 · ADR-0205):
#   워크트리가 21개 · 11GB 까지 불어나 정리했다. 「깨끗하고(미커밋 0) main 에 다 들어간」
#   12개를 지웠는데 **그중 셋이 살아 있는 세션의 작업 폴더였다.** 세 세션이 동시에 죽었다 —
#   `.claude/hooks/` 가 같이 사라져 PreToolUse 훅이 파일을 못 찾았고, 그래서 그 세션들은
#   **Bash 가 통째로 막혀 스스로 복구도 못 했다.** 한 세션이 사람을 통해 알려 와서 알았다.
#
#   🔴 그때 쓴 자가 틀렸다: **파일 mtime 30분**으로 «쓰는 중»을 쟀다.
#      세션은 파일을 한 번도 안 건드리고 그 폴더에 붙어 있을 수 있다 — 막 시작했거나,
#      읽기만 하고 있거나, 사람 답을 기다리는 중이거나. 셋 다 그 상태였다.
#      «조용하다»는 «아무도 안 쓴다»가 아니다.
#
#   🔴 옳은 자는 **프로세스의 cwd** 다. 세션이 붙어 있으면 그 디렉터리를 cwd 로 잡고 있다.
#      실측: 살아 있는 세션의 워크트리는 8개 프로세스가 잡고 있었고, 죽은 워크트리는 0이었다.
#
# 지우지 않는 조건 (하나라도 걸리면 남긴다):
#   ① 살아 있는 프로세스가 cwd 로 쓰고 있다        ← 오늘의 사고
#   ② 미커밋 변경이 있다                            (§커밋 위생 2 — 남의 것은 안 건드린다)
#   ③ 브랜치에 main 에 없는 커밋이 있다             (patch-id 로 잰다)
#   ④ 본 체크아웃에 없는 **유료 산출물**이 있다     (scenes/*.png · clips/*.mp4 ·
#      voice/*.mp3 · **reel.mp4**) — 지우면 돈으로 다시 사야 한다. 오늘 두 곳에 154개가 있었다.
#      🔴 카드뉴스(`slide-*.png` · `motion/*.mp4`)는 2026-09-04 에 늘렸다. 이 목록도
#      «편»을 릴스로만 알고 있었다 — 워크트리에서 태어난 카드뉴스 지면이 여기서도 안 보였다.
#      렌더가 공짜라도 **픽셀 재현이 안 되고**, 발행된 판과 다시 구운 판이 갈린다.
#      🔴 `reel.mp4`(완성본)는 2026-09-03 에 늘렸다. 제일 비싼데 빠져 있었다 — 다시 만들려면
#         프레임 렌더부터 합성 체인 전체다. 클립·그림·음성을 다 살려도 이게 없으면 헛일이다.
#      🔴 이 목록은 `_link-worktree.sh` 의 `LT_WT_RETURN` 과 **같아야 한다** (ADR-0236):
#         여기서 못 지우게 붙드는 파일이 곧 거기서 집으로 보내는 파일이다. 한쪽만 늘리면
#         ⓐ 여기만 늘리면 영영 못 지우는 워크트리가 생기고 ⓑ 거기만 늘리면 안 보낸 채
#         지운다. `_link-worktree.test.sh` 가 두 목록을 대조한다.
#      👉 걸렸으면 `./scripts/return-artifacts.sh` 로 집에 보내면 풀린다.
#
# 쓰는 법:
#   ./scripts/worktree-gc.sh              # 판정만 (기본 · 아무것도 안 지운다)
#   ./scripts/worktree-gc.sh --remove     # 지워도 되는 것만 지운다
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1
ROOT="$PWD"
# 🔴 «본 체크아웃»은 지금 폴더가 아니다 — 이 스크립트는 워크트리 안에서도 돈다.
#    `git worktree list` 의 **첫 줄**이 본 체크아웃이다(git 규약). 유일본 판정의
#    기준도 여기다 — 처음 짤 때 `$PWD` 를 써서 본 체크아웃이 목록에 끼어 나왔다.
MAIN_WT="$(git worktree list --porcelain | sed -n '1s/^worktree //p')"
REMOVE=0
case "${1:-}" in
  --remove) REMOVE=1 ;;
  -h|--help) sed -n '1,32p' "$0"; exit 0 ;;
  "") ;;
  *) echo "❌ 모르는 인자: $1"; exit 1 ;;
esac

git fetch -q origin 2>/dev/null || true

# 🔴 **`lsof` 가 없으면 지우지 않는다.** 없으면 ①(살아 있는 세션)이 **항상 0**이 되어
#    조용히 통과한다 — 그건 이 스크립트가 막으려는 사고 그 자체다. 「검사할 게 없었다」는
#    「통과」가 아니다(CLAUDE.md §9). 판정만 하는 기본 모드는 돌되, 크게 알린다.
if ! command -v lsof >/dev/null 2>&1; then
  echo "🔴 lsof 가 없습니다 — «살아 있는 세션이 쓰는 중»을 **잴 수 없습니다.**" >&2
  echo "   이 검사 없이 지우면 2026-09-02 사고(세 세션이 동시에 죽었다)가 그대로 재발합니다." >&2
  [ "$REMOVE" = 1 ] && { echo "   → --remove 는 거부합니다. 손으로 지우기 전에 산 세션에 물어보세요." >&2; exit 3; }
  echo "   → 판정만 합니다. 아래 «지워도 된다»는 **①을 못 본 판정**입니다." >&2
fi

# 살아 있는 세션이 잡고 있는 경로 — 한 번만 훑는다(lsof 는 느리다)
CWDS="$(lsof -d cwd -F n 2>/dev/null | sed -n 's/^n//p' || true)"

KEEP=0; GONE=0; CAND=""
printf '%-34s %-6s %s\n' "워크트리" "크기" "판정"
printf '%s\n' "──────────────────────────────────────────────────────────────────────"

while IFS=$'\t' read -r W B; do
  [ -n "$W" ] || continue
  [ "$W" = "$MAIN_WT" ] && continue
  N="$(basename "$W")"
  # ⑤ 러너의 집 — cockpit-main 은 이름으로 남긴다 (ADR-0718 · 설계서 §3-9 D1: 러너·제안자·시계 셋·원장이 거기 산다).
  #    막 만든 직후엔 ①~④ 어느 것도 안 걸려 «지워도 된다»로 찍힐 수 있다 — 비어 보여도 안 쓰는 게 아니다(ADR-0205 의 정신).
  if [ "$N" = "cockpit-main" ]; then
    KEEP=$((KEEP + 1)); printf '%-34s %-6s %s\n' "$N" "$(du -sh "$W" 2>/dev/null | cut -f1 | tr -d ' ')" "🔴 러너의 집 (ADR-0718) — 지우지 않는다"; continue
  fi
  SZ="$(du -sh "$W" 2>/dev/null | cut -f1 | tr -d ' ')"
  WHY=""

  # ① 살아 있는 세션이 쓰는가 — **제일 먼저 본다**
  # 🔴 `grep -q` 를 쓰지 않는다: `set -o pipefail` 아래서 `-q` 가 조기 종료하면 앞의
  #    `printf` 가 SIGPIPE(141)로 죽고 **파이프라인 전체가 «거짓»이 된다.** 이 검사를
  #    처음 짤 때 정확히 그래서 헛돌았다 — 살아 있는 세션의 워크트리를 「지워도 된다」고
  #    찍었다. 세는 검사(`-c`)로 받아 값으로 판정한다.
  HIT="$(printf '%s\n' "$CWDS" | grep -cE "/worktrees/$N(/|\$)" || true)"
  [ "${HIT:-0}" -gt 0 ] && WHY="🔴 살아 있는 세션이 쓰는 중 (cwd · 프로세스 ${HIT}개)"

  # ② 미커밋
  if [ -z "$WHY" ]; then
    D="$(git -C "$W" status --porcelain 2>/dev/null | wc -l | tr -d ' ')"
    [ "${D:-0}" -gt 0 ] && WHY="🔴 미커밋 ${D}건"
  fi

  # ③ main 에 없는 커밋
  if [ -z "$WHY" ] && [ "$B" != "DETACHED" ]; then
    U="$(git cherry origin/main "$B" 2>/dev/null | grep -c '^+' || true)"
    [ "${U:-0}" -gt 0 ] && WHY="🔴 main 에 없는 커밋 ${U}개"
  fi

  # ④ 유료 산출물의 유일본
  if [ -z "$WHY" ]; then
    MISS=0
    while IFS= read -r P; do
      REL="${P#$W/}"
      [ -e "$MAIN_WT/$REL" ] || MISS=$((MISS + 1))
    done < <(find "$W/output" \( -path '*/scenes/*.png' -o -path '*/clips/*.mp4' \
                                 -o -path '*/voice/*.mp3' -o -path '*/reel.mp4' \
                                 -o -path '*/slide-*.png' -o -path '*/motion/*.mp4' \) -type f 2>/dev/null)
    # 🔴 **출구를 같이 말한다** (2026-09-03 · ADR-0236). 이 조건은 «막기»만 하고
    #    푸는 길이 없어서, 걸린 워크트리는 영영 못 지우는 자리가 된다 — 21개·11GB 가
    #    그렇게 쌓였다. 산출물을 집으로 보내면 이 조건이 스스로 풀린다.
    [ "$MISS" -gt 0 ] && WHY="🔴 유일본 산출물 ${MISS}개 — ./scripts/return-artifacts.sh 로 집에 보내면 풀린다"
  fi

  if [ -n "$WHY" ]; then
    KEEP=$((KEEP + 1)); printf '%-34s %-6s %s\n' "$N" "$SZ" "$WHY"
  else
    GONE=$((GONE + 1)); printf '%-34s %-6s %s\n' "$N" "$SZ" "✅ 지워도 된다"
    CAND="$CAND$N"$'\n'
  fi
done < <(git worktree list --porcelain \
         | awk '/^worktree /{w=$2} /^branch /{print w"\t"$2} /^detached/{print w"\tDETACHED"}')

echo
if [ "$REMOVE" != 1 ]; then
  echo "▶ 판정만 했습니다 — 남길 것 $KEEP · 지워도 되는 것 $GONE"
  [ "$GONE" -gt 0 ] && echo "   지우려면: ./scripts/worktree-gc.sh --remove"
  exit 0
fi

[ "$GONE" -gt 0 ] || { echo "▶ 지울 것이 없습니다"; exit 0; }
printf '%s' "$CAND" | while IFS= read -r N; do
  [ -n "$N" ] || continue
  # 🔴 **지우기 직전에 한 번 더 본다.** 판정과 삭제 사이에 세션이 붙을 수 있다 —
  #    이 레포가 §커밋 위생 4 에서 배운 그 창이다(세는 순간과 쓰는 순간이 다르다).
  H2="$(lsof -d cwd -F n 2>/dev/null | sed -n 's/^n//p' \
        | grep -cE "/worktrees/$N(/|\$)" || true)"
  if [ "${H2:-0}" -gt 0 ]; then
    echo "  ⏭  $N — 방금 세션이 붙었습니다. 안 지웁니다"
    continue
  fi
  git worktree remove --force ".claude/worktrees/$N" >/dev/null 2>&1 \
    && echo "  ✓ 제거  $N" || echo "  ❌ 못 지움  $N"
done
git worktree prune
echo "▶ 남은 워크트리 $(git worktree list | wc -l | tr -d ' ')개 · $(du -sh .claude/worktrees 2>/dev/null | cut -f1)"
