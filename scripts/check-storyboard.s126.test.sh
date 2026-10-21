#!/usr/bin/env bash
# `S126` 짝 시험 — 띠 앞줄은 인용해도 되고 뒷줄은 안 된다 (ADR-0732)
#
# 🔴 왜 생겼나 (2026-10-21). 사장님이 제목 꼴을 직접 정하셨다:
#      「"동생 갖다 버려!" / 동생이 미운 이유」
#    그런데 `S126` 이 「meta.hook 에 따옴표를 쓰지 않는다」로 반려했다. 그 금지는
#    ADR-0607 의 설계 논리(「대사를 인용하면 무엇에 대한 이야기인지가 아니라 무슨 말을
#    했나가 된다」)였는데, **띠는 두 줄**이라 뒷줄이 주제를 들면 전제가 안 선다.
#    ADR-0732 가 그 조항을 갈음했고, 막는 자리를 **뒷줄 하나로** 좁혔다.
#
# 🔴 이 시험이 지키는 것은 **좁힌 폭**이다 — 금지를 통째로 걷으면 두 줄이 다 인용인
#    제목이 들어와 원래 막으려던 것이 그대로 살아난다.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
fail=0
ok()  { printf '  ✓ %s\n' "$1"; }
bad() { printf '  ❌ %s\n' "$1"; fail=1; }

SRC="output/drafts/2026-11-01-동생갖다버려/storyboard.json"
[ -f "$SRC" ] || SRC="$(ls -1 output/drafts/*/storyboard.json 2>/dev/null \
  | xargs grep -l '"layout": *"hookbox-v2"' 2>/dev/null | head -1)"
[ -n "$SRC" ] && [ -f "$SRC" ] || { echo "  ❌ hookbox-v2 편을 하나도 못 찾았다"; exit 1; }

n126() {   # n126 <hook> → S126 몇 건
  local T; T="$(mktemp -d "${TMPDIR:-/tmp}/2026-11-01-s126.XXXXXX")"
  python3 -c "
import json, sys, pathlib
d = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding='utf-8'))
d['meta']['hook'] = sys.argv[2]
pathlib.Path(sys.argv[3], 'storyboard.json').write_text(
    json.dumps(d, ensure_ascii=False), encoding='utf-8')" "$SRC" "$1" "$T"
  python3 scripts/check-storyboard.py "$T" 2>&1 | grep -c "S126" || true
  rm -rf "$T"
}

echo "▶ 사장님이 정한 꼴 — 앞줄 인용 · 뒷줄 주제"
[ "$(n126 '"동생 갖다 버려!"//동생이 ==미운 이유==')" = "0" ] \
  && ok '"대사" / 주제 → 통과' || bad '사장님 꼴이 반려됐다 — ADR-0732 가 안 걸려 있다'

echo "▶ 뒷줄 인용은 막는다 (원래 금지가 지키려던 자리)"
[ "$(n126 '동생 버리라는//"동생이 ==미운 이유=="')" -ge 1 ] \
  && ok "뒷줄 따옴표 → 반려" || bad "뒷줄 인용이 통과했다 — 금지를 통째로 걷었다"

echo "▶ 두 줄이 다 인용이면 막는다"
[ "$(n126 '"동생 갖다 버려!"//"==미운 이유=="')" -ge 1 ] \
  && ok "둘 다 인용 → 반려" || bad "둘 다 인용이 통과했다 — «무슨 말을 했나»만 남는다"

echo "▶ 나머지 규격은 그대로다 (두 줄 · 줄당 11자 · 강조 한 덩어리)"
[ "$(n126 '"동생 갖다 버려!"')" -ge 1 ] \
  && ok "한 줄짜리 → 반려" || bad "`//` 없는 훅이 통과했다"
[ "$(n126 '"동생 갖다 버려!"//동생이 미운 이유')" -ge 1 ] \
  && ok "강조 없음 → 반려" || bad "==강조== 없는 훅이 통과했다"

echo
[ "$fail" = 0 ] && echo "✅ S126 짝 시험 통과" || echo "❌ 실패"
exit "$fail"
