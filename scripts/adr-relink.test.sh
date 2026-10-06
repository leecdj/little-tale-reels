#!/usr/bin/env bash
# 보관함으로 내린 번호를 쫓아가고, 날짜 파일명(specs/2026-…)은 건드리지 않고, 둘 있는 번호는 안 고친다.
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/docs/decisions/_archive" "$TMP/docs/specs" "$TMP/.claude/skills/x"
printf -- '---\nadr: 0001\n---\n# ADR-0001\n' > "$TMP/docs/decisions/0001-alive.md"
printf -- '---\nadr: 0002\n---\n# ADR-0002\n' > "$TMP/docs/decisions/_archive/0002-gone.md"
# 🔴 0003 은 본 폴더와 보관함에 **둘** 있고, 링크는 **옛 이름**을 가리킨다 — 그래야 「둘 중
#    하나를 임의로 고르면 안 된다」가 실제로 재진다. 실존 경로를 가리키면 이 길을 안 밟는다.
printf -- '---\nadr: 0003\n---\n# ADR-0003\n' > "$TMP/docs/decisions/0003-dup.md"
printf -- '---\nadr: 0003\n---\n# ADR-0003\n' > "$TMP/docs/decisions/_archive/0003-dup.md"
printf '# spec\n' > "$TMP/docs/specs/2026-01-01-spec.md"
cat > "$TMP/docs/X.md" <<'MD'
ok [a](decisions/0001-alive.md) · moved [b](decisions/0002-gone.md#s1) · spec [s](specs/2026-01-01-spec.md) · spec-broken [t](specs/2026-02-02-nope.md) · dup [d](decisions/0003-renamed.md) · none [n](decisions/0009-never.md)
MD
printf '[a](../0001-alive.md) [b](0002-gone.md)\n' > "$TMP/docs/decisions/_archive/README.md"
printf '[b](../../../docs/decisions/0002-gone.md)\n' > "$TMP/.claude/skills/x/SKILL.md"
# 🔴 파일이 «한 단 깊어지면» 그 안의 ADR 링크는 docs/decisions 아래로 안 풀린다 —
#    가드가 깨지는 바로 그 순간 눈을 감는다. 파일명이 정확히 맞는 ADR 이 있으면 쫓아간다.
mkdir -p "$TMP/docs/audits/_archive"
printf '[d](../decisions/_archive/0002-gone.md) · [e](../decisions/0001-alive.md)\n' > "$TMP/docs/audits/_archive/r.md"
# 🔴 자가 `.md` 만 보면 **코드 주석의 ADR 링크가 영구히 안 보인다** — 실측 14곳이
#    깨진 채 「전수 실존 ✓」을 받고 있었고 그중 셋은 이번 보관이 깨뜨린 것이었다.
mkdir -p "$TMP/scripts"
printf '# 근거: [ADR-0002](../docs/decisions/0002-gone.md)\nx = 1\n' > "$TMP/scripts/s.py"
printf '# 보라: [ADR-0002](../docs/decisions/0002-gone.md)\n' > "$TMP/scripts/s.sh"
printf '{"why": "[ADR-0002](../docs/decisions/0002-gone.md)"}\n' > "$TMP/data.json"
# 🔴 **자기 짝 시험은 안 본다** — `.sh` 를 읽기 시작하자 재배선기가 자기 픽스처 문자열을
#    고쳐 놨다(다섯 번째 자기참조). 울타리 가드는 `.md` 에서만 돈다.
printf '# 픽스처: [ADR-0002](../docs/decisions/0002-gone.md)\n' > "$TMP/scripts/zz.test.sh"
# 🔴 코드 울타리 안의 링크는 «클릭하는 링크»가 아니다 — 계획서·문서의 픽스처 문자열이다.
cat > "$TMP/docs/FENCE.md" <<'MD'
살아있는 링크 [a](decisions/0002-gone.md)

```bash
printf '[b](decisions/0002-gone.md)' > fixture.md
```

들여쓴 울타리:

  ```
  [c](decisions/0002-gone.md)
  ```
MD

C1="$(python3 scripts/adr-relink.py --root "$TMP" 2>&1)"; RC1=$?
t "check: 깨진 것이 있으면 exit 1" "$RC1" "^1$"
t "check: 옮긴 번호를 깨진 것으로 센다" "$C1" "docs/X.md:1 → decisions/0002-gone.md"
t "check: 날짜 파일명은 안 본다" "$(echo "$C1" | grep -c 'specs/')" "^0$"
t "기본은 고치지 않는다 (--fix 가 있어야 쓴다)" "$(cat "$TMP/docs/X.md")" "\(decisions/0002-gone.md#s1\)"

F="$(python3 scripts/adr-relink.py --root "$TMP" --fix 2>&1)"; RC2=$?
t "fix: 둘 있는 번호·없는 번호가 남아 exit 1" "$RC2" "^1$"
X="$(cat "$TMP/docs/X.md")"
t "fix: 보관함 경로로 고쳤다 (앵커 보존)" "$X" "\(decisions/_archive/0002-gone.md#s1\)"
t "fix: 산 링크는 그대로" "$X" "\(decisions/0001-alive.md\)"
t "fix: 날짜 파일명 링크는 깨져도 그대로" "$X" "\(specs/2026-02-02-nope.md\)"
t "fix: 둘 있는 번호는 안 고치고 알린다" "$F" "0003-renamed.md"
t "fix: 둘 있는 번호 링크는 원문 그대로" "$X" "\(decisions/0003-renamed.md\)"
t "fix: 없는 번호는 알린다" "$F" "0009-never.md"
t "fix: 보관함 README 의 ../ 링크는 그대로" "$(cat "$TMP/docs/decisions/_archive/README.md")" "\(\.\./0001-alive.md\)"
t "fix: 보관함 README 의 같은 폴더 링크는 그대로" "$(cat "$TMP/docs/decisions/_archive/README.md")" "\(0002-gone.md\)"
FENCE="$(cat "$TMP/docs/FENCE.md")"
t "fix: 울타리 밖 링크는 고친다" "$FENCE" "\[a\]\(decisions/_archive/0002-gone.md\)"
t "fix: 울타리 안 링크는 그대로" "$FENCE" "\[b\]\(decisions/0002-gone.md\)"
t "fix: 들여쓴 울타리 안도 그대로" "$FENCE" "\[c\]\(decisions/0002-gone.md\)"
t "check: 울타리 안은 깨진 것으로 안 센다" "$(echo "$C1" | grep -c 'FENCE.md')" "^1$"
t "fix: 스킬의 ../../../ 링크도 보관함으로" "$(cat "$TMP/.claude/skills/x/SKILL.md")" "\(\.\./\.\./\.\./docs/decisions/_archive/0002-gone.md\)"
DEEP="$(cat "$TMP/docs/audits/_archive/r.md")"
t "fix: 한 단 깊어진 파일의 ADR 링크도 쫓아간다" "$DEEP" "\(\.\./\.\./decisions/_archive/0002-gone.md\)"
t "fix: 같은 파일의 산 ADR 링크도 맞춘다" "$DEEP" "\(\.\./\.\./decisions/0001-alive.md\)"
t "fix: .py 주석의 ADR 링크도 고친다" "$(cat "$TMP/scripts/s.py")" "\\(\\.\\./docs/decisions/_archive/0002-gone.md\\)"
t "fix: .sh 주석도" "$(cat "$TMP/scripts/s.sh")" "\\(\\.\\./docs/decisions/_archive/0002-gone.md\\)"
t "fix: .json 도 (루트 파일이라 ../ 없음)" "$(cat "$TMP/data.json")" "\\(docs/decisions/_archive/0002-gone.md\\)"
t "fix: 코드는 본문이 안 바뀐다" "$(cat "$TMP/scripts/s.py")" "^x = 1$"
t "fix: 짝 시험의 픽스처는 안 건드린다 (다섯째 자기참조)" "$(cat "$TMP/scripts/zz.test.sh")" "\\(\\.\\./docs/decisions/0002-gone.md\\)"
C2="$(python3 scripts/adr-relink.py --root "$TMP" 2>&1 | tail -1)"
t "다시 세기: 남은 것은 둘(dup·never)" "$C2" "깨진 곳 2"
[ "$FAIL" = 0 ] && echo "✅ adr-relink" || { echo "❌ adr-relink"; exit 1; }
