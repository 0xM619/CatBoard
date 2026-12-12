"""Exercise the actual capture run loop compiled with device operations removed."""
import signal
import select
import struct
import subprocess
import time

subprocess.run(["swiftc", "-D", "SIMULATED_CAPTURE", "-module-cache-path", ".build/cache",
                "Sources/CatBoard/Hardware.swift", "Sources/CatBoard/Shortcut.swift",
                "Sources/CatBoard/DeviceService.swift", "Sources/CatBoard/Capture.swift", "Tools/main.swift",
                "-o", ".build/watchdog-test"], check=True)


def start(seconds, *args):
    proc = subprocess.Popen([".build/watchdog-test", str(seconds), *args], stdin=subprocess.PIPE,
                            stdout=subprocess.PIPE)
    proc.stdin.write(b"1")
    proc.stdin.flush()
    proc.deadline = struct.unpack("<d", proc.stdout.read(8))[0]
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

proc = start(120, "--extend")
proc.stdin.write(bytes([1, 2]))
proc.stdin.flush()
assert select.select([proc.stdout], [], [], 1)[0]
assert struct.unpack("<d", proc.stdout.read(8))[0] == proc.deadline + 1800
proc.stdin.close()
assert proc.wait(timeout=2) == 0
print("Extension acknowledged, then released on disconnect")

# Pause the worker while a fresh UI pulse is queued. A wake gap must win
# over the queued heartbeat, even before the three-second alarm fires.
proc = start(60)
proc.send_signal(signal.SIGSTOP)
try:
    time.sleep(2.2)
    proc.stdin.write(b"1")
    proc.stdin.flush()
finally:
    proc.send_signal(signal.SIGCONT)
assert proc.wait(timeout=2) == 0
print("Suspended capture released after resume despite queued heartbeat")

proc = start(60)
proc.kill()
assert proc.wait(timeout=2) == -signal.SIGKILL
assert proc.stdout.read() == b""
replacement = start(10)
replacement.stdin.close()
assert replacement.wait(timeout=2) == 0
print("Worker crash closed the channel and a fresh session started")
