#!/usr/bin/env python3
"""score-rules.py — SCORECARD 규칙 원장 채점기

docs/SCORECARD.md 의 「규칙 원장」 표를 읽어 규칙들이 살아 있는 상태인지 본다.

무엇을 잡나:
  1. 미배선   — 층 1 게이트가 없는 규칙 (G1 미달)
  2. 만료     — 만료일이 지났는데 층 2 판정이 안 난 규칙
  3. 상한 초과 — 1단계 이식 규칙 12줄 상한 (SCORECARD 지속 규칙 2)
  4. 모순     — 배선됐다면서 배선란이 비었거나, 판정불가인데 사유가 없는 줄
  5. 유령 배선 — 배선란이 가리키는 파일이 레포에 없음
  6. 고아 ID  — SWIPE-FILE 이식 판정 원장에 없는 ID

왜 기계가 보나: 규칙은 늘고 판정은 안 나는 게 이 레포의 실제 병이다
(SCORECARD "왜 이 문서가 생겼나"). 사람의 규율로는 안 막힌다 — PRINCIPLES P0.

사용법:
  python3 scripts/score-rules.py            # 전체 점검
  python3 scripts/score-rules.py --gates    # G1(배선 완료)만 판정
  python3 scripts/score-rules.py --today 2027-03-01   # 만료 검사용 기준일 주입(테스트)

종료코드: 실패 0건이면 0, 있으면 1
"""
from __future__ import annotations

import argparse
import datetime as _dt
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SCORECARD = ROOT / "docs" / "SCORECARD.md"
SWIPE_FILE = ROOT / "docs" / "SWIPE-FILE.md"

# 🔴 12 → 15 (2026-08-25 사용자 확정). 13번째 규칙이 들어오며 상한에 걸렸는데,
#    「가장 오래된 미판정 규칙을 내려라」로 푸는 대신 **상한을 열기로** 했다.
# 🔴 이 값은 `docs/SCORECARD.md` 「지속 규칙 2」와 **계약 관계**다 — 한쪽만 고치면
#    문서와 기계가 다른 말을 하고, 그때 사람은 문서를 믿는다(기계는 조용하니까).
MAX_TIER1_RULES = 15  # SCORECARD 지속 규칙 2 — 문서와 같이 움직인다

# 상태 어휘 — SCORECARD "상태 어휘" 절과 계약 관계다. 여기를 고치면 문서도 고친다.
WIRED = "✅배선됨"
PENDING = "🔧배선대기"
MEASURING = "📊측정중"
PROMOTED = "⬆️승격"
REJECTED = "❌기각"
UNJUDGEABLE = "🚫판정불가"
STATUSES = {WIRED, PENDING, MEASURING, PROMOTED, REJECTED, UNJUDGEABLE}

# 배선란이 "이미 배선됐다"고 주장하는 상태들 — 배선란이 비어 있으면 모순이다.
CLAIMS_WIRING = {WIRED, MEASURING, PROMOTED, REJECTED}

EMPTY = {"—", "-", "–", ""}

# ── 콘텐츠 규칙 원장 (2026-09-15 신설 · Content OS Phase 2) ──────────────────
# 🔴 왜 표가 둘인가: 위 「규칙 원장」은 **벤치마크에서 이식한 규칙**(T·R)이고
#    여기는 **우리 게시 실측에서 나온 규칙**(C)이다. 상한과 만료가 다르다 —
#    이식 규칙은 15줄 상한(자리를 뺏어야 들어온다), 콘텐츠 규칙은 **미검증 가설만** 10개 상한이다.
#    확정·기각은 **지식**이고 가설은 **빚**이다.
# 🔴 이 파서가 없으면 새 절은 **아무 기계도 안 본다** — 「규칙은 늘고 판정은 0」의 재발이다.
CONTENT_STATUSES = {"CONFIRMED", "HYPOTHESIS", "REJECTED"}
MAX_HYPOTHESES = 10          # 미검증 가설 상한 — 넘으면 오래된 것을 판정하거나 내린다
CONFIRMED_MIN_SAMPLE = 3     # SCORECARD 지속 규칙 3 — 1~2편으로 규칙을 굳히지 않는다
HYPOTHESIS_STALE_DAYS = 90   # 가설이 석 달 동안 안 움직이면 빚이다 (이식 규칙 6개월보다 짧다)

