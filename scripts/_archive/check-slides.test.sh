#!/usr/bin/env bash
# check-slides.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 픽스처를 임시 폴더에 만든다. output/ 의 실제 편을 쓰면 승인·보류로 옮겨질 때마다 깨진다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { # t <설명> <실제> <기대패턴>
  if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi
}

# 정상 편 하나를 만들고, 각 테스트는 이걸 복사해 한 군데만 망가뜨린다.
# 🔴 **해시태그 자리는 편의 날짜가 정한다** (2026-08-25 신설).
#    ADR-0014(2026-08-15) 「첫 댓글에 3~5개」 → ADR-0031(2026-08-18) 「캡션 맨 끝 한 줄」.
#    0031 은 옛 편을 소급 면제했으므로 **규칙 12·29 가 편마다 다른 규격을 요구**한다.
#    옛 픽스처는 한 벌뿐이라, 날짜 없는 픽스처(=새 규격)와 날짜 박힌 소급 픽스처가
#    같은 캡션을 썼고 **어느 쪽이든 한쪽은 반드시 실패**했다. 자리를 날짜에서 파생시킨다.
tags_at() { # tags_at <폴더> — 폴더명 날짜로 ADR-0031 이후/이전을 갈라 해시태그를 놓는다
  local d="$1" base ymd
  base="$(basename "$d")"
  ymd="$(printf '%s' "$base" | sed -n 's#^\([0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}\).*#\1#p')"
  if [ -n "$ymd" ] && [ "$ymd" \< "2026-08-19" ]; then
    # 옛 규격 — 캡션엔 없고 첫 댓글 맨 끝에
    printf '\n#육아팁 #질문육아 #리틀테일\n' >> "$d/comment.txt"
  else
    # ADR-0031 — 캡션 맨 끝 한 줄, 첫 댓글에서는 뺀다
    printf '\n#육아팁 #질문육아 #리틀테일\n' >> "$d/caption.txt"
  fi
}

mk() { # mk <이름> — $TMP/<이름> 에 통과하는 초안을 만든다
  local d="$TMP/$1"; mkdir -p "$d"
  cat > "$d/slides.json" <<'JSON'
[
 {"type":"hook","img":"/a.png","kicker":"4~8세 부모님께","headline":"\u201c정말이야?\u201d를 듣고\n말문이 막히셨죠","punch":"이 말이 전부가 아니에요","sub":"저도 그날은 더 안 물었어요.","hook_type":"거울-선언 복합형","hook_layout":"H2"},
 {"type":"quote","bg":"cream","badge":"1","said":"“정말이야?”","after":"저도 그렇게 물었어요."},
 {"type":"note","bg":"note","kicker":"그런데","title":"사실은\n다른 뜻이에요","text":"속이려는 게 아니에요.\n아직 모르는 거거든요."},
 {"type":"stat","bg":"sky","big":"4~8세엔\n정상이에요","label":"흔한 일이에요","caption":"지나가는 시기예요."},
 {"type":"compare","bg":"cream","title":"둘은 달라요","bad":"이건 짚어줘요.","good":"이건 받아주면 돼요."},
 {"type":"script","bg":"note","title":"이렇게 해보세요","lines":[{"who":"kid","name":"아이","text":"엄마, 있잖아."},{"who":"parent","name":"엄마","text":"응, 그래서?"}]},
 {"type":"list","bg":"sky","title":"세 마디","items":["“그래서?”","“누가 나와?”","“책으로 만들까?”"],"foot":"바로 물어볼까요, 다 듣고 나서 물을까요?"},
 {"type":"cta","img":"/b.png","title":"막막했다면","promise":"매일 밤 한 장씩 올려요.","follow":"팔로우하고 받기","soft":"아이가 직접 만드는 동화책, 곧 나와요.\n프로필 링크에서 먼저 알려드려요.","variant":"V1","cta_promise":"regular"}
]
JSON
  # 🔴 2026-08-27: 캡션 꼬리를 ADR-0074(캡션·첫 댓글 v2)로 맞췄다 — 규칙 12 «캡션 성역»이
  #    요구하는 세 블록(정기성 약속에 **핸들** · 연구 기반 소개 · North Star 착지)이
  #    2026-08-26 에 들어왔는데 픽스처는 ADR-0009 시절 꼬리(「곧 나와요 / 프로필 링크」)를
  #    들고 있었다. 그래서 «통과해야 하는 기준선» 43개가 매번 실패했다 — 2026-08-25 에
  #    해시태그 자리로 한 번 겪은 것과 **같은 병**이다(아래 주석). 규격 원본은
  #    `brand/voice.md` §3 성역 · `scripts/check-slides.py` CAPTION_SANCTUARY.
  cat > "$d/caption.txt" <<'CAP'
아이가 그렇게 말하면 뭐라고 답하세요?

—
매일 밤 한 장, 리틀테일 (@littletale_official)
해외 아동발달 연구를 기반으로, 아이의 속마음을 동화로 풀어내요.
내일 밤 편이 궁금하면 팔로우해 두세요.

동화를 읽는 아이에서,
동화를 만드는 아이로.
Little Tale, 곧 만나요. 🌙
CAP
  # 규칙 18~19(도달 패키지, 2026-08-15 신설)가 unconditional이라 baseline도 있어야
  # "통과하는 초안"이라는 mk()의 계약이 유지된다. 키워드는 caption.txt 본문(위)의
  # 부분 문자열이어야 한다 — "뭐라고 답하세요"는 기본 본문에도, cap-quoted-q처럼
  # 본문을 통째로 갈아끼우는 테스트의 새 본문에도 공통으로 들어 있다.
  cat > "$d/reach.json" <<'JSON'
{"keywords":["뭐라고 답하세요"],"alt":"장면 설명이에요.",
 "hashtags":["#육아팁","#질문육아","#리틀테일"],"first_comment":"#육아팁 #질문육아 #리틀테일"}
JSON
  # 🔴 2026-08-25: 해시태그 자리를 ADR-0031 로 맞췄다 — **캡션 맨 끝 한 줄 · 첫 댓글에서는 뺀다.**
  #    옛 픽스처는 ADR-0014(첫 댓글에 3~5개) 시절 그대로였고, 0031 이 2026-08-18 에 뒤집은 뒤로
  #    «통과해야 하는 기준선»이 규칙 12·29 로 **매번 실패**하고 있었다. 픽스처가 폐기된 결정을
  #    들고 있으면 그 스위트 전체가 빨간불이 되고, 빨간불이 상수가 되면 아무도 안 읽는다.
  # 🔴 2026-08-18: 첫 댓글이 **전 편** 필수가 됐다(규칙 29 확대) — 계정이 토론장이라
  #    정보형 편도 댓글창을 연다. 기준선 픽스처도 그래서 이걸 갖는다.
  cat > "$d/comment.txt" <<'CMT'
저희 집은 그날 밤 아무 말도 못 했어요. 다음 날 아침에야 물어봤어요.
다른 집은 그 밤을 어떻게 넘겼는지 궁금해요.
CMT
  # 🔴 2026-08-19: 규칙 40 이 **레시피 라벨을 요구**하게 됐다(meta.json·recipe 가 없으면 실패).
  #    전에는 라벨이 없으면 규칙이 통째로 안 돌아서 «meta.json 을 지우는 쪽»이 라벨을 쓰는
  #    쪽보다 쌌다 — 규칙에 오프 스위치가 달려 있었다. 그래서 기준선 픽스처도 라벨을 갖는다.
  #    claim 은 mk() 훅의 실제 인용구, source 는 근거 원장(data/trends) 안의 실재 파일이다.
  cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1",
 "density":{"kind":"quote","claim":"\u201c정말이야?\u201d","source":"data/trends/2026-08-17-questions.md"}}
JSON
  tags_at "$d"
  echo "$d"
}

# 픽스처의 slides.json 에서 문자열 하나를 바꿔 결함을 심는다
break_it() { python3 - "$1" "$2" "$3" <<'PY'
import sys
p=sys.argv[1]+"/slides.json"; s=open(p,encoding="utf-8").read()
open(p,"w",encoding="utf-8").write(s.replace(sys.argv[2],sys.argv[3],1))
PY
}

# 🔴 `--log /dev/null` 로 실제 제작 로그(data/log.jsonl)에서 격리한다 — mk() 가 meta.json 을
#    갖게 되면서 이력 규칙(A1 레시피·A3 캐스팅·A7 훅)이 **살아 있는 로그**를 상대로 돌기
#    시작했다. 그러면 다른 세션이 편 하나를 기록할 때마다 내용 규칙 테스트가 무더기로 깨진다.
#    이력 규칙 자체는 아래 runlog·run6·runhook 블록이 전용 로그로 따로 본다.
run() { python3 scripts/check-slides.py "$1" --log /dev/null 2>&1; }
code() { python3 scripts/check-slides.py "$1" --log /dev/null >/dev/null 2>&1; echo $?; }

echo "▶ check-slides.py"

OK="$(mk ok)"
t "정상 초안은 통과"        "$(run "$OK")"   "검수 통과"
t "정상 초안 exit 0"        "$(code "$OK")"  "^0$"

D="$(mk haeyo)";  break_it "$D" "아직 모르는 거거든요." "아직 모릅니다."
t "합니다체를 잡는다"        "$(run "$D")"    "1 해요체"

D="$(mk age)";    break_it "$D" "4~8세엔" "4~7세엔"
t "연령 이탈을 잡는다(big)"  "$(run "$D")"    "8 연령.*big"

D="$(mk badge)";  break_it "$D" '"badge":"1"' '"badge":"어젯밤 우리 집"'
t "긴 badge를 잡는다"        "$(run "$D")"    "9 badge"

D="$(mk price)";  break_it "$D" "흔한 일이에요" "9,900원이에요"
t "가격 언급을 잡는다"       "$(run "$D")"    "3 가격"

D="$(mk prod)";   break_it "$D" "그래서?" "리틀테일"
t "제품 조기 노출을 잡는다"  "$(run "$D")"    "2 제품위치"

D="$(mk dash)";   break_it "$D" "지나가는 시기예요." "지나가는 — 시기예요."
t "em dash를 잡는다"         "$(run "$D")"    "10 em dash"

D="$(mk dup)";    break_it "$D" '"type":"note","bg":"note"' '"type":"quote","bg":"note"'
t "연속 같은 타입을 잡는다"  "$(run "$D")"    "4 타입"

D="$(mk caplong)"; python3 -c "
import sys;p='$D/caption.txt';s=open(p,encoding='utf-8').read()
open(p,'w',encoding='utf-8').write(s.replace('아이가 그렇게','아이가 '+'아주 '*30+'그렇게',1))"
t "캡션 상한 초과를 잡는다" "$(run "$D")"    "11 캡션: 본문"

D="$(mk capsanc)"; python3 -c "
import sys;p='$D/caption.txt';s=open(p,encoding='utf-8').read()
open(p,'w',encoding='utf-8').write(s.replace('매일 밤 한 장, 리틀테일 (@littletale_official)','매일 올려요.',1))"
t "캡션 성역 누락을 잡는다"  "$(run "$D")"    "12 캡션 성역"

D="$(mk nocap)";  rm -f "$D/caption.txt"
t "caption.txt 부재를 잡는다" "$(run "$D")"   "11 캡션: caption.txt"

# 슬라이드만 검사하면 캡션으로 새어 나간다 — 2026-08-06 보류편에서 실제로 그랬다
D="$(mk capage)"; python3 -c "
p='$D/caption.txt';s=open(p,encoding='utf-8').read()
open(p,'w',encoding='utf-8').write(s.replace('아이가 그렇게','4~7세 아이가 그렇게',1))"
t "캡션의 연령 이탈을 잡는다" "$(run "$D")"   "8 연령: 캡션"

D="$(mk caphae)"; python3 -c "
p='$D/caption.txt';s=open(p,encoding='utf-8').read()
open(p,'w',encoding='utf-8').write(s.replace('아이가 그렇게','이건 정상입니다, 아이가 그렇게',1))"
t "캡션의 합니다체를 잡는다" "$(run "$D")"   "1 해요체: 캡션"

t "실패는 exit 1"           "$(code "$(mk x)" ; break_it "$TMP/x" "4~8세엔" "4~7세엔"; code "$TMP/x")" "1$"
t "없는 폴더는 exit 2"      "$(code "$TMP/없음")" "^2$"

# art(구석 컷)는 img(전면 사진)와 다르다 — 3줄 본문이 오탐으로 잡히면 안 된다
D="$(mk artok)"; break_it "$D" '"text":"속이려는 게 아니에요.\n아직 모르는 거거든요."' \
  '"art":"/c.png","text":"속이려는 게 아니에요.\n아직 모르는 거예요.\n그러니 괜찮아요."'
t "art 장의 3줄 본문은 통과" "$(run "$D")"    "검수 통과"

# proof(note 하단 근거 밴드)는 mind와 형제 필드다 — 2026-08-07 최종 리뷰 F1:
# mind만 PROSE_KEYS/BODY_KEYS에 들어가고 proof는 빠져 있어 합니다체·가격·제품 홍보가 그냥 통과했다.
D="$(mk proof)"; python3 -c "
import json
p='$D/slides.json'; d=json.load(open(p,encoding='utf-8'))
for s in d:
    if s['type'] == 'note':
        s['proof'] = '사실 그렇습니다.'
        break
json.dump(d, open(p,'w',encoding='utf-8'), ensure_ascii=False)
"
t "proof 필드의 합니다체를 잡는다(F1)" "$(run "$D")" "1 해요체.*proof"

# ── 이력 규칙 A1·A3·A4 (log.jsonl + meta.json) ──
echo "▶ 이력 규칙"
LOG="$TMP/log.jsonl"
cat > "$LOG" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","title":"a"}
{"date":"2026-08-02","pillar":"P2","subtopic":"자존감","recipe":"R2","casting":"엄마","palette":"P3","title":"b"}
{"date":"2026-08-03","pillar":"P3","subtopic":"책 고르기","recipe":"R6","casting":"엄마","palette":"P4","title":"c"}
JSONL

