#!/usr/bin/env bash
# room.py 짝 시험 — morning 의 «한 단계가 죽어도 다음으로» 와 «대조기를 부른다»만 본다 (네트워크 없음 · 전부 가짜).
#
# 🔴 왜 (2026-10-16 리뷰 I1·I5): Apps Script 다리는 재시도 뒤 RuntimeError 를 던진다. 옛 morning 은 성과 탭·브리핑을
#    맨 호출로 두어 다리가 하루 흔들리면 트레이스백으로 끝나고 episodes.json 이 안 나갔다. 그리고 ADR-0712 D2 가 「하루
#    세 번 대조 — 07:00 포함」인데 아침 작업이 대조기를 안 불렀다(밤새 손 발행을 다음 18:30 까지 아무도 말하지 않는다).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-room-test-$$-XXXXXX.py")"
trap 'rm -f "$TMP"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, importlib.util, io, contextlib
spec = importlib.util.spec_from_file_location("room", os.path.join(sys.argv[1], "room.py"))
room = importlib.util.module_from_spec(spec); spec.loader.exec_module(room)
calls = []
class R:  # subprocess.CompletedProcess 흉내
    def __init__(self, argv, rc=0): self.args = argv; self.returncode = rc; self.stdout = "마지막 줄"; self.stderr = ""
def fake_run(argv, **kw):
    calls.append(argv)
    # 대조기는 발견이 있으면 1 로 끝난다 — 그건 실패가 아니다
    return R(argv, rc=1 if any("reconcile-buffer.py" in a for a in argv) else 0)
room.subprocess.run = fake_run
room.cmd_perf = lambda dry: (_ for _ in ()).throw(RuntimeError("다리 오류: 404"))
room.cmd_brief = lambda dry: print("brief ok")
buf = io.StringIO()
with contextlib.redirect_stdout(buf):
    room.run_morning(dry=True)
out = buf.getvalue()
print("PERF_FAIL_SOFT", "성과 탭 실패" in out, "brief ok" in out)
names = [" ".join(os.path.basename(a) for a in argv) for argv in calls]
print("STEPS", [n.split()[1] if len(n.split()) > 1 else n for n in names])
print("RECON_NOT_FAILURE", not any("대조" in l and "실패" in l for l in out.splitlines()))
print("SUPA_STEP", "Supabase 거울" in out)   # P4 (ADR-0746 D2) — 아침 끝에 거울 단계가 돈다(dry 면 전송 없이 표별 행 수만)
PYEOF

OUT="$(python3 "$TMP" "$HERE" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT"; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "I1 — 성과 탭이 죽어도 브리핑으로 간다" "$(g PERF_FAIL_SOFT)" "True True"
t "P4 — 아침 끝에 Supabase 거울 단계가 돈다 (dry)" "$(g SUPA_STEP)" "True"
t "I5 — 단계 순서 (수집 · 대조 · API 수집 · … · 내보내기 · Supabase 거울 · P4)" "$(g STEPS)" "['collect-ig-metrics.py', 'reconcile-buffer.py', 'collect-ig-insights.py', 'export-episodes.py', 'supabase-mirror.py']"
t "대조기의 종료 1(발견 있음)은 실패로 적지 않는다" "$(g RECON_NOT_FAILURE)" "True"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
