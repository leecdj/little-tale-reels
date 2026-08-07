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
mk() { # mk <이름> — $TMP/<이름> 에 통과하는 초안을 만든다
  local d="$TMP/$1"; mkdir -p "$d"
  cat > "$d/slides.json" <<'JSON'
[
 {"type":"hook","img":"/a.png","kicker":"4~8세 부모님께","headline":"우리 아이가\n그러던 날,","sub":"저도 그랬어요."},
 {"type":"quote","bg":"cream","badge":"1","said":"“정말이야?”","after":"저도 그렇게 물었어요."},
 {"type":"note","bg":"note","kicker":"그런데","title":"사실은\n다른 뜻이에요","text":"속이려는 게 아니에요.\n아직 모르는 거거든요."},
 {"type":"stat","bg":"sky","big":"4~8세엔\n정상이에요","label":"흔한 일이에요","caption":"지나가는 시기예요."},
 {"type":"compare","bg":"cream","title":"둘은 달라요","bad":"이건 짚어줘요.","good":"이건 받아주면 돼요."},
 {"type":"script","bg":"note","title":"이렇게 해보세요","lines":[{"who":"kid","name":"아이","text":"엄마, 있잖아."},{"who":"parent","name":"엄마","text":"응, 그래서?"}]},
 {"type":"list","bg":"sky","title":"세 마디","items":["“그래서?”","“누가 나와?”","“책으로 만들까?”"]},
 {"type":"cta","img":"/b.png","title":"막막했다면","promise":"매일 밤 한 장씩 올려요.","follow":"팔로우하고 받기","soft":"아이가 직접 만드는 동화책, 곧 나와요.\n프로필 링크에서 먼저 알려드려요.","variant":"V1"}
]
JSON
  cat > "$d/caption.txt" <<'CAP'
우리 아이가 그러던 날 🌙

저도 그렇게 물었어요. 그런데 속이려는 게 아니라 아직 모르는 거였어요.

오늘은 한 마디만 바꿔보세요. "그래서 어떻게 됐어?"

—
매일 밤 한 장, 리틀테일.
아이 말에 뭐라고 답할지 하나씩 올려요.

아이가 직접 만드는 동화책, 곧 나와요.
프로필 링크에서 먼저 알려드려요.

#육아 #4세 #5세 #6세 #7세 #상상력 #유아교육 #육아꿀팁 #엄마표 #아빠육아 #그림책 #창의력 #말놀이 #리틀테일
CAP
  echo "$d"
}

# 픽스처의 slides.json 에서 문자열 하나를 바꿔 결함을 심는다
break_it() { python3 - "$1" "$2" "$3" <<'PY'
import sys
p=sys.argv[1]+"/slides.json"; s=open(p,encoding="utf-8").read()
open(p,"w",encoding="utf-8").write(s.replace(sys.argv[2],sys.argv[3],1))
PY
}

run() { python3 scripts/check-slides.py "$1" 2>&1; }
code() { python3 scripts/check-slides.py "$1" >/dev/null 2>&1; echo $?; }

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
open(p,'w',encoding='utf-8').write(s.replace('오늘은','오늘은 '+'아주 '*120,1))"
t "캡션 400자 초과를 잡는다" "$(run "$D")"    "11 캡션: 본문"

D="$(mk capsanc)"; python3 -c "
import sys;p='$D/caption.txt';s=open(p,encoding='utf-8').read()
open(p,'w',encoding='utf-8').write(s.replace('매일 밤 한 장, 리틀테일.','매일 올려요.',1))"
t "캡션 성역 누락을 잡는다"  "$(run "$D")"    "12 캡션 성역"

D="$(mk nocap)";  rm -f "$D/caption.txt"
t "caption.txt 부재를 잡는다" "$(run "$D")"   "11 캡션: caption.txt"

# 슬라이드만 검사하면 캡션으로 새어 나간다 — 2026-08-06 보류편에서 실제로 그랬다
D="$(mk capage)"; python3 -c "
p='$D/caption.txt';s=open(p,encoding='utf-8').read()
open(p,'w',encoding='utf-8').write(s.replace('저도 그렇게','4~7세엔 그렇게',1))"
t "캡션의 연령 이탈을 잡는다" "$(run "$D")"   "8 연령: 캡션"

D="$(mk caphae)"; python3 -c "
p='$D/caption.txt';s=open(p,encoding='utf-8').read()
open(p,'w',encoding='utf-8').write(s.replace('아직 모르는 거였어요.','아직 모릅니다.',1))"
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
  cat > "$1/meta.json" <<JSON
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"역할놀이",
 "recipe":"$2","casting":"$3","palette":"$4","title":"테스트"}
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

D="$(mk hist-none)"
t "meta.json 없으면 이력 검사를 건너뛰고 안내한다" "$(runlog "$D")" "meta.json"
t "meta.json 없어도 통과 판정은 유지" "$(python3 scripts/check-slides.py "$D" --log "$LOG" >/dev/null 2>&1; echo $?)" "^0$"

# 🔴 폐기 규칙 부활 방지 — 1장 스타일 번갈기는 2026-08-06 폐기(RECIPES.md 규칙 2)
t "A2(1장 스타일)는 존재하지 않는다" "$(grep -c 'slide1_style' scripts/check-slides.py)" "^0$"

# --append-log 는 통과했을 때만 줄을 추가한다
BEFORE=$(wc -l < "$LOG")
D="$(mk hist-append)"; meta "$D" R3 아빠 P2
python3 scripts/check-slides.py "$D" --log "$LOG" --append-log >/dev/null 2>&1
t "통과 시 로그가 1줄 늘어난다" "$(( $(wc -l < "$LOG") - BEFORE ))" "^1$"

BEFORE=$(wc -l < "$LOG")
D="$(mk hist-append-fail)"; meta "$D" R3 아빠 P2   # R3는 방금 추가돼 A1 위반
python3 scripts/check-slides.py "$D" --log "$LOG" --append-log >/dev/null 2>&1
t "실패 시 로그가 늘지 않는다" "$(( $(wc -l < "$LOG") - BEFORE ))" "^0$"

# 깨진 로그 한 줄이 있어도 게이트 전체가 죽으면 안 된다 (fail-closed 방지, viz-coverage.py와 같은 관용)
BADLOG="$TMP/log-bad.jsonl"
cat > "$BADLOG" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"질문의 힘","recipe":"R4","casting":"엄마","palette":"P1","title":"a"}
{이건 JSON이 아니다
{"date":"2026-08-03","pillar":"P3","subtopic":"책 고르기","recipe":"R6","casting":"엄마","palette":"P4","title":"c"}
JSONL
D="$(mk hist-badline)"; meta "$D" R9 아빠 P2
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
  cat > "$1/meta.json" <<JSON
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"$2",
 "recipe":"R1","casting":"아빠","palette":"P2","title":"테스트"}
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
  cat > "$1/meta.json" <<JSON
{"date":"2026-08-07","type":"cardnews","pillar":"P1","subtopic":"결말 바꾸기",
 "recipe":"R1","casting":"아빠","palette":"P2","texture":$2,"title":"테스트"}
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
 "recipe":"R1","casting":"아빠","palette":"P2","title":"질감없음"}
JSON
t "texture 없으면 A6를 건너뛴다" "$(run6 "$D")" "✅ 검수 통과"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