meta() { # meta <폴더> <recipe> <casting> <palette>
  # 🔴 규칙 40(정보 밀도) 신설로 R1~R6 편은 density 없이 "통과"할 수 없다 —
  #    mk() 기본 훅의 실제 인용구("정말이야?")를 claim 으로 써서 기준선을 다시 통과시킨다.
  cat > "$1/meta.json" <<JSON
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"역할놀이",
 "recipe":"$2","casting":"$3","palette":"$4","title":"테스트",
 "density":{"kind":"quote","claim":"“정말이야?”","source":"docs/EXTERNAL-FACTS.md"}}
JSON
}
runlog() { python3 scripts/check-slides.py "$1" --log "$LOG" 2>&1; }

D="$(mk hist-ok)"; meta "$D" R1 아빠 P2
t "이력 통과 — 새 레시피·다른 캐스팅·다른 팔레트" "$(runlog "$D")" "✅ 검수 통과"

D="$(mk hist-a1)"; meta "$D" R2 아빠 P2
t "A1 최근 3편에 있는 레시피는 실패" "$(runlog "$D")" "A1 레시피"

D="$(mk hist-a3)"; meta "$D" R1 엄마 P2
t "A3 최근 3편 전부 엄마인데 또 엄마면 실패" "$(runlog "$D")" "A3 캐스팅"

D="$(mk hist-a4)"; meta "$D" R1 아빠 P4
t "A4 직전 편과 같은 팔레트는 실패" "$(runlog "$D")" "A4 팔레트"

D="$(mk hist-none)"; rm "$D/meta.json"
t "meta.json 없으면 이력 검사를 건너뛰고 안내한다" "$(runlog "$D")" "meta.json"
# 🔴 2026-08-19 뒤집힘 — 예전엔 «meta.json 이 없어도 통과 판정은 유지»가 계약이었다.
#    그게 규칙 40 의 오프 스위치였다: 라벨을 안 쓰는 것보다 파일을 지우는 게 쌌다.
#    이제 규칙 5는 그대로 «수동»으로 넘기고(이력은 사람이 본다), 규칙 40 이 실패시킨다.
t "meta.json 이 없으면 규칙 40 이 실패시킨다" \
  "$(python3 scripts/check-slides.py "$D" --log "$LOG" 2>&1)" "40 밀도.*meta.json 이 없습니다"
t "meta.json 없음은 exit 1" "$(python3 scripts/check-slides.py "$D" --log "$LOG" >/dev/null 2>&1; echo $?)" "^1$"

# 🔴 폐기 규칙 부활 방지 — 1장 스타일 번갈기는 2026-08-06 폐기(RECIPES.md 규칙 2)
t "A2(1장 스타일)는 존재하지 않는다" "$(grep -c 'slide1_style' scripts/check-slides.py)" "^0$"

# --append-log 는 통과했을 때만 줄을 추가한다
BEFORE=$(wc -l < "$LOG")
D="$(mk hist-append)"; meta "$D" R3 아빠 P2
python3 scripts/check-slides.py "$D" --log "$LOG" --append-log >/dev/null 2>&1
t "통과 시 로그가 1줄 늘어난다" "$(( $(wc -l < "$LOG") - BEFORE ))" "^1$"

BEFORE=$(wc -l < "$LOG")
# 🔴 방금 추가된 줄과 **다른 편**이어야 한다. 같은 (date, subtopic, title) 이면
#    "자기 자신 제외"에 걸려 A1 이 안 잡힌다 — 이력 규칙이 아니라 테스트가 틀린 것.
D="$(mk hist-append-fail)"
cat > "$D/meta.json" <<'JSON'
{"date":"2026-08-08","type":"cardnews","pillar":"P1","subtopic":"질문의 힘",
 "recipe":"R3","casting":"아빠","palette":"P2","title":"다음 편"}
JSON
python3 scripts/check-slides.py "$D" --log "$LOG" --append-log >/dev/null 2>&1
t "실패 시 로그가 늘지 않는다(A1 위반)" "$(( $(wc -l < "$LOG") - BEFORE ))" "^0$"

# 🔴 멱등 — 같은 편을 두 번 적재해도 로그는 한 줄이다 (2026-08-18).
#    make-cardnews Phase 4-9(텍스트 왕복)는 되박기마다 게이트를 다시 돌린다. 그래서
#    "한 번만 부르기"를 절차로 지킬 수 없다 — 스크립트가 막아야 한다(PRINCIPLES P0).
#    안 막으면 판정 쪽은 자기 줄을 빼서(check_history) 멀쩡해 보이는데 viz-coverage 만
#    조용히 2편으로 세는, 가장 늦게 발견되는 어긋남이 된다.
IDEMLOG="$TMP/log-idem.jsonl"; : > "$IDEMLOG"
D="$(mk hist-idem)"; meta "$D" R3 아빠 P2
python3 scripts/check-slides.py "$D" --log "$IDEMLOG" --append-log >/dev/null 2>&1
t "멱등 ① 첫 적재는 쌓인다" "$(wc -l < "$IDEMLOG" | tr -d ' ')" "^1$"
OUT_IDEM="$(python3 scripts/check-slides.py "$D" --log "$IDEMLOG" --append-log 2>&1)"
t "멱등 ② 같은 편을 다시 적재해도 안 쌓인다" "$(wc -l < "$IDEMLOG" | tr -d ' ')" "^1$"
t "멱등 ③ 재적재해도 검수 자체는 통과한다" "$OUT_IDEM" "검수 통과"
t "멱등 ④ 건너뛴 이유를 말해준다" "$OUT_IDEM" "이미 기록된 편"

# 깨진 로그 한 줄이 있어도 게이트 전체가 죽으면 안 된다 (fail-closed 방지, viz-coverage.py와 같은 관용)
BADLOG="$TMP/log-bad.jsonl"
cat > "$BADLOG" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","title":"a"}
{이건 JSON이 아니다
{"date":"2026-08-03","pillar":"P3","subtopic":"책 고르기","recipe":"R6","casting":"엄마","palette":"P4","title":"c"}
JSONL
# 🔴 R9 를 쓰고 있었다(A1 충돌 회피용 «없는 값»). 규칙 40 이 모르는 레시피를 실패시키므로
#    BADLOG 에 없는 **유효한** 값 R3 로 바꾼다.
D="$(mk hist-badline)"; meta "$D" R3 아빠 P2
OUT_BAD="$(python3 scripts/check-slides.py "$D" --log "$BADLOG" 2>&1)"
t "깨진 로그 줄이 있어도 검수가 끝까지 돈다" "$OUT_BAD" "검수 통과"

# ── A5 서브토픽 중복 (2026-08-07: 5편 중 2편이 같은 칸이었다) ──
# 위 $LOG 는 --append-log 테스트가 줄을 더해서 최근 3편이 바뀐다. 독립된 로그를 쓴다.
echo "▶ A5 서브토픽"
LOG5="$TMP/log5.jsonl"
cat > "$LOG5" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","title":"a"}
{"date":"2026-08-02","pillar":"P2","subtopic":"자존감","recipe":"R2","casting":"아빠","palette":"P3","title":"b"}
{"date":"2026-08-03","pillar":"P3","subtopic":"책 고르기","recipe":"R6","casting":"엄마","palette":"P4","title":"c"}
JSONL
# 레시피 R1·캐스팅 아빠·팔레트 P2 는 전부 A1·A3·A4 를 통과한다 → A5 만 변수로 남는다
meta_sub() { # meta_sub <폴더> <subtopic>
  # 🔴 규칙 40(정보 밀도) — recipe R1 이라 density 가 있어야 "통과"할 수 있다.
  cat > "$1/meta.json" <<JSON
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"$2",
 "recipe":"R1","casting":"아빠","palette":"P2","title":"테스트",
 "density":{"kind":"quote","claim":"“정말이야?”","source":"docs/EXTERNAL-FACTS.md"}}
JSON
}
runlog5() { python3 scripts/check-slides.py "$1" --log "$LOG5" 2>&1; }

D="$(mk sub-dup)"; meta_sub "$D" "질문의 힘"
OUT_SUB="$(runlog5 "$D")"
t "A5 최근 3편에 있는 서브토픽은 실패"        "$OUT_SUB" "A5 서브토픽"
t "A5 실패 메시지가 공백 칸 찾는 법을 알려준다" "$OUT_SUB" "list-gaps"

D="$(mk sub-new)"; meta_sub "$D" "결말 바꾸기"
t "A5 안 쓴 서브토픽은 통과" "$(runlog5 "$D")" "✅ 검수 통과"
t "깨진 로그 줄에 경고를 낸다"                "$OUT_BAD" "2행 JSON 파싱 실패"

# ── A6 질감 조합 (2026-08-07) ──
echo "▶ A6 질감"
LOG6="$TMP/log6.jsonl"
cat > "$LOG6" <<'JSONL'
{"date":"2026-08-05","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","texture":["rip","tape"],"title":"a"}
JSONL
meta_tx() { # meta_tx <폴더> <질감 JSON 배열>
  # 🔴 규칙 40(정보 밀도) — recipe R1 이라 density 가 있어야 "통과"할 수 있다.
  cat > "$1/meta.json" <<JSON
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"결말 바꾸기",
 "recipe":"R1","casting":"아빠","palette":"P2","texture":$2,"title":"테스트",
 "density":{"kind":"quote","claim":"“정말이야?”","source":"docs/EXTERNAL-FACTS.md"}}
JSON
}
run6() { python3 scripts/check-slides.py "$1" --log "$LOG6" 2>&1; }

D="$(mk tx-same)"; meta_tx "$D" '["rip","tape"]'
t "A6 직전 편과 같은 질감 조합은 실패" "$(run6 "$D")" "A6 질감"

D="$(mk tx-same-order)"; meta_tx "$D" '["tape","rip"]'
t "A6 순서만 바꾼 같은 조합도 실패" "$(run6 "$D")" "A6 질감"

D="$(mk tx-diff)"; meta_tx "$D" '["grid","hl"]'
t "A6 다른 조합은 통과" "$(run6 "$D")" "✅ 검수 통과"

D="$(mk tx-none)"
cat > "$D/meta.json" <<'JSON'
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"결말 바꾸기",
 "recipe":"R1","casting":"아빠","palette":"P2","title":"질감없음",
 "density":{"kind":"quote","claim":"“정말이야?”","source":"docs/EXTERNAL-FACTS.md"}}
JSON
t "texture 없으면 A6를 건너뛴다" "$(run6 "$D")" "✅ 검수 통과"

echo "▶ 4-2 무거운 폼은 편당 1회 (2026-08-07 신설)"
# 사고: 2장과 6장이 둘 다 script 였는데 "연속 중복"만 보던 규칙 4가 통과시켰다.
D="$(mk heavy-twice)"
python3 - "$D" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
d = json.load(open(p, encoding="utf-8"))
# 2장 quote → script. 이제 2장·6장이 둘 다 script 지만 연속은 아니다.
d[1] = {"type": "script", "bg": "cream", "title": "여기서 멈추죠",
        "lines": [{"who": "kid", "name": "아이", "text": "엄마, 있잖아."},
                  {"who": "parent", "name": "엄마", "text": "응, 왜?"}]}
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "떨어져 있어도 script 2회면 실패" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "무거운 폼 «script» 이 2회"
t "그 실패가 '연속 중복'으로 잘못 잡히지 않는다" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "4 타입: 무거운 폼"

D="$(mk heavy-once)"
t "무거운 폼이 각 1회면 통과" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "✅ 검수 통과"

D="$(mk light-twice)"
python3 - "$D" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
d = json.load(open(p, encoding="utf-8"))
# 4장 stat → list. list 는 가벼운 폼이라 2회여도 통과해야 한다.
d[3] = {"type": "list", "bg": "sky", "title": "먼저 이것부터",
        "items": ["“그래서?”", "“누가 나와?”"]}
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "가벼운 폼(list)은 2회여도 통과" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "✅ 검수 통과"

echo "▶ 13 개념어 사슬 (2026-08-07 신설)"
# 사고: 「마지막 줄 / 결론 / 앞부분 / 장면」 넷이 같은 뜻이었는데 아무 규칙도 안 걸렸다.
cc() { # cc <폴더> <3장제목> <5장제목> <6장제목>
  python3 - "$1" "$2" "$3" "$4" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
d = json.load(open(p, encoding="utf-8"))
d[2]["title"], d[4]["title"], d[5]["title"] = sys.argv[2], sys.argv[3], sys.argv[4]
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
}
D="$(mk concept-3)"; cc "$D" "[[결론]]만 남아요" "[[앞부분]]을 물어요" "[[장면]]이 되면"
t "본문 개념어 3개면 실패" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "13 개념어: 본문에 서로 다른 개념어 3개"

D="$(mk concept-2)"; cc "$D" "[[결과]]만 말해요" "[[무슨 일]]을 물어요" "[[무슨 일]]을 물으면"
t "2개면 통과 (같은 낱말 반복은 1개로 센다)" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "✅ 검수 통과"

D="$(mk concept-edge)"
python3 - "$D" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
d = json.load(open(p, encoding="utf-8"))
# 1장(훅)·8장(CTA)은 개념 전개가 아니라 호명이다 — 세지 않는다.
d[0]["headline"] = "[[하나]]"
d[7]["promise"] = "[[매일 밤 한 장]]씩 올려요."
d[2]["title"] = "[[둘]]만 남아요"
d[4]["title"] = "[[셋]]을 물어요"
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "1장·마지막 장의 개념어는 세지 않는다" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "✅ 검수 통과"

