#!/usr/bin/env python3
"""Próby z zabijaniem procesu w trakcie przełączania szyfrowania bazy (F-09).

    tool/database_cipher_kill.py [--trials N] [--rows N] [--dir KATALOG] [--keep]

Każda próba uruchamia osobny proces `flutter test test/storage/database_cipher_kill_child.dart`
na tych samych plikach i zabija go sygnałem SIGKILL w losowej chwili: zwykle w trakcie
przełączania (po znaczniku CONV), czasem przy starcie i dokańczaniu przerwanej zmiany.
Następna próba sprawdza stan po zabiciu (otwarcie, komplet potwierdzonych wierszy, brak
jawnej treści po dokończeniu zmiany). Wynik: liczba prób i wpisów OK/FAIL z results.log.

Polecenie SDK: zmienna FLUTTER (domyślnie `flutter` z PATH).
"""

import argparse
import os
import random
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHILD = "test/storage/database_cipher_kill_child.dart"


def read_events(path):
    try:
        with open(path, encoding="utf-8") as f:
            return [line.split(" ", 1) for line in f.read().splitlines() if line]
    except FileNotFoundError:
        return []


def durations(events):
    """Czasy pełnych przełączeń (od CONV do CONVDONE) w sekundach."""
    out = []
    begun = None
    for stamp, text in events:
        if text.startswith("CONV "):
            begun = int(stamp)
        elif text == "CONVDONE" and begun is not None:
            out.append((int(stamp) - begun) / 1e6)
            begun = None
    return out


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--trials", type=int, default=50)
    parser.add_argument("--rows", type=int, default=200000)
    parser.add_argument("--dir")
    parser.add_argument("--keep", action="store_true")
    parser.add_argument("--seed", type=int)
    args = parser.parse_args()
    rng = random.Random(args.seed)
    work = args.dir or tempfile.mkdtemp(prefix="f42-kill-")
    os.makedirs(work, exist_ok=True)
    events_path = os.path.join(work, "events")
    flutter = os.environ.get("FLUTTER", "flutter")
    env = dict(os.environ, F42_KILL_DIR=work, F42_KILL_ROWS=str(args.rows))
    kills = {"conv": 0, "start": 0}
    failed_starts = 0
    steps = {}
    for trial in range(args.trials):
        all_events = read_events(events_path)
        conv_times = durations(all_events)
        start_offset = len(all_events)
        proc = subprocess.Popen(
            [flutter, "test", "--no-pub", CHILD],
            cwd=ROOT,
            env=env,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
        child_pid = None
        mode = "start" if rng.random() < 0.25 else "conv"
        deadline = time.monotonic() + 600
        kill_at = None
        conv_start = None
        status = "?"
        while time.monotonic() < deadline:
            events = read_events(events_path)[start_offset:]
            for _, text in events:
                if text.startswith("PID "):
                    child_pid = int(text.split()[1])
            texts = [t for _, t in events]
            if "FAIL" in texts:
                status = "FAIL"
                break
            if child_pid and kill_at is None:
                if mode == "start" and any(t in ("RECONCILE",) for t in texts):
                    kill_at = time.monotonic() + rng.uniform(0, 2.0)
                elif mode == "conv":
                    if any(t.startswith("CONV ") for t in texts):
                        conv_start = time.monotonic()
                        span = max(conv_times[-6:]) if conv_times else 3.0
                        kill_at = conv_start + rng.uniform(0, span * 1.15)
            if kill_at is not None and time.monotonic() >= kill_at:
                os.kill(child_pid, signal.SIGKILL)
                kills[mode] += 1
                status = "killed"
                break
            if proc.poll() is not None:
                status = "exited"
                break
            time.sleep(0.01)
        try:
            proc.wait(timeout=60)
        except subprocess.TimeoutExpired:
            proc.kill()
            proc.wait()
        phase = [t for _, t in read_events(events_path)[start_offset:]]
        if status == "killed":
            last = next(
                (t for t in reversed(phase) if t.startswith(("STEP ", "CONV", "READY", "RECONCILE"))),
                "start",
            )
            if last.startswith("CONV ") or last == "READY":
                last = "zapisy"
            steps[last] = steps.get(last, 0) + 1
        print(
            f"próba {trial + 1}: {status} ({mode}), ostatnie zdarzenia: {phase[-3:]}",
            flush=True,
        )
        if status == "exited" and not phase:
            # Proces skończył się przed startem testu (np. kompilacja): jeszcze raz.
            failed_starts += 1
            if failed_starts < 3:
                continue
        if status in ("FAIL", "exited", "?"):
            break
        failed_starts = 0
    # Ostatnie uruchomienie bez zabijania sprawdza stan po ostatniej próbie.
    start_offset = len(read_events(events_path))
    proc = subprocess.Popen(
        [flutter, "test", "--no-pub", CHILD],
        cwd=ROOT,
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    while True:
        texts = [t for _, t in read_events(events_path)[start_offset:]]
        pid_line = [t for t in texts if t.startswith("PID ")]
        if "READY" in texts or "FAIL" in texts or proc.poll() is not None:
            break
        time.sleep(0.05)
    if pid_line and proc.poll() is None:
        os.kill(int(pid_line[0].split()[1]), signal.SIGKILL)
    proc.wait()
    with open(os.path.join(work, "results.log"), encoding="utf-8") as f:
        results = f.read().splitlines()
    ok = sum(1 for r in results if r.startswith("OK"))
    failed = [r for r in results if r.startswith("FAIL")]
    print(f"zabicia: {kills}, sprawdzenia OK: {ok}, FAIL: {len(failed)}")
    print(f"krok w chwili zabicia: {steps}")
    for line in failed:
        print(line)
    times = durations(read_events(events_path))
    print(f"czasy przełączania [s]: {[round(t, 2) for t in times[:10]]}")
    if not args.keep and not args.dir:
        shutil.rmtree(work)
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
