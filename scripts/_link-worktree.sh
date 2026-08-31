#!/usr/bin/env bash
# 🔴 새 워크트리에 **본 체크아웃의 gitignore 산출물**을 잇는다 — 한 군데서만 한다.
#
# 왜 생겼나 (2026-08-28 · 같은 병의 **두 번째** 재발):
#   CLAUDE.md §「세션이 여럿이다」 8 이 이미 정확히 적어 뒀다 —
#   «격리되는 건 강제만이 아니다 — 설정도 같이 격리된다».
#   그런데 그때 심은 기계(`_link-env.sh`)는 **`.env` 한 자리에만** 있었다.
#   규칙은 넓고 기계는 좁았다. §6·§8 이 반복해서 배운 그 모양 그대로다.
#
#   실측: 새 워크트리에서 `scripts/speech-rate.py --measure` 가 「잰 행이 0개」로 죽었다.
#   원장(`voice/.lines.json`)은 **추적되는데** 그 짝인 `voice/*.mp3` 는 `.gitignore` 의
#   `*.mp3` 에 걸려 `git worktree add` 가 안 가져왔다. 사람이 손으로 293개를 이어서 넘어갔다.
#   👉 «추적되는 원장 + 안 추적되는 짝» 인 자리는 **전부** 같은 병을 앓는다.
#      그리고 이 병은 안 터진다 — 표본이 0이 될 뿐이라 §9 의 «조용히 틀리는» 자리다.
#
# 쓰는 법:  . "$(dirname "$0")/_link-worktree.sh"   →  lt_link_worktree <워크트리경로>
#           (`.env` + 산출물을 **같이** 잇는다. 부르는 쪽은 이 한 줄만 안다)

# 🔴 `.env` 판정은 `_link-env.sh` 에 그대로 둔다 — 여기로 옮기지 않는다.
#    (`${BASH_SOURCE}` 가 없는 셸에서 손으로 source 할 때를 위해 `$0` 로 떨어진다)
. "$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)/_link-env.sh"

# ══ 무엇을 잇나 ═══════════════════════════════════════════════════════════
# 형식:  <편 폴더 안의 하위 폴더>:<glob>:<사람이 읽을 이름>
#
# 🔴 여기 적힌 것만 잇는다. 고르는 기준은 둘 다 만족하는 것:
#    ① **다시 굽는 게 비싸다** (외부 API 호출·돈). 로컬에서 공짜로 다시 나오는 건 안 잇는다.
#    ② **짝인 원본이 추적된다** — 그래야 아래 「대본이 갈린 편은 건너뛴다」가 성립한다.
#
# 🔴 일부러 **안** 잇는 것과 그 이유:
#    · `frames/*.png`  — 렌더 게이트(check-render·check-fonts·check-style-pair)가
#      **바로 이 파일을 보고 판정한다.** 게이트의 입력을 미리 깔아 두면, 내 렌더가
#      조용히 실패해도 본 체크아웃의 옛 프레임으로 게이트가 통과한다. 게다가 로컬
#      헤드리스 렌더는 공짜다 — 위 ①에 걸린다.
#    · `*.mp4` · `capcut/` · `motion/` — 완성본·인계 팩이다. 편당 수십 MB 인데
#      워크트리에서 참고할 일이 없다(「완성본은 잘라 쓴다, 다시 굽지 않는다」).
#    · `.env` 를 뺀 나머지 설정 — `_link-env.sh` 몫이다.
LT_WT_ARTIFACTS="
voice:*.mp3:음성 조각
scenes:*.png:장면 그림
"