# 배선란에서 레포 경로처럼 보이는 토큰. 백틱 안의 것만 본다.
PATH_HINT = re.compile(r"`([A-Za-z0-9_./-]+\.(?:py|sh|html|md|json))`")


class Row:
    __slots__ = ("rule_id", "hypothesis", "wiring", "metric", "bar", "sample", "listed", "expires", "status", "lineno")

    def __init__(self, cells: list[str], lineno: int) -> None:
        (self.rule_id, self.hypothesis, self.wiring, self.metric,
         self.bar, self.sample, self.listed, self.expires, self.status) = cells
        self.lineno = lineno

    def status_tokens(self) -> set[str]:
        """한 칸에 상태가 여럿 적힐 수 있다 (예: 배선대기 + 층2는 판정불가)."""
        return {s for s in STATUSES if s in self.status}


def _strip_md(text: str) -> str:
    """마크다운 강조·링크를 벗겨 비교 가능한 평문으로."""
    text = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", text)
    return text.replace("**", "").replace("`", "").strip()


def parse_ledger(md: str) -> tuple[list[Row], list[str]]:
    """「규칙 원장」 절의 표만 파싱한다. 다른 표(목표·배선 명세)는 건드리지 않는다."""
    errors: list[str] = []
    lines = md.splitlines()

    start = None
    for i, line in enumerate(lines):
        if line.strip() == "## 규칙 원장":
            start = i
            break
    if start is None:
        return [], ["docs/SCORECARD.md 에 '## 규칙 원장' 절이 없다 — 표 위치가 바뀌었나"]

    rows: list[Row] = []
    for i in range(start, len(lines)):
        line = lines[i]
        if line.startswith("## ") and i != start:
            break  # 다음 절로 넘어갔다
        if not line.lstrip().startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) != 9:
            continue  # 헤더 구분선이나 다른 폭의 표
        rule_id = _strip_md(cells[0])
        if not re.fullmatch(r"[TR]\d+", rule_id):
            continue  # 헤더 행
        cells[0] = rule_id
        rows.append(Row(cells, i + 1))

    if not rows:
        errors.append("규칙 원장 표에서 규칙 행을 하나도 못 읽었다 — 컬럼 9개가 맞나")
    return rows, errors


def _sample_n(cell: str) -> int | None:
    """표본 칸을 숫자로. `전수` 는 «다 봤다»라 상한 없이 통과, `—` 는 0, `4편`·`1기간` 은 4·1."""
    c = _strip_md(cell)
    if c in EMPTY:
        return 0
    if "전수" in c:
        return CONFIRMED_MIN_SAMPLE      # 전수 관찰은 표본 하한을 만족한다
    m = re.search(r"(\d+)", c)
    return int(m.group(1)) if m else None


def parse_content_ledger(md: str) -> tuple[list[list[str]], list[str]]:
    """「콘텐츠 규칙 원장」 절의 표만 파싱한다. 위 T·R 표와 섞지 않는다."""
    lines = md.splitlines()
    # 🔴 `startswith` 로 찾는다. 정확 일치로 짰다가 제목에 «(2026-09-15 신설)» 을 붙이는
    #    순간 **조용히 0줄**을 읽었다 (2026-09-15 실측 · CLAUDE.md §9 「안 터지고 조용히 틀리는 자리」).
    #    절이 아예 없는 것과 제목 꼬리 때문에 못 찾는 것은 **다른 일**인데 결과가 같았다.
    start = next((i for i, l in enumerate(lines)
                  if l.strip().startswith("## 콘텐츠 규칙 원장")), None)
    if start is None:
        # 없는 것은 실패가 아니다 — 이 절이 생기기 전 판도 돌아야 한다
        return [], []
    rows, n = [], 0
    for i in range(start, len(lines)):
        line = lines[i]
        if line.startswith("## ") and i != start:
            break
        if not line.lstrip().startswith("|"):
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if len(cells) != 9:
            continue
        rid = _strip_md(cells[0])
        if not re.fullmatch(r"C\d+", rid):
            continue
        cells[0] = rid
        cells.append(str(i + 1))          # 줄 번호를 꼬리에 붙인다
        rows.append(cells)
        n += 1
    if n == 0:
        return [], ["「콘텐츠 규칙 원장」 절은 있는데 규칙 행을 하나도 못 읽었다 — 컬럼 9개가 맞나"]
    return rows, []


