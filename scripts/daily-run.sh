#!/usr/bin/env bash
# Little Tale 마케팅 — 매일 자동 실행 (생성 → 알림 → 게시)
#
# 사용법:
#   ./scripts/daily-run.sh create     # 카드뉴스 1건 생성 → drafts + 알림
#   ./scripts/daily-run.sh publish    # approved 중 미게시분을 인스타 게시
#   ./scripts/daily-run.sh trends     # 유튜브 트렌드 갱신만
#   ./scripts/daily-run.sh weekly     # 월요일 배치: 트렌드 갱신 + 카드뉴스 5편
#
# cron 등록은 ./scripts/setup-cron.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
mkdir -p logs output/drafts output/approved
LOG="logs/$(date +%F).log"
say(){ printf '[%s] %s\n' "$(date +%T)" "$1" | tee -a "$LOG"; }
notify(){ osascript -e "display notification \"$2\" with title \"$1\"" 2>/dev/null || true; }

# 「승인 대기 재고」를 셀 때 intro 편은 빼야 한다.
#
# 🔴 왜 (2026-08-18): intro 는 프로필 **상단 고정 3칸** 전용이고 정원이 3편이다
#    ([ADR-0024](../docs/decisions/)). 매일 리듬(격일 카드뉴스↔릴스)에 안 낀다 —
#    즉 「오늘 몫을 이미 만들었다」의 증거가 아니다. 그런데 가드는 `slide-0.png` 만
#    보므로 intro 를 그 증거로 센다. 그대로 두면 intro 3편이 승인 대기하는 동안
#    `create` 가 매일 멈춘다 — 오늘 아침에 7일치를 날린 것과 **똑같은 사고**가
#    문만 바꿔 다시 난다.
#    기각한 반대 논거: 「승인 안 된 게 쌓여 있으면 뭐든 멈추는 게 맞다」 — 상한이 있는
#    자산에는 안 맞는다. intro 는 정원 3편이라 무한히 쌓일 수 없다.
is_intro(){ [ "$(jq -r '.kind // ""' "${1%/}/meta.json" 2>/dev/null || echo "")" = "intro" ]; }

# 초안 폴더 목록 — 항상 이걸 쓴다. `ls -1d output/drafts/*/` 를 쓰면 안 된다.
#
# 🔴 왜 (2026-08-18): 폴더가 하나도 없으면 glob 이 안 맞아 `ls` 가 **exit 1** 을 낸다.
#    `set -o pipefail` 이 그 코드를 파이프라인 밖으로 올리고 `set -e` 가 스크립트를
#    죽인다. `2>/dev/null` 은 stderr 만 지우지 **종료코드는 못 지운다.**
#    하필 우리가 유도하는 상태에서 터진다 — 새 알림을 받은 사람이 대기분을 승인·정리하면
#    `drafts` 가 비고, 그 다음 크론부터 매일 여기서 죽는다. 알림도 못 보낸다(죽는 지점이
#    notify 보다 앞이다). 오늘 고친 「조용한 정지」가 한 줄 아래로 옮겨갈 뻔했다.
#    `find` 는 빈 디렉터리에서 exit 0 이고, 이 파일 46행이 이미 그 판본을 쓰고 있었다.
#    ⚠️ 출력에 후행 슬래시가 없다 — 경로를 이을 땐 "$D/파일" 처럼 슬래시를 직접 넣는다.
list_drafts(){ find output/drafts -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort; }

# comm -13 결과에서 «새 폴더 하나»를 고른다. 둘 이상이면 조용히 버리지 않고 알린다.
pick_new(){ # pick_new <BEFORE파일> → 마지막 새 폴더 (없으면 빈 문자열)
  local news count
  news="$(comm -13 "$1" <(list_drafts))"
  count="$(printf '%s' "$news" | grep -c . || true)"
  # 🔴 경고는 stderr 로 뺀다. 이 함수의 stdout 은 NEWD 로 «캡처»되므로 여기에 한 줄이라도
  #    쓰면 그게 폴더 경로에 섞여 들어간다 (테스트가 잡았다).
  [ "$count" -gt 1 ] && say "⚠️ 새 폴더가 ${count}개입니다 — 마지막 것만 씁니다: $(printf '%s' "$news" | tr '\n' ' ')" >&2
  printf '%s\n' "$news" | tail -1
}

case "${1:-create}" in

trends)
  say "유튜브 트렌드 수집 시작"
  ./scripts/collect-youtube.sh >>"$LOG" 2>&1 && say "트렌드 수집 완료" \
    || { say "트렌드 수집 실패 (아래 계속 진행)"; }
  ;;

