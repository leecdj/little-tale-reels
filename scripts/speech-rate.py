#!/usr/bin/env python3
"""발화 회귀표 — «자막 폭 → 낭독 초»의 **유일한** 원장.

🔴 왜 생겼나 (2026-08-28 실측). `check-storyboard.py` 의 `SPEECH_CAL` 은 {1.3, 1.6} 만
   갖고 있는데 `VOICE_SPEED = 1.25` 였다 — 같은 파일이 「**비율 환산은 틀렸다**」고
   실측으로 적어 놓고, 정작 그 방법으로 돌고 있었다(경고를 찍으면서).
   그리고 `plan-clips.py` 가 대본 단계 예측을 하려면 같은 표가 필요했다. 표를 둘로
   만들면 CLAUDE.md §5(중복 구현)라 여기 모은다.

🔴 **표는 재측정이 0원이다** — `voice/.lines.json` 원장(`ONETAKE|보이스|속도|…|본문`)과
   실제 mp3 가 이미 레포에 있다. `--measure` 가 그걸로 표를 다시 뽑는다.
   **자동으로 덮어쓰지 않는다** — 값은 결정이라 사람이 옮겨 적는다.

사용법:
    python3 scripts/speech-rate.py --measure     # 원장에서 표를 다시 뽑아 출력
    python3 scripts/speech-rate.py --table       # 지금 표를 출력
"""
import argparse
import collections
import glob
import json
import os
import re
import subprocess
import sys

# 🔴 `check-storyboard.py` 의 CAP_W_SPACE·CAP_W_LATIN·EMPH_RE 와 **같은 값이어야 한다.**
#    거기가 자막 폭 상한을 이 폭으로 재고, 여기가 그 폭을 초로 바꾼다.
CAP_W_SPACE, CAP_W_LATIN = 0.35, 0.55
EMPH_RE = re.compile(r"==([^=]+)==")


def cap_width(text):
    """자막의 «한글 한 자» 단위 폭. `==강조==` 표시는 빼고 잰다 (ADR-0034 ④)."""
    text = EMPH_RE.sub(r"\1", str(text or ""))
    w = 0.0
    for ch in text:
        if ch.isspace():
            w += CAP_W_SPACE
        elif "가" <= ch <= "힣" or "ㄱ" <= ch <= "ㆎ":
            w += 1.0
        else:
            w += CAP_W_LATIN
    return w


# ── 표 ────────────────────────────────────────────────────────────────────────
# 🔴 **키는 «실효속도»다** — `SPEED(기준) × 역할 배수(acting-map speeds) × cuts[].rate`.
#    `voice/.lines.json` 이 그 값을 그대로 적어 두므로 원장과 표의 키가 같다.
# 🔴 1.3 · 1.6 은 `check-storyboard.py` 의 옛 `SPEECH_CAL` 을 **그대로 옮긴 것**이고
#    덮어쓰지 않았다 (먼저 심은 쪽을 살린다 · CLAUDE.md §5).
#    ⚠️ 2026-08-28 재측정은 1.6 을 (0.1219, -0.1372) 로 준다 — 옛 값 (0.0799, 0.2550) 과
#    갈린다. 표본이 다르다(옛 44줄 = 여러 보이스 · 새 13줄 = Kore 만). **여기서 고르지
#    않는다** — 1.6 을 실제로 쓰게 되는 날 `--measure` 로 다시 재고 그때 결정한다.
BY_SPEED = {                    # 실효속도: (기울기 A, 상수항 B)
    # 🔴 1.0 = pace 경로 (ADR-0376 · 지시로 빠르게 읽고 atempo 는 0.9~1.1 한 번 · key_speed 가 이 띠를 모은다)
    1.0:   (0.0998,  0.3406),   # 2026-09-13 · n=74 · 평균오차 0.155초 · 최대 0.67 (속마음 극장 4편 · Gemini pace)
    # 🔴 1.3 = Typecast 기본 tempo (ADR-0380 · 네이티브 · 후처리 0) — 키는 tempo 그대로다
    1.3:   (0.1061,  0.3307),   # 2026-09-13 · n=62 · 평균오차 0.148초 · 최대 0.54 (Typecast 셋 · 4편)
    1.2:   (0.0931,  0.5578),   # 2026-08-28 · n=37 · 평균오차 0.266초
    1.242: (0.1277,  0.1590),   # 2026-08-28 · n=10 · 평균오차 0.206초
    1.25:  (0.0882,  0.3120),   # 2026-08-28 · n=48 · 평균오차 0.137초 ← 지금 쓰는 기준속도
    1.288: (0.1815, -0.2494),   # 2026-08-28 · n=14 · 평균오차 0.132초
    1.3:   (0.1097,  0.2914),   # 2026-08-23 · n=46 · 옛 SPEECH_CAL 그대로
    1.35:  (0.1026,  0.2074),   # 2026-08-28 · n=22 · 평균오차 0.179초
    1.6:   (0.0799,  0.2550),   # 2026-08-25 · n=44 · 옛 SPEECH_CAL 그대로 (위 ⚠️ 참고)
    1.92:  (0.0981, -0.0467),   # 2026-08-28 · n=8  · 평균오차 0.171초
}