def check_content(rows: list[list[str]], today: _dt.date) -> tuple[list[str], dict[str, int]]:
    """콘텐츠 규칙이 «살아 있는 상태»인가.

    🔴 여기서 막는 것은 넷이다. 전부 실제로 밟은 자리에서 나왔다:
      ① 1~2편으로 CONFIRMED 를 올리는 것 (지속 규칙 3)
      ② 검증 계획 없는 HYPOTHESIS — 계획이 없으면 **영구 가설**이 된다
      ③ 근거 없는 REJECTED — 왜 기각했는지가 없으면 **같은 자리를 다시 밟는다**
      ④ 가설이 빚처럼 쌓이는 것 (10개 상한 · 석 달 만료)
    """
    fails: list[str] = []
    counts = {"총": len(rows), "CONFIRMED": 0, "HYPOTHESIS": 0, "REJECTED": 0}
    for cells in rows:
        rid, status, rule, evidence, sample, _var, _conf, listed, nextv = cells[:9]
        ln = cells[9]
        status = _strip_md(status).strip("`")
        if status not in CONTENT_STATUSES:
            fails.append(f"SCORECARD.md:{ln} [{rid}] 상태 {status!r} 가 어휘 밖이다 — "
                         f"{sorted(CONTENT_STATUSES)}")
            continue
        counts[status] = counts.get(status, 0) + 1
        n = _sample_n(sample)
        if status == "CONFIRMED" and (n is None or n < CONFIRMED_MIN_SAMPLE):
            fails.append(f"SCORECARD.md:{ln} [{rid}] CONFIRMED 인데 표본이 {sample!r} 다 — "
                         f"{CONFIRMED_MIN_SAMPLE}편 미만으로 규칙을 굳히지 않는다(지속 규칙 3). "
                         f"HYPOTHESIS 로 내려라")
        if status == "HYPOTHESIS" and _strip_md(nextv) in EMPTY:
            fails.append(f"SCORECARD.md:{ln} [{rid}] HYPOTHESIS 인데 «다음 검증»이 비었다 — "
                         f"무엇을 재서 판정할지 없으면 **영구 가설**이 된다")
        if status == "REJECTED" and _strip_md(evidence) in EMPTY:
            fails.append(f"SCORECARD.md:{ln} [{rid}] REJECTED 인데 근거가 비었다 — "
                         f"왜 기각했는지가 남아야 같은 자리를 다시 안 밟는다")
        if status == "HYPOTHESIS":
            try:
                d = _dt.date.fromisoformat(_strip_md(listed))
            except ValueError:
                fails.append(f"SCORECARD.md:{ln} [{rid}] 등재일 {listed!r} 을 못 읽는다 (YYYY-MM-DD)")
            else:
                age = (today - d).days
                if age > HYPOTHESIS_STALE_DAYS:
                    fails.append(f"SCORECARD.md:{ln} [{rid}] 가설이 {age}일째 안 움직였다 "
                                 f"(상한 {HYPOTHESIS_STALE_DAYS}일) — 판정하거나 내려라")
    if counts.get("HYPOTHESIS", 0) > MAX_HYPOTHESES:
        fails.append(f"미검증 가설 {counts['HYPOTHESIS']}개 — 상한 {MAX_HYPOTHESES}. "
                     f"가설은 지식이 아니라 **빚**이다. 오래된 것부터 판정하거나 내려라")
    return fails, counts


