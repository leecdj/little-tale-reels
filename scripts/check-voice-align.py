#!/usr/bin/env python3
"""자막과 음성이 **1:1 로 맞는가** — 줄 파일마다 STT 로 되받아 자막과 대조한다.

🔴 왜 생겼나 (2026-08-20 사용자 반려 · ADR-0039 보강):
  원테이크 첫 배선이 «가장 긴 무음 = 문장 경계»로 분할했는데, 문장 **안** 쉼이 문장
  **사이** 쉼보다 길면 경계가 밀린다 — 완성본에서 자막과 말이 통째로 어긋났다.
  길이 휴리스틱(폭 대비 초)은 이걸 못 잡았다(0.8초짜리 오절단이 문턱 안에 있었다).
  자막이 음성과 맞는지는 길이가 아니라 **내용**으로만 판정된다. 그래서 되받아 읽는다.

무엇을 하나:
  voice/v-{컷}-{줄}.mp3 각각을 Gemini STT 로 전사 → 원장(.lines.json)의 자막과
  유사도 대조. 정규화(«»·문장부호·공백 제거) 뒤 difflib 비율이 문턱 미만이면 실패.

사용법:
  python3 scripts/check-voice-align.py output/drafts/{슬러그}          # 게이트 (실패=exit 1)
  python3 scripts/check-voice-align.py <폴더> --show                   # 전사문 전부 표시

ship-check ②-3 과 gen-voice-onetake.py(분할 자가검증)가 부른다.
"""
import argparse
import base64
import difflib
import json
import os
import pathlib
import re
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
# 🔴 수사 표는 `_korean_num.py` 하나가 안다 — `check-storyboard.py`(S71) 와 같은 표다 (ADR-0137)
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import _korean_num  # noqa: E402
# 🔴 고정 버전명이 아니라 별칭 — gemini-2.5-flash 는 2026-08 시점 «신규 사용자 불가» 404 를 냈다
STT_MODEL = os.environ.get("GEMINI_STT_MODEL", "gemini-flash-latest")
FAIL = 0.60    # 정규화 유사도 이 미만 = 어긋남 (짧은 한국어 문장 STT 는 보통 0.9+)
WARN = 0.80


def env_key():
    v = os.environ.get("GEMINI_API_KEY")
    if not v and (ROOT / ".env").exists():
        for line in (ROOT / ".env").read_text(encoding="utf-8").splitlines():
            if line.startswith("GEMINI_API_KEY="):
                v = line.split("=", 1)[1].strip().strip('"').strip("'")
    if not v:
        sys.exit("❌ GEMINI_API_KEY 없음 (.env)")
    return v


def gemini(key, parts, response_json=False):
    gen = {"temperature": 0}
    if response_json:
        gen["responseMimeType"] = "application/json"
    body = json.dumps({"contents": [{"parts": parts}],
                       "generationConfig": gen}, ensure_ascii=False).encode()
    req = urllib.request.Request(
        f"https://generativelanguage.googleapis.com/v1beta/models/{STT_MODEL}:generateContent?key={key}",
        data=body, method="POST", headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=120) as r:
        resp = json.load(r)
    return "".join(p.get("text", "")
                   for p in resp.get("candidates", [{}])[0].get("content", {}).get("parts", []))


def audio_part(path):
    return {"inline_data": {"mime_type": "audio/mp3",
                            "data": base64.b64encode(path.read_bytes()).decode()}}


def transcribe(key, path):
    """짧은 mp3 하나를 전사한다 — 원문 그대로, 덧붙임 없이."""
    return gemini(key, [audio_part(path),
        {"text": "이 오디오의 한국어 발화를 들리는 그대로 한 줄로 적어라. 설명·따옴표 없이 발화만."}]).strip()


def line_starts(key, path, texts):
    """원테이크 전체에서 각 문장의 (시작, 끝) 초를 추정한다 — 분할 경계 선택용."""
    numbered = "\n".join(f"{i}. {t}" for i, t in enumerate(texts))
    out = gemini(key, [audio_part(path), {"text":
        "이 오디오는 아래 문장들을 순서대로 읽은 것이다. 각 문장이 시작되고 끝나는 시각(초)을 재라.\n"
        "JSON 배열만 출력: [{\"n\":0,\"start\":0.0,\"end\":1.8}, ...]\n\n" + numbered}],
        response_json=True)
    rows = json.loads(out)
    return {int(r["n"]): (float(r["start"]), float(r["end"])) for r in rows}


