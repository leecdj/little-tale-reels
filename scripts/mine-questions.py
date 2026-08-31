#!/usr/bin/env python3
"""편 하나 → 캡션 착지에 쓸 «맘카페 실측 질문» 후보 5개 (ADR-0144).

왜 있나 (2026-08-31):
캡션은 두 갈래로 닫고 있었다 —「그냥 또 읽어주시나요, 짚어가며 가르치시나요?」.
갈림을 우리가 만들어 주니 부모가 고를 수는 있어도 자기 말을 꺼낼 자리가 좁다.
맘카페에는 **이미 갈려 있는 질문**이 있다. 그걸 가져온다.

이 스크립트가 하지 않는 것:
  · 문장을 다듬지 않는다 — 후보만 낸다. 해요체로 다듬는 건 캡션 쓰는 쪽 일이다(사용자 확정).
  · 사실 판정을 하지 않는다 — 여기서 나온 건 «무엇을 궁금해하나»(수요)일 뿐이다.

사용법:
  mine-questions.py <편폴더>                          # 후보 뽑기
  mine-questions.py <편폴더> --adopt 0 --line "…"     # 채택 기록
  mine-questions.py <편폴더> --adopt-off-corpus "이유" --line "…"
  mine-questions.py <편폴더> --corpus-root <경로>     # 시험용

종료 코드: 0 = 성공 · 2 = 코퍼스·키 없음 (🔴 3 은 halt.sh 의 «정지 신호»다)
"""
import argparse
import glob
import json
import os
import re
import subprocess
import sys
from collections import Counter
from datetime import date

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from _parent_questions import (                                          # noqa: E402
    age_out_of_range, in_context, is_ad, looks_like_question, TOPICS,
)

TOP_N = 5
MIN_CANDIDATES = 3          # 이보다 적으면 «부족»
MIN_TOP_SCORE = 6           # 1위가 이보다 낮으면 «부족»

# ── 열린형 ────────────────────────────────────────────────────────────────────
# 🔴 «표지»(버리는 자)와 «어미»(점수 주는 자)는 다르다. 표지는 넓고 어미는 좁다.
#    「어떤 책 보여주세요?」는 후보로 남지만 +3 은 못 받는다.
OPEN_MARK = ("어떻게", "언제", "어디까지", "어떤", "무엇", "뭘")
OPEN_SCORE = re.compile(r"어떻게\s*(하세요|하시나요|하고\s*계|하시는지|해야|하나요|시키)")
DEGREE = re.compile(r"언제\s*(부터)?|어디까지")
PEER = re.compile(r"다들|남들|보통\s")

# 🔴 임상은 «재되 만들지는 않는» 영역이다 (절대룰 7 — 근거 없이 들어갈 자리가 아니다).
CLINICAL = re.compile(r"정상인가요|정상인지|ADHD|틱|자폐|치료|진단|병원|한의원|증후군|처방")

SRC_WEIGHT = {"cafe": 2, "kin": 1, "blog": 0}

# 조사·어미는 **한 번만** 벗긴다. 형태소 분석기를 쓰지 않는다(새 의존성 없음).
JOSA = ("에서", "으로", "에게", "까지", "부터", "이나", "라도", "해요", "했어요",
        "하다", "은", "는", "이", "가", "을", "를", "에", "로", "도", "의", "와", "과", "만")
# 🔴 활용 어미로 끝나는 토큰은 검색어가 못 된다 — 「읽어주나요」·「있었어요」·「지어낸다」.
#    안 버리면 **길다는 이유로 명사를 밀어내고** 상위를 차지한다.
TAIL = ("요", "다", "죠", "까", "며", "고", "서", "면", "는", "은")
# 코퍼스 전체가 육아라 이 말들은 변별력이 없다 — 검색어로 쓰면 전부가 걸린다.
# 🔴 부사·연결어도 버린다. 「어떻게」는 **열린형 표지로는 신호**지만 «검색어»로는 노이즈다 —
#    코퍼스 절반에 들어 있어서 `hits` 점수를 통째로 부풀린다. 역할이 다르면 취급도 다르다.
STOP = {"아이", "아기", "엄마", "아빠", "우리", "그냥", "정말", "오늘", "어제", "이제",
        "때문", "사람", "생각", "이야기", "리틀테일", "육아", "부모",
        "어떻게", "아니라", "아직", "다시", "너무", "자꾸", "계속", "진짜"}
MARKUP = ("[[", "]]", "==")