BY_VOICE_SPEED = {              # (보이스, 실효속도): (A, B)
    # 🔴 pace 경로(키 1.0 · ADR-0376) — 2026-09-13 속마음 극장 4편 실측. 옛 키(1.25·1.4·1.488)는
    #    atempo 배수 경로의 값이라 그대로 둔다(pace 가 없는 화자·언어가 아직 쓴다).
    ("Kore", 1.0):          (0.1217,  0.1240),   # n=24 · 평균오차 0.140초 · 최대 0.32
    # 🔴 Typecast 배우 (ADR-0380 · 2026-09-13 4편 실측) — 이름은 원장의 «tc:배우» 그대로
    ("tc:Lindsay", 1.3):    (0.1257,  0.2224),   # n=25 · 평균오차 0.117초 · 최대 0.36  (아이)
    ("tc:Leehyun", 1.3):    (0.1214,  0.2389),   # n=12 · 평균오차 0.170초 · 최대 0.45  (엄마)
    ("tc:Leehyun", 1.48):   (0.0888,  0.5352),   # n=12 · 평균오차 0.221초 · 최대 0.74  (남의집아이 — 클립 예산으로 tempo 가 오른 편)
    ("tc:Yuri", 1.3):       (0.0855,  0.4566),   # n=25 · 평균오차 0.118초 · 최대 0.67  (선생님)
    ("Vindemiatrix", 1.0):  (0.0604,  0.6575),   # n=25 · 평균오차 0.112초 · 최대 0.56
    ("Zephyr", 1.0):        (0.1413,  0.0828),   # n=25 · 평균오차 0.153초 · 최대 0.46
    ("Algieba", 1.25):      (0.0755,  0.4435),   # n=19 · 평균오차 0.131초
    ("Kore", 1.2):          (0.1021,  0.2030),   # n=10 · 평균오차 0.058초
    ("Kore", 1.25):         (0.0892,  0.3025),   # n=29 · 평균오차 0.140초
    ("Kore", 1.6):          (0.1219, -0.1372),   # n=13 · 평균오차 0.155초
    ("Vindemiatrix", 1.242): (0.1277, 0.1590),   # n=10 · 평균오차 0.206초
    ("Vindemiatrix", 1.35): (0.1026,  0.2074),   # n=22 · 평균오차 0.179초
    ("Vindemiatrix", 1.92): (0.0981, -0.0467),   # n=8  · 평균오차 0.171초
    ("Zephyr", 1.2):        (0.0883,  0.7039),   # n=27 · 평균오차 0.266초
    ("Zephyr", 1.288):      (0.1815, -0.2494),   # n=14 · 평균오차 0.132초
    # 🔴 2026-08-29 신설. 이 조합이 없어 `rate()` 가 voice-approx 로 떨어졌고, 1.288 행
    #    기울기를 비율 환산한 값(≈0.167)이 실측 기울기의 거의 2배였다 — 그 결과
    #    「부부싸움」편 사전 예측이 컷 7개 **전부**를 클립 사다리 한 단씩 높게 잘못
    #    짚었다(합계 33초 예측 vs 25초 실측). 「비율 환산은 틀렸다」(2026-08-23, 위 주석)가
    #    실측으로 다시 증명된 사례다.
    ("Zephyr", 1.4):        (0.0753,  0.4050),   # n=17 · 평균오차 0.104초 · 최대 0.23초 (표 최고 정확도)
}
MIN_SAMPLES = 8                 # 이보다 적으면 표에 안 올린다 (기울기가 못 믿을 값이 된다)