echo "▶ 14 훅 슬롯 중복 (2026-08-07 신설)"
hk() { # hk <폴더> <punch> <sub>
  python3 - "$1" "$2" "$3" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
d = json.load(open(p, encoding="utf-8"))
d[0]["punch"], d[0]["sub"] = sys.argv[2], sys.argv[3]
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
}
# 실제로 통과해버렸던 그 문장 쌍
D="$(mk hook-dup)"; hk "$D" "무슨 일이 있었는지는 안 말해요" "저도 무슨 일이 있었는지는 안 물어봤더라고요."
t "punch·sub 가 같은 낱말을 쓰면 실패" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "14 훅 슬롯"

# 사용자가 확정한 정본 조합
D="$(mk hook-ok)"; hk "$D" "이 말이 전부가 아니에요" "저도 그날 밤엔 잠이 안 왔어요."
t "정본 조합은 통과" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "✅ 검수 통과"

# 한 낱말만 겹치는 건 우연이다 — 막지 않는다
D="$(mk hook-one)"; hk "$D" "이 말이 전부가 아니에요" "저도 그 말에 놀랐어요."
t "겹치는 낱말이 하나면 통과" "$(python3 scripts/check-slides.py "$D" --log /dev/null 2>&1)" "✅ 검수 통과"

echo "▶ 11~12 캡션 = 질문 하나 · 해시태그 없음 (2026-08-07 확정)"
# 본문(구분선 앞)만 갈아끼운다 — 성역 3블록은 그대로 둬야 다른 규칙이 안 걸린다.
capw() { python3 - "$1" "$2" <<'PYEOF'
import sys
p = sys.argv[1] + "/caption.txt"
s = open(p, encoding="utf-8").read()
_, rest = s.split("\n—\n", 1)
open(p, "w", encoding="utf-8").write(sys.argv[2] + "\n\n—\n" + rest)
PYEOF
}

D="$(mk cap-noq)"; capw "$D" "아이가 그렇게 말하면 이렇게 답해요."
t "물음표로 안 끝나면 실패" "$(run "$D")" "물음표로 안 끝난다"

# 🔴 2026-08-27: 옛 시험은 「질문이 둘이면 실패」였는데, 규칙 11 은 2026-08-26 에
#    상한을 2개로 **완화**했다(사용자가 Buffer 에서 확정한 캡션이 갈림을 물음표로 갈라
#    썼다 — 「바로 아니라고 하시나요? 먼저 이유를 물어보시나요?」). 시험이 폐기된 규칙을
#    들고 있어 «둘은 통과»가 실패로 나왔다. 완화 뒤의 경계는 **셋**이다.
D="$(mk cap-2q)"; capw "$D" "바로 아니라고 하시나요? 아니면 먼저 뭐라고 답하세요?"
t "갈림 두 문장은 통과 (2026-08-26 완화)" "$(run "$D")" "검수 통과"

D="$(mk cap-3q)"; capw "$D" "왜 그럴까요? 뭐라고 답하세요? 어떻게 하세요?"
t "질문이 셋이면 실패" "$(run "$D")" "인용 밖 물음표가 3개"

# 아이 대사 안의 물음표는 읽는 사람에게 던지는 질문이 아니다 (2026-08-07 오탐 수정)
D="$(mk cap-quoted-q)"; capw "$D" "아이가 “왜?”라고 물으면 뭐라고 답하세요?"
t "인용 안의 물음표는 안 센다" "$(run "$D")" "✅ 검수 통과"

# 🔴 ADR-0031(2026-08-18)이 뒤집었다 — 해시태그는 **캡션 맨 끝**이 자리다. 금지된 건
#    «본문»에 섞는 것이다. 옛 테스트는 「캡션에 있으면 실패」를 기대해 0031 이후로
#    거짓말하고 있었다 — 규칙은 멀쩡한데 테스트가 폐기된 결정을 지키고 있었다.
D="$(mk cap-tag)"; capw "$D" "아이가 #육아 그렇게 말하면 뭐라고 답하세요?"
t "본문에 섞인 해시태그는 실패" "$(run "$D")" "12 해시태그: 캡션 «본문»에"

D="$(mk cap-ok)"
t "질문 하나 · 해시태그 0개는 통과" "$(run "$D")" "✅ 검수 통과"

echo "── 규칙 12 (해시태그는 캡션 «맨 끝» — ADR-0031, 2026-08-18 개정)"
# 🔴 이 절은 ADR-0014(「첫 댓글에 3~5개」) 시절 그대로였다. 0031 이 자리를 캡션 맨 끝으로
#    옮겼는데 테스트가 안 따라와, **0031 대로 만든 편을 실패시키는 쪽**을 지키고 있었다.
d="$(mk tag1)"
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "맨 끝 해시태그는 통과" "$(echo "$out" | grep -c '12 해시태그')" "^0$"

d="$(mk tag2)"
# 맨 끝 해시태그 줄만 지운다 — 본문·성역 블록은 그대로 둔다
sed -i '' '/^#육아팁 #질문육아 #리틀테일$/d' "$d/caption.txt"
t "해시태그가 아예 없으면 실패" "$(python3 scripts/check-slides.py "$d" 2>&1 || true)" "12 해시태그: 캡션에 0개"

echo "▶ 6 훅 4슬롯 계약 (2026-08-07 개정)"
hd() { python3 - "$1" "$2" "$3" <<'PYEOF'
import json, sys
p = sys.argv[1] + "/slides.json"
d = json.load(open(p, encoding="utf-8"))
d[0]["headline"], d[0]["punch"] = sys.argv[2], sys.argv[3]
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PYEOF
}
# 계약대로 쓴 훅은 경고가 하나도 없어야 한다 — 규칙이 계약과 싸우면 아무도 경고를 안 읽는다
D="$(mk hook-contract)"
t "계약대로 쓴 훅은 6번 경고가 없다" "$(run "$D" | grep -c '6 훅')" "^0$"

D="$(mk hook-no2nd)"; hd "$D" "“정말이야?”를 듣고 말문이 막혔다" "이 말이 전부가 아니에요"
t "2인칭 호명이 없으면 경고" "$(run "$D")" "부모를 2인칭으로 안 부름"

D="$(mk hook-noscene)"; hd "$D" "그날 저녁\n마음이 내려앉으셨죠" "이 말이 전부가 아니에요"
t "대사도 등장인물도 없으면 경고" "$(run "$D")" "장면이 안 그려짐"

D="$(mk hook-answer)"; hd "$D" "“정말이야?”를 듣고 말문이 막히셨죠" "앞부터 물어보세요"
t "punch 가 답을 주면 경고" "$(run "$D")" "punch 가 답을 준다"

echo "▶ 이력에서 자기 자신 제외 (2026-08-07 fail-closed 수정)"
# daily-run.sh:107 은 drafts/ 를 매일 검사한다. 한 번 --append-log 로 기록된 편이
# 다음날 자기 줄과 비교해 실패하면 폰 전송이 통째로 끊긴다.
LOGS="$TMP/log-self.jsonl"
cat > "$LOGS" <<'JSONL'
{"date":"2026-08-07","pillar":"P1","subtopic":"역할놀이","recipe":"R1","casting":"아빠","palette":"P2","texture":["rip","tape"],"title":"테스트"}
JSONL
D="$(mk hist-self)"
cat > "$D/meta.json" <<'JSON'
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"역할놀이",
 "recipe":"R1","casting":"아빠","palette":"P2","texture":["rip","tape"],"title":"테스트",
 "density":{"kind":"quote","claim":"“정말이야?”","source":"docs/EXTERNAL-FACTS.md"}}
JSON
t "이미 기록된 자기 편을 다시 검사해도 통과" \
  "$(python3 scripts/check-slides.py "$D" --log "$LOGS" 2>&1)" "✅ 검수 통과"

# 다른 편이면 그대로 걸려야 한다 — 제외가 과하게 먹으면 A1 이 죽는다
D="$(mk hist-other)"
cat > "$D/meta.json" <<'JSON'
{"date":"2026-08-08","type":"cardnews","pillar":"P1","subtopic":"질문의 힘",
 "recipe":"R1","casting":"아빠","palette":"P3","texture":["grid","hl"],"title":"다른 편"}
JSON
t "다른 편은 A1 이 그대로 걸린다" \
  "$(python3 scripts/check-slides.py "$D" --log "$LOGS" 2>&1)" "A1 레시피"

echo "▶ 16 은유 금지 표현 (2026-08-07 신설 · voice.md §1-5)"
BAN="$TMP/banned.tsv"
printf '# 주석은 건너뛴다\n마지막 줄\t번역이 필요하다\t결과\n' > "$BAN"
# 규칙은 data/banned-phrases.tsv 를 읽는다 — 테스트는 실제 목록으로 돌린다
D="$(mk ban-hit)"; break_it "$D" "사실은\n다른 뜻이에요" "그건\n마지막 줄이에요"
t "금지 표현을 잡는다" "$(run "$D")" "16 은유.*마지막 줄"
t "대안을 같이 알려준다" "$(run "$D")" "대안:"

D="$(mk ban-clean)"
t "금지 표현이 없으면 통과" "$(run "$D")" "✅ 검수 통과"

# 캡션으로 새는 것도 막는다 — 연령·해요체와 같은 이유
D="$(mk ban-cap)"; capw "$D" "아이 말이 마지막 줄이면 뭐라고 하세요?"
t "캡션의 금지 표현도 잡는다" "$(run "$D")" "16 은유: 캡션"

# 목록 파일이 없어도 검수 전체가 죽으면 안 된다 (fail-closed 방지)
t "목록 파서가 주석·빈 줄을 건너뛴다" \
  "$(python3 -c "
import sys; sys.path.insert(0,'scripts')
import importlib.util
spec = importlib.util.spec_from_file_location('cs','scripts/check-slides.py')
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(len(m.load_banned('$BAN')), len(m.load_banned('/없는/경로.tsv')))")" \
  "^1 0$"

echo "▶ 17 부정문 주어 (2026-08-08 신설)"
# 실제로 반려된 문장 그대로 넣는다 — 규칙이 그 자리를 못 잡으면 의미가 없다.
pu() { python3 - "$1" "$2" <<'PYEOF'
import json, sys
p = sys.argv[1] + "/slides.json"
d = json.load(open(p, encoding="utf-8"))
d[0]["punch"] = sys.argv[2]
json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PYEOF
}
D="$(mk subj-1)"; pu "$D" "답을 원하는 게 아니에요"
t "반려 문장 ①을 잡는다" "$(run "$D")" "17 주어"

D="$(mk subj-2)"; pu "$D" "지겨워서 고르는 게 아니에요"
t "반려 문장 ②를 잡는다" "$(run "$D")" "17 주어"

D="$(mk subj-ok1)"; pu "$D" "아이는 답을 원한 게 아니에요"
t "주어(아이는)가 있으면 통과" "$(run "$D")" "✅ 검수 통과"

D="$(mk subj-ok2)"; pu "$D" "이 말이 전부가 아니에요"
t "«가 아니에요»(게 없음)는 검사 대상이 아니다" "$(run "$D")" "✅ 검수 통과"

D="$(mk subj-ok3)"; pu "$D" "안 채워줘도 괜찮아요"
t "부정문이 아니면 통과" "$(run "$D")" "✅ 검수 통과"

D="$(mk subj-ok4)"; pu "$D" "아직 말로 못 하는 거예요"
t "«거예요»는 오탐이라 안 잡는다" "$(run "$D")" "✅ 검수 통과"

echo "── 규칙 18~19 (도달 패키지, ADR-0014 · 2026-08-15 신설)"
# 🔴 브리프 원문 번호는 17~18이지만 이 파일엔 이미 규칙 17(부정문 주어)이 있어 18~19로 밀었다.
d="$(mk reach1)"; rm -f "$d/reach.json"  # mk()의 기본 reach.json을 지워 부재 상태를 만든다
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "reach.json 없으면 실패" "$out" "18 도달"

d="$(mk reach2)"
cat > "$d/reach.json" <<'J'
{"keywords":["아이가 그렇게 말하면"],"alt":"장면 설명이에요.",
 "hashtags":["#하나","#둘","#셋"],"first_comment":"#하나 #둘 #셋"}
J
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "정상 reach.json 은 통과" "$(echo "$out" | grep -cE '1[89] 도달')" "^0$"

d="$(mk reach3)"
cat > "$d/reach.json" <<'J'
{"keywords":["캡션에 없는 말"],"alt":"장면 설명이에요.",
 "hashtags":["#하나","#둘","#셋"],"first_comment":"#하나 #둘 #셋"}
J
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "캡션에 없는 키워드는 실패" "$out" "19 도달"

echo "── 규칙 20 (훅 제목 2줄 — 2026-08-16: 줄당 글자 수 상한 폐기, 폭은 규칙 15가 잰다)"
d="$(mk hook3line)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[0]["headline"] = "한 줄\n두 줄\n세 줄"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "훅 제목 3줄은 실패" "$out" "20 훅"

# 폭을 넘는 줄은 여전히 잡힌다 — 이제는 글자 수(규칙 20)가 아니라 폭(규칙 15)로.
# 한글 14자 순수 문자열(가나다라...) = 14×70=980px > 912px 로 폭을 확실히 넘는다.
d="$(mk hooklong)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[0]["headline"] = "가나다라마바사아자차카타파하\n짧은 줄"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "폭을 넘는 줄은 규칙 15가 잡는다" "$out" "15 훅 폭"
t "규칙 20은 더 이상 글자 수로 잡지 않는다" "$(echo "$out" | grep -c '20 훅')" "^0$"