# ══ 왜 심볼릭 링크가 아니라 복제인가 ═══════════════════════════════════════
# `.env` 는 **설정**이라 링크가 맞다 — 키를 돌리면 워크트리 전부가 같이 따라가야 한다.
# 산출물은 반대다. 파이프라인이 **같은 이름에 덮어쓴다**:
#   `gen-voice-onetake.py` 는 ffmpeg 로 `voice/v-3-0.mp3` 를 그대로 다시 굽고,
#   `gen-scene.sh` 는 `scenes/cut3.png` 를 그대로 다시 굽는다.
# 링크였다면 그 덮어쓰기가 **본 체크아웃의 마스터를 뚫고 나간다** — 워크트리에서 한
# 컷만 다시 구웠는데 본 체크아웃의 편이 바뀌고, 게이트는 전부 통과한다.
# §커밋 위생 4 가 이름 붙인 그 사고(「두 세션이 동시에 렌더하자 한 편의 착지 카드가
# 다른 편 내용으로 나갔다」)를 **새 경로로 하나 더 만드는 셈**이다.
#
# 그래서 APFS 복제(`cp -c` clonefile)를 쓴다: 만드는 건 링크만큼 싸고(디스크 0),
# 쓰는 순간 갈라진다. APFS 가 아니면 진짜 복사로 떨어진다 — 느려도 **안 뚫린다**.
LT_COPY_MODE=""

lt__copy_artifact() {
  local src="$1" dst="$2"
  if [ "$LT_COPY_MODE" != "copy" ] && cp -c "$src" "$dst" 2>/dev/null; then
    LT_COPY_MODE="clone"; return 0
  fi
  # 🔴 `-p` 로 **시각을 지킨다** (2026-08-29 · P7 이 생기면서 mtime 이 판정에 쓰인다).
  #    `check-scene-sync.py` 는 «그림을 언제 구웠나»를 `scenes/*.png` 의 mtime 으로 읽는다.
  #    맨 `cp` 는 그 시각을 «지금»으로 갈아엎어서, 워크트리에서는 이 검사가 과거를 통째로
  #    잃고 **조용히 아무것도 못 보게** 된다. `cp -c`(위 갈래)는 원래 시각을 지킨다 — 실측.
  if cp -p "$src" "$dst" 2>/dev/null; then LT_COPY_MODE="copy"; return 0; fi
  return 1
}

# ══ 원본이 갈린 자리는 건너뛴다 ════════════════════════════════════════════
# 산출물은 **추적되는 원본에서 파생된 것**이다. 원본이 두 체크아웃에서 다르면 그 산출물은
# 이 워크트리 것이 아니다 — 가져오면 「낡은 그림 위에 새 대본」이 되고, 그건 안 터진다.
# 그래서 ①워크트리 HEAD ↔ 본 체크아웃 HEAD 의 추적 파일이 같은가 ②본 체크아웃에 안
# 커밋된 변경이 없는가 를 보고, 갈린 자리는 **안 가져오고 말한다.**
#
# 🔴 판정 단위는 «편»이 아니라 **산출물이 든 하위 폴더**다. 짝이 되는 원본이 바로 옆에
#    있기 때문이다 — `voice/*.mp3` 의 원본은 `voice/.lines.json`(무슨 목소리·속도·
#    문장으로 구웠는지가 그대로 적혀 있다) 이고, `scenes/*.png` 의 원본은
#    `scenes/*.prompt.txt` 다. 편 단위로 보면 같은 편의 `caption.txt` 한 줄이 갈렸다는
#    이유로 멀쩡한 음성 21개를 통째로 버린다 (실측: 12편 중 6편이 그렇게 걸렸다).
lt__drifted_eps() {
  local wt="$1" main="$2" mainhead="$3"
  {
    git -C "$main" status --porcelain -z -- output/ 2>/dev/null \
      | tr '\0' '\n' | sed 's/^...//'
    git -C "$wt" diff --name-only -z "HEAD" "$mainhead" -- output/ 2>/dev/null \
      | tr '\0' '\n'
  } | awk -F/ 'NF>=4 && $1=="output" {print $1"/"$2"/"$3"/"$4}' | sort -u
}