# 🔴 **pace 경로의 키는 1.0 이다** (2026-09-13 · ADR-0376). 속도를 지시로 받으면 atempo 는
#    테이크마다 0.9~1.1 사이 미세 보정값이라, 그대로 키로 쓰면 표가 0.93·1.04·1.07… 로
#    조각나 어느 행도 MIN_SAMPLES 를 못 채운다. 그 띠는 전부 «같은 낭독법»이므로 한 키로
#    모은다. 옛 경로(1.2·1.25·1.4…)는 그대로다.
PACE_BAND = (0.85, 1.15)


def key_speed(speed):
    s = round(float(speed), 3)
    return 1.0 if PACE_BAND[0] <= s <= PACE_BAND[1] else s


def _approx(a, b, measured_speed, want_speed):
    """🔴 «비율 환산은 틀렸다»(2026-08-23 실측). 그래도 예측을 아예 못 하는 것보다는
    낫기에 **기울기만** 환산하고 상수항은 그대로 둔다. 출처를 같이 돌려주므로
    부르는 쪽이 «어림»임을 표시할 수 있다."""
    return a * measured_speed / want_speed, b


def base(speed):
    """속도만으로 (A, B). 보이스를 모르는 자리(자막 폭 상한)가 쓴다."""
    speed = key_speed(speed)
    if speed in BY_SPEED:
        return BY_SPEED[speed]
    near = min(BY_SPEED, key=lambda k: abs(k - speed))
    a, b = BY_SPEED[near]
    sys.stderr.write(f"⚠️ 속도 {speed} 는 실측이 없다 — {near} 에서 어림한다. "
                     f"첫 편을 굽고 `speech-rate.py --measure` 로 재서 BY_SPEED 에 "
                     f"한 줄을 추가하라 (재측정 0원)\n")
    return _approx(a, b, near, speed)


def rate(voice, speed):
    """(A, B, 출처). 출처: exact · voice-approx · speed-pooled"""
    speed = key_speed(speed)
    if voice and (voice, speed) in BY_VOICE_SPEED:
        a, b = BY_VOICE_SPEED[(voice, speed)]
        return a, b, "exact"
    if voice:
        same = [k[1] for k in BY_VOICE_SPEED if k[0] == voice]
        if same:
            near = min(same, key=lambda s: abs(s - speed))
            a, b = BY_VOICE_SPEED[(voice, near)]
            a, b = _approx(a, b, near, speed)
            return a, b, "voice-approx"
    a, b = base(speed)
    return a, b, "speed-pooled"


def predict(text, voice, speed):
    a, b, _ = rate(voice, speed)
    return a * cap_width(text) + b


# ── 재측정 ────────────────────────────────────────────────────────────────────
def _dur(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                          "-of", "csv=p=0", path], capture_output=True, text=True).stdout
    try:
        return float(out.strip())
    except ValueError:
        return 0.0


def _fit(points):
    n = len(points)
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    mx, my = sum(xs) / n, sum(ys) / n
    den = sum((x - mx) ** 2 for x in xs)
    if den == 0:
        return None
    slope = sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / den
    inter = my - slope * mx
    res = [abs(y - (inter + slope * x)) for x, y in zip(xs, ys)]
    return round(slope, 4), round(inter, 4), n, round(sum(res) / n, 3), round(max(res), 2)