# 2026-08-16: 실측 사례를 그대로 옮긴 회귀 테스트 — 13자 한 줄은 옛 규칙 20(<=12자)엔
# 걸렸지만 실제 폭은 910px(13×70)로 종이 폭 912px 안에 들어온다. 글자 수가 틀린 잣대였다는
# 증거를 그대로 테스트로 남긴다(scripts/check-slides.py 규칙 20 주석 참고).
d="$(mk hook20-charsafe)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[0]["headline"] = "가" * 13 + "\n짧은 줄"  # 13*70=910px < 912px, but 13자 > 옛 12자 상한
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "13자여도 폭 안이면 규칙 20·15 둘 다 안 잡는다" "$(echo "$out" | grep -cE '15 훅 폭|20 훅')" "^0$"

d="$(mk hookok)"
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "정상 훅 제목은 통과" "$(echo "$out" | grep -c '20 훅')" "^0$"

echo "── 규칙 15 재조준 (종이 폭 912px·자당 70px, 2026-08-15)"
# 규칙 20(<=12자)을 통과하는 순수 한글 입력은 새 폭(912px)을 절대 못 넘는다
# (12자 × 70px = 840px < 912px). 그래서 "20은 통과, 15만 걸리는" 입력은 존재하지
# 않는다 — 대신 그 경계에서 15가 오탐(false positive)을 내지 않는지를 잠근다.
# 옛 기하학(872px·자당 90px)이었다면 12×90=1080>872 로 이 입력은 걸렸을 것이다.
d="$(mk hook15-boundary)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[0]["headline"] = "가가가가가가가가가가가가\n가"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "한글 12자 제목은 새 폭에서 오탐 없이 통과" "$(echo "$out" | grep -cE '15 훅 폭|20 훅')" "^0$"

# punch는 더 이상 1장에 렌더되지 않으므로(Task 1) 아무리 길어도 규칙 15가 걸지 않는다
d="$(mk hook15-punch)"; pu "$d" "가가가가가가가가가가가가가가가가가가가가가가가가가가가가가가가가가가가가가가"
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "punch는 아무리 길어도 15 훅 폭에 안 걸린다" "$(echo "$out" | grep -c '15 훅 폭')" "^0$"

echo "── 규칙 15 임계값 상한 고정 (2026-08-15 재리뷰 Minor 2)"
# 여기서 확인하는 건 규칙 15의 임계값이 (예: HOOK_W 를 실수로 5000처럼 과하게 느슨히
# 바꿨을 때) 조용히 안 느슨해졌는가다.
# 🔴 2026-08-16: 규칙 20의 줄당 글자 수 상한(<=12자)이 폐기됐다 — 그래서 이 14자
# 입력이 규칙 20에도 같이 걸린다는 보증은 더 이상 없다(실제로 이제 안 걸린다: 1줄이라
# 줄 수 상한도 안 넘는다). 규칙 15 단독으로만 잠근다.
d="$(mk hook15-upper)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[0]["headline"] = "가" * 14  # 14 * 70 = 980px > 912px
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "한글 14자(980px>912px)는 규칙 15가 발화한다" "$out" "15 훅 폭"

echo "── 규칙 15 F1 (cover 타입은 옛 872px·자당 90px, 2026-08-15 재리뷰)"
# cover 는 타이포형 훅의 또 다른 렌더 타입이다(brand/templates/cardnews.html:632).
# 이번 개정(Task 1, 9d03538)은 `.slide.hook`만 바꿨고 `.slide.cover .headline`은
# 여전히 92px·padding-right 260px(:401,:412)라 가용폭이 약 612px — 규칙 20은 타입이
# 정확히 hook인 장만 보므로 cover 경로는 규칙 15가 유일한 방어선이다. 11자 한글 한 줄은
# 옛 기하학(872px·자당90)에서 990px>872px 로 걸려야 한다.
d="$(mk hook15-cover-narrow)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[0]["type"] = "cover"
s[0]["headline"] = "가" * 11  # 11 * 90 = 990px > 872px (cover 옛 폭)
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
# ⚠️ type을 cover로 바꾸면 다른 규칙(타입 요구·필드 등)이 함께 발화할 수 있다 —
# 여기서는 규칙 15 문자열만 본다("20 훅" 방식과 동일).
t "cover 1장 11자는 옛 폭(872px)에서 규칙 15가 발화한다" "$out" "15 훅 폭"

# 대비: 같은 11자라도 1장이 hook 타입이면 새 폭(912px)에서 통과한다(11*70=770<912)
d="$(mk hook15-hook-narrow)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"
s = json.load(open(p, encoding="utf-8"))
s[0]["headline"] = "가" * 11  # 11 * 70 = 770px < 912px (hook 새 폭)
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(python3 scripts/check-slides.py "$d" 2>&1 || true)
t "같은 11자도 hook 타입이면 새 폭에서 규칙 15를 통과한다" "$(echo "$out" | grep -c '15 훅 폭')" "^0$"

echo "── 규칙 21 성과·서열 언어 (2026-08-16 신설 · SCORECARD T4)"

# 본문에 서열 낱말이 들어가면 잡는다
d="$(mk r21-body)"
python3 - "$d/slides.json" <<'PY'
import json, sys
p = sys.argv[1]; s = json.load(open(p, encoding="utf-8"))
s[2]["text"] = "이 시기를 놓치면 상위권이 어려워요."
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(run "$d")
t "본문의 «상위권»을 규칙 21이 잡는다" "$out" "21 놀이 언어.*상위권"

# 캡션에 들어가도 잡는다 — 캡션은 본문 필드가 아니라 별도로 읽어야 한다
d="$(mk r21-cap)"
printf '학습 효과가 달라져요.\n\n—\n매일 밤 한 장, 리틀테일.\n뭐라고 답하세요\n' > "$d/caption.txt"
out=$(run "$d")
t "캡션의 «학습 효과»를 규칙 21이 잡는다" "$out" "21 놀이 언어.*캡션"

# 오탐 방지 — "완성"·"점수"는 우리 맥락에서 멀쩡한 말이라 목록에 없어야 한다
d="$(mk r21-ok)"
python3 - "$d/slides.json" <<'PY'
import json, sys
p = sys.argv[1]; s = json.load(open(p, encoding="utf-8"))
s[2]["text"] = "아이가 이야기를 완성했어요.\n점수를 매기지 않아요."
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out=$(run "$d")
t "«완성»·«점수»는 규칙 21이 안 잡는다 (오탐 방지)" "$(echo "$out" | grep -c '21 놀이 언어')" "^0$"

# 기본 픽스처는 통과해야 한다 — 게이트가 정상 편을 막으면 곧 꺼진다
d="$(mk r21-base)"
out=$(run "$d")
t "정상 편은 규칙 21을 통과한다" "$(echo "$out" | grep -c '21 놀이 언어')" "^0$"

echo "── 라벨 게이트 22·26 (SCORECARD T2·T5)"

d="$(mk r22-none)"; break_it "$d" ',"hook_type":"거울-선언 복합형"' ''
t "hook_type 누락을 규칙 22가 잡는다" "$(run "$d")" "22 라벨.*hook_type 이 없"

d="$(mk r22-bad)"; break_it "$d" '"hook_type":"거울-선언 복합형"' '"hook_type":"내맘대로형"'
t "라이브러리에 없는 hook_type 을 규칙 22가 잡는다" "$(run "$d")" "22 라벨.*라이브러리에 없"

# 🔴 SWIPE-FILE 의 "1단계 이식 규칙" 표도 `| 숫자 | **이름** |` 꼴이다.
#    절을 안 자르면 "화자는부모다" 같은 이식 규칙이 훅 유형으로 통과된다.
d="$(mk r22-scope)"; break_it "$d" '"hook_type":"거울-선언 복합형"' '"hook_type":"화자는 부모다"'
t "이식 규칙 이름은 hook_type 으로 안 통한다(절 스코프)" "$(run "$d")" "22 라벨.*라이브러리에 없"

d="$(mk r26-none)"; break_it "$d" ',"cta_promise":"regular"' ''
t "cta_promise 누락을 규칙 26이 잡는다" "$(run "$d")" "26 라벨"

d="$(mk r26-bad)"; break_it "$d" '"cta_promise":"regular"' '"cta_promise":"아무거나"'
t "cta_promise 오값을 규칙 26이 잡는다" "$(run "$d")" "26 라벨"

echo "── 규칙 24 아이 호칭 (SCORECARD T1 — 수신자는 부모다)"

d="$(mk r24-hit)"; break_it "$d" '"text":"속이려는 게 아니에요.' '"text":"친구들 잘 들어보세요.'
t "서술문의 «친구들»을 규칙 24가 잡는다" "$(run "$d")" "24 화자"

# 인용 대사에서 아이를 부르는 건 정상이다 — 여기서 잡으면 script·quote 를 못 쓴다
d="$(mk r24-quote)"; break_it "$d" '"text":"엄마, 있잖아."' '"text":"친구들아, 같이 가자."'
t "인용 대사(lines)의 «친구들»은 규칙 24가 안 잡는다" "$(echo "$(run "$d")" | grep -c '24 화자')" "^0$"

echo "── 시리즈 B 전용 23·25 (SCORECARD T6·T3)"

# 시리즈 A(재고 11편)에는 안 걸려야 한다 — 적용 범위지 유예가 아니다
d="$(mk sA)"; meta "$d" R1 아빠 P2
python3 -c "
import json,sys
p='$d/meta.json'; m=json.load(open(p,encoding='utf-8')); m['series']='A'
json.dump(m, open(p,'w',encoding='utf-8'), ensure_ascii=False)"
t "시리즈 A는 23·25를 안 받는다" "$(echo "$(runlog "$d")" | grep -cE '2[35] (고유명|병치)')" "^0$"

# 시리즈 B인데 밀리가 없으면 23, compare 가 없으면 25
d="$(mk sB)"; meta "$d" R1 아빠 P2
python3 -c "
import json
p='$d/meta.json'; m=json.load(open(p,encoding='utf-8')); m['series']='B'
json.dump(m, open(p,'w',encoding='utf-8'), ensure_ascii=False)"
t "시리즈 B에 밀리가 없으면 규칙 23이 잡는다" "$(runlog "$d")" "23 고유명"

d="$(mk sB2)"; meta "$d" R1 아빠 P2
python3 -c "
import json
p='$d/meta.json'; m=json.load(open(p,encoding='utf-8')); m['series']='B'
json.dump(m, open(p,'w',encoding='utf-8'), ensure_ascii=False)
p2='$d/slides.json'; s=json.load(open(p2,encoding='utf-8'))
for x in s:
    if x['type']=='compare': x['type']='note'; x['text']='둘은 달라요.'; x.pop('bad',None); x.pop('good',None)
json.dump(s, open(p2,'w',encoding='utf-8'), ensure_ascii=False)"
t "시리즈 B에 병치 장이 없으면 규칙 25가 잡는다" "$(runlog "$d")" "25 병치"

echo "── A7·A8 훅 다양성 (C1 · docs/HOOKS.md)"

# 훅 서명이 실린 로그를 따로 만든다 — 기존 LOG 에는 hook_* 가 없어 A7·A8 이 건너뛴다
HLOG="$TMP/log-hook.jsonl"
cat > "$HLOG" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","title":"a","hook_type":"거울-선언 복합형","hook_ending":"셨죠"}
{"date":"2026-08-02","pillar":"P2","subtopic":"자존감","recipe":"R2","casting":"아빠","palette":"P3","title":"b","hook_type":"선언형 훅","hook_ending":"에요"}
JSONL
runhook() { python3 scripts/check-slides.py "$1" --log "$HLOG" 2>&1; }

# 픽스처의 hook_type 은 「거울-선언 복합형」이고 제목 마지막 줄은 «막히셨죠» 다 → 둘 다 걸린다
d="$(mk a7)"; meta "$d" R1 엄마 P2
t "A7 최근 2편에 있는 hook_type 은 실패" "$(runhook "$d")" "A7 훅 유형"
t "A8 최근 2편과 같은 어미는 실패"       "$(runhook "$d")" "A8 훅 어미"

# 유형과 어미를 둘 다 바꾸면 통과해야 한다 — 게이트가 빠져나갈 길을 남겨야 쓸 수 있다
d="$(mk a7ok)"; meta "$d" R1 엄마 P2
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_type"] = "거울형"
s[0]["headline"] = "책 읽어줄 때\n몰래 두 장 넘기는 밤"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out="$(runhook "$d")"
t "유형·어미를 둘 다 바꾸면 A7·A8 통과" "$(echo "$out" | grep -cE 'A[78] 훅')" "^0$"

# 로그에 훅 서명이 없으면 건너뛴다 (기존 로그 하위호환 — A1·A4 와 같은 관용)
d="$(mk a7skip)"; meta "$d" R1 아빠 P2
t "훅 서명 없는 로그에서는 A7·A8 을 건너뛴다" "$(echo "$(runlog "$d")" | grep -cE 'A[78] 훅')" "^0$"

# --append-log 가 hook_type·hook_ending 을 로그에 실어야 다음 편이 A7·A8 을 볼 수 있다
APLOG="$TMP/log-append.jsonl"; : > "$APLOG"
d="$(mk a7append)"; meta "$d" R1 아빠 P2
# 🔴 hook_layout 도 같은 record 에 실려야 A9 가 다음 편에서 이 편을 볼 수 있다 (리뷰 라운드 1
#    Important ①). mk() 기본 픽스처엔 hook_layout 이 없어 심어야 실릴 값이 생긴다.
#    APLOG 가 빈 파일이라 어떤 유효값을 골라도 A9 는 안 걸린다 — H2 로 고른다.
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_layout"] = "H2"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
python3 scripts/check-slides.py "$d" --log "$APLOG" --append-log >/dev/null 2>&1
t "append 시 hook_type 이 로그에 실린다"   "$(cat "$APLOG")" '"hook_type": *"거울-선언 복합형"'
t "append 시 hook_ending 이 로그에 실린다" "$(cat "$APLOG")" '"hook_ending": *"셨죠"'
t "append 시 hook_layout 이 로그에 실린다" "$(cat "$APLOG")" '"hook_layout": *"H2"'

