#!/usr/bin/env python3
"""컷마다 **몇 초짜리 클립을 굽나**를 정한다 — `clips/.plan.json`.

🔴 왜 생겼나 (2026-08-28 실측 · ADR-0132):
   음성판 10편 90컷에서 **구운 초의 53.4%를 버리고 있었다**(451.8초 중 241.4초).
   원인은 하나다 — `gen-clips.sh` 가 컷마다 `--duration 5` 를 하드코딩했다.
   Kling 은 5초 고정이 아니다: **3~15초 정수 · 초당 1.75크레딧(견적) 선형**이다.
   컷 중앙값이 2.26초인데 5.04초를 굽고 있었으니 절반이 버려질 수밖에 없었다.

🔴 **크레딧이 나가는 지점을 계획 뒤로 옮기는 것**이 이 파일의 존재 이유다.
   순서: 대본 → 음성 → fit-to-voice → **plan-clips** → 그림 → 관문 → gen-clips.
   필요초를 모르면 몇 초를 구울지 정할 수 없으므로 음성이 그림보다 앞이다.

두 모드:
  · 기본(실측)  — `cuts[].sec`(fit-to-voice 가 음성으로 다시 쓴 값)에서 정한다. **굽는 값이다.**
  · `--predict` — 음성 전, 자막 글자수에서 예측한다. **게이트 ① 승인표용이고 굽지 않는다.**

사용법:
  plan-clips.py <편 폴더>              # clips/.plan.json 을 쓴다
  plan-clips.py <편 폴더> --predict     # 음성 전 예측표 (파일 안 씀)
  plan-clips.py <편 폴더> --check       # 계획이 신선한지만 본다
  plan-clips.py <편 폴더> --json        # 표 대신 계획 JSON 을 stdout 으로

종료 코드: 0 통과 · 1 계획 불가 · 2 입력 오류 · 3 계획이 낡음(--check)
"""
import argparse
import hashlib
import importlib.util
import json
import math
import os
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))


def _load(name, mod):
    spec = importlib.util.spec_from_file_location(mod, os.path.join(ROOT, name))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


# 🔴 상수를 **다시 적지 않는다.** GAP·MIN_SLOT 은 fit-to-voice 가 원본이고,
#    회귀표는 speech-rate 가 원본이다 (CLAUDE.md §5 · LESSONS 「딸린 상수」).
_ftv = _load("fit-to-voice.py", "_fit_to_voice")
_sr = _load("speech-rate.py", "_speech_rate")

# 🔴 실측 (2026-08-28 · higgsfield generate cost kling3_0):
#    duration 1·2 거부 · 3~15 정수 · 20 거부 · 견적 1.75cr/초 선형.
#    실청구는 견적의 0.857배다 (COST.md: duration 5 견적 8.75 → 실청구 7.5).
CLIP_MIN, CLIP_MAX = 3, 15
CREDITS_PER_SEC_EST = 1.75
CREDITS_PER_SEC_ACTUAL = 1.5
# 🔴 **연출 상한** — 기술 상한(Kling 15초)과 다른 것이다 (사용자 확정 2026-08-28).
#    실측 p95 가 3.80초라 평소엔 안 걸리고, 착지·반전에 한 호흡을 준다.
#    넘기려면 `meta.overLength` 에 이유를 적는다 (S47·S66 과 같은 장치).
STAGE_MAX = 6.0
PLAN = "clips/.plan.json"


def ladder(need):
    """필요초 → 굽을 정수초. 바닥 3(Kling 제약) · 천장 15(Kling 제약)."""
    d = max(CLIP_MIN, math.ceil(round(float(need), 6) - 1e-9))
    if d > CLIP_MAX:
        raise ValueError(f"{need}초는 Kling 상한 {CLIP_MAX}초를 넘는다 — 컷을 쪼개라")
    return d


def offsets(slots):
    """줄 길이 목록 → 클립 안에서 각 줄이 시작하는 **누적** 오프셋.

    🔴 이게 «같은 장면 반복»을 없애는 자리다. 전에는 줄마다 `클립길이 − 그 줄 길이` 로
       **꼬리를 되감았다** — 3줄짜리 컷이면 같은 꼬리를 세 번 틀었다(실측 42/90 컷)."""
    out, acc = [], 0.0
    for s in slots:
        out.append(round(acc, 3))
        acc += float(s)
    return out


def scene_cuts(sb):
    """클립을 굽는 컷만. 연구 컷(rcard)은 카드가 화면을 덮으므로 클립이 없다
    (ADR-0043 · compose-reel-v2.sh:9). 착지·CTA 도 컷이 아니다."""
    return [c for c in (sb.get("cuts") or [])
            if c.get("kind") == "scene" and not c.get("rcard")]


