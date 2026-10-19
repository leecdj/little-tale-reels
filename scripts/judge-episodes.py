#!/usr/bin/env python3
"""판정 원장 — 게시 7일 뒤 편마다 «게시 전에 적은 가설»을 자동으로 채점한다 (설계서 §3-9 D2 · P3 Task 3 · 2026-10-19).

왜: 원장에 가설(`hypothesis`)과 변수(`test_variable`)는 69편에 적혀 있는데 **아무도 채점하지 않았다.** 적기만 한 가설은
  결정이 아니라 메모다. 그리고 C12(docs/SCORECARD.md)가 가르친 것 — 합격선만 적고 «한쪽 표본이 몇이어야 하는가»를 안 적으면
  그 합격선은 못 잰다 — 를 코드로 박는다.

자(§3-5 · §3-9 D2):
  · 비율 관문(팔로우/도달 · 공유/도달 · 저장/도달)은 **Wilson 95% 구간**. 하한이 «직전 5편 중앙값»을 넘으면 이김, 상한이 못 미치면 짐,
    걸치면 **모름**. 분모가 작은 편은 구간이 넓어 저절로 모름이 된다(도달 N 에 팔로우 N 같은 편).
  · 수 관문(도달)은 **중앙값 배수** — 1.5배 이김 · 0.7배 짐 · 사이 모름.
  · 직전 편이 5 미만이거나 분자·분모가 없으면 모름. **모름은 실패가 아니라 «이 표본으로는 못 잰다»다.**
  · 사전 등록 증거: 가설이 적힌 시각 < Buffer sentAt(= posted_at). 시각은 ① 가설 **문장**이 git 에 처음 등장한 커밋(`git log -S<가설> --reverse`
    · storyboard.json 과 원장 둘 다 본다) ② storyboard.json `meta.proposal.at` ③ `.approved-script` 둘째 줄 — 하나도 없으면
    `preregistered: null`(「증거 없음」 · false 가 아니다). 🔴 원장 파일의 **첫 커밋**은 증거가 아니다 — 수집기가 게시 뒤에 만드는 파일이라
    그걸 보면 전부 False 가 된다(2026-10-19 실측 24/25). 문장이 들어온 시각만 센다.

쓰는 것: data/insights/<slug>.json(원장) · output/*/<slug>/storyboard.json · .approved-script.  쓰는 곳: data/judgments/<slug>.json
🔴 git 은 **읽기만**(커밋 시각). 원장은 안 고친다.  🔴 빈칸은 null(절대룰 7).

사용법:
  python3 scripts/judge-episodes.py [--root R] [--json] [--force] [--only <slug>] [--now ISO]
    --force  게시 7일 전이라도 판정(시험·미리보기)   --json  판정 목록을 JSON 으로   --now  «지금»을 꾸민다(시험)
"""
import argparse, datetime as dt, glob, json, math, os, statistics, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
KST = dt.timezone(dt.timedelta(hours=9))
Z = 1.96
MIN_PREV = 5          # 직전 편이 이보다 적으면 모름 (C12)
WAIT_DAYS = 7         # 게시 뒤 이만큼 지나야 판정
MULT_WIN, MULT_LOSE = 1.5, 0.7   # 수 관문의 배수 자 (§3-5)
# 관문 → (종류, 분자 칸, 분모 칸)
GATES = {"reach": ("count", "reach", None), "follow": ("rate", "follows", "reach"),
         "share": ("rate", "sends", "reach"), "save": ("rate", "saves", "reach")}
# 변수 → 기본 관문 (storyboard/원장의 `gate` 가 있으면 그게 우선)
VAR_GATE = {"hook": "reach", "topic": "reach", "title": "reach", "cover": "reach",
            "ending": "follow", "payoff_wording": "follow", "cta": "follow", "cta_variant": "follow", "stance": "follow"}
FOLDERS = ("output/drafts", "output/approved", "output/held")


# ── 자 ───────────────────────────────────────────────────────────────────────
def wilson(k, n, z=Z):
    """Wilson 95% 구간 (lo, hi). n 이 0 이면 None."""
    if not n or n <= 0 or k is None:
        return None
    p = k / n
    d = 1 + z * z / n
    c = p + z * z / (2 * n)
    h = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n))
    return ((c - h) / d, (c + h) / d)


