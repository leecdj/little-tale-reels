#!/usr/bin/env bash
# 캡션 자 짝 시험 — **사장님이 실제로 발행한 캡션이 통과하는가** (ADR-0730)
#
# 🔴 왜 생겼나 (2026-10-21). 사장님이 「34·35 에피소드 버퍼에 올라간 캡션 형식으로」라고
#    하셔서 그 꼴로 EP.36·37 을 썼더니 `check-comment.py` 가 반려했다. 의심스러워서
#    **사장님 EP.34 원고를 그대로 먹여 봤더니 그것도 반려됐다** — 실패 4건이었다
#    (A13 덩어리 12개 · A7 연구 문단 없음 · A25 연구 인용 없음 · 이모지 6개).
#    규격을 준 사람의 원고를 반려하는 게이트는 틀린 게이트다.
#
# 🔴 그래서 이 시험의 픽스처는 **버퍼에서 내려받은 원문 그대로**다
#    (`tests/fixtures/captions/ep3{4,5}-owner.txt` · post 6ad1b856… · 6ad0ff1a…).
#    자를 고칠 때마다 여기부터 본다 — 자가 원고를 따라야지 그 반대가 아니다.
#
# 🔴 **무엇을 보나**
#    ① 두 편이 v7 이야기형으로 **인식되는가** (안 그러면 publish-buffer 가 R2 전에 거절한다)
#    ② 하드 실패가 **0건**인가
#    ③ 옛 정보형(🙋 없는 1️⃣ 캡션)은 **여전히 걸러지는가** — 문을 너무 열지 않았나
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
fail=0
ok()  { printf '  ✓ %s\n' "$1"; }
bad() { printf '  ❌ %s\n' "$1"; fail=1; }

judge() {   # judge <캡션파일> → "<이야기형?>\t<하드실패수>\t<첫 실패>"
  python3 - "$1" <<'PY'
import importlib.util, pathlib, sys
spec = importlib.util.spec_from_file_location("cc", "scripts/check-comment.py")
cc = importlib.util.module_from_spec(spec); spec.loader.exec_module(cc)
text = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
is_story = cc.caption_is_v7_story(text)
if not is_story:
    print("no\t-\t-"); raise SystemExit
err, warn = cc.check_caption_v7_story(text, "output/drafts/2026-11-01-x")
print("yes\t%d\t%s" % (len(err), (err[0][:70] if err else "-")))
PY
}

for ep in 34 35; do
  f="tests/fixtures/captions/ep${ep}-owner.txt"
  [ -f "$f" ] || { bad "픽스처가 없다: $f"; continue; }
  IFS=$'\t' read -r story n first <<<"$(judge "$f")"
  echo "▶ 사장님 EP.${ep} 원고 ($(python3 -c "print(len(open('$f',encoding='utf-8').read()))")자)"
  if [ "$story" = "yes" ]; then ok "v7 이야기형으로 인식된다"
  else bad "이야기형으로 인식이 안 된다 — publish-buffer 가 R2 업로드 전에 거절한다"; continue; fi
  if [ "$n" = "0" ]; then ok "하드 실패 0건"
  else bad "하드 실패 ${n}건 — 첫 건: ${first}"; fi
done

echo "▶ 옛 정보형은 여전히 걸러진다 (문을 너무 열지 않았나)"
old="$(mktemp)"; trap 'rm -f "$old"' EXIT
printf '🧠 아이가 왜 그럴까요?\n\n1️⃣ 첫째 이유\n2️⃣ 둘째 이유\n\n✨ 왜 효과 있나\n📌 실천\n' > "$old"
IFS=$'\t' read -r story _ _ <<<"$(judge "$old")"
[ "$story" = "no" ] && ok "🙋 없는 1️⃣ 캡션은 이야기형이 아니다" \
                    || bad "옛 정보형이 이야기형으로 샜다"

echo "▶ 🙋 가 없으면 이야기형이 아니다 (판별자가 살아 있나)"
nh="$(mktemp)"; trap 'rm -f "$old" "$nh"' EXIT
printf '🧠 아이 마음\n\n💡 말해 보세요\n\n🌱 정리\n💬 질문\n' > "$nh"
IFS=$'\t' read -r story _ _ <<<"$(judge "$nh")"
[ "$story" = "no" ] && ok "🙋 없으면 떨어진다" || bad "🙋 없는 캡션이 이야기형으로 샜다"

echo
[ "$fail" = 0 ] && echo "✅ 캡션 자 짝 시험 통과 — 사장님 원고가 통과한다" || echo "❌ 실패"
exit "$fail"