def lines_of(cut):
    vo = cut.get("vo")
    if isinstance(vo, list):
        return vo
    return [vo] if vo else []


def _speaker(cut, meta):
    return cut.get("speaker") or (meta or {}).get("speaker") or "child"


def _voice_and_speed(speaker, folder):
    """`brand/acting-map.json` 에서 보이스와 **실효속도**를 푼다.
    실효속도 = 기준 SPEED × 역할 배수. `gen-voice-onetake.py` 의 `speed_of` 와 같은 식이다."""
    try:
        vmap = json.load(open(os.path.join(os.path.dirname(ROOT), "brand", "acting-map.json"),
                              encoding="utf-8"))
    except Exception:
        return None, float(os.environ.get("SPEED", "1.25"))
    voice = (vmap.get("voices") or {}).get(speaker)
    speeds = vmap.get("speeds") or {}
    mult = float(speeds.get(speaker, speeds.get("_default", 1.0)))
    base_speed = float(os.environ.get("SPEED", "1.25"))
    return voice, round(base_speed * mult, 4)


def slots_measured(folder, cut):
    """음성 실측에서 줄 자리를 낸다 — `fit-to-voice.py` 가 이미 `voSec` 에 써 뒀다.
    없으면 그 자리에서 같은 함수로 다시 잰다(순서를 어겼을 때도 답이 갈리지 않게)."""
    vs = cut.get("voSec")
    n_lines = max(1, len(lines_of(cut)))
    if isinstance(vs, list) and len(vs) == n_lines and all(
            isinstance(x, (int, float)) for x in vs):
        return [round(float(x), 2) for x in vs]
    slots = [_ftv.slot_seconds(folder, cut["n"], i) for i in range(n_lines)]
    if all(s is not None for s in slots):
        return slots
    # 🔴 음성도 voSec 도 없다 — 대본의 `sec` 을 줄 수로 나눠 쓴다. 이게 «조용히»
    #    되면 안 되므로 말한다. gen-clips 는 어차피 `--check` 의 voiceHash 로 막히고,
    #    음성을 구운 뒤 fit-to-voice → plan-clips 를 다시 돌리면 정확한 값이 들어온다.
    even = round(max(_ftv.MIN_SLOT, float(cut.get("sec") or 0) / n_lines), 2)
    print(f"   🔺 컷{cut['n']}: 음성이 없어 대본 sec 을 {n_lines}줄로 나눠 씁니다 "
          f"({even}초/줄) — 음성을 구운 뒤 다시 돌리세요", file=sys.stderr)
    return [s if s is not None else even for s in slots]


def slots_predicted(folder, cut, meta):
    """음성 전 — 자막 폭에서 예측한다. `--predict` 전용."""
    voice, speed = _voice_and_speed(_speaker(cut, meta), folder)
    out = []
    for line in lines_of(cut):
        sec = _sr.predict(line, voice, speed) + _ftv.GAP
        out.append(round(max(_ftv.MIN_SLOT, sec), 2))
    return out


def voice_hash(folder):
    """계획이 어떤 음성 위에서 만들어졌나. 음성을 다시 구우면 값이 바뀐다."""
    h = hashlib.sha256()
    vdir = os.path.join(folder, "voice")
    if os.path.isdir(vdir):
        for name in sorted(os.listdir(vdir)):
            if not name.endswith(".mp3"):
                continue
            h.update(name.encode())
            with open(os.path.join(vdir, name), "rb") as f:
                h.update(f.read())
    return "sha256:" + h.hexdigest()[:32]