def baseline(prev_values):
    """직전 편들의 중앙값. 5 미만이면 None — «못 잰다»."""
    v = [x for x in prev_values if isinstance(x, (int, float))]
    return statistics.median(v) if len(v) >= MIN_PREV else None


def _res(verdict, value, ci, base, n_prev, reason):
    return {"verdict": verdict, "value": value, "ci": list(ci) if ci else None, "baseline": base, "n_prev": n_prev, "reason": reason}


def judge_rate(k, n, prev_rates):
    n_prev = len([x for x in prev_rates if isinstance(x, (int, float))])
    base = baseline(prev_rates)
    if k is None or not n:
        return _res("모름", None, None, base, n_prev, "분자나 분모가 없다(캡처 필요)")
    value = k / n
    ci = wilson(k, n)
    if base is None:
        return _res("모름", value, ci, None, n_prev, f"직전 편 {n_prev} < {MIN_PREV}")
    if ci[0] > base:
        return _res("이김", value, ci, base, n_prev, "Wilson 하한이 직전 5편 중앙값을 넘는다")
    if ci[1] < base:
        return _res("짐", value, ci, base, n_prev, "Wilson 상한이 직전 5편 중앙값에 못 미친다")
    return _res("모름", value, ci, base, n_prev, "구간이 중앙값을 걸친다 — 이 표본으로는 못 잰다")


def judge_count(value, prev_values):
    n_prev = len([x for x in prev_values if isinstance(x, (int, float))])
    base = baseline(prev_values)
    if value is None:
        return _res("모름", None, None, base, n_prev, "값이 없다")
    if base is None or base <= 0:
        return _res("모름", value, None, base, n_prev, f"직전 편 {n_prev} < {MIN_PREV}")
    m = value / base
    if m >= MULT_WIN:
        return _res("이김", value, None, base, n_prev, f"중앙값의 {m:.1f}배 ≥ {MULT_WIN}")
    if m <= MULT_LOSE:
        return _res("짐", value, None, base, n_prev, f"중앙값의 {m:.1f}배 ≤ {MULT_LOSE}")
    return _res("모름", value, None, base, n_prev, f"중앙값의 {m:.1f}배 — 사이")


def gate_for(test_variable, meta_gate):
    if meta_gate in GATES:
        return meta_gate
    return VAR_GATE.get(str(test_variable or "").strip(), "follow")


# ── 사전 등록 증거 ───────────────────────────────────────────────────────────
def parse_ts(s):
    if not s:
        return None
    try:
        t = dt.datetime.fromisoformat(str(s).replace("Z", "+00:00"))
    except ValueError:
        return None
    return t if t.tzinfo else t.replace(tzinfo=KST)


def _git_first_seen(text, paths, root):
    """`text` 가 git 이력에 처음 들어온 커밋 시각(pickaxe) — git **읽기만**. 레포 밖·추적 안 됨·없으면 None."""
    if not text or not root or not os.path.isdir(os.path.join(root, ".git")) and not os.path.isfile(os.path.join(root, ".git")):
        return None
    rel = [os.path.relpath(p, root) for p in paths if p and os.path.isfile(p)]
    if not rel:
        return None
    try:
        r = subprocess.run(["git", "log", "--format=%cI", "--reverse", "-S", str(text)[:80], "--"] + rel,
                           cwd=root, capture_output=True, text=True, timeout=20)
        first = r.stdout.strip().splitlines()
        return first[0].strip() if first else None
    except (OSError, subprocess.SubprocessError):
        return None


def evidence(folder, ledger_path, sent_at, hypothesis=None, root=None):
    """가설이 적힌 시각을 찾아 sent_at 과 비교. 못 찾으면 preregistered None(증거 없음)."""
    hyp_at, src = None, None
    sb = os.path.join(folder, "storyboard.json") if folder else None
    if hypothesis and root:
        t = _git_first_seen(hypothesis, [sb, ledger_path], root)
        if t:
            hyp_at, src = t, "git"
    if not hyp_at and sb and os.path.isfile(sb):
        try:
            meta = (json.load(open(sb, encoding="utf-8")).get("meta") or {})
            pa = ((meta.get("proposal") or {}).get("at"))
            if pa:
                hyp_at, src = pa, "proposal"
        except (json.JSONDecodeError, OSError):
            pass
    ap = os.path.join(folder, ".approved-script") if folder else None
    if not hyp_at and ap and os.path.isfile(ap):
        try:
            lines = open(ap, encoding="utf-8").read().splitlines()
            if len(lines) >= 2 and lines[1].strip():
                hyp_at, src = lines[1].strip(), "approved-script"
        except OSError:
            pass
    a, b = parse_ts(hyp_at), parse_ts(sent_at)
    pre = (a < b) if (a and b) else None
    return {"hypothesis_at": hyp_at, "sent_at": sent_at, "preregistered": pre, "source": src}