# 🔴 **숫자는 글자로 비교하면 안 된다** (2026-08-22 실측). 자막 「1위는」 을 STT 는
#    「일위는」 으로 받아쓰는데 글자로 재면 유사도 **0.00** 이다 — 멀쩡한 음성이 하드
#    실패로 나갔다. F3 리스트 편은 «1위·2위·3위» 를 항상 쓰고 연구 카드 편은 숫자가
#    많아서(268명·3배) 이 오탐이 계속 난다. 그래서 비교 전에 숫자를 **읽는 대로** 편다.
#
# 🔴 **한자어 한 갈래로만 펴면 감도가 뒤집힌다** (2026-08-29 실측 · ADR-0137).
#    옛 `norm()` 은 `3` 을 언제나 「삼」으로 폈다. 그런데 한국어는 단위에 따라 고유어로
#    읽는다(3살 = **세** 살). 그래서 같은 오디오에 대해:
#      · 틀리게 읽힌 「삼 살」  → 자막 「3살」과 **정확히 겹친다** (유사도 1.00) — 못 잡는다
#      · 바르게 읽힌 「여섯 살」 → 자막 「6살」과 어긋난다 (0.84) — 멀쩡한데 깎인다
#    **틀리면 만점, 맞으면 감점**이었다. 받아쓰기 지시를 «들린 음절 그대로»로 바꿔도
#    안 낫는다 — 그 실측이 위 1.00 이다(리터럴 전사 「삼 살 아이 열여섯 명에게」).
#    👉 여기서는 **두 읽기를 다 받는다**(오탐만 없앤다). «어느 쪽으로 읽혔나»는 이 검사가
#       못 재는 것이라, 원천에서 `check-storyboard.py` **S71** 이 자막에서 숫자를 없앤다.
#       한 검사가 못 하는 일을 억지로 시키지 않고, 할 수 있는 검사로 옮긴 것이다.
_NUM_RE = re.compile(r"\d+")
MAX_NUM_SPOTS = 3    # 숫자 뭉치가 이보다 많으면 두 갈래를 안 편다 (조합이 2^n 로 는다)


def _strip(t):
    return re.sub(r"[^0-9a-zA-Z가-힣]", "", str(t))


def norm(t):
    """한자어 한 갈래로 편 꼴 — 표시·뒤 호환용. **견주기는 `norm_variants`** 를 쓴다."""
    return _strip(_NUM_RE.sub(lambda m: _korean_num.sino(m.group()), str(t)))


def norm_variants(t):
    """숫자를 **두 읽기 다**로 편 꼴들. 「3살」은 「삼 살」일 수도 「세 살」일 수도 있다."""
    t = str(t)
    spots = _NUM_RE.findall(t)
    if not spots or len(spots) > MAX_NUM_SPOTS:
        return [norm(t)]
    parts = _NUM_RE.split(t)
    outs = [""]
    for i, num in enumerate(spots):
        reads = [_korean_num.sino(num)]
        nat = _korean_num.native(num)
        if nat and nat not in reads:
            reads.append(nat)
        outs = [o + parts[i] + r for o in outs for r in reads]
    return [_strip(o + parts[-1]) for o in outs]


def similarity(a, b):
    return max(difflib.SequenceMatcher(None, x, y).ratio()
               for x in norm_variants(a) for y in norm_variants(b))


def drifted(text, heard, others):
    """들림이 **옆 줄**과 더 닮았나 — 그래야 «분할 경계가 밀렸다» 다.

    🔴 이 검사가 잡으려는 건 «이 조각에 옆 문장이 들어갔다» 이지 STT 오인식이 아니다
       (2026-08-22). 「보이거든요」를 「보이셨더냐」로 받아쓴 것은 경계 문제가 아닌데
       하드 실패로 나갔다. 옆 줄과 더 닮지 않았으면 **경고**로 내린다.
    """
    mine = similarity(text, heard)
    return any(similarity(o, heard) > mine + 0.15 for o in others)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--show", action="store_true")
    a = ap.parse_args()
    folder = pathlib.Path(a.folder)
    ledger = json.loads((folder / "voice/.lines.json").read_text(encoding="utf-8"))
    key = env_key()

    def sortkey(k):
        x, y = k.split("-"); return (int(x), int(y))

    bad = warn = 0
    for lid in sorted(ledger, key=sortkey):
        text = ledger[lid].split("|")[-1]
        f = folder / f"voice/v-{lid}.mp3"
        if not f.exists():
            print(f"  ✗ {lid}: 파일 없음"); bad += 1; continue
        heard = transcribe(key, f)
        r = similarity(text, heard)
        if r < FAIL:
            # 옆 줄과 더 닮았을 때만 «경계가 밀린» 것이다. 아니면 STT 오인식이다.
            _others = [ledger[k].split("|")[-1] for k in ledger if k != lid]
            if drifted(text, heard, _others):
                print(f"  ✗ {lid} 유사도 {r:.2f} — 자막 「{text}」 ≠ 들림 「{heard}」 "
                      f"(옆 줄과 더 닮았다 = 분할 경계가 밀렸다)"); bad += 1
            else:
                print(f"  ⚠️ {lid} 유사도 {r:.2f} — 자막 「{text}」 · 들림 「{heard}」 "
                      f"(옆 줄과도 안 닮았다 = STT 오인식으로 본다)"); warn += 1
        elif r < WARN:
            print(f"  ⚠️ {lid} 유사도 {r:.2f} — 자막 「{text}」 · 들림 「{heard}」"); warn += 1
        elif a.show:
            print(f"  ✓ {lid} {r:.2f} 「{heard}」")
    n = len(ledger)
    if bad:
        print(f"❌ 자막↔음성 어긋남 {bad}/{n}줄 — 분할 경계가 밀렸다. gen-voice-onetake.py 를 다시")
        sys.exit(1)
    print(f"✓ 자막과 음성이 1:1 로 맞는다 ({n}줄{f' · 주의 {warn}' if warn else ''})")


if __name__ == "__main__":
    main()