def script_hash(sb):
    """계획이 어떤 자리 위에서 만들어졌나 — 컷마다 (n, sec, voSec)."""
    payload = [[c.get("n"), c.get("sec"), c.get("voSec")] for c in scene_cuts(sb)]
    return "sha256:" + hashlib.sha256(
        json.dumps(payload, ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:32]


def build(folder, predict=False):
    sb = json.load(open(os.path.join(folder, "storyboard.json"), encoding="utf-8"))
    meta = sb.get("meta") or {}
    over = str(meta.get("overLength") or "").strip()
    cuts, errs = [], []
    for c in scene_cuts(sb):
        slots = slots_predicted(folder, c, meta) if predict else slots_measured(folder, c)
        need = round(sum(slots), 2)
        if need > STAGE_MAX + 0.001 and len(over) < 10:
            errs.append(f"컷{c['n']} 이 {need}초 — 연출 상한 {STAGE_MAX}초다. 컷을 쪼개거나 "
                        f"meta.overLength 에 이유를 적어라")
            continue
        try:
            dur = ladder(need)
        except ValueError as e:
            errs.append(f"컷{c['n']}: {e}")
            continue
        cuts.append({
            "n": c["n"], "need": need, "dur": dur,
            "estCr": round(dur * CREDITS_PER_SEC_EST, 2),
            "waste": round(dur - need, 2),
            "lines": [{"i": i, "sec": s, "off": o}
                      for i, (s, o) in enumerate(zip(slots, offsets(slots)))],
        })
    if errs:
        for e in errs:
            print(f"   🔴 {e}", file=sys.stderr)
        return None
    tot_need = round(sum(c["need"] for c in cuts), 2)
    tot_dur = sum(c["dur"] for c in cuts)
    return {
        "v": 1,
        "from": "predicted" if predict else "measured",
        "voiceHash": None if predict else voice_hash(folder),
        "scriptHash": script_hash(sb),
        "clipMin": CLIP_MIN, "clipMax": CLIP_MAX, "stageMax": STAGE_MAX,
        "creditsPerSec": {"est": CREDITS_PER_SEC_EST, "actual": CREDITS_PER_SEC_ACTUAL},
        "cuts": cuts,
        "totals": {
            "need": tot_need, "dur": tot_dur,
            "waste": round(tot_dur - tot_need, 2),
            "wastePct": round(100 * (tot_dur - tot_need) / tot_dur, 1) if tot_dur else 0.0,
            "estCr": round(tot_dur * CREDITS_PER_SEC_EST, 2),
            "actualCr": round(tot_dur * CREDITS_PER_SEC_ACTUAL, 2),
        },
    }


def table(plan, sb):
    """사람이 보는 표 — 게이트 ① 승인 시트에 그대로 붙인다."""
    texts = {c["n"]: lines_of(c) for c in scene_cuts(sb)}
    print(f"  {'컷':>3s}  {'자막':<26s} {'필요초':>6s} {'클립초':>6s} {'낭비':>5s} {'견적cr':>7s}")
    for c in plan["cuts"]:
        first = (texts.get(c["n"]) or [""])[0]
        if len(first) > 24:
            first = first[:23] + "…"
        print(f"  {c['n']:>3d}  {first:<26s} {c['need']:6.2f} {c['dur']:6d} "
              f"{c['waste']:5.2f} {c['estCr']:7.2f}")
    t = plan["totals"]
    print(f"  ──── 본문 {t['need']:.1f}초 · 굽는 초 {t['dur']} · "
          f"낭비 {t['waste']:.1f}초({t['wastePct']:.1f}%) · "
          f"견적 {t['estCr']:.1f}크레딧 (실청구 ≈{t['actualCr']:.1f})")
    if plan["from"] == "predicted":
        print("  · 예측이다 — 굽는 값은 음성 실측으로 다시 낸다 (오차 ±0.3초/줄)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--predict", action="store_true", help="음성 전 예측 (파일 안 씀)")
    ap.add_argument("--check", action="store_true", help="계획이 신선한지만 본다")
    ap.add_argument("--json", action="store_true", help="표 대신 JSON")
    a = ap.parse_args()
    folder = a.folder.rstrip("/")
    src = os.path.join(folder, "storyboard.json")
    if not os.path.exists(src):
        print(f"❌ storyboard.json 이 없습니다: {src}", file=sys.stderr)
        return 2
    sb = json.load(open(src, encoding="utf-8"))
    out = os.path.join(folder, PLAN)

    if a.check:
        if not os.path.exists(out):
            print(f"❌ 계획이 없습니다: {out} — `plan-clips.py {folder}` 를 먼저 돌리세요",
                  file=sys.stderr)
            return 3
        saved = json.load(open(out, encoding="utf-8"))
        if saved.get("scriptHash") != script_hash(sb):
            print("❌ 계획이 낡았습니다 — 대본의 컷 자리가 바뀌었습니다. "
                  "`plan-clips.py <폴더>` 를 다시 돌리세요", file=sys.stderr)
            return 3
        if saved.get("voiceHash") and saved["voiceHash"] != voice_hash(folder):
            print("❌ 계획이 낡았습니다 — 음성을 다시 구웠습니다. "
                  "`fit-to-voice.py` → `plan-clips.py` 순서로 다시 돌리세요", file=sys.stderr)
            return 3
        print(f"✅ 계획이 신선합니다 ({saved['totals']['dur']}초 · "
              f"{saved['totals']['estCr']}크레딧 견적)")
        return 0

    plan = build(folder, predict=a.predict)
    if plan is None:
        return 1
    if a.json:
        print(json.dumps(plan, ensure_ascii=False, indent=1))
    else:
        table(plan, sb)
    if not a.predict:
        os.makedirs(os.path.join(folder, "clips"), exist_ok=True)
        json.dump(plan, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        if not a.json:
            print(f"✅ {out} — 🔴 다음: gen-clips.sh 가 이 초로 굽습니다")
    return 0


if __name__ == "__main__":
    sys.exit(main())
