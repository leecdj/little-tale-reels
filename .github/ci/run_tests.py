#!/usr/bin/env python3
"""Run scripts/*.test.sh for CI, skipping those listed in known-failing.txt.

Each test runs in its own process group and is killed (with its children,
e.g. ffmpeg) after TIMEOUT seconds. Fails if 0 tests ran or any test failed.
"""
import concurrent.futures as cf, os, re, signal, subprocess, sys, time

ROOT = subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip()
os.chdir(ROOT)
TIMEOUT = int(os.environ.get("CI_TEST_TIMEOUT", "300"))
JOBS = int(os.environ.get("CI_TEST_JOBS", "4"))

skip = set()
for line in open(".github/ci/known-failing.txt", encoding="utf8"):
    line = line.strip()
    if line and not line.startswith("#"):
        skip.add(line.split()[0])

files = subprocess.check_output(
    ["git", "ls-files", "-z", "scripts/*.test.sh", ":!:scripts/_archive/*", ":!:scripts/_pending/*"]
).decode().split("\0")
tests = [f for f in files if f and os.path.basename(f)[: -len(".test.sh")] not in skip]


def run(path):
    name = os.path.basename(path)[: -len(".test.sh")]
    t0 = time.time()
    p = subprocess.Popen(["bash", path], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, start_new_session=True)
    try:
        out, _ = p.communicate(timeout=TIMEOUT)
        status = "ok" if p.returncode == 0 else "FAIL"
    except subprocess.TimeoutExpired:
        os.killpg(p.pid, signal.SIGKILL)
        out, _ = p.communicate()
        status = "TIMEOUT"
    return name, status, int(time.time() - t0), out.decode("utf8", "replace")


bad = []
with cf.ThreadPoolExecutor(JOBS) as ex:
    for name, status, secs, out in ex.map(run, tests):
        print(f"{status:<8}{name} ({secs}s)", flush=True)
        if status != "ok":
            bad.append(name)
            print("\n".join(out.splitlines()[-25:]), flush=True)

print(f"\nran {len(tests)} · failed {len(bad)} · skipped {len(skip)}")
if not tests:
    sys.exit("0 tests ran")
if bad:
    sys.exit("failed: " + " ".join(bad))