weekly)
  # 🔴 카드뉴스 트랙 보관 (2026-09-07 · ADR-0348) — make-cardnews 스킬과 check-slides.py 가 scripts/_archive/ 에 있다.
  #    이 모드는 크론에 남아 있어도 조용히 틀리지 않고 여기서 멈춘다.
  [ -f scripts/check-slides.py ] || { echo "🔴 카드뉴스 트랙 보관(ADR-0348) — ${1:-create} 모드는 돌지 않는다"; exit 0; }
  # 월요일 아침 배치 — 트렌드를 새로 보고 그 주 카드뉴스 5편을 한 번에 만든다.
  # 매일 1편씩 만들면 그날의 트렌드가 아니라 "그 주 월요일의 트렌드"로 어차피 만들어진다.
  # 한 번에 만들면 다섯 편의 레시피·팔레트·CTA 순번이 서로 안 겹치게 짤 수 있다.
  say "주간 배치 시작 — 트렌드 갱신 + 카드뉴스 5편"
  ./scripts/collect-youtube.sh >>"$LOG" 2>&1 && say "트렌드 수집 완료" || say "트렌드 수집 실패 (계속 진행)"
  # 수집 직후 인덱스 갱신 — 같은 키워드가 매주 다시 들어와야 시계열(growth)이 생긴다
  ./scripts/collect-shorts.sh >>"$LOG" 2>&1 && say "쇼츠 수집 완료" || say "쇼츠 수집 실패 (계속 진행)"
  python3 scripts/lt-index.py ingest 'data/shorts/*.json' 'data/youtube/*.json' 'data/research/*.json' \
    --db data/index.db >>"$LOG" 2>&1 && say "인덱스 갱신 완료" || say "인덱스 갱신 실패 (계속 진행)"
  # --from-db 는 조회수가 아니라 **댓글 수** 상위 + 기둥 매핑된 영상만 고른다.
  # --from-json(조회수 상위)은 연예인 육아 예능만 긁어와 육아 고민 언어가 2.4%였다(2026-08-07).
  ./scripts/collect-comments.sh --from-db --top 20 >>"$LOG" 2>&1 \
    && python3 scripts/lt-index.py ingest-comments 'data/comments/*.json' --db data/index.db >>"$LOG" 2>&1 \
    && say "댓글 수집·적재 완료" || say "댓글 수집 실패 (계속 진행)"
  python3 scripts/viz-duration.py --db data/index.db --out out/duration.svg >>"$LOG" 2>&1 \
    && bash scripts/viz-render.sh out/duration.svg >>"$LOG" 2>&1 || say "길이 차트 실패 (계속 진행)"
  python3 scripts/viz-coverage.py --topics docs/TOPICS.md --log data/log.jsonl --out out/coverage.svg >>"$LOG" 2>&1 \
    && bash scripts/viz-render.sh out/coverage.svg >>"$LOG" 2>&1 || say "커버리지 차트 실패 (계속 진행)"
  # 생성 경로가 둘이라 재고 기준도 둘 다 같아야 한다 — intro 는 여기서도 뺀다(is_intro 주석)
  HAVE=0
  while IFS= read -r d; do is_intro "$d" || HAVE=$((HAVE+1)); done \
    < <(list_drafts)
  NEED=$((5 - HAVE)); [ "$NEED" -lt 0 ] && NEED=0
  # ⚠️ 중괄호 필수 — macOS bash 3.2 는 "$HAVE편" 을 변수명 `HAVE편` 으로 읽어 set -u 에서 죽는다.
  say "승인 대기 ${HAVE}편 → ${NEED}편 추가 생성"
  for n in $(seq 1 "$NEED"); do
    say "  ($n/$NEED) 생성 중"
    # ⚠️ 완료 폴더를 ls -dt(수정시각)로 잡으면 안 된다 — 기존 편을 손보면 그게 최신이 되어
    #    새 편을 놓친다(2026-08-06 실측: 배치가 기존 편을 "완료"로 오보). 실행 전 목록과 비교한다.
    BEFORE="$(mktemp)"; list_drafts > "$BEFORE"
    claude -p "make-cardnews 스킬로 카드뉴스 1건을 끝까지 만들어 output/drafts/ 에 넣어줘.
