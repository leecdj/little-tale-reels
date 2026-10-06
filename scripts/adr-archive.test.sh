#!/usr/bin/env bash
# 판정표를 집행한다 — 이동·프런트매터·색인·링크 넷을 한 번에, auto-keep 은 거부, 기존 superseded-by 는 보존.
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
FAIL=0
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/docs/decisions/_archive" "$TMP/scripts"
mk() { printf -- '---\nadr: %s\nstatus: accepted\ndate: 2026-09-01\ntopic: reel\nsupersedes:\nsuperseded-by:%s\n---\n\n# ADR-%s: %s\n\n본문\n' "$1" "$2" "$1" "$3" > "$TMP/docs/decisions/$1-$4.md"; }
mk 0001 "" "산다" alive
mk 0002 "" "흡수된 것" absorbed
mk 0003 "" "갈음된 것" old
mk 0004 "" "갈음한 것" new
mk 0005 " 0611" "이미 superseded-by 가 있는 것" has-sup
printf '# 마스터\n' > "$TMP/docs/MASTER.md"
printf -- '- [ADR-0002](0002-absorbed.md) — 흡수\n- 🆕 [ADR-0003](0003-old.md) — 옛\n- [ADR-0001](0001-alive.md)\n' > "$TMP/docs/decisions/README.md"
printf '[x](decisions/0002-absorbed.md) [y](decisions/0003-old.md) [z](decisions/0001-alive.md)\n' > "$TMP/docs/X.md"
printf '# ADR-0002 를 근거로 (ADR-0002)\n' > "$TMP/scripts/a.py"
printf 'kind\tid\tpath\tprovisional\nadr\t0001\tdocs/decisions/0001-alive.md\tauto-keep\nadr\t0002\tdocs/decisions/0002-absorbed.md\tread\n' > "$TMP/inventory.tsv"
printf 'id\tverdict\tlives_in\tsuperseded_by\tone_line\tevidence\n0002\tabsorbed\tdocs/MASTER.md §1\t\t마스터 §1 이 들었다\tdocs/MASTER.md:1\n0003\tsuperseded\t\t0004\t0004 가 갈음\tdocs/decisions/0004-new.md:1\n0005\tincident\tscripts/a.py\t\t게이트가 들었다\tscripts/a.py:1\n0001\tkeep\t\t\t\t\n' > "$TMP/approved.tsv"
git init -q "$TMP" && git -C "$TMP" add docs scripts && git -C "$TMP" -c user.name=t -c user.email=t@t commit -qm init

D="$(python3 scripts/adr-archive.py "$TMP/approved.tsv" --root "$TMP" --inventory "$TMP/inventory.tsv" --dry-run --date 2026-10-06 2>&1)"
t "dry-run 은 옮기지 않는다" "$(ls "$TMP/docs/decisions/" | grep -c '^000[235]-')" "^3$"
t "dry-run 이 셋을 말한다" "$D" "보관 3편"

printf 'id\tverdict\tlives_in\tsuperseded_by\tone_line\tevidence\n0001\tincident\tscripts/a.py\t\t커널이 부르는데 옮기려 한다\tscripts/a.py:1\n' > "$TMP/bad.tsv"
B="$(python3 scripts/adr-archive.py "$TMP/bad.tsv" --root "$TMP" --inventory "$TMP/inventory.tsv" 2>&1)"; RCB=$?
t "auto-keep 은 거부 (exit≠0)" "$RCB" "^[1-9]"
t "auto-keep 거부 문구" "$B" "auto-keep 번호가 판정표에 있다"
t "거부면 안 옮긴다" "$(ls "$TMP/docs/decisions/")" "0001-alive.md"