def corpus_root() -> str:
    """`data/naver` 가 있는 **본 체크아웃**을 찾는다.

    🔴 `data/naver` 는 gitignore 다(.gitignore:39). 그래서 `git worktree add` 가 안
    가져오고, 워크트리에서는 코퍼스가 **0개**다. 이대로 두면 워크트리마다
    「후보 0 → 자동 수집」이 돌아 API 를 헛되이 때리고, 사람은 «수요가 없다»로 읽는다.
    `.env` 가 안 따라와서 「❌만 찍고 ✅ 0장」으로 끝났던 것과 같은 병이다(CLAUDE.md §8).

    `_link-env.sh` 의 `lt_main_checkout()` 과 **같은 손잡이**를 쓴다 —
    `--git-common-dir` 는 워크트리 전부가 공유하고, 그 부모가 본 체크아웃이다.
    """
    try:
        r = subprocess.run(["git", "rev-parse", "--git-common-dir"],
                           capture_output=True, text=True, check=True)
    except (OSError, subprocess.CalledProcessError):
        print("❌ git 저장소가 아닙니다 — 코퍼스를 찾을 수 없습니다", file=sys.stderr)
        sys.exit(2)
    cmn = r.stdout.strip()
    if not os.path.isabs(cmn):
        cmn = os.path.join(os.getcwd(), cmn)
    return os.path.dirname(os.path.abspath(cmn))


def _plain(s) -> str:
    out = str(s or "")
    for m in MARKUP:
        out = out.replace(m, " ")
    return out.replace("//", " ")


def keywords(folder: str) -> list[str]:
    """편에서 검색어를 뽑는다. storyboard 가 없는 편(무자막 릴스)도 돌아야 한다."""
    src: list[str] = []
    sb_p = os.path.join(folder, "storyboard.json")
    if os.path.exists(sb_p):
        try:
            meta = (json.load(open(sb_p, encoding="utf-8")).get("meta") or {})
            src += [meta.get(k) for k in ("title", "insight", "concept", "ask", "pillar")]
        except (OSError, ValueError):
            pass
    cap_p = os.path.join(folder, "caption.txt")
    if os.path.exists(cap_p):
        src += [t.lstrip("#") for t in
                re.findall(r"#[^\s#]+", open(cap_p, encoding="utf-8").read())]
    src.append(re.sub(r"^\d{4}-\d{2}-\d{2}-", "", os.path.basename(folder.rstrip("/"))))

    words: list[str] = []
    for w in re.findall(r"[가-힣]{2,}", " ".join(_plain(s) for s in src)):
        for j in JOSA:
            if len(w) > 2 and w.endswith(j):
                w = w[: -len(j)]
                break
        if len(w) < 2 or w in STOP or w.endswith(TAIL):
            continue
        words.append(w)
    # 🔴 **빈도 먼저, 길이 나중.** 여러 칸(title·insight·concept·ask)에 거듭 나온 말이
    #    그 편의 주제다. 길이만 보면 활용형이 명사를 이긴다(그래서 TAIL 로 한 번 걸렀다).
    freq = Counter(words)
    return sorted(freq, key=lambda x: (-freq[x], -len(x), x))[:6]


def expand(kws: list[str]) -> list[str]:
    """`TOPICS` 묶음에 걸리면 그 묶음의 동의어까지 검색어로 쓴다."""
    out = list(kws)
    for words in TOPICS.values():
        if any(any(k in w or w in k for w in words) for k in kws):
            out += [w for w in words if w not in out]
    return out


def _source_of(path: str) -> str:
    b = os.path.basename(path)
    return "kin" if "-kin-" in b else ("cafe" if "-cafe-" in b else "blog")


def score(text: str, src: str, hits: int, repeat: int) -> tuple[int, list[str]]:
    s, why = 0, []
    if OPEN_SCORE.search(text):
        s += 3; why.append("열린형+3")
    if DEGREE.search(text):
        s += 3; why.append("시점·정도+3")
    if PEER.search(text):
        s += 2; why.append("또래비교+2")
    w = SRC_WEIGHT.get(src, 0)
    if w:
        s += w; why.append(f"{src}+{w}")
    r = min(3, max(0, repeat - 1))
    if r:
        s += r; why.append(f"반복+{r}")
    h = min(3, hits)
    if h:
        s += h; why.append(f"키워드{hits}+{h}")
    return s, why