def measure(root):
    """`output/*/*/voice/.lines.json` 원장 + 실제 mp3 로 표를 다시 뽑는다."""
    by_v, by_s = collections.defaultdict(list), collections.defaultdict(list)
    bad_ledgers = []   # 파싱 자체가 안 된 원장 — 표에서 통째로 빠진다
    missing_mp3 = 0    # 줄은 읽었는데 mp3 가 없는 경우 — 갓 판 워크트리면 흔하다
    for led in glob.glob(os.path.join(root, "output", "*", "*", "voice", ".lines.json")):
        vd = os.path.dirname(led)
        # 🔴 여기서 조용히 `continue` 만 하면 CLAUDE.md §9 가 이름 붙인 이 저장소의
        #    대표 사고("안 터지고 조용히 틀리는 자리")가 된다: 원장 40개 중 1개가
        #    깨져도 나머지 39개로 만든 표가 «정상»처럼 나오고, «0건이면 실패» 가드는
        #    행이 1개라도 나오면 통과라 이 누락을 못 잡는다. 그래서 깨진 원장은
        #    하드 실패로 만들지 않되(사람이 볼 문제라 판단은 사람 몫) 개수·경로를
        #    모아 뒀다가 아래에서 stderr 에 이름까지 남긴다.
        try:
            ledger = json.load(open(led, encoding="utf-8"))
        except Exception:
            bad_ledgers.append(led)
            continue
        for lid, val in ledger.items():
            parts = str(val).split("|")
            if len(parts) < 6 or parts[0] != "ONETAKE":
                continue
            voice, speed, text = parts[1], key_speed(parts[2]), "|".join(parts[5:])
            mp3 = os.path.join(vd, f"v-{lid}.mp3")
            if not os.path.exists(mp3):
                missing_mp3 += 1
                continue
            sec, w = _dur(mp3), cap_width(text)
            if sec > 0.2 and w > 0:
                by_v[(voice, speed)].append((w, sec))
                by_s[speed].append((w, sec))
    if bad_ledgers:
        sys.stderr.write(f"❌ 원장 {len(bad_ledgers)}개를 못 읽었다(JSON 파싱 실패) — "
                         f"이만큼 표에서 빠졌다:\n")
        for p in bad_ledgers[:5]:
            sys.stderr.write(f"   · {p}\n")
        if len(bad_ledgers) > 5:
            sys.stderr.write(f"   · ... 외 {len(bad_ledgers) - 5}개 더\n")
    if missing_mp3:
        sys.stderr.write(f"🔺 mp3 없는 줄 {missing_mp3}개 — 새 워크트리라면 흔하다"
                         f"(*.mp3 는 gitignore 라 안 따라온다)\n")
    return by_v, by_s


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--measure", action="store_true", help="원장에서 표를 다시 뽑는다")
    ap.add_argument("--table", action="store_true", help="지금 표를 출력한다")
    a = ap.parse_args()
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

    if a.measure:
        by_v, by_s = measure(root)
        rows = 0
        print("BY_SPEED = {   # 실효속도: (기울기, 상수항)")
        for k in sorted(by_s):
            r = _fit(by_s[k])
            if not r or r[2] < MIN_SAMPLES:
                continue
            rows += 1
            print(f"    {k}: ({r[0]}, {r[1]}),   # n={r[2]} · 평균오차 {r[3]}초 · 최대 {r[4]}")
        print("}")
        print("BY_VOICE_SPEED = {   # (보이스, 실효속도): (기울기, 상수항)")
        for k in sorted(by_v):
            r = _fit(by_v[k])
            if not r or r[2] < MIN_SAMPLES:
                continue
            rows += 1
            print(f'    ("{k[0]}", {k[1]}): ({r[0]}, {r[1]}),   '
                  f"# n={r[2]} · 평균오차 {r[3]}초 · 최대 {r[4]}")
        print("}")
        # 🔴 «0건 통과» 금지 (CLAUDE.md §9 ②) — 아무것도 못 재고 성공하면 안 된다
        if rows == 0:
            sys.exit("❌ 잰 행이 0개다 — 원장(voice/.lines.json)이나 mp3 를 못 찾았다")
        print(f"\n· {rows}행. 값은 **손으로 옮겨 적는다** — 자동으로 안 덮어쓴다(값은 결정이다)")
        return 0

    if a.table:
        print("BY_SPEED =", json.dumps({str(k): v for k, v in BY_SPEED.items()}))
        print("BY_VOICE_SPEED =",
              json.dumps({f"{k[0]}@{k[1]}": v for k, v in BY_VOICE_SPEED.items()},
                         ensure_ascii=False))
        return 0

    ap.print_help()
    return 0


if __name__ == "__main__":
    sys.exit(main())