def swipe_file_ids() -> set[str]:
    """SWIPE-FILE 이식 판정 원장의 ID 집합. 없으면 빈 집합(교차검사 생략)."""
    if not SWIPE_FILE.exists():
        return set()
    return set(re.findall(r"\|\s*\*\*([TR]\d+)\*\*\s*\|", SWIPE_FILE.read_text(encoding="utf-8")))


def check(rows: list[Row], today: _dt.date) -> tuple[list[str], list[str], dict[str, int]]:
    failures: list[str] = []
    notes: list[str] = []

    if len(rows) > MAX_TIER1_RULES:
        failures.append(
            f"상한 초과: 이식 규칙 {len(rows)}줄 > 상한 {MAX_TIER1_RULES}줄. "
            "가장 오래된 미판정 규칙을 내려라 (SCORECARD 지속 규칙 2)"
        )

    known_ids = swipe_file_ids()
    seen: set[str] = set()

    for row in rows:
        where = f"SCORECARD.md:{row.lineno} [{row.rule_id}]"

        if row.rule_id in seen:
            failures.append(f"{where} 중복 ID")
        seen.add(row.rule_id)

        tokens = row.status_tokens()
        if not tokens:
            failures.append(f"{where} 상태 어휘를 못 읽었다: {row.status!r}")
            continue

        if known_ids and row.rule_id not in known_ids:
            failures.append(
                f"{where} 고아 ID — SWIPE-FILE 이식 판정 원장에 없다. "
                "채택 없이 성공 기준만 있는 규칙은 근거가 없다"
            )

        wiring_empty = _strip_md(row.wiring) in EMPTY

        # 모순 1: 배선됐다면서 배선란이 비었다
        if tokens & CLAIMS_WIRING and wiring_empty:
            failures.append(f"{where} 모순 — 상태는 '{row.status}'인데 층 1 배선란이 비었다")

        # 모순 2: 판정불가인데 사유가 없다
        if UNJUDGEABLE in tokens and "(" not in row.status:
            failures.append(
                f"{where} 모순 — '{UNJUDGEABLE}'에 사유가 없다. "
                "판정 못 하는 이유를 괄호로 적어라 (SCORECARD 지속 규칙 4)"
            )

        # 유령 배선 1: 배선란이 가리키는 파일이 실제로 있나
        hinted_paths = PATH_HINT.findall(row.wiring)
        for hinted in hinted_paths:
            if not (ROOT / hinted).exists():
                failures.append(f"{where} 유령 배선 — '{hinted}' 파일이 레포에 없다")

        # 유령 배선 2: "배선됐다"고 주장하는 줄이 가리키는 **규칙 번호**가 그 파일에 실제로 있나.
        #   파일 존재만 보면 "scripts/check-slides.py R99" 같은 거짓 주장을 못 잡는다.
        #   레포 관례상 규칙은 `# 21.` 형태의 주석 블록으로 시작한다 — 그걸 계약으로 쓴다.
        if tokens & CLAIMS_WIRING:
            rule_nums = re.findall(r"\bR(\d+)\b", _strip_md(row.wiring))
            for hinted in hinted_paths:
                target = ROOT / hinted
                if not target.exists() or target.suffix not in {".py", ".sh"}:
                    continue
                body = target.read_text(encoding="utf-8", errors="replace")
                for num in rule_nums:
                    if not re.search(rf"^\s*#\s*{num}\.", body, re.M):
                        failures.append(
                            f"{where} 유령 배선 — '{hinted}' 에 규칙 {num} 구현이 없다 "
                            f"(`# {num}.` 주석 블록을 못 찾았다)"
                        )

        # 만료: 기한이 지났는데 아직 판정(승격/기각)이 안 났다
        expires_raw = _strip_md(row.expires)
        try:
            expires = _dt.date.fromisoformat(expires_raw)
        except ValueError:
            failures.append(f"{where} 만료일을 못 읽었다: {expires_raw!r} (YYYY-MM-DD)")
            continue
        judged = bool(tokens & {PROMOTED, REJECTED, UNJUDGEABLE})
        if expires < today and not judged:
            failures.append(
                f"{where} 만료 — {expires} 이 지났는데 판정이 없다. "
                f"'{UNJUDGEABLE}(사유)'로 강등하고 층 1 게이트에서 빼라 (지속 규칙 1)"
            )

        if PENDING in tokens:
            notes.append(f"{row.rule_id} 미배선 — 층 1이 아직 기계로 강제되지 않는다")

    counts = {
        "총": len(rows),
        "미배선": sum(1 for r in rows if PENDING in r.status_tokens()),
        "배선됨": sum(1 for r in rows if WIRED in r.status_tokens()),
        "측정중": sum(1 for r in rows if MEASURING in r.status_tokens()),
        "판정완료": sum(1 for r in rows if r.status_tokens() & {PROMOTED, REJECTED}),
        "판정불가": sum(1 for r in rows if UNJUDGEABLE in r.status_tokens()),
    }
    return failures, notes, counts


