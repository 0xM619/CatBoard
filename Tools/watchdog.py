"""Exercise the actual capture run loop compiled with device operations removed."""
import signal
import subprocess
import time

subprocess.run(["swiftc", "-D", "SIMULATED_CAPTURE", "-module-cache-path", ".build/cache",
                "Sources/CatBoard/Hardware.swift", "Sources/CatBoard/Shortcut.swift",
                "Sources/CatBoard/DeviceService.swift", "Sources/CatBoard/Capture.swift", "Tools/main.swift",
                "-o", ".build/watchdog-test"], check=True)


def start(seconds):
    proc = subprocess.Popen([".build/watchdog-test", str(seconds)], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE)
    proc.stdin.write(b"1")
    proc.stdin.flush()
    assert proc.stdout.read(1) == b"\x01"
    return proc


for _ in range(100):
    proc = start(10)
    proc.stdin.close()
    assert proc.wait(timeout=2) == 0
print("100 simulated parent exits released capture")

proc = start(10)
assert proc.wait(timeout=5) == -signal.SIGALRM
print("Stalled parent triggered watchdog")

proc = start(4)
before = time.monotonic()
while proc.poll() is None and time.monotonic() - before < 5:
    proc.stdin.write(b"1")
    proc.stdin.flush()
    time.sleep(.25)
assert proc.wait(timeout=1) == 0 and 3.9 <= time.monotonic() - before < 5
print("Auto-release with healthy heartbeats")
