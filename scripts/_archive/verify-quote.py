#!/usr/bin/env python3
"""근거 원장의 «원문 인용»이 1차 출처에 **실제로 그 글자로** 있는지 기계가 확인한다.

왜 있나 (2026-09-04 · ADR-0291):
  [ADR-0258](../../docs/decisions/_archive/0258-brief-facts-come-from-an-id-ledger.md) 이 빚을 적어 뒀다 —
  「🔴 기계가 잡는 것은 «달았나»지 «맞나»가 아니다. 2026-09-04 실측에서 근거 왜곡 6건이
  나왔는데 `check-brief` 는 **0건**을 잡았다 … 그 검사는 아직 없다.」
  그 왜곡 6건은 전부 **사람이 원문을 읽고 옮겨 적는 사이**에 생겼다:
  한정어 누락(「중점학교의」) · 원문에 없는 부사(「대폭」) · 기관 오귀속 · 상관을 인과로.
  사람은 요약하면서 옮긴다. 기계는 **글자로** 대조한다 — 그 차이가 이 파일이다.

🔴 이 검사는 «뜻이 맞나»를 안 본다. **«그 글자가 거기 있나»만** 본다.
   뜻은 사람이 본다(그래서 원장에 «주장» 칸과 «원문» 칸이 따로 있다).

🔴 **못 받아 오면 통과가 아니라 실패다.** 2026-09-04 실측: CNBC 가 403 을 낸다.
   받을 수 없는 출처는 우리도 확인할 수 없고, 확인 못 한 것은 원장에 못 올린다
   (make-brief 삽질방지 ① — 「후킹이 센 수치일수록 1차가 흐리다」).

사용법:
  python3 scripts/verify-quote.py --url <URL> --quote "<원문 그대로>"
  python3 scripts/verify-quote.py --file <로컬파일> --quote "<원문 그대로>"
  python3 scripts/verify-quote.py --ledger            # 원장의 «원문» 칸 전수 재확인

성공하면 `data/quote-verified.json` 에 확인 기록을 남긴다(출처 해시 · 확인일).
그 파일이 있어야 나중에 「그때 정말 있었나」를 되짚을 수 있다.
"""
import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import unicodedata
from datetime import date

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEDGER = os.path.join(ROOT, "docs", "EXTERNAL-FACTS.md")
RECORD = os.path.join(ROOT, "data", "quote-verified.json")

# 🔴 «같은 글자»의 범위. 여기를 넓힐수록 검사가 헐거워진다 — 넓힐 때는 이유를 적는다.
#   · 공백 여러 개 → 하나 (HTML·PDF 가 줄바꿈을 아무 데나 넣는다)
#   · 굽은 따옴표 ↔ 곧은 따옴표 (매체마다 다르게 저장한다. 뜻이 안 바뀐다)
#   · 유니코드 NFC 정규화
#   여기 없는 것은 **안 봐준다.** 특히 낱말 추가·삭제·어순은 절대 안 봐준다 — 그게 왜곡이다.
_QUOTES = {"‘": "'", "’": "'", "“": '"', "”": '"',
           "–": "-", "—": "-", " ": " "}


def norm(s):
    s = unicodedata.normalize("NFC", s or "")
    for a, b in _QUOTES.items():
        s = s.replace(a, b)
    return re.sub(r"\s+", " ", s).strip()