# lt_link_artifacts <워크트리경로>
#   · 이미 있는 파일은 **안 건드린다** (§커밋 위생 2 — 남이 둔 것일 수 있다)
#   · 워크트리에 **없는 폴더는 안 만든다** — 채우는 것이지 되살리는 게 아니다.
#     (그 브랜치가 지운 편을 여기서 부활시키면 `check-deleted.py` 와 싸운다)
lt_link_artifacts() {
  local wt="$1" main wtabs mainhead drifted summary="" total=0 drift_n=0 fail_n=0 samples=""
  main="$(lt_main_checkout)" || return 0
  wtabs="$(cd "$wt" 2>/dev/null && pwd)" || return 0
  if [ "$wtabs" = "$main" ]; then return 0; fi
  [ -d "$main/output" ] || return 0
  mainhead="$(git -C "$main" rev-parse --verify --quiet HEAD 2>/dev/null)" || return 0
  [ -n "$mainhead" ] || return 0

  drifted="$(lt__drifted_eps "$wtabs" "$main" "$mainhead")"

  local spec sub pat label d ep src dst n
  # 🔴 glob 으로 돈다 — `git ls-files` 를 루프에 그대로 쓰면 한글 편 폴더를 건너뛴다(§9 ②).
  #    이 레포는 편 폴더가 **전부** 한글이라 그 병이 «가끔»이 아니라 항상이다.
  while IFS=: read -r sub pat label; do
    if [ -z "$sub" ]; then continue; fi
    n=0
    for d in "$main"/output/*/*/"$sub"; do
      [ -d "$d" ] || continue
      ep="${d#$main/}"; ep="${ep%/$sub}"
      [ -d "$wtabs/$ep/$sub" ] || continue
      if printf '%s\n' "$drifted" | grep -qFx "$ep/$sub"; then
        drift_n=$((drift_n + 1)); continue
      fi
      for src in "$d"/$pat; do
        [ -f "$src" ] || continue
        dst="$wtabs/$ep/$sub/$(basename "$src")"
        if [ -e "$dst" ]; then continue; fi
        if lt__copy_artifact "$src" "$dst"; then
          n=$((n + 1))
          [ -n "$samples" ] || samples="$ep/$sub/$(basename "$src")"
        else
          fail_n=$((fail_n + 1))
        fi
      done
    done
    if [ "$n" -gt 0 ]; then
      summary="$summary · $label $n"
      total=$((total + n))
    fi
  done <<EOF
$LT_WT_ARTIFACTS
EOF

  if [ "$total" -gt 0 ]; then
    echo "   🎞 본 체크아웃에서 가져왔습니다${summary} (${LT_COPY_MODE:-copy} · gitignore 라 커밋되지 않습니다)"
  fi
  if [ "$fail_n" -gt 0 ]; then
    echo "   🔺 $fail_n 개를 못 가져왔습니다 — 손으로 확인하세요"
  fi
  # 🔴 갈린 편은 **말한다.** 조용히 비워 두면 「왜 여긴 그림이 없지」를 다시 추적하게 된다.
  if [ "$drift_n" -gt 0 ]; then
    echo "   🔺 $drift_n 곳은 본 체크아웃과 추적 원본이 달라 안 가져왔습니다 — 여기서 다시 구우세요"
  fi

  # 🔴 «가져오고 나서도 무시되나»를 그 자리에서 본다. 산출물이 추적 대상이 되면
  #    다음 세션의 `branch-finish.sh` 가 「커밋 안 된 게 있다」로 막힌다 (§7 실측).
  if [ -n "$samples" ] && ! git -C "$wtabs" check-ignore -q "$samples"; then
    echo "   🔴 가져온 산출물을 **gitignore 가 안 잡습니다** ($samples) — 커밋되기 전에 .gitignore 를 고치세요"
  fi
  return 0
}

# lt_link_worktree <워크트리경로>
#   워크트리를 파는 길은 둘이다 (`branch-start.sh --worktree` · `worktree-attach.sh`).
#   🔴 둘 다 **이 함수 하나만** 부른다 — 한쪽만 고치면 다른 길로 같은 사고가 난다.
lt_link_worktree() {
  local wt="$1"
  lt_link_env "$wt"
  lt_link_artifacts "$wt"
}