1장은 hook(팝업북) 고정이다 — cover 를 쓰지 않는다 (DESIGN-STANDARD §1-2).
docs/RECIPES.md 에서 최근 3건과 다른 레시피를, docs/DESIGN-STANDARD.md §1-2 에서 최근 3건과 다른 팔레트 세트(P1~P4)를 고른다.
CTA 문구는 docs/CTA-VARIANTS.md 의 순번(V1→V2→V3→V4)을 이어서 쓰고 slides.json 마지막 슬라이드에 variant 를 적는다.
Phase 3-5(humanizer + 논리·문형 검수)를 반드시 거치고, 🔴 항목이 남으면 렌더하지 마라.
주제는 'python3 scripts/viz-coverage.py --topics docs/TOPICS.md --log data/log.jsonl --list-gaps' 를 먼저 돌려 나온 공백 칸 중에서, data/trends 최신 신호와 가장 맞닿는 것으로 정해라.
다섯 편은 서로 다른 서브토픽이어야 한다 (check-slides.py A5 가 최근 3편과 겹치면 막는다).
caption.txt 도 함께 저장해. reach.json 도 make-reach.py 로 만들어 — 없으면 규칙 18이 무조건 막는다(Phase 4-6).
사람 확인 없이 끝까지 진행하고 마지막에 폴더 경로만 한 줄로 출력해." \
      --permission-mode acceptEdits >>"$LOG" 2>&1 || true
    # 새로 생긴 폴더만 잡고, 3종 파일이 다 있어야 완료로 친다
    NEWD="$(pick_new "$BEFORE")"; rm -f "$BEFORE"
    if [ -n "$NEWD" ] && [ -f "$NEWD/slide-0.png" ] && [ -f "$NEWD/slides.json" ] && [ -f "$NEWD/caption.txt" ]; then
      say "  ($n/$NEED) 완료 — $NEWD"
      # 🔴 자동 검수 게이트 — 통과해야 폰으로 간다.
      #    Phase 3-5는 스킬 문서에만 있어 무인 실행에서 건너뛰어도 몰랐다(감사 BKL-P1-001).
      #    사람 눈이 유일한 검출기가 되지 않도록 여기서 기계로 막는다.
      if python3 scripts/check-slides.py "${NEWD%/}" --log data/log.jsonl --append-log >>"$LOG" 2>&1 \
         && python3 scripts/check-render.py "${NEWD%/}" >>"$LOG" 2>&1; then
        # 🔴 초안을 폰으로 밀지 않는다 (ADR-0029). 확정은 챗에서 하고, 폰은 확정 뒤에만 쓴다.
        #    예전엔 여기서 바로 쐈고, 그래서 «뭐가 확정본이고 뭐가 초안인지» 폰에서 안 보였다.
        say "  ($n/$NEED) 확정 대기 — 챗에서 확정하면 ship-check.sh → next-slot.py → publish-buffer.sh 로 큐에 들어갑니다"
      else
        say "  ($n/$NEED) ❌ 검수 실패 → 폰 전송 안 함. 로그: $LOG"
        notify "Little Tale 마케팅" "검수 실패 · $(basename "${NEWD%/}")"
      fi
    else
      say "  ($n/$NEED) ❌ 미완성 — ${NEWD:-새 폴더 없음} (slide-0/slides.json/caption.txt 중 누락). 로그: $LOG"
    fi
  done
  say "주간 배치 완료"
  notify "Little Tale 마케팅" "이번 주 카드뉴스 준비됨 — 승인해 주세요"
  ;;

create)
  # 🔴 카드뉴스 트랙 보관 (2026-09-07 · ADR-0348) — make-cardnews 스킬과 check-slides.py 가 scripts/_archive/ 에 있다.
  #    이 모드는 크론에 남아 있어도 조용히 틀리지 않고 여기서 멈춘다.
  [ -f scripts/check-slides.py ] || { echo "🔴 카드뉴스 트랙 보관(ADR-0348) — ${1:-create} 모드는 돌지 않는다"; exit 0; }
  # 승인 대기 초안이 있으면 중복 생성하지 않는다.
  #
  # 🔴 2026-08-18: 이 가드가 «조용히» 파이프라인을 세웠다. 09:00 크론 7회가 전부
  #    "생성 건너뜀"으로 끝났고(logs/*.log 실측), 그동안 폰으로 아무것도 안 갔다.
  #    맥 알림은 몇 초 뒤 사라지고 로그는 아무도 안 읽으니 «멈춤»이 안 보였다.
  #    가드는 그대로 둔다(재고를 쌓지 않는 게 맞다) — 대신 **밀렸다는 걸 폰으로 알린다.**
  #    정지는 알려야 정지다.
  PENDING=(); INTRO=0
  while IFS= read -r d; do
    [ -f "$d/slide-0.png" ] || continue
    if is_intro "$d"; then INTRO=$((INTRO+1)); continue; fi   # 정원 3편 · 매일 리듬 밖
    PENDING+=("$d")
  done < <(list_drafts)
  [ "$INTRO" -gt 0 ] && say "(intro ${INTRO}편은 재고에서 제외 — 상단 고정 3칸 전용)"
  if [ "${#PENDING[@]}" -gt 0 ]; then
    OLDEST="$(basename "${PENDING[0]%/}")"
    # 슬러그 앞 YYYY-MM-DD 로 나이를 센다 (폴더 mtime 은 편을 손보면 오늘이 되어 못 쓴다)
    AGE="$(python3 -c 'import datetime,re,sys