def mine(folder: str, root: str) -> dict:
    kws = keywords(folder)
    search = expand(kws)
    files = sorted(glob.glob(os.path.join(root, "data", "naver", "*.json")))
    dropped = {"context": 0, "ad": 0, "age": 0, "closed": 0, "clinical": 0,
               "length": 0, "notq": 0}
    rows, seen, where = [], {}, {}
    n_rows = 0
    for p in files:
        src = _source_of(p)
        try:
            data = json.load(open(p, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for row in data:
            for f in ("title", "description"):
                t = re.sub(r"<[^>]+>", "", str(row.get(f) or "")).strip()
                t = re.sub(r"\s+", " ", t)
                if not t:
                    continue
                n_rows += 1
                if not (6 <= len(t) <= 60):
                    dropped["length"] += 1; continue
                # 🔴 «질문처럼 생겼나». 지식iN 은 건너뛴다 — 구조적으로 전부 질문인데
                #    제목이 「…는데요」 사연형이라 어미 검사가 진짜 질문을 버린다.
                #    `rank-questions.py` 의 `always_question` 예외와 같은 자리다(실측).
                if src != "kin" and not looks_like_question(t):
                    dropped["notq"] += 1; continue
                if not in_context(t):
                    dropped["context"] += 1; continue
                if is_ad(t):
                    dropped["ad"] += 1; continue
                if age_out_of_range(t):
                    dropped["age"] += 1; continue
                if CLINICAL.search(t):
                    dropped["clinical"] += 1; continue
                if not any(m in t for m in OPEN_MARK):
                    dropped["closed"] += 1; continue
                key = re.sub(r"[^가-힣]", "", t)[:16]
                if not key:
                    continue
                where.setdefault(key, set()).add(os.path.basename(p))
                if key in seen:
                    continue
                seen[key] = True
                hits = sum(1 for k in search if k in t)
                rows.append({"text": t, "source": src,
                             "file": os.path.relpath(p, root), "_key": key, "_hits": hits})

    cands = []
    for r in rows:
        if r["_hits"] == 0:
            continue                       # 편과 무관한 질문은 후보가 아니다
        rep = len(where.get(r["_key"], ()))
        sc, why = score(r["text"], r["source"], r["_hits"], rep)
        cands.append({"text": r["text"], "source": r["source"], "file": r["file"],
                      "score": sc, "why": why, "repeat": rep})
    cands.sort(key=lambda c: (-c["score"], -SRC_WEIGHT.get(c["source"], 0), len(c["text"])))
    return {
        "version": 1,
        "minedAt": date.today().isoformat(),
        "keywords": kws,
        "corpus": {"root": root, "files": len(files), "rows": n_rows,
                   "kept": len(cands), "dropped": dropped},
        "collected": False,
        "candidates": cands[:TOP_N],
        "chosen": None,
    }


def enough(out: dict) -> bool:
    c = out["candidates"]
    return len(c) >= MIN_CANDIDATES and c[0]["score"] >= MIN_TOP_SCORE


def collect(root: str, kws: list[str]) -> bool:
    """부족할 때만 부른다. 🔴 한 번만 — 재귀하지 않는다.

    🔴 키가 없거나 수집이 실패하면 **조용히 넘어가지 않는다.** CLAUDE.md §8 의
    실측 사고가 「키 없음과 모델 거부가 구분이 안 돼 ❌만 찍고 ✅ 0장으로 끝난 것」이다.
    """
    sh = os.environ.get("LT_COLLECT_SH") or os.path.join(root, "scripts", "collect-naver.sh")
    if not os.path.exists(sh) and sh != "/bin/false":
        print(f"❌ 수집기가 없습니다: {sh}")
        return False
    ok = True
    for kind in ("kin", "cafe"):
        r = subprocess.run(["bash", sh, "--keywords", *kws[:3], "--type", kind],
                           cwd=root, capture_output=True, text=True)
        if r.returncode != 0:
            print(f"❌ 수집 실패 ({kind}) — {(r.stderr or r.stdout).strip()[:200]}")
            print("   → NAVER_CLIENT_ID / NAVER_CLIENT_SECRET 가 .env 에 있는지 보세요.")
            print("     워크트리라면 `.env` 링크가 끊겼을 수 있습니다 (CLAUDE.md §8).")
            ok = False
    return ok


def adopt(folder: str, a) -> int:
    """채택을 기계로 적는다 — 사람이 JSON 을 손으로 고치게 하지 않는다.

    🔴 `--line` 이 `caption.txt` 안에 **실제로 있는지** 확인하고 쓴다. 손으로 적는
    계약은 낡는다 — 캡션을 고치고 여기를 안 고치면 게이트가 «맞다»고 거짓말한다.
    """
    p = os.path.join(folder, "caption-question.json")
    if not os.path.exists(p):
        print(f"❌ {p} 가 없습니다 — 먼저 후보를 뽑으세요")
        return 2
    line = (a.line or "").strip()
    if not line:
        print("❌ --line 이 필요합니다 — 캡션에 실제로 넣은 질문 한 줄")
        return 2
    cap_p = os.path.join(folder, "caption.txt")
    if not os.path.exists(cap_p):
        print(f"❌ {cap_p} 가 없습니다 — 캡션을 먼저 쓰세요")
        return 2
    cap = open(cap_p, encoding="utf-8").read()
    # 🔴 부분 문자열로 보면 「?」 같은 조각도 통과한다. 근거는 «질문 한 줄»이어야 하므로
    #    캡션의 줄 하나와 **정확히** 같아야 한다.
    cap_lines = {l.strip() for l in cap.splitlines() if l.strip()}
    if line not in cap_lines:
        print(f"❌ 그 줄이 캡션에 없습니다: «{line[:40]}»")
        print("   → 캡션에 실제로 들어간 **한 줄**을 글자까지 그대로 주세요")
        return 2
    d = json.load(open(p, encoding="utf-8"))
    if a.adopt_off_corpus:
        d["chosen"] = {"index": None, "offCorpus": a.adopt_off_corpus,
                       "line": line}
    else:
        if not (0 <= a.adopt < len(d.get("candidates") or [])):
            print(f"❌ 후보 번호가 범위 밖입니다: {a.adopt}")
            return 2
        d["chosen"] = {"index": a.adopt, "line": line}
    json.dump(d, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"✅ 채택 기록: {p}")
    return 0


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--corpus-root", help="시험용 — 본 체크아웃 대신 이 경로를 읽는다")
    # 🔴 여기서 미리 받는다. Task 3 이 수집 폴백을 넣을 때 **다시 추가하지 않는다** —
    #    argparse 는 같은 플래그를 두 번 받으면 예외를 던진다.
    ap.add_argument("--no-collect", action="store_true",
                    help="후보가 부족해도 수집하지 않는다 (오프라인·시험용)")
    ap.add_argument("--adopt", type=int, metavar="N", help="후보 N 번을 채택한다")
    ap.add_argument("--adopt-off-corpus", metavar="이유",
                    help="후보 밖에서 쓴 질문을 채택한다 — 이유를 남긴다")
    ap.add_argument("--line", help="캡션에 실제로 들어간 질문 한 줄")
    a = ap.parse_args()

    folder = a.folder.rstrip("/")
    if not os.path.isdir(folder):
        print(f"❌ 편 폴더가 없습니다: {folder}")
        return 2
    if a.adopt is not None or a.adopt_off_corpus:
        return adopt(folder, a)
    root = a.corpus_root or corpus_root()
    if not os.path.isdir(os.path.join(root, "data", "naver")):
        print(f"❌ 코퍼스가 없습니다: {root}/data/naver")
        print("   → 본 체크아웃에서 돌리거나 `bash scripts/collect-naver.sh` 로 먼저 모으세요")
        return 2

    out = mine(folder, root)
    if not enough(out) and not a.no_collect:
        print(f"🔎 후보가 부족합니다 (후보 {len(out['candidates'])}개 · "
              f"1위 {out['candidates'][0]['score'] if out['candidates'] else 0}점) — 수집합니다")
        if not collect(root, out["keywords"]):
            return 2                      # 🔴 «조용히 0건»으로 끝내지 않는다
        out = mine(folder, root)          # 🔴 한 번만 — 재귀하지 않는다
        out["collected"] = True

    p = os.path.join(folder, "caption-question.json")
    json.dump(out, open(p, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
    print(f"▶ 키워드 {' · '.join(out['keywords'])}")
    print(f"   {out['corpus']['rows']}행 중 후보 {out['corpus']['kept']}개 "
          f"· 버림 {out['corpus']['dropped']}")
    for i, c in enumerate(out["candidates"]):
        print(f"  [{i}] {c['score']:2}점 ({c['source']}) {c['text']}")
        print(f"       {' · '.join(c['why'])}")
    print(f"✅ {p}")
    print("   👤 후보 하나를 해요체 한 줄로 다듬어 캡션에 넣고, "
          "`--adopt <번호> --line \"<그 줄>\"` 로 기록하세요")
    return 0


if __name__ == "__main__":
    sys.exit(main())
