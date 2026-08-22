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
_D1 = "영일이삼사오육칠팔구"
_UNIT = [(10000, "만"), (1000, "천"), (100, "백"), (10, "십")]


def _read_num(s):
    """한자어 수사로 읽는다 — 1→일 · 3→삼 · 268→이백육십팔 · 2026→이천이십육."""
    v = int(s)
    if v == 0:
        return "영"
    out = ""
    for base, name in _UNIT:
        q, v = divmod(v, base)
        if q:
            # 십·백·천 앞의 «일» 은 읽지 않는다 (10 = 십, 100 = 백)
            out += ("" if q == 1 and base <= 1000 else _D1[q]) + name
    return out + (_D1[v] if v else "")


def norm(t):
    t = re.sub(r"\d+", lambda m: _read_num(m.group()), str(t))
    return re.sub(r"[^0-9a-zA-Z가-힣]", "", t)


def similarity(a, b):
    return difflib.SequenceMatcher(None, norm(a), norm(b)).ratio()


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