def fetch(url):
    """1차 출처를 받아 온다. 🔴 실패는 «건너뜀»이 아니라 실패다."""
    ua = ("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 "
          "(KHTML, like Gecko) Chrome/126.0 Safari/537.36")
    # 🔴 **HTTP 상태를 본다** (2026-09-04 실측). 처음엔 «빈 응답»만 실패로 봤는데,
    #    ACM(F-0003)은 403 과 함께 **5KB 짜리 오류 페이지**를 준다. 그걸 원문으로 알고
    #    뒤지면 「인용이 원문에 없다」가 나오고, 사람은 **멀쩡한 인용을 고치러 간다.**
    #    「못 받았다」와 「글자가 다르다」는 사람이 할 일이 정반대라 반드시 갈라야 한다.
    #    상태를 마지막 줄에 붙여 받는다 — 본문에 섞이지 않게 개행으로 가른다.
    try:
        r = subprocess.run(["curl", "-sSL", "--max-time", "45", "-A", ua,
                            "-w", "\n__HTTP__%{http_code}", url],
                           capture_output=True, timeout=60)
    except subprocess.TimeoutExpired:
        return None, "45초 안에 못 받았다"
    if r.returncode != 0:
        return None, (r.stderr or b"").decode("utf-8", "replace").strip()[:200]
    raw = r.stdout
    code = ""
    mark = raw.rfind(b"\n__HTTP__")
    if mark != -1:
        code = raw[mark + 9:].decode("ascii", "replace").strip()
        raw = raw[:mark]
    if code and not code.startswith("2"):
        return None, (f"HTTP {code} — 막혔습니다(봇 차단). 받은 것은 오류 페이지지 "
                      f"원문이 아닙니다. **인용을 고치지 마세요** — 받아지는 1차를 찾거나 "
                      f"「🔺 안 씀 — 확인 실패」 표에 적으세요")
    if not raw:
        return None, "빈 응답 — 막혔을 수 있다(403·봇 차단)"
    if raw[:5] == b"%PDF-":
        # PDF 는 pdftotext 로. 없으면 그렇다고 말한다 — 조용히 실패하지 않는다.
        import tempfile
        with tempfile.NamedTemporaryFile(suffix=".pdf", delete=False) as f:
            f.write(raw); tmp = f.name
        # 🔴 `-layout` 을 **먼저 쓰면 안 된다** (2026-09-04 실측). 그 모드는 단(column)
        #    배치를 그대로 살리느라 두 단 사이 글자를 **번갈아 뽑아** 문장을 쪼갠다 —
        #    WEF·OECD 보고서에서 원장 인용 셋이 「없다」로 나왔는데 셋 다 **PDF 에는
        #    있었다.** 검사기가 원고를 반려한 게 아니라 **자기 눈이 틀렸다.**
        #    읽는 순서가 필요하면 기본 모드고, `-layout` 은 표를 볼 때 쓰는 것이다.
        #    둘 다 붙여 놓고 어느 쪽에든 있으면 통과로 본다.
        try:
            outs = []
            for extra in ([], ["-layout"]):
                p = subprocess.run(["pdftotext", *extra, tmp, "-"],
                                   capture_output=True, timeout=120)
                if p.returncode == 0:
                    outs.append(p.stdout.decode("utf-8", "replace"))
            if not outs:
                return None, "pdftotext 실패 — brew install poppler"
            return "\n".join(outs), None
        except FileNotFoundError:
            return None, "pdftotext 가 없다 — brew install poppler"
        finally:
            os.unlink(tmp)
    text = raw.decode("utf-8", "replace")
    text = re.sub(r"(?is)<(script|style)\b.*?</\1>", " ", text)
    text = re.sub(r"(?s)<[^>]+>", " ", text)
    for a, b in (("&nbsp;", " "), ("&amp;", "&"), ("&quot;", '"'),
                 ("&#39;", "'"), ("&lt;", "<"), ("&gt;", ">"),
                 ("&rsquo;", "'"), ("&ldquo;", '"'), ("&rdquo;", '"')):
        text = text.replace(a, b)
    return text, None


def check(text, quote):
    """있으면 (True, None). 없으면 (False, 제일 가까운 자리) — «어디까지 맞았나»를 보여준다."""
    hay, needle = norm(text), norm(quote)
    if not needle:
        return False, "인용이 비었다"
    if needle in hay:
        return True, None
    # 🔴 잘라 쓴 인용의 **끝 문장부호**는 봐준다 (2026-09-04). 원문이
    #    `…more important than ever," she explained` 인데 우리가 `…than ever.` 로
    #    끊는 것은 왜곡이 아니라 **인용 관용**이다. 낱말은 여전히 안 봐준다 —
    #    끝의 `.,;:` 하나만 벗겨서 다시 본다.
    if needle[-1] in ".,;:" and needle[:-1] in hay:
        return True, None
    # 🔴 «없다»만 말하면 사람이 오타인지 왜곡인지 못 가른다. 앞부분이 어디까지 맞는지 찍는다.
    lo, hi = 0, len(needle)
    while lo < hi:
        mid = (lo + hi + 1) // 2
        if needle[:mid] in hay:
            lo = mid
        else:
            hi = mid - 1
    if lo < 12:
        return False, "첫 열두 글자도 원문에 없다 — 출처가 틀렸을 수 있다"
    at = hay.find(needle[:lo])
    return False, (f"앞 {lo}자까지만 맞는다. 원문은 여기서 갈린다:\n"
                   f"        원문: …{hay[at:at + lo + 60]}…\n"
                   f"        인용: …{needle[:lo + 60]}…")


