#!/usr/bin/env python3
"""대사 컷 굽기 콘테스트 — 같은 그림·같은 소리, 변수 하나씩. 프롬프트·명령·결과를 전부 파일로 남긴다.
   python3 contest.py cost     # 견적만
   python3 contest.py bake A2 A3 A4
"""
import subprocess, sys, pathlib, json, re, time
HERE = pathlib.Path(__file__).resolve().parent
EP   = HERE.parent
IMG  = EP / "scenes" / "cut2.png"
AUD  = EP / "clips" / ".say-2.mp3"          # A0·A1 이 쓴 바로 그 5초 소리
DUR, RES, AR = "5", "1080p", "9:16"

MINIMAL = (
    "The six-year-old girl in the image looks into the camera and speaks the attached audio. "
    "Use the attached audio exactly as it is — do not trim, loop, stretch or pitch-shift it, and add "
    "no other sound of any kind. Her mouth follows that audio phoneme by phoneme; while the audio is "
    "silent her lips stay closed. Her expression: anxious, inner brows lifted, a nervous laugh "
    "breaking through as she talks. The camera does not move."
)
ARMS = {
    "A2": ("wan3_0",        MINIMAL),
    "A3": ("wan3_0_prime",  MINIMAL),
    "A4": ("seedance_2_5",  MINIMAL),
    "A5": ("minimax_h3_max", MINIMAL),
}
def hf(*args):
    return subprocess.run(["higgsfield", *args], capture_output=True, text=True)

def argv(model, prompt):
    res = "768p" if model.startswith("minimax") else RES   # minimax 는 480p/768p 만 받는다
    return [model, "--prompt", prompt, "--image", str(IMG), "--audio", str(AUD),
            "--duration", DUR, "--resolution", res, "--aspect-ratio", AR]

def cost(arm):
    model, prompt = ARMS[arm]
    r = hf("generate", "cost", *argv(model, prompt))
    line = (r.stdout.strip().splitlines() or [r.stderr.strip()])[-1]
    print(f"{arm}  {model:<16} {len(prompt)}자  → {line}")

def bake(arm):
    model, prompt = ARMS[arm]
    (HERE / f"{arm}.prompt.txt").write_text(prompt, encoding="utf-8")
    (HERE / f"{arm}.cmd.txt").write_text("higgsfield generate create " + " ".join(argv(model, prompt)), encoding="utf-8")
    r = hf("generate", "create", *argv(model, prompt))
    jid = (r.stdout.strip().splitlines() or [""])[-1].strip()
    if not re.fullmatch(r"[0-9a-f-]{36}", jid):
        print(f"❌ {arm}: 작업 생성 실패 — {r.stdout}{r.stderr}"); return
    print(f"{arm} ▷ {jid} 기다리는 중…")
    w = hf("generate", "wait", jid)
    url = next((t for t in re.findall(r"https?://\S+", w.stdout + w.stderr) if t.endswith(".mp4") or "mp4" in t), None)
    (HERE / f"{arm}.wait.txt").write_text(w.stdout + w.stderr, encoding="utf-8")
    if not url:
        print(f"❌ {arm}: 결과 URL 없음 — {arm}.wait.txt 참조"); return
    out = HERE / f"{arm}.{model}.raw.mp4"
    subprocess.run(["curl", "-sL", "-o", str(out), url], check=True)
    d = subprocess.run(["ffprobe","-v","error","-show_entries","format=duration","-of","csv=p=0",str(out)],capture_output=True,text=True).stdout.strip()
    print(f"✓ {arm} → {out.name} · {d}s")

if __name__ == "__main__":
    mode = sys.argv[1] if len(sys.argv) > 1 else "cost"
    arms = sys.argv[2:] or list(ARMS)
    for a in arms:
        (cost if mode == "cost" else bake)(a)