── () { echo "── $*"; }

── "규칙 27~31 토론형 (ADR-0022)"

# 통과하는 R7 편을 하나 만들고, 각 테스트는 이걸 복사해 한 군데만 망가뜨린다.
# 흐름은 RECIPES R7: hook → quote → script → note → fork → big → note → cta
mk7() { local d="$TMP/$1"; mkdir -p "$d"
  cat > "$d/slides.json" <<'JSON'
[
 {"type":"hook","img":"/a.png","kicker":"4~8세 부모님께","headline":"동생 생긴 뒤 첫째가\n아기처럼 굴었죠","punch":"첫째도 할 말이 있었어요","sub":"저는 그날 웃어넘겼어요.","hook_type":"거울-선언 복합형","hook_layout":"H2"},
 {"type":"quote","bg":"cream","badge":"1","said":"“나도 아기 할래.”","after":"첫째가 이렇게 말했어요."},
 {"type":"script","bg":"note","title":"여기서 말이 막혀요","lines":[{"who":"kid","name":"첫째","text":"나도 아기 할래."},{"who":"parent","name":"엄마","text":"…어떻게 답하지?"}]},
 {"type":"note","bg":"sky","kicker":"왜 갈리냐면","title":"둘 다\n이유가 있어요","text":"받아주는 쪽도, 선을 긋는 쪽도\n첫째를 지키려는 마음이에요."},
 {"type":"fork","bg":"cream","kicker":"여기서 갈려요","title":"이런 상황에서, 뭐라고 하는 게 좋을까요","aTag":"받아주는 집","a":"“그래, 오늘은\n아기 해도 돼.”","bTag":"선을 긋는 집","b":"“속상했구나.\n그래도 형은 형이야.”"},
 {"type":"big","bg":"lilac","line":"어느 쪽이세요?","sub":"우리 집은 어땠나요."},
 {"type":"note","bg":"note","kicker":"오늘 밤","title":"둘 다\n사랑해서 갈려요","text":"받아주는 집도, 선을 긋는 집도\n첫째를 아끼는 밤이에요."},
 {"type":"cta","img":"/b.png","title":"답이 막혔던 밤","promise":"매일 밤 한 장씩 올려요.","follow":"팔로우하고 받기","soft":"아이가 직접 만드는 동화책, 곧 나와요.\n프로필 링크에서 먼저 알려드려요.","variant":"V1","cta_promise":"regular"}
]
JSON
  cat > "$d/caption.txt" <<'CAP'
동생 생긴 뒤 아기처럼 구는 첫째, 뭐라고 답하세요?

—
매일 밤 한 장, 리틀테일 (@littletale_official)
해외 아동발달 연구를 기반으로, 아이의 속마음을 동화로 풀어내요.
내일 밤 편이 궁금하면 팔로우해 두세요.

동화를 읽는 아이에서,
동화를 만드는 아이로.
Little Tale, 곧 만나요. 🌙
CAP
  cat > "$d/reach.json" <<'JSON'
{"keywords":["뭐라고 답하세요"],"alt":"장면 설명이에요.",
 "hashtags":["#첫째맘","#형제육아","#리틀테일"],"first_comment":"#첫째맘 #형제육아 #리틀테일"}
JSON
  cat > "$d/comment.txt" <<'CMT'
저희 집은 받아주는 쪽이었어요. 대신 아기 흉내는 딱 그 밤까지만 했어요.
CMT
  cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-18","type":"cardnews","pillar":"P2","subtopic":"형제 갈등","recipe":"R7",
 "casting":"엄마","palette":"P2","texture":["grid","hl"],"title":"동생 생긴 뒤 첫째","series":"A",
 "fork":"받아주기 / 선 긋기"}
JSON
  tags_at "$d"
  echo "$d"
}
run7() { python3 scripts/check-slides.py "$1" --log /dev/null 2>&1; }

d="$(mk7 debate-ok)"
t "R7 기본 편이 통과한다" "$(run7 "$d")" "✅ 검수 통과"

# 27 — 두 갈래가 서로 같은 무게여야 한다
d="$(mk7 fork-len)"
break_it "$d" '“속상했구나.\n그래도 형은 형이야.”' '“응.”'
t "27 두 갈래 길이 차가 크면 실패" "$(run7 "$d")" "27 갈림: .*길이 차"

d="$(mk7 fork-emph)"
break_it "$d" '“그래, 오늘은\n아기 해도 돼.”' '“그래, ==오늘은==\n아기 해도 돼.”'
t "27 강조가 한쪽에만 있으면 실패" "$(run7 "$d")" "27 갈림: .*강조"

d="$(mk7 fork-tag)"
break_it "$d" '"aTag":"받아주는 집"' '"aTag":"오늘은 받아주기로 한 집"'
t "27 갈래 라벨이 길면 실패" "$(run7 "$d")" "27 갈림: .*aTag"

# 28 — 레시피와 fork 는 서로를 요구한다
d="$(mk7 fork-presc)"
break_it "$d" '{"type":"big","bg":"lilac","line":"어느 쪽이세요?","sub":"우리 집은 어땠나요."}' \
  '{"type":"list","bg":"lilac","title":"오늘 밤 세 가지","items":["기다려요","물어봐요","안아줘요"]}'
t "28 R7 인데 처방(list)으로 착지하면 실패" "$(run7 "$d")" "28 토론형: .*처방 착지"

d="$(mk7 fork-norecipe)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/meta.json"; m = json.load(open(p, encoding="utf-8"))
m["recipe"] = "R5"
json.dump(m, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "28 fork 가 있는데 R7 이 아니면 실패" "$(run7 "$d")" "28 토론형: fork 장.*R7 전용"

# 29 — 첫 댓글은 **폐지됐다** (2026-09-04 · ADR-0087). 없어도 반려하지 않는다.
#   🔴 이 시험은 2026-09-05 에 뒤집었다. 전엔 「없으면 실패」를 요구했는데, ADR-0087 이
#   첫 댓글이라는 자리 자체를 없앴고 `ACCOUNTS.md` 는 「없는 것이 정상」이라고 적는다.
#   구현(ADR-0266)만 고치고 여기를 안 고쳐서, 머지 게이트의 «바뀐 검사기의 짝 시험»이
#   잡았다 — 시험이 낡으면 **옳은 변경이 실패로 보인다.**
d="$(mk7 fork-nocomment)"; rm "$d/comment.txt"
t "29 comment.txt 가 없어도 통과한다 (ADR-0087 폐지)" "$(run7 "$d")" "검수 통과"

# 🔴 읽는 쪽은 남는다 — 있으면 내용은 그대로 본다. 아래 두 시험이 그 증거다.

d="$(mk7 fork-tagsonly)"; printf '#첫째맘 #형제육아 #리틀테일\n' > "$d/comment.txt"
t "29 해시태그만 있는 첫 댓글은 실패" "$(run7 "$d")" "29 첫 댓글: 답 본문이"

d="$(mk7 fork-hapnida)"
printf '저희 집은 받아주는 쪽이었습니다. 아기 흉내는 그 밤까지만 했습니다.\n' > "$d/comment.txt"
t "29 첫 댓글 합니다체는 실패" "$(run7 "$d")" "29 첫 댓글: 합니다체"

# 30 — 구걸 금지 (R7 이 아니어도 걸린다)
d="$(mk7 fork-beg)"
printf '어느 쪽이신지 댓글 남겨주세요.\n\n#첫째맘 #형제육아 #리틀테일\n' > "$d/comment.txt"
t "30 첫 댓글의 댓글 구걸을 잡는다" "$(run7 "$d")" "30 구걸"

d="$(mk beg-slide)"
break_it "$d" '“책으로 만들까?”' '댓글로 알려주세요'
t "30 슬라이드의 구걸도 잡는다" "$(run "$d")" "30 구걸"

# 29 — 해시태그 권위는 reach.json 하나다 (두 곳에 적히면 어긋난다)
# 🔴 ADR-0031(2026-08-18) 이후 편은 **첫 댓글에 해시태그를 아예 안 쓴다.** 그래서 «reach.json
#    과 다른가»를 볼 자리가 없어졌다 — 옛 테스트는 그 비교를 기대해 0031 이후로 거짓말했다.
#    지금 지켜야 할 것은 «첫 댓글에 해시태그가 있으면 실패»다.
d="$(mk7 fork-tagdrift)"
printf '저희 집은 받아주는 쪽이었어요.\n\n#딴태그 #형제육아 #리틀테일\n' > "$d/comment.txt"
t "29 첫 댓글에 해시태그가 있으면 실패" "$(run7 "$d")" "29 첫 댓글: 해시태그가 있습니다"

# 31 — 쓴 갈림을 meta 에 남긴다
d="$(mk7 fork-nolog)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/meta.json"; m = json.load(open(p, encoding="utf-8")); m.pop("fork", None)
json.dump(m, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "31 meta.fork 가 없으면 실패" "$(run7 "$d")" "31 갈림 기록: meta.json 에 fork"

d="$(mk7 fork-badlog)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/meta.json"; m = json.load(open(p, encoding="utf-8")); m["fork"] = "형제갈등"
json.dump(m, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "31 두 갈래가 안 적힌 meta.fork 는 실패" "$(run7 "$d")" "31 갈림 기록: .*두 갈래가 안 보"

# fork 는 무거운 폼이다 — R7 이 아닌 경로에서 2회 쓰는 걸 규칙 4-2 가 막는다
t "fork 가 무거운 폼 목록에 있다" "$(grep -c '\"compare\", \"fork\"' scripts/check-slides.py)" "^1$"

── "규칙 6 훅 계약 — 유형별로 갈렸다 (2026-08-18 · HOOKS.md §4)"

# 기준선 픽스처는 거울-선언복합형(…셨죠)이라 MD 계약을 만족한다
d="$(mk hook-md)"
t "MD 계약을 지킨 훅은 경고 없음" "$(echo "$(run "$d")" | grep -c '6 훅')" "^0$"

# 🔴 이 개정의 목적 — MD 전용 계약(…셨죠)이 다른 유형에 안 걸려야 한다
d="$(mk hook-fork)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_type"] = "갈림길형"
s[0]["headline"] = "동생 재우고 왔더니\n첫째가 젖병을 물고 있어요"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "갈림길형에 «…셨죠» 계약을 안 건다" "$(echo "$(run "$d")" | grep -c '2인칭으로 안 부름')" "^0$"

# 갈림길형인데 2인칭 교정형 어미를 쓰면 MD 와 구분이 안 된다 → 그때만 경고
d="$(mk hook-fork-md)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_type"] = "갈림길형"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "갈림길형이 2인칭 교정형이면 경고" "$(run "$d")" "갈림길.*2인칭 교정형"

# 거울형은 명사구 2줄 — 종결 어미를 붙이면 그 순간 MD 다
d="$(mk hook-mirror)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_type"] = "거울형"
s[0]["headline"] = "책 읽어줄 때\n아이 몰래 두 장 넘겨요"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "거울형 마지막 줄이 종결 어미면 경고" "$(run "$d")" "M.*종결 어미"

d="$(mk hook-mirror-ok)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_type"] = "거울형"
s[0]["headline"] = "책 읽어줄 때\n아이 몰래 두 장 넘기는 밤"
s[0]["punch"] = "아이는 그거 다 알아요"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "명사구로 끝나는 거울형은 통과" "$(echo "$(run "$d")" | grep -c '6 훅(경고·M)')" "^0$"

# 선언형은 등장인물이 없어도 정상 — 장면 검사를 걸지 않는다. 대신 공포 축을 막는다(ADR-0011)
d="$(mk hook-decl)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_type"] = "선언형훅"
s[0]["headline"] = "다 읽어주는 게\n잘 읽어주는 건 아니에요"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "선언형에 장면 검사를 안 건다" "$(echo "$(run "$d")" | grep -c '장면이 안 그려짐')" "^0$"

d="$(mk hook-fear)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_type"] = "선언형훅"
s[0]["headline"] = "이 시기를 놓치면\n말이 늦어요"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "선언형의 불안 증폭을 잡는다 (ADR-0011)" "$(run "$d")" "D.*불안을 증폭"

# punch 가 답을 주는 건 유형과 무관한 공통 검사다
d="$(mk hook-punch)"; break_it "$d" '"punch":"이 말이 전부가 아니에요"' '"punch":"이렇게 물어보세요"'
t "punch 가 답을 주면 유형 무관하게 경고" "$(run "$d")" "punch 가 답을 준다"

── "규칙 33 질문을 아껴 쓴다 (2026-08-18 사용자 지적)"

# 사고 ①: big 이 같은 질문을 두 번 했다 — 되묻기는 한 번일 때 힘이 있다
d="$(mk q-double)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[3] = {"type": "big", "bg": "sky", "line": "어느 쪽이세요?", "sub": "우리 집은 어땠나요?"}
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "33 big 의 line·sub 가 둘 다 질문이면 경고" "$(run "$d")" "33 질문.*둘 다 질문"

d="$(mk q-single)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[3] = {"type": "big", "bg": "sky", "line": "어느 쪽이세요?", "sub": "우리 집은 그랬어요."}
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "33 질문이 하나면 통과" "$(echo "$(run "$d")" | grep -c '33 질문')" "^0$"

# 사고 ②: 4·5·6장이 연달아 물음표로 끝나 되묻기 장이 묻혔다. kicker 도 센다 —
# 실제로 연타를 만든 건 4장 **kicker** 였다
d="$(mk q-triple)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[2]["kicker"] = "뭐라고 대답해야 할까요?"
s[3]["title"] = "이런 상황에서 뭐라고 하는 게 좋을까요?"
s[4] = {"type": "big", "bg": "sky", "line": "어느 쪽이세요?"}
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "33 물음표 장이 3개면 경고" "$(run "$d")" "33 질문.*3개"
t "33 은 kicker 도 센다" "$(run "$d")" "3장, 4장, 5장"