def record(url, quote, text):
    os.makedirs(os.path.dirname(RECORD), exist_ok=True)
    try:
        db = json.load(open(RECORD, encoding="utf-8"))
    except Exception:
        db = {}
    db[norm(quote)[:200]] = {
        "url": url,
        "src_sha256": hashlib.sha256(norm(text).encode()).hexdigest()[:16],
        "checked": date.today().isoformat(),
    }
    json.dump(db, open(RECORD, "w", encoding="utf-8"),
              ensure_ascii=False, indent=2, sort_keys=True)


def ledger_rows():
    """원장에서 «원문: "…"» 꼴의 인용과 그 행의 첫 http 링크를 뽑는다."""
    out = []
    for line in open(LEDGER, encoding="utf-8"):
        if not line.startswith("| **F-"):
            continue
        fid = re.search(r"\*\*(F-\d{4})\*\*", line).group(1)
        q = re.search(r"원문 보고:\s*\*?\"(.+?)\"\*?", line) or \
            re.search(r"원문:\s*\*?\"(.+?)\"\*?", line)
        u = re.search(r"\((https?://[^\s)]+)\)", line)
        if q and u:
            out.append((fid, u.group(1), q.group(1)))
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--url")
    ap.add_argument("--file")
    ap.add_argument("--quote")
    ap.add_argument("--ledger", action="store_true")
    a = ap.parse_args()

    jobs = []
    if a.ledger:
        jobs = ledger_rows()
        if not jobs:
            print("🔺 원장에 «원문» 인용이 달린 행이 없다 — 검사할 게 없다")
            return 0
    elif a.quote and (a.url or a.file):
        jobs = [("(직접)", a.url or a.file, a.quote)]
    else:
        ap.error("--url/--file 과 --quote 를 주거나, --ledger 를 주세요")

    bad = 0
    for fid, src, quote in jobs:
        if src.startswith("http"):
            text, err = fetch(src)
        else:
            try:
                text, err = open(src, encoding="utf-8").read(), None
            except OSError as e:
                text, err = None, str(e)
        if text is None:
            # 🔴 «못 받았다»는 통과가 아니다. 확인 못 한 것은 원장에 못 올린다.
            print(f"❌ {fid} 출처를 못 받았다 — {err}\n   {src}")
            print("   👉 받을 수 없는 출처는 확인할 수 없습니다. 받아지는 1차를 찾거나, "
                  "「🔺 안 씀 — 확인 실패」 표에 이유를 적으세요.")
            bad += 1
            continue
        ok, why = check(text, quote)
        if ok:
            print(f"✅ {fid} 원문에 그 글자가 있다 ({len(norm(quote))}자)")
            record(src, quote, text)
        else:
            print(f"❌ {fid} 원문에 그 글자가 없다 — {why}\n   {src}")
            bad += 1

    print()
    if bad:
        print(f"❌ {bad}건 확인 실패 — 원장을 고치거나 그 행을 걷으세요")
        print("   🔴 이 검사는 «뜻»을 안 봅니다. 글자가 맞아도 «맥락을 잘랐나»는 사람이 봅니다.")
        return 1
    print(f"✅ {len(jobs)}건 전부 원문과 글자가 같다")
    print("   🔴 이 검사는 «그 글자가 거기 있나»만 봤습니다 — 한정어를 잘랐는지,")
    print("      앞뒤 맥락이 뜻을 뒤집는지는 **사람이** 봅니다.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