R="$(python3 scripts/adr-archive.py "$TMP/approved.tsv" --root "$TMP" --inventory "$TMP/inventory.tsv" --date 2026-10-06 2>&1)"; RC=$?
t "집행 exit 0" "$RC" "^0$"
t "0002 가 보관함에" "$(ls "$TMP/docs/decisions/_archive/")" "0002-absorbed.md"
t "0001 은 그대로" "$(ls "$TMP/docs/decisions/")" "0001-alive.md"
A2="$(cat "$TMP/docs/decisions/_archive/0002-absorbed.md")"
t "absorbed: status archived" "$A2" "^status: archived$"
t "absorbed: lives-in" "$A2" "^lives-in: docs/MASTER.md §1$"
t "absorbed: archived-why" "$A2" "^archived-why: absorbed$"
t "absorbed: archived 날짜" "$A2" "^archived: 2026-10-06$"
t "absorbed: superseded-by 비어 있음" "$A2" "^superseded-by:$"
t "본문은 그대로" "$A2" "^본문$"
A3="$(cat "$TMP/docs/decisions/_archive/0003-old.md")"
t "superseded: status superseded" "$A3" "^status: superseded$"
t "superseded: superseded-by 0004" "$A3" "^superseded-by: 0004$"
t "갈음한 쪽 supersedes 에 0003" "$(cat "$TMP/docs/decisions/0004-new.md")" "^supersedes: 0003$"
A5="$(cat "$TMP/docs/decisions/_archive/0005-has-sup.md")"
t "incident: 기존 superseded-by 는 안 건드린다" "$A5" "^superseded-by: 0611$"
t "incident: status archived" "$A5" "^status: archived$"
RM="$(cat "$TMP/docs/decisions/_archive/README.md")"
t "보관 색인 머리" "$RM" "^# 보관된 결정"
t "보관 색인 행 셋" "$(grep -c '^| \[000' "$TMP/docs/decisions/_archive/README.md")" "^3$"
t "보관 색인에 흡수 자리" "$RM" "docs/MASTER.md §1"
IDX="$(cat "$TMP/docs/decisions/README.md")"
t "산 색인: 0002 줄 긋고 보관 표시" "$IDX" "^- ~~\[ADR-0002\]\(_archive/0002-absorbed.md\)~~ — 보관 2026-10-06 \(흡수\) — 흡수$"
t "산 색인: 🆕 붙은 0003 도" "$IDX" "^- 🆕 ~~\[ADR-0003\]\(_archive/0003-old.md\)~~ — 보관 2026-10-06 \(갈음\) — 옛$"
t "I4: 못 그은 색인 줄을 알린다 (0005 는 색인에 없다)" "$R" "색인에서 못 찾았다.*0005"
t "산 색인: 0001 은 그대로" "$IDX" "^- \[ADR-0001\]\(0001-alive.md\)$"
X="$(cat "$TMP/docs/X.md")"
t "문서 링크가 보관함으로" "$X" "\(decisions/_archive/0002-absorbed.md\)"
t "산 링크는 그대로" "$X" "\(decisions/0001-alive.md\)"
C="$(python3 scripts/check-adr-citations.py --paths "$TMP/scripts/a.py" --decisions "$TMP/docs/decisions" --no-commits 2>&1)"; RCC=$?
t "코드 주석의 ADR-0002 인용이 보관 뒤에도 닿는다 (하드 실패 0)" "$RCC" "^0$"
# ── C2: 재고표가 없으면 **가드가 조용히 꺼진다**(2026-10-06 리뷰 실측) ──
E="$(python3 scripts/adr-archive.py "$TMP/approved.tsv" --root "$TMP" --inventory "$TMP/없는표.tsv" --date 2026-10-06 2>&1)"; RCE=$?
t "C2: 재고표가 없으면 거부한다" "$RCE" "^[1-9]"
t "C2: 왜 거부하는지 말한다" "$E" "재고표.*없다"

# ── C3: 집행기가 **자기가 쓴 것을 스테이지한다** (안 하면 git mv 가 옛 내용만 올린다) ──
t "C3: 보관된 파일이 새 내용으로 스테이지됐다" "$(git -C "$TMP" show :docs/decisions/_archive/0002-absorbed.md 2>/dev/null | grep '^status:')" "^status: archived$"
t "C3: 보관 색인이 추적된다" "$(git -C "$TMP" status --porcelain -- docs/decisions/_archive/README.md)" "^A"
t "C3: 산 색인 변경도 스테이지됐다" "$(git -C "$TMP" status --porcelain -- docs/decisions/README.md)" "^M"

# ── I1: 같은 번호가 본 폴더에 **둘**이면 「이미 보관함」이라 거짓말하면 안 된다 ──
cp "$TMP/docs/decisions/0004-new.md" "$TMP/docs/decisions/0004-dup.md"
printf 'id	verdict	lives_in	superseded_by	one_line	evidence
0004	incident	scripts/a.py		둘인 번호	scripts/a.py:1
' > "$TMP/dup.tsv"
P="$(python3 scripts/adr-archive.py "$TMP/dup.tsv" --root "$TMP" --inventory "$TMP/inventory.tsv" --date 2026-10-06 2>&1)"; RCP=$?
t "I1: 본 폴더에 둘이면 거부 (exit≠0)" "$RCP" "^[1-9]"
t "I1: «둘»이라고 말한다" "$P" "2개"
rm -f "$TMP/docs/decisions/0004-dup.md"

R2="$(python3 scripts/adr-archive.py "$TMP/approved.tsv" --root "$TMP" --inventory "$TMP/inventory.tsv" --date 2026-10-06 2>&1)"
t "두 번 돌려도 이미 보관함이라 건너뛴다" "$R2" "0002 이미 보관함"
[ "$FAIL" = 0 ] && echo "✅ adr-archive" || { echo "❌ adr-archive"; exit 1; }
