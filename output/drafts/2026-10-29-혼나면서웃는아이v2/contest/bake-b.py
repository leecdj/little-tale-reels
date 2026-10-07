#!/usr/bin/env python3
"""⑤ 방식(minimax_h3_max · 768p · 짧은 프롬프트 · 손 안 댐)을 다른 컷에 — 견고성 확인.
   python3 bake-b.py <이름> <그림> <소리mp3> "<표정 한 줄(영문)>" """
import subprocess, sys, pathlib, re
HERE = pathlib.Path(__file__).resolve().parent
name, img, aud, expr = sys.argv[1:5]
prompt = ("The six-year-old girl in the image looks into the camera and speaks the attached audio. "
          "Use the attached audio exactly as it is — do not trim, loop, stretch or pitch-shift it, and add "
          "no other sound of any kind. Her mouth follows that audio phoneme by phoneme; while the audio is "
          f"silent her lips stay closed. Her expression: {expr} The camera does not move.")
args = ["minimax_h3_max", "--prompt", prompt, "--image", img, "--audio", aud,
        "--duration", "5", "--resolution", "768p", "--aspect-ratio", "9:16"]
(HERE / f"{name}.prompt.txt").write_text(prompt, encoding="utf-8")
(HERE / f"{name}.cmd.txt").write_text("higgsfield generate create " + " ".join(args), encoding="utf-8")
r = subprocess.run(["higgsfield", "generate", "create", *args], capture_output=True, text=True)
jid = (r.stdout.strip().splitlines() or [""])[-1].strip()
if not re.fullmatch(r"[0-9a-f-]{36}", jid): sys.exit(f"❌ {name}: {r.stdout}{r.stderr}")
print(f"{name} ▷ {jid}")
w = subprocess.run(["higgsfield", "generate", "wait", jid], capture_output=True, text=True)
url = next((t for t in re.findall(r"https?://\S+", w.stdout + w.stderr) if "mp4" in t), None)
(HERE / f"{name}.wait.txt").write_text(w.stdout + w.stderr, encoding="utf-8")
if not url: sys.exit(f"❌ {name}: 결과 URL 없음")
out = HERE / f"{name}.minimax.raw.mp4"
subprocess.run(["curl", "-sL", "-o", str(out), url], check=True)
print(f"✓ {name} → {out.name}")