# 🔴 갈림길 punch 규칙은 «추정»을 잡으면 안 된다 — 사용자 카피가 오탐으로 걸렸었다
d="$(mk fork-guess)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_type"] = "갈림길형"
s[0]["headline"] = "동생 재우고 왔더니\n첫째가 젖병을 물고 있다면"
s[0]["punch"] = "그날 밤 답은 집마다 다를 거예요"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "갈림길 punch 의 추정형은 경고 안 함(오탐 방지)" "$(echo "$(run "$d")" | grep -c '한쪽을 고른다')" "^0$"

d="$(mk fork-pick)"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_type"] = "갈림길형"
s[0]["headline"] = "동생 재우고 왔더니\n첫째가 젖병을 물고 있다면"
s[0]["punch"] = "받아주는 게 맞아요"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
t "갈림길 punch 가 한쪽을 고르면 경고" "$(run "$d")" "갈림길.*한쪽을 고른다"

── "규칙 32 죽은 배경 토큰 (2026-08-18 — mint 폐기를 문서가 안 따라왔다)"

# 폐기된 토큰(mint)을 쓰면 배경 클래스가 없어 순백으로 렌더된다. 텍스트 게이트에서 잡아야
# 8장을 굽기 전에 멈춘다 — 픽셀 게이트 R2 는 다 굽고 나서야 잡는다.
d="$(mk bg-dead)"; break_it "$d" '"bg":"cream","badge"' '"bg":"mint","badge"'
t "32 죽은 배경 토큰(mint)을 잡는다" "$(run "$d")" "32 배경: .*mint.*죽은 토큰"

d="$(mk bg-typo)"; break_it "$d" '"bg":"sky","big"' '"bg":"skyy","big"'
t "32 오타 배경 토큰도 잡는다" "$(run "$d")" "32 배경: .*skyy"

d="$(mk bg-live)"
t "32 살아 있는 토큰은 통과" "$(echo "$(run "$d")" | grep -c '32 배경')" "^0$"

# 판정 근거는 문서가 아니라 tokens.css 다 — 문서와 코드가 갈리면 문서를 믿은 쪽이 진다
t "32 는 tokens.css 를 읽는다" "$(grep -c 'brand", "tokens.css"' scripts/check-slides.py)" "^1$"

── "규칙 2-1 intro 계급 (ADR-0024) — 절대룰 2 예외 + 정원 3편"

# meta.json 에 "kind":"intro" 가 있으면 규칙 2(제품 언급 위치)만 건너뛴다. 정원은 3편이다.
# 프로필 상단 고정 3칸은 본문 전체가 제품 설명이라 지금까지는 규칙 2로 반려됐다 — 그 예외.
# 🔴 body는 PROSE_KEYS에 없어 collect()가 안 줍는다 — note는 text, cta는 promise를 쓴다.
# 정원은 형제 폴더(meta.json)를 세므로 호출마다 새 임시 루트를 써서 다른 테스트와 안 섞는다.
intro_fixture() {   # $1=kind ("" 면 meta.json 없음)
  local d; d="$(mktemp -d)/drafts/2026-08-18-intro-t"; mkdir -p "$d"
  cat > "$d/slides.json" <<'JSON'
[{"type":"hook","hook_layout":"H2","headline":"두 줄 훅이에요","punch":"이렇게 해요","sub":"저는 그랬어요."},
 {"type":"note","text":"동화책을 아이가 만들어요"},
 {"type":"cta","promise":"팔로우 해주세요"}]
JSON
  [ -n "$1" ] && printf '{"kind":"%s"}\n' "$1" > "$d/meta.json"
  echo "$d"
}

D="$(intro_fixture intro)"
t "intro 는 규칙 2를 건너뛴다" "$(echo "$(run "$D")" | grep -c '2 제품위치')" "^0$"

D="$(intro_fixture "")"
t "kind 없으면 규칙 2가 그대로 걸린다" "$(run "$D")" "2 제품위치"

# 정원 4편이면 반려 — D 와 같은 부모 아래 형제 폴더 3개를 더 만든다(총 4)
D="$(intro_fixture intro)"; P="$(dirname "$D")"
for i in a b c; do
  mkdir -p "$P/2026-08-18-intro-$i"
  printf '{"kind":"intro"}\n' > "$P/2026-08-18-intro-$i/meta.json"
done
t "intro 4편이면 정원 초과로 반려한다" "$(run "$D")" "정원"

# 정원 경계값 — 정확히 3편이면 통과해야 한다(1편·4편만 있고 3편이 없었다, 리뷰 Minor)
D="$(intro_fixture intro)"; P="$(dirname "$D")"
for i in a b; do
  mkdir -p "$P/2026-08-18-intro-$i"
  printf '{"kind":"intro"}\n' > "$P/2026-08-18-intro-$i/meta.json"
done
t "intro 정확히 3편이면 정원 통과" "$(echo "$(run "$D")" | grep -c '정원')" "^0$"

# 문법이 깨진 meta.json — 크래시하지 않고, kind 를 못 읽었으니 정규 편처럼 규칙 2가 걸려야
# 한다(리뷰 Important 1 · 규칙 5 가 같은 파일을 try/except 없이 다시 열어서 죽던 것을 고쳤다)
D="$(intro_fixture intro)"
printf '{"kind":' > "$D/meta.json"   # 문법 오류로 덮어쓴다
OUT="$(run "$D")"
t "깨진 meta.json 이어도 크래시하지 않는다(Traceback 없음)" "$(echo "$OUT" | grep -c 'Traceback')" "^0$"
t "깨진 meta.json 은 정규 편 취급 — 규칙 2가 걸린다" "$OUT" "2 제품위치"
t "깨진 meta.json 은 «읽을 수 없다»로 갈라 안내한다(«없다»와 다르게)" "$OUT" "5 이력: meta.json 을 읽을 수 없습니다"

# 🔴 라운드 2 — 문법은 맞지만 최상위가 dict 가 아닌 JSON(배열·문자열·숫자…)도 같은 버그
# 클래스였다. meta_obj 가 non-dict 로 남아 있다가 규칙 5의 check_history(meta.get(...))에서
# 죽었다 — «meta_obj 에 값이 있으면 dict 다»를 대입 지점 하나로 강제해서 고쳤다.
for v in '[1,2,3]' '"x"'; do
  D="$(intro_fixture intro)"
  printf '%s' "$v" > "$D/meta.json"   # 문법은 유효하지만 최상위가 객체가 아니다
  OUT="$(run "$D")"
  t "non-dict meta.json($v) 이어도 크래시하지 않는다(Traceback 없음)" "$(echo "$OUT" | grep -c 'Traceback')" "^0$"
  t "non-dict meta.json($v) 은 정규 편 취급 — 규칙 2가 걸린다" "$OUT" "2 제품위치"
  t "non-dict meta.json($v) 은 «읽을 수 없다»고 안내한다" "$OUT" "5 이력: meta.json 을 읽을 수 없습니다"
done

── "규칙 5 이력·다양성(A1·A3·A4·A6·A7·A8·A9) — intro 는 안 받는다 (ADR-0024 조항 추가)"

# 스펙 §7(핀 커버 3종은 "한 세트" — 레이아웃 고정, 색·번호·글자만 변경)과 A7·A8("훅을 매번
# 다르게")이 정반대라 intro 는 이력·다양성 규칙 전체를 건너뛴다. A5(서브토픽 중복)는 다르다 —
# 로테이션이 아니라 내용 중복 문제라 intro 에도 그대로 건다(건너뛰는 목록에 A5가 없다).
# mk()의 기본 훅(headline "...말문이 막히셨죠", hook_type "거울-선언 복합형")을 그대로 써서
# A7·A8 충돌까지 한 픽스처로 만든다. meta()는 이미 파일에 있는 헬퍼(kind 없음 = 정규 편)다.
meta_intro() { # meta_intro <폴더> <recipe> <casting> <palette>
  # 🔴 규칙 40(정보 밀도) — intro 도 recipe 가 R1~R6 범위면 그대로 걸린다(kind 로 안 봐준다).
  cat > "$1/meta.json" <<JSON
{"date":"2026-08-19","type":"cardnews","kind":"intro","pillar":"P1","subtopic":"제품소개",
 "recipe":"$2","casting":"$3","palette":"$4","title":"intro 테스트",
 "density":{"kind":"quote","claim":"“정말이야?”","source":"docs/EXTERNAL-FACTS.md"}}
JSON
}

LOGI="$TMP/log-intro-a134.jsonl"
cat > "$LOGI" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","title":"a"}
{"date":"2026-08-02","pillar":"P2","subtopic":"자존감","recipe":"R2","casting":"엄마","palette":"P3","title":"b"}
{"date":"2026-08-03","pillar":"P3","subtopic":"책 고르기","recipe":"R6","casting":"엄마","palette":"P4","title":"c"}
JSONL

HLOGI="$TMP/log-intro-a78.jsonl"
cat > "$HLOGI" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","title":"a","hook_type":"거울-선언 복합형","hook_ending":"셨죠"}
{"date":"2026-08-02","pillar":"P2","subtopic":"자존감","recipe":"R2","casting":"아빠","palette":"P3","title":"b","hook_type":"선언형 훅","hook_ending":"에요"}
JSONL

# 🔴 A9 는 A7·A8 과 같은 if kind != "intro": 블록 안에 있다(리뷰 라운드 1 Important ②) —
#    그 사실을 지키는 단언이 없으면 이 블록이 A9 에는 적용 안 된다. HLOGI9 는 최근 3편이
#    전부 hook_layout 을 갖도록(H4·H2·H5) 새로 만든다 — HLOGI 를 재사용하면 hook_layout
#    필드가 없어 A9 가 애초에 안 걸려 «면제됐다»와 «걸릴 게 없었다»를 못 가른다.
HLOGI9="$TMP/log-intro-a9.jsonl"
cat > "$HLOGI9" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","title":"a","hook_layout":"H4"}
{"date":"2026-08-02","pillar":"P2","subtopic":"자존감","recipe":"R2","casting":"아빠","palette":"P3","title":"b","hook_layout":"H2"}
{"date":"2026-08-03","pillar":"P3","subtopic":"책 고르기","recipe":"R6","casting":"엄마","palette":"P4","title":"c","hook_layout":"H5"}
JSONL
set_hook_layout() { python3 - "$1" "$2" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_layout"] = sys.argv[2]
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
}

# ① intro 는 값이 최근 이력과 겹쳐도 A1·A3·A4·A7·A8·A9 가 안 걸린다
D="$(mk intro-hist-ok)"; meta_intro "$D" R6 엄마 P4
OUT="$(python3 scripts/check-slides.py "$D" --log "$LOGI" 2>&1)"
t "intro는 A1 레시피가 겹쳐도 안 걸린다" "$(echo "$OUT" | grep -c 'A1 레시피')" "^0$"
t "intro는 A3 캐스팅이 겹쳐도 안 걸린다" "$(echo "$OUT" | grep -c 'A3 캐스팅')" "^0$"
t "intro는 A4 팔레트가 겹쳐도 안 걸린다" "$(echo "$OUT" | grep -c 'A4 팔레트')" "^0$"
t "intro는 값이 겹쳐도 검수를 통과한다"   "$OUT" "검수 통과"

OUTHOOK="$(python3 scripts/check-slides.py "$D" --log "$HLOGI" 2>&1)"
t "intro는 A7 훅 유형이 겹쳐도 안 걸린다" "$(echo "$OUTHOOK" | grep -c 'A7 훅 유형')" "^0$"
t "intro는 A8 훅 어미가 겹쳐도 안 걸린다" "$(echo "$OUTHOOK" | grep -c 'A8 훅 어미')" "^0$"

set_hook_layout "$D" H4
OUTHOOK9="$(python3 scripts/check-slides.py "$D" --log "$HLOGI9" 2>&1)"
t "intro는 A9 훅 레이아웃이 겹쳐도 안 걸린다" "$(echo "$OUTHOOK9" | grep -c 'A9 훅 레이아웃')" "^0$"

# ② 정규 편은 같은 충돌에서 여전히 A1~A9 를 전부 받는다 — 예외가 새는지 보는 검사(제일 중요)
D="$(mk reg-hist-leak)"; meta "$D" R6 엄마 P4
OUT="$(python3 scripts/check-slides.py "$D" --log "$LOGI" 2>&1)"
t "정규 편은 A1이 그대로 걸린다(예외 누출 아님)" "$OUT" "A1 레시피"
t "정규 편은 A3이 그대로 걸린다(예외 누출 아님)" "$OUT" "A3 캐스팅"
t "정규 편은 A4가 그대로 걸린다(예외 누출 아님)" "$OUT" "A4 팔레트"

OUTHOOK="$(python3 scripts/check-slides.py "$D" --log "$HLOGI" 2>&1)"
t "정규 편은 A7이 그대로 걸린다(예외 누출 아님)" "$OUTHOOK" "A7 훅 유형"
t "정규 편은 A8이 그대로 걸린다(예외 누출 아님)" "$OUTHOOK" "A8 훅 어미"

set_hook_layout "$D" H4
OUTHOOK9="$(python3 scripts/check-slides.py "$D" --log "$HLOGI9" 2>&1)"
t "정규 편은 A9가 그대로 걸린다(예외 누출 아님)" "$OUTHOOK9" "A9 훅 레이아웃"