def main() -> int:
    ap = argparse.ArgumentParser(description="SCORECARD 규칙 원장 채점기")
    ap.add_argument("--gates", action="store_true", help="G1(배선 완료) 판정만 낸다")
    ap.add_argument("--today", default=None, help="만료 기준일 (YYYY-MM-DD). 기본=오늘")
    args = ap.parse_args()

    if not SCORECARD.exists():
        print(f"❌ {SCORECARD} 가 없다", file=sys.stderr)
        return 1

    today = _dt.date.fromisoformat(args.today) if args.today else _dt.date.today()

    _md = SCORECARD.read_text(encoding="utf-8")
    rows, parse_errors = parse_ledger(_md)
    failures, notes, counts = check(rows, today)
    failures = parse_errors + failures

    # 🔴 콘텐츠 규칙 원장 — 있으면 같이 본다. 없으면 조용하다(이 절이 생기기 전 판도 돈다)
    crows, cperr = parse_content_ledger(_md)
    cfails, ccounts = check_content(crows, today)
    failures += cperr + cfails

    if args.gates:
        unwired = counts.get("미배선", 0)
        expired = sum(1 for f in failures if "만료" in f)
        over = sum(1 for f in failures if "상한 초과" in f)
        ok = unwired == 0 and expired == 0 and over == 0
        print(f"G1 배선 완료 — 미배선 {unwired} · 만료 {expired} · 상한 초과 {over}")
        print("✅ G1 달성" if ok else "🔧 G1 미달")
        return 0 if ok else 1

    print(f"📋 규칙 원장 — 총 {counts['총']}/{MAX_TIER1_RULES}줄 (기준일 {today})")
    print(
        f"   배선됨 {counts['배선됨']} · 미배선 {counts['미배선']} · 측정중 {counts['측정중']} "
        f"· 판정완료 {counts['판정완료']} · 판정불가 {counts['판정불가']}"
    )
    for note in notes:
        print(f"   🔧 {note}")

    if ccounts["총"]:
        print(f"\n📋 콘텐츠 규칙 원장 — 총 {ccounts['총']}줄 (우리 실측에서 나온 규칙)")
        print(f"   CONFIRMED {ccounts.get('CONFIRMED', 0)} · "
              f"HYPOTHESIS {ccounts.get('HYPOTHESIS', 0)}/{MAX_HYPOTHESES} · "
              f"REJECTED {ccounts.get('REJECTED', 0)}")

    if failures:
        print(f"\n❌ 실패 {len(failures)}건")
        for f in failures:
            print(f"   - {f}")
        return 1

    print("\n✅ 원장 정합 — 만료·모순·유령 배선 없음")
    if counts["미배선"]:
        print(f"   (G1은 아직 미달 — 미배선 {counts['미배선']}건. `--gates` 로 확인)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