m = re.match(r"(\d{4}-\d{2}-\d{2})", sys.argv[1])
print((datetime.date.today() - datetime.date.fromisoformat(m.group(1))).days if m else -1)' "$OLDEST" 2>/dev/null || echo -1)"
    say "승인 대기 ${#PENDING[@]}편 → 생성 건너뜀 (가장 오래된 편: $OLDEST · ${AGE}일째)"
    notify "Little Tale 마케팅" "승인 대기 ${#PENDING[@]}편 · 생성 멈춤"
    ./scripts/send-telegram.sh --text "확정 대기 초안이 ${#PENDING[@]}편 쌓여 있어요.
가장 오래된 건 «$OLDEST» — ${AGE}일째예요.

새 카드뉴스 생성이 그동안 멈춰 있어요. 챗에서 확정하거나 정리해 주세요." >>"$LOG" 2>&1 \
      || say "텔레그램 미설정 — 폰 알림 건너뜀 (docs/PHONE-APPROVAL.md)"
    exit 0
  fi
  say "카드뉴스 자동 생성 시작 (claude headless)"
  # 생성 «전» 목록을 떠둔다 — 아래에서 새로 생긴 폴더만 골라내는 기준이다
  BEFORE="$(mktemp)"; list_drafts > "$BEFORE"
  # Claude Code 헤드리스로 make-cardnews 파이프라인 실행
  claude -p "make-cardnews 스킬로 오늘의 카드뉴스 1건을 끝까지 만들어 output/drafts/ 에 넣어줘.
docs/RECIPES.md 규칙대로 최근 3건과 다른 레시피를 고르고, 주제는 'python3 scripts/viz-coverage.py --topics docs/TOPICS.md --log data/log.jsonl --list-gaps' 로 나온 공백 칸 중 data/trends 최신 신호와 가장 맞닿는 것으로 정해.
Phase 3-5(humanizer + 논리·문형 검수)를 반드시 거치고, 🔴 항목이 남으면 렌더하지 마라.
만든 뒤 ./scripts/check-slides.py <폴더> 를 돌려 통과할 때까지 고쳐라 — 실패하면 폰으로 안 간다.
캡션도 caption.txt 로 함께 저장해. reach.json 도 make-reach.py 로 만들어(없으면 규칙 18 실패, Phase 4-6). 사람 확인 없이 끝까지 진행하고, 마지막에 만든 폴더 경로만 한 줄로 출력해." \
    --permission-mode acceptEdits >>"$LOG" 2>&1 \
    && { say "생성 완료"; notify "Little Tale 마케팅" "새 카드뉴스 초안이 나왔어요 · 승인해주세요"; } \
    || { say "생성 실패 — 로그 확인: $LOG"; notify "Little Tale 마케팅" "카드뉴스 생성 실패"; exit 1; }
  # 폰으로 초안 전송 — «방금 만든 폴더»만 본다.
  # 🔴 예전엔 output/drafts/*/ 를 훑어 첫 폴더를 보냈다. 글롭은 사전순이라 새 편이 아니라
  #    «이름이 제일 앞선 편»이 잡힌다 — 지금 상태로 돌리면 11일 전 초안이 폰으로 갔다.
  #    weekly) 가 이미 comm -13 으로 푼 문제인데 create) 에만 안 들어와 있었다 (2026-08-18).
  NEWD="$(pick_new "$BEFORE")"; rm -f "$BEFORE"
  if [ -z "$NEWD" ]; then
    say "❌ 새 폴더가 안 생겼습니다 → 폰 전송 안 함. 로그: $LOG"
    notify "Little Tale 마케팅" "생성 결과를 못 찾았어요"
    exit 1
  fi
  # 🔴 자동 검수 게이트 — weekly 와 같은 규칙. 생성 경로가 둘이라 둘 다 막아야 한다.
  if python3 scripts/check-slides.py "${NEWD%/}" --log data/log.jsonl --append-log >>"$LOG" 2>&1 \
     && python3 scripts/check-render.py "${NEWD%/}" >>"$LOG" 2>&1; then
    # 🔴 초안을 폰으로 밀지 않는다 (ADR-0029) — weekly 와 같은 규칙.
    say "확정 대기: $(basename "${NEWD%/}") — 챗에서 확정하면 ship-check.sh → next-slot.py → publish-buffer.sh 로 큐에 들어갑니다"
    ./scripts/send-telegram.sh --text "새 카드뉴스 초안 1편이 나왔어요 · $(basename "${NEWD%/}")