# ③ intro 는 다음 정규 편의 이력 창에 안 보인다 (읽기 쪽 — load_log 필터)
#    로그 마지막 줄이 kind:"intro" 다. 필터가 없으면 그 줄의 recipe·palette 로
#    A1·A4 가 걸려야 정상인데(그게 바로 "새는" 상태), 필터가 있으면 안 걸려야 한다.
LOGI2="$TMP/log-intro-hidden.jsonl"
cat > "$LOGI2" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","title":"a"}
{"date":"2026-08-02","pillar":"P2","subtopic":"자존감","recipe":"R2","casting":"아빠","palette":"P3","title":"b"}
{"date":"2026-08-18","subtopic":"제품소개","recipe":"R9","casting":"","palette":"P9","kind":"intro","title":"핀1"}
JSONL
D="$(mk reg-after-intro)"; meta "$D" R9 아빠 P9
OUT="$(python3 scripts/check-slides.py "$D" --log "$LOGI2" 2>&1)"
t "로그의 intro 줄은 다음 정규 편의 A1 창에서 빠진다"     "$(echo "$OUT" | grep -c 'A1 레시피')" "^0$"
t "로그의 intro 줄은 A4 직전편 비교에도 안 쓰인다"        "$(echo "$OUT" | grep -c 'A4 팔레트')" "^0$"

# ④ 적재 쪽 — --append-log 는 intro 편을 애초에 로그에 안 남긴다(양방향 방어의 나머지 반)
APLOGI="$TMP/log-intro-append.jsonl"; : > "$APLOGI"
D="$(mk intro-append)"; meta_intro "$D" R1 아빠 P1
python3 scripts/check-slides.py "$D" --log "$APLOGI" --append-log >/dev/null 2>&1
t "intro는 --append-log 로 로그에 안 쌓인다(적재 쪽)" "$(( $(wc -l < "$APLOGI") ))" "^0$"

── "규칙 7 제목 상한 — 자리마다 다르다 (2026-08-18)"

# 🔴 근거는 「후킹 제목이 3줄 되면 임팩트 죽는다」였다 — 훅과 big 얘기다. 본문 장 title 은 다르다.
d="$(mk t3-body)"; break_it "$d" '"title":"사실은\\n다른 뜻이에요"' '"title":"사실\\n아이 말들은\\n틀린 게 아니에요"'
t "본문 title 3줄은 통과" "$(echo "$(run "$d")" | grep -c '7 길이')" "^0$"

d="$(mk t3-hook)"
python3 - "$d" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["headline"] = "한 줄\n두 줄\n세 줄"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
t "훅 headline 3줄은 여전히 실패" "$(run "$d")" "7 길이: 1장 headline 3줄 \(제목 상한 2줄\)"

d="$(mk t3-big)"
python3 - "$d" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[3] = {"type": "big", "bg": "sky", "line": "한 줄\n두 줄\n세 줄"}
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
t "big line 3줄은 여전히 실패" "$(run "$d")" "7 길이: 4장 line 3줄 \(제목 상한 2줄\)"

── "규칙 36 그림 프롬프트가 캐스팅 시트를 따르는가 (2026-08-18)"

# 🔴 재고 편 프롬프트가 「하늘색 셔츠·회색 바지·안경 없음」이었는데 시트는 「둥근 안경·파란
#    니트·남색 청바지」였다. 새 편이 그걸 복사해 쓰다가 구석 컷만 안경을 써서 배우가 갈렸다.
d="$(mk cast-bad)"
python3 - "$d" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = "Flat cartoon, Dad with SHORT DARK BROWN hair wearing a LIGHT BLUE SHIRT and grey trousers, no text"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
t "시트 서명이 빠진 아빠 프롬프트를 잡는다" "$(run "$d")" "36 캐스팅: 1장.*Dad"
t "무엇이 빠졌는지 이름으로 알려준다"     "$(run "$d")" "ROUND GLASSES"

d="$(mk cast-ok)"
python3 - "$d" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = ("Flat cartoon, Dad with SHORT DARK BROWN side-parted hair wearing ROUND GLASSES "
                     "with thin brown rims, a LIGHT BLUE KNIT SWEATER and NAVY trousers, no text")
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
t "시트대로 쓴 프롬프트는 통과" "$(echo "$(run "$d")" | grep -c '36 캐스팅')" "^0$"

d="$(mk cast-milli)"
python3 - "$d" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = "Flat cartoon, Milli a 6-year-old girl in a hoodie and jeans, no text"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
t "밀리의 우비·장화가 빠져도 잡는다" "$(run "$d")" "36 캐스팅.*Milli"

echo "▶ 36 소급 적용 안 함 — 규칙 40 과 같은 기준일(2026-08-19 사용자 판정)"
# 🔴 캐릭터 시트는 2026-08-18 확정이지만, 경계는 캘린더로 다시 안 쪼개고 규칙 40 과 같은
#    생일(2026-08-19)을 쓴다. 날짜는 폴더명의 YYYY-MM-DD 접두사에서 읽는다(규칙 40 과 동일).
#    🔴 표정(규칙 39, 건드리지 않음)까지 같이 걸리면 "✅ 검수 통과" 단언이 39 때문에 깨져서
#    36 면제 판정을 못 본다 — 눈썹·입 두 갈래를 프롬프트에 넣어 39 를 미리 충족시킨다.
BAD_DAD_PROMPT='Flat cartoon, Dad with SHORT DARK BROWN hair wearing a LIGHT BLUE SHIRT and grey trousers, raised eyebrows and a wide smile, no text'

d="$(mk 2026-08-07-cast-old)"
python3 - "$d" "$BAD_DAD_PROMPT" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = sys.argv[2]
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
out="$(run "$d")"
t "36 면제: 신설일 이전 편은 시트 서명 없어도 안 잡는다" "$out" "✅ 검수 통과"
t "36 면제: 안내 문구가 뜬다" "$out" "36 캐스팅\(면제\)"
t "36 면제: 조용히 넘어가지 않는다 — 소급 적용 안 함 문구가 뜬다" "$out" "소급 적용 안 함"

d="$(mk 2026-08-19-cast-new)"
python3 - "$d" "$BAD_DAD_PROMPT" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = sys.argv[2]
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
t "36 경계(신설일 당일): 시트 서명 없으면 여전히 잡힌다" "$(run "$d")" "36 캐스팅: 1장.*Dad"

d="$(mk 2026-08-18-cast-boundary)"
python3 - "$d" "$BAD_DAD_PROMPT" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = sys.argv[2]
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
out="$(run "$d")"
t "36 경계(신설 하루 전): 면제된다 — 소급 적용 안 함의 경계는 규칙 생일이다" "$out" "✅ 검수 통과"
t "36 경계(신설 하루 전): 안내 문구가 뜬다" "$out" "36 캐스팅\(면제\)"

d="$(mk cast-nodate-old)"
python3 - "$d" "$BAD_DAD_PROMPT" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = sys.argv[2]
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
out="$(run "$d")"
t "36 fail-closed: 폴더명에 날짜 접두사가 없으면 면제하지 않는다" "$out" "36 캐스팅: 1장.*Dad"
if echo "$out" | grep -q "면제"; then
  echo "  ✗ 36 fail-closed: 날짜 없는 폴더가 면제로 샜다 — 받음: '$out'"; FAIL=1
else
  echo "  ✓ 36 fail-closed: 날짜 없는 폴더는 면제 문구가 안 뜬다"
fi

echo "▶ 39 표정 — 화면에 선 사람은 표정을 연기한다 (2026-08-19 사용자 지시 「표정연기 일순위」)"
# 🔴 재고 두 편의 CTA 장에서 밀리 몫이 「laughing too」 한 마디였다 — 그건 모델이 지시 없이도
#    그리는 기본 얼굴이라 사실상 빈칸이다. 눈썹·입·눈 중 두 갈래를 요구해 그 한 마디를 막는다.
SIGN_DAD="Dad with SHORT DARK BROWN side-parted hair wearing ROUND GLASSES with thin brown rims, a LIGHT BLUE KNIT SWEATER and NAVY trousers"
SIGN_MILLI="Milli a 6-year-old girl in a yellow raincoat and red rain boots"

d="$(mk face-thin)"
python3 - "$d" "$SIGN_DAD" "$SIGN_MILLI" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = f"Flat cartoon, {sys.argv[2]}, laughing. {sys.argv[3]}, laughing too. no text"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
t "「laughing too」 한 마디를 잡는다"   "$(run "$d")" "39 표정: 1장.*Milli"
t "무엇을 찾았는지 알려준다"          "$(run "$d")" "찾은 것: 입"
t "아빠도 같은 기준으로 잡힌다"       "$(run "$d")" "39 표정: 1장.*Dad"

d="$(mk face-ok)"
python3 - "$d" "$SIGN_DAD" "$SIGN_MILLI" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = (f"Flat cartoon, {sys.argv[2]}, eyebrows raised and mouth open in surprise. "
                     f"{sys.argv[3]}, eyes squeezed shut and laughing. no text")
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
t "두 갈래를 쓰면 통과"               "$(echo "$(run "$d")" | grep -c '39 표정')" "^0$"

d="$(mk face-none)"
python3 - "$d" <<'PY2'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["imgPrompt"] = "Flat cartoon, an empty living room rug at dusk with crayons, no people, no text"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY2
t "사람이 없는 프롬프트는 안 건다"    "$(echo "$(run "$d")" | grep -c '39 표정')" "^0$"

echo "▶ 40 정보 밀도 — 라벨만 적고 본문엔 없는 것·출처 없는 파일을 막는다 (T17)"
# 🔴 meta.json 에 recipe 를 채운 픽스처는 data/log.jsonl(실제 제작 로그)의 A1 레시피
#    로테이션 검사에 걸릴 수 있다 — 이 레포의 최근 실제 편이 R1 이면 A1 이 "R1 중복"으로
#    잡아 "✅ 검수 통과"가 안 뜬다(실측 확인). run7 과 같은 방식으로 --log /dev/null 로
#    격리해 이 블록을 실제 제작 이력에서 독립시킨다.
run40() { python3 scripts/check-slides.py "$1" --log /dev/null 2>&1; }

d="$(mk density-ok)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"“정말이야?”","source":"docs/EXTERNAL-FACTS.md"}}
JSON
out="$(run40 "$d")"
t "40 통과: 라벨·본문·출처가 다 이어져 있으면 안 잡는다" "$out" "✅ 검수 통과"

d="$(mk density-missing)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1"}
JSON
out="$(run40 "$d")"
t "40 누락: density 가 없으면 잡는다" "$out" "40 밀도.*density"

d="$(mk density-badkind)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"insight","claim":"“정말이야?”","source":"docs/EXTERNAL-FACTS.md"}}
JSON
out="$(run40 "$d")"
t "40 갈래: kind 가 세 값 밖이면 잡는다" "$out" "40 밀도.*kind"

# 🔴 2026-08-19 재판정 — quote·threshold·caveat 세 갈래는 전부 원문(미국 대행 플레이북)에서
#    그대로 옮긴 값이라, 이 계정이 가장 많이 쓰는 모양(특정 아이·특정 집에서 실제로 관찰된
#    것)에 자리가 없었다. `observation` 이 네 번째 갈래다 (docs/audits/2026-08-19-density-labeling.md).
d="$(mk density-observation)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"observation","claim":"“정말이야?”","source":"docs/EXTERNAL-FACTS.md"}}
JSON
out="$(run40 "$d")"
t "40 갈래: observation 은 네 번째 값으로 통과한다" "$out" "✅ 검수 통과"

d="$(mk density-ghost-claim)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"본문에 없는 문장이에요","source":"docs/EXTERNAL-FACTS.md"}}
JSON
out="$(run40 "$d")"
t "40 유령 인용: claim 이 본문에 없으면 잡는다" "$out" "40 밀도.*본문"

d="$(mk density-ghost-source)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"“정말이야?”","source":"data/trends/없는파일.md"}}
JSON
out="$(run40 "$d")"
t "40 유령 출처: source 파일이 없으면 잡는다" "$out" "40 밀도.*출처"

# 🔴 리뷰 지적(2026-08-19) — os.path.join(ROOT, src) 는 src 가 절대경로면 ROOT 를
#    버리고 src 를 그대로 쓴다(Python 표준 동작). ../ 상위 이동도 안 막으면 레포 밖
#    파일을 "출처 확인됨"으로 통과시킨다 — 검사가 없는 것보다 나쁘다(검증됐다고 읽힌다).
d="$(mk density-escape-abs)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"“정말이야?”","source":"/etc/hosts"}}
JSON
out="$(run40 "$d")"
t "40 유령 출처: 절대경로는 레포를 벗어나므로 잡는다" "$out" "40 밀도.*레포 밖"

d="$(mk density-escape-traverse)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"“정말이야?”","source":"../../../../etc/hosts"}}
JSON
out="$(run40 "$d")"
t "40 유령 출처: ../ 상위 이동으로 레포를 벗어나면 잡는다" "$out" "40 밀도.*레포 밖"

# 🔴 적용 범위 — R7(토론형)은 density 가 없어도 안 걸려야 한다.
#    이 줄이 없으면 범위 누수를 못 잡는다. R1~R6 전용이라는 게 이 규칙의 절반이다.
#    mk() 기본 픽스처는 정보형 구조(list 착지 장 포함)라 recipe 를 R7 로 덮으면
#    규칙 28(토론형인데 처방 착지·fork 0개)·31(meta.fork 없음)이 먼저 걸려
#    "✅ 검수 통과"가 뜨지 않는다(실측 확인) — 그래서 "40 밀도가 출력에 없다"로 본다.
d="$(mk density-r7)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R7"}
JSON
out="$(run40 "$d")"
if echo "$out" | grep -q "40 밀도"; then
  echo "  ✗ 40 범위: R7 인데 40 이 걸렸다 — 받음: '$out'"; FAIL=1
else
  echo "  ✓ 40 범위: R7 은 40 으로 안 잡힌다"
fi

── "규칙 A9 훅 레이아웃 로테이션 (2026-08-19 — 훅 레이아웃 스펙 §5-1)"

