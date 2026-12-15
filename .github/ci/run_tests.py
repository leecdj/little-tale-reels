#!/usr/bin/env python3
"""Run the fast CI subset of scripts/*.test.sh (listed in fast-tests.txt).

Each test runs in its own process group and is killed (with its children,
e.g. ffmpeg) after TIMEOUT seconds. Fails if 0 tests ran or any test failed.
"""
import concurrent.futures as cf, os, re, signal, subprocess, sys, time

ROOT = subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip()
os.chdir(ROOT)
TIMEOUT = int(os.environ.get("CI_TEST_TIMEOUT", "300"))
JOBS = int(os.environ.get("CI_TEST_JOBS", "4"))

# CI runs only the fast tests listed in fast-tests.txt (each under ~10 s locally and
# green on the GitHub macOS runner). The full suite is local-only: ./scripts/run-tests.sh
names = [l.split()[0] for l in open(".github/ci/fast-tests.txt", encoding="utf8") if l.strip() and not l.startswith("#")]
tests = [f"scripts/{n}.test.sh" for n in names]
missing = [t for t in tests if not os.path.isfile(t)]
if missing:
    sys.exit("listed but missing: " + " ".join(missing))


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

print(f"\nran {len(tests)} · failed {len(bad)}")
if not tests:
    sys.exit("0 tests ran")
if bad:
    sys.exit("failed: " + " ".join(bad))