챗에서 확정해 주세요. 확정하면 큐에 들어가고, 나가는 날 아침에 다시 알려드려요." >>"$LOG" 2>&1 \
      || say "텔레그램 미설정 — 상태 알림 건너뜀 (docs/PHONE-APPROVAL.md)"
  else
    say "❌ 검수 실패 → 폰 전송 안 함: $(basename "${NEWD%/}"). 로그: $LOG"
    notify "Little Tale 마케팅" "검수 실패 · $(basename "${NEWD%/}")"
  fi
  ;;

remind)
  # 🔴 발행 시각(릴스 19:00 · ADR-0604)에 «지금» 한 통을 보낸다 (ADR-0029 조항 6 · 통2).
  #    승인 버튼 폴러(approve-poll)를 대신한다 — 승인이 챗으로 옮겨져 누를 버튼이 없다.
  #    원장 5열째(dueAt)가 «오늘»인 편만 고른다. 자리를 모르는 줄(4열·`-`)은 건너뛴다.
  QLOG="output/queued.log"
  if [ ! -f "$QLOG" ]; then say "큐 원장이 없습니다 — 보낼 것 없음"; exit 0; fi
  TODAY="$(date +%F)"
  SENT=0
  while IFS=$'\t' read -r _d slug _kind _pid due; do
    [ -n "${due:-}" ] && [ "$due" != "-" ] || continue
    # dueAt 은 UTC 다. KST 로 옮겨 «오늘»인지 본다 (19:00 KST = 10:00 UTC — 날짜가 갈린다)
    DUE_KST="$(python3 -c '
import datetime,sys
d=datetime.datetime.fromisoformat(sys.argv[1].replace("Z","+00:00"))
print(d.astimezone(datetime.timezone(datetime.timedelta(hours=9))).date())' "$due" 2>/dev/null || echo "")"
    [ "$DUE_KST" = "$TODAY" ] || continue
    D="output/queued/$slug"
    [ -d "$D" ] || { say "⚠️  큐에는 있는데 폴더가 없습니다: $slug"; continue; }
    ./scripts/send-telegram.sh "$D" --stage publish >>"$LOG" 2>&1 \
      && { say "발행 알림 전송: $slug"; SENT=$((SENT+1)); } \
      || say "❌ 발행 알림 실패: $slug"
  done < "$QLOG"
  say "발행 알림 ${SENT}건"
  ;;

publish)
  shopt -s nullglob
  POSTED="output/posted.log"; touch "$POSTED"
  FOUND=0
  for d in output/approved/*/; do
    SLUG="$(basename "$d")"
    [ -f "$d/slide-0.png" ] || continue
    grep -q "	$SLUG	" "$POSTED" && continue   # 이미 게시됨
    FOUND=1
    say "게시 시도: $SLUG"
    if ./scripts/publish-instagram.sh "$d" >>"$LOG" 2>&1; then
      say "게시 완료: $SLUG"; notify "Little Tale 마케팅" "게시 완료 · $SLUG"
    else
      code=$?
      if [ $code -eq 2 ]; then
        say "인스타 자격증명 없음 → 게시 보류 (docs/AUTOMATION.md)"
        notify "Little Tale 마케팅" "승인본 준비됨 · 인스타 API 설정 필요"
      else
        say "게시 실패: $SLUG"; notify "Little Tale 마케팅" "게시 실패 · $SLUG"
      fi
      break
    fi
  done
  [ $FOUND -eq 0 ] && say "게시할 승인본 없음"
  ;;

*)
  echo "사용법: $0 {create|publish|trends|approve-poll}"; exit 1;;
esac