# 🔴 brief 원안의 `mk a9` 단독 픽스처는 meta.json 을 안 쓴다. check()는
#    `if meta_obj is not None:` 일 때만 check_history() 를 부르므로, meta.json 이 없으면
#    A9 를 아무리 심어도 check_history() 자체가 안 불려 테스트가 항상 초록으로만 나온다
#    (검증해봄 — 이 파일 자체엔 meta.json 관련 문자열이 0개). meta() 로 실제 meta.json 을
#    만든다. A1·A3·A4 가 같이 걸려 grep 결과가 섞이는 걸 막으려고, 아래 로그들엔 없는
#    레시피·팔레트(R9·P9)를 이 편의 값으로 고른다.
d="$(mk a9)"; meta "$d" R9 아빠 P9
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_layout"] = "H4"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY

echo "▸ A9 훅 레이아웃 — 최근 3편에 쓴 안은 못 쓴다"
# 최근 3편이 H4·H2·H5 인 로그를 만든다 — H4 가 창 안에 있다
cat > "$TMP/a9log.jsonl" <<'LOG'
{"date":"2026-08-01","recipe":"R1","palette":"P1","casting":"엄마","hook_layout":"H4"}
{"date":"2026-08-02","recipe":"R2","palette":"P2","casting":"아빠","hook_layout":"H2"}
{"date":"2026-08-03","recipe":"R3","palette":"P3","casting":"엄마","hook_layout":"H5"}
LOG
out="$(python3 scripts/check-slides.py "$d" --log "$TMP/a9log.jsonl" 2>&1)"
t "최근 3편에 있는 안이면 실패" "$out" 'A9 훅 레이아웃'

# 창 밖으로 밀어내면 통과해야 한다 — 4번째 줄을 더해 H4 를 3편 창 밖으로 민다
cat > "$TMP/a9log2.jsonl" <<'LOG'
{"date":"2026-08-01","recipe":"R1","palette":"P1","casting":"엄마","hook_layout":"H4"}
{"date":"2026-08-02","recipe":"R2","palette":"P2","casting":"아빠","hook_layout":"H2"}
{"date":"2026-08-03","recipe":"R3","palette":"P3","casting":"엄마","hook_layout":"H5"}
{"date":"2026-08-04","recipe":"R4","palette":"P4","casting":"아빠","hook_layout":"H6"}
LOG
out="$(python3 scripts/check-slides.py "$d" --log "$TMP/a9log2.jsonl" 2>&1)"
# 🔴 brief 원안의 '^((?!A9 훅 레이아웃).)*$|검수' 는 부정 전방탐색이다 — t()가 쓰는
#    grep -qE 는 POSIX ERE라 lookahead가 없어 이 패턴은 읽히는 뜻대로 동작하지 않는다
#    (사용자 교정 2). 바로 아래(옛 줄 케이스)가 이미 쓰는 카운팅 형태로 바꾼다.
t "창(3편) 밖으로 나가면 A9 가 안 뜬다" "$(echo "$out" | grep -c 'A9 훅 레이아웃')" '^0$'

echo "▸ A9 — 로그에 hook_layout 이 없으면 건너뛴다 (재고 18편 대응)"
cat > "$TMP/a9log3.jsonl" <<'LOG'
{"date":"2026-08-01","recipe":"R1","palette":"P1","casting":"엄마"}
{"date":"2026-08-02","recipe":"R2","palette":"P2","casting":"아빠"}
LOG
out="$(python3 scripts/check-slides.py "$d" --log "$TMP/a9log3.jsonl" 2>&1)"
t "옛 줄만 있으면 A9 를 안 건다" \
  "$(echo "$out" | grep -c 'A9 훅 레이아웃')" '^0$'

echo "▸ A9 — 폐기 번호는 유효값이 아니다"
python3 - "$d" <<'PY'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
s[0]["hook_layout"] = "H3"
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY
out="$(python3 scripts/check-slides.py "$d" --log "$TMP/a9log3.jsonl" 2>&1)"
t "폐기된 H3 를 쓰면 실패" "$out" 'A9 훅 레이아웃.*(폐기|유효)'

── "규칙 40 훅 레이아웃 라벨 — 안 적으면 훅이 조용히 하나로 돌아간다"

# 🔴 A9 는 `if hook_layout:` 안에 있어서 값이 있을 때만 발화한다. 필드를 빼면 게이트가
#   한 마디도 안 하고 템플릿이 H1 으로 떨어뜨린다 — 그게 이 규칙이 생긴 이유다.
set_hl() { python3 - "$1" "$2" "$3" <<'PY40'
import json, sys
p = sys.argv[1] + "/slides.json"; s = json.load(open(p, encoding="utf-8"))
if sys.argv[2] == "-":         s[0].pop("hook_layout", None)
elif sys.argv[2] == "cover":   s[0]["type"] = "cover"; s[0].pop("hook_layout", None)
else:                          s[0]["hook_layout"] = sys.argv[2]
if sys.argv[3] != "-":         s[0]["imgPos"] = sys.argv[3]
json.dump(s, open(p, "w", encoding="utf-8"), ensure_ascii=False)
PY40
}
r40() { python3 scripts/check-slides.py "$1" 2>&1; }

d="$(mk h40a)"; meta "$d" R1 아빠 P2; set_hl "$d" - -
t "hook_layout 이 없으면 실패" "$(r40 "$d")" "40 훅 레이아웃: 1장에 hook_layout 이 없습니다"

d="$(mk h40b)"; meta "$d" R1 아빠 P2; set_hl "$d" H2 -
t "정상 값이면 안 걸린다" "$(r40 "$d" | grep -c '40 훅 레이아웃')" '^0$'

# H5 는 보이는 폭이 460px 뿐이라 가로값이 없으면 밀리가 종이에 가린다
d="$(mk h40c)"; meta "$d" R1 아빠 P2; set_hl "$d" H5 "44%"
t "H5 인데 가로값이 없으면 실패" "$(r40 "$d")" "40 훅 레이아웃: H5 인데 imgPos"

# 템플릿이 trim 먼저 하므로 앞공백만 있는 값도 «가로값 없음»이다 (폐기된 R7 이 이걸 놓쳤었다)
d="$(mk h40d)"; meta "$d" R1 아빠 P2; set_hl "$d" H5 " 44%"
t "H5 + 앞공백만 있어도 실패" "$(r40 "$d")" "40 훅 레이아웃: H5 인데 imgPos"

# cover 는 템플릿이 hook_layout 을 아예 안 읽는다 — 걸면 안 된다
d="$(mk h40e)"; meta "$d" R1 아빠 P2; set_hl "$d" cover -
t "cover 에는 안 건다" "$(r40 "$d" | grep -c '40 훅 레이아웃')" '^0$'
# 🔴 적용 범위 — `kind:"intro"`(프로필 고정 핀 커버 · ADR-0024)는 흐름 레시피가 아니라
#    `recipe` 가 설계상 없다. 사용자 판정(2026-08-19)으로 규칙 40 전체를 면제한다.
#    🔴 **오프 스위치와 가르는 줄이 아래 «짝» 이다.** intro 라고 «선언»하면 면제되지만,
#    선언 없이 `recipe` 만 빠진 편은 여전히 실패한다 — 지우는 건 공짜가 아니다.
#    (짝이 없으면 면제가 무테스트가 되고, 그럼 다시 구멍이다.)
d="$(mk density-intro)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","type":"cardnews","kind":"intro","pin":2,"title":"핀 커버"}
JSON
out="$(run40 "$d")"
if echo "$out" | grep -q "40 밀도"; then
  echo "  ✗ 40 범위: intro 인데 40 이 걸렸다 — 받음: '$out'"; FAIL=1
else
  echo "  ✓ 40 범위: intro 는 recipe·density 가 없어도 40 으로 안 잡힌다"
fi
t "40 범위: intro 는 검수를 통과한다" "$out" "✅ 검수 통과"

d="$(mk density-intro-pair)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","type":"cardnews","pin":2,"title":"핀 커버"}
JSON
out="$(run40 "$d")"
t "40 범위: intro 선언이 없으면 같은 meta 도 여전히 잡힌다" "$out" "40 밀도.*recipe 가 없습니다"

# 🔴 리뷰(2026-08-19 최종) — 규칙에 **오프 스위치**가 있었다. recipe 를 못 읽으면 규칙 40 이
#    통째로 안 돌아서, meta.json 을 지우는 게 라벨을 쓰는 것보다 쌌다(«{"date":…}» 하나로 초록불).
#    라벨을 못 읽으면 실패다 — 릴스 쪽 S11(format 누락·미지값 거절)과 같은 형태로 맞춘다.
d="$(mk density-no-meta)"; rm "$d/meta.json"
out="$(run40 "$d")"
t "40 라벨: meta.json 이 아예 없으면 잡는다" "$out" "40 밀도.*meta.json 이 없습니다"

d="$(mk density-no-recipe)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19"}
JSON
out="$(run40 "$d")"
t "40 라벨: recipe 키가 없으면 잡는다" "$out" "40 밀도.*recipe 가 없습니다"

d="$(mk density-broken-meta)"
printf '%s' '{"date":' > "$d/meta.json"
out="$(run40 "$d")"
t "40 라벨: meta.json 이 깨져 있으면 잡는다" "$out" "40 밀도.*읽을 수 없습니다"

d="$(mk density-unknown-recipe)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R9"}
JSON
out="$(run40 "$d")"
t "40 라벨: 모르는 레시피 값이면 잡는다" "$out" "40 밀도.*R9"

# 🔴 R8(역질문형 · ADR-0028)도 「구체적인 말 한마디」로 착지한다 — 정보형과 같은 자리가 있다.
#    옛 정규식 R[1-6] 은 R8 을 조용히 빠뜨렸고, 밀도 감사는 그 편을 분모에 넣어 두고 있었다.
d="$(mk density-r8-missing)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R8"}
JSON
out="$(run40 "$d")"
t "40 범위: R8 도 density 를 요구한다" "$out" "40 밀도.*density"

d="$(mk density-r8-ok)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R8","density":{"kind":"quote","claim":"\u201c정말이야?\u201d","source":"data/trends/2026-08-17-questions.md"}}
JSON
out="$(run40 "$d")"
t "40 범위: R8 도 셋을 갖추면 통과한다" "$out" "✅ 검수 통과"

# 🔴 출처는 «레포에 있는 아무 파일»이 아니라 **근거 원장**이다 (SWIPE-FILE T17 번역 —
#    「출처를 레포 원장(data/trends 질문 원문 · EXTERNAL-FACTS)으로 갈고」). README.md 가
#    통과하면 출처 칸은 장식이다.
d="$(mk density-source-nonledger)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"\u201c정말이야?\u201d","source":"README.md"}}
JSON
out="$(run40 "$d")"
t "40 출처: 근거 원장이 아니면 잡는다" "$out" "40 밀도.*근거 원장"

d="$(mk density-source-trends)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1","density":{"kind":"quote","claim":"\u201c정말이야?\u201d","source":"data/trends/2026-08-17-questions.md"}}
JSON
out="$(run40 "$d")"
t "40 출처: data/trends 아래 실재 파일이면 통과한다" "$out" "✅ 검수 통과"

echo "▶ 40 소급 적용 안 함 — 규칙 신설일(2026-08-19) 이전 편은 면제한다 (2026-08-19 사용자 판정)"
# 🔴 날짜는 meta.json 의 date 가 아니라 **폴더명**의 YYYY-MM-DD 접두사에서 읽는다.
#    mk() 는 넘긴 이름을 그대로 $TMP 밑 폴더명으로 쓰므로, 이름 자체를 날짜 접두사로 준다.
#    meta.json 의 date 필드는 일부러 무관한 값(2026-08-19)으로 둔다 — 그걸 보고 판정하면
#    안 된다는 걸 이 값 자체가 증명한다.

d="$(mk 2026-08-07-old-ep)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1"}
JSON
out="$(run40 "$d")"
t "면제: 신설일 이전 편은 density 없어도 안 잡는다" "$out" "✅ 검수 통과"
t "면제: 안내 문구가 뜬다" "$out" "40 밀도\(면제\)"
t "면제: 조용히 넘어가지 않는다 — 통과와 면제가 화면에서 구분된다" "$out" "소급 적용 안 함"

d="$(mk 2026-08-01-old-norecipe-ep)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19"}
JSON
out="$(run40 "$d")"
t "면제: 레시피 라벨 자체가 없어도 신설일 이전이면 규칙 40 전체가 면제된다" "$out" "✅ 검수 통과"
t "면제(무라벨): 안내 문구가 뜬다" "$out" "40 밀도\(면제\)"

d="$(mk 2026-08-19-new-ep)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1"}
JSON
out="$(run40 "$d")"
t "경계(신설일 당일): density 없으면 여전히 잡힌다" "$out" "40 밀도.*density"

d="$(mk 2026-08-18-boundary-ep)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1"}
JSON
out="$(run40 "$d")"
t "경계(신설 하루 전): 면제된다 — 소급 적용 안 함의 경계는 규칙 생일이다" "$out" "✅ 검수 통과"
t "경계(신설 하루 전): 안내 문구가 뜬다" "$out" "40 밀도\(면제\)"

d="$(mk nodate-prefix-ep)"
cat > "$d/meta.json" <<'JSON'
{"date":"2026-08-19","recipe":"R1"}
JSON
out="$(run40 "$d")"
t "fail-closed: 폴더명에 날짜 접두사가 없으면 면제하지 않는다" "$out" "40 밀도.*density"
if echo "$out" | grep -q "면제"; then
  echo "  ✗ fail-closed: 날짜 없는 폴더가 면제로 샜다 — 받음: '$out'"; FAIL=1
else
  echo "  ✓ fail-closed: 날짜 없는 폴더는 면제 문구가 안 뜬다"
fi

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