# ── 편 하나 ──────────────────────────────────────────────────────────────────
def judge_episode(ep, prev, folder, ledger_path, now, force=False, root=None):
    if not ep.get("hypothesis") or not ep.get("test_variable"):
        return None
    posted = parse_ts(ep.get("posted_at"))
    if not posted:
        return None
    if not force and now - posted < dt.timedelta(days=WAIT_DAYS):
        return None
    gate = gate_for(ep.get("test_variable"), ep.get("gate"))
    kind, num, den = GATES[gate]
    if kind == "rate":
        prev_rates = [p[num] / p[den] for p in prev if isinstance(p.get(num), (int, float)) and p.get(den)]
        res = judge_rate(ep.get(num), ep.get(den), prev_rates)
    else:
        res = judge_count(ep.get(num), [p.get(num) for p in prev if isinstance(p.get(num), (int, float))])
    return {"slug": ep["slug"], "ep": ep.get("ep"), "title": ep.get("title"), "judged_at": now.astimezone(KST).isoformat(timespec="minutes"),
            "variable": ep.get("test_variable"), "hypothesis": ep.get("hypothesis"), "gate": gate, **res,
            "evidence": evidence(folder, ledger_path, ep.get("posted_at"), hypothesis=ep.get("hypothesis"), root=root)}


def _folder_of(root, slug):
    for base in FOLDERS:
        d = os.path.join(root, base, slug)
        if os.path.isdir(d):
            return d
    return None


def run(root, now, force=False, only=None):
    led_dir = os.path.join(root, "data", "insights")
    eps = []
    for p in sorted(glob.glob(os.path.join(led_dir, "*.json"))):
        if os.path.basename(p).startswith("_"):
            continue
        try:
            d = json.load(open(p, encoding="utf-8"))
        except (json.JSONDecodeError, OSError):
            continue
        # 🔴 리뷰 C2 (2026-10-19): 삭제된 편(gone·deleted)은 기준선에도 판정에도 넣지 않는다 — 실물 22/69 가 gone 이고 도달 중앙이 181 vs N 이라
        #    끼면 «직전 5편 중앙값»이 내려가 이김이 쉬워진다(room.py·rank-performance.py 와 같은 기준).
        if str(d.get("status") or "").startswith(("gone", "deleted")):
            continue
        if d.get("slug") and parse_ts(d.get("posted_at")):
            d["_path"] = p
            eps.append(d)
    eps.sort(key=lambda d: parse_ts(d["posted_at"]))
    out_dir = os.path.join(root, "data", "judgments")
    os.makedirs(out_dir, exist_ok=True)
    done = []
    for i, ep in enumerate(eps):
        if only and ep["slug"] != only:
            continue
        prev = eps[max(0, i - MIN_PREV):i][::-1]          # 직전 5편 (최근 것부터)
        j = judge_episode(ep, prev, _folder_of(root, ep["slug"]), ep["_path"], now, force=force, root=root)
        if not j:
            continue
        with open(os.path.join(out_dir, f"{ep['slug']}.json"), "w", encoding="utf-8") as f:
            json.dump(j, f, ensure_ascii=False, indent=1)
        done.append(j)
    return done


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--root", default=ROOT); ap.add_argument("--json", action="store_true")
    ap.add_argument("--force", action="store_true"); ap.add_argument("--only"); ap.add_argument("--now")
    a = ap.parse_args()
    now = parse_ts(a.now) or dt.datetime.now(KST)
    done = run(a.root, now, force=a.force, only=a.only)
    c = {k: sum(1 for j in done if j["verdict"] == k) for k in ("이김", "짐", "모름")}
    if a.json:
        print(json.dumps(done, ensure_ascii=False, indent=1))
    print(f"✓ 판정 {len(done)} · 이김 {c['이김']} 짐 {c['짐']} 모름 {c['모름']} → data/judgments/")
    return 0


if __name__ == "__main__":
    sys.exit(main())
