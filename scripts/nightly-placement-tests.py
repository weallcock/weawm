#!/usr/bin/env python3
"""Serialized placement batches through 06:00 and durable failure-free totals."""
import argparse
import datetime as dt
import fcntl
import json
import os
from pathlib import Path
import re
import secrets
import subprocess
import time

ROOT = Path(__file__).resolve().parents[1]
DATA = ROOT / 'build' / 'nightly-tests'
HARNESS = ROOT / 'build/WeaWMPlacementTestApp.app/Contents/MacOS/WeaWMPlacementTestApp'
DIAGNOSTIC_APP = ROOT / 'build/WeaWM.app'
APP = Path.home() / 'Applications/WeaWM.app'
BASELINE = 42778


def save(path, value):
    temp = path.with_suffix(path.suffix + '.tmp')
    temp.write_text(json.dumps(value, indent=2) + '\n')
    temp.replace(path)


def window(now, start_now=False):
    """Explicit manual starts run immediately until the next local 06:00."""
    end = now.replace(hour=6, minute=0, second=0, microsecond=0)
    if start_now and now >= end:
        end += dt.timedelta(days=1)
    return start_now or now.hour < 6, end


def result(base):
    text = ''
    for suffix in ('.log.previous', '.log'):
        path = Path(str(base) + suffix)
        if path.exists():
            text += path.read_text(errors='replace') + '\n'
    counts = [int(x) for x in re.findall(r'\bcompleted=(\d+)', text)]
    counts += [int(x) for x in re.findall(r'^PASS iteration=(\d+)\b', text, re.M)]
    verdict = 'incomplete'
    if re.search(r'^FAIL\b', text, re.M):
        verdict = 'failure'
    elif re.search(r'^STOP seed=', text, re.M):
        verdict = 'stopped'
    elif re.search(r'^PASS seed=', text, re.M):
        verdict = 'pass'
    return verdict, max(counts, default=0)


def check_in(night, final=False):
    """One bounded Codex check-in, never overlapping another check-in."""
    prompt = (
        'Read CODEX_HANDOFF.md and docs/NIGHTLY_TESTING.md. This is an authorized '
        'nightly testing check-in. Read only the current state at ' + str(night / 'state.json') +
        ' and the current report tails; inspect failure traces if present. '
        'Report progress, failures versus pauses, tonight completed exercises, '
        'and the cumulative failure-free streak. Do not change files, launch tests, '
        'restart apps, modify trust/credentials, publish, or start additional agents. '
        'The supervisor owns testing and summary accounting. Keep response short. '
        + ('This is the final nightly summary.' if final else 'This is a 15-minute status check.')
    )
    tag = 'final' if final else dt.datetime.now().strftime('%H%M%S')
    output = night / ('review-' + tag + '.md')
    log = night / ('review-' + tag + '.log')
    with log.open('w') as stream:
        try:
            completed = subprocess.run(
                ['/opt/homebrew/bin/codex', '--no-daemon', 'exec', '--approve-for-me',
                 '-C', str(ROOT), '-o', str(output), prompt],
                cwd=ROOT, stdout=stream, stderr=subprocess.STDOUT, timeout=180)
            return completed.returncode
        except (OSError, subprocess.TimeoutExpired) as error:
            stream.write('\nCheck-in unavailable: ' + str(error) + '\n')
            return -1


def report(night, state, aggregate):
    completed = sum(b.get('completed', 0) for b in state['batches'])
    state['completed'] = completed
    state['failure_free_streak'] = aggregate['streak']
    save(night / 'state.json', state)
    rows = ['# Nightly tests — ' + state['date'], '',
            'Status: **' + state['status'] + '**. Local time zone: ' + state['timezone'] + '.', '',
            f'Tonight: **{completed:,} completed exercises**. '
            f'Aggregate since last observed product failure: **{aggregate["streak"]:,} exercises**.', '',
            '| Batch | Screen | Windows | Seed | Completed | Result |',
            '|---:|---:|---:|---:|---:|---|']
    for index, batch in enumerate(state['batches'], 1):
        rows.append(f'| {index} | {batch["display"]} | {batch["windows"]} | {batch["seed"]} | '
                    f'{batch.get("completed", 0):,} | {batch["status"]} |')
    rows += ['', 'Historical baseline: 42,778 verified successful exercises through November 7, '
             '2026. Aborted/paused input is not counted. A product FAIL resets the streak; '
             'a deliberate stop, missed schedule or infrastructure error does not.', '',
             'Reports, bounded app traces and sample slots are retained by batch basename. '
             'New batches are admitted only before local 06:00; an admitted test may finish afterward.']
    (night / 'summary.md').write_text('\n'.join(rows) + '\n')


def run(start_now=False):
    DATA.mkdir(parents=True, exist_ok=True)
    with (DATA / 'supervisor.lock').open('w') as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print('Another nightly supervisor is already running.')
            return
        now = dt.datetime.now()
        allowed, end = window(now, start_now)
        if not allowed:
            print('Outside midnight–06:00; no tests launched.')
            return
        night = DATA / end.strftime('%Y-%m-%d')
        night.mkdir(exist_ok=True)
        if (night / 'state.json').exists():
            print('This night already has a run; not duplicating completed or interrupted work.')
            return
        aggregate_path = DATA / 'aggregate.json'
        aggregate = json.loads(aggregate_path.read_text()) if aggregate_path.exists() else {
            'streak': BASELINE, 'baseline': BASELINE, 'baseline_date': '2026-11-07'}
        state = {'date': end.date().isoformat(), 'timezone': time.tzname[time.localtime().tm_isdst],
                 'status': 'running', 'batches': [], 'started': now.isoformat()}
        save(DATA / 'current.json', {'directory': str(night)})
        power = subprocess.Popen(['/usr/bin/caffeinate', '-di', '-w', str(os.getpid())])
        reviewer = None
        next_check = time.monotonic() + 900
        try:
            while dt.datetime.now() < end:
                if (DATA / 'STOP').exists():
                    state['status'] = 'stopped by stop file'
                    break
                displays = json.loads(subprocess.check_output([str(HARNESS), '--list-displays'], text=True))
                if not displays:
                    raise RuntimeError('No available displays.')
                display = secrets.choice(displays)
                batch = {'display': display['index'], 'screen': display,
                         'windows': secrets.randbelow(20) + 1,
                         'seed': secrets.randbits(32), 'status': 'running', 'completed': 0}
                base = night / ('batch-' + str(len(state['batches']) + 1))
                batch['report'] = str(base)
                environment = os.environ.copy()
                environment.update(WEAWM_PLACEMENT_REPORT=str(base) + '.log',
                                   WEAWM_DIAGNOSTIC_REPORT=str(base) + '-app.log',
                                   WEAWM_PAUSE_SAMPLE_DIR=str(base) + '-samples',
                                   WEAWM_TEST_START_DEADLINE=str(int(end.timestamp())))
                command = ['bash', str(ROOT / 'scripts/run-diagnostic-placement-test.sh'), str(DIAGNOSTIC_APP),
                           '--overlay', 'on', '--tracing', 'on', '--sampling', 'on',
                           '--key-delay', '0', '--key-settling', '0', '--idle', '0',
                           '--coverage', 'all', '--iterations', '2000', '--stop-on-click',
                           '--display', str(batch['display']), '--windows', str(batch['windows']),
                           '--seed', str(batch['seed'])]
                if dt.datetime.now() >= end:
                    break
                state['batches'].append(batch)
                report(night, state, aggregate)
                with Path(str(base) + '-runner.log').open('w') as stream:
                    child = subprocess.Popen(command, cwd=ROOT, env=environment,
                                             stdout=stream, stderr=subprocess.STDOUT)
                    while child.poll() is None:
                        _, batch['completed'] = result(base)
                        # Streak accounting is committed only once per completed batch.
                        live_aggregate = dict(aggregate, streak=aggregate['streak'] + batch['completed'])
                        report(night, state, live_aggregate)
                        if time.monotonic() >= next_check:
                            if reviewer is None or not reviewer.is_alive():
                                # A thread waits for a separate, bounded Codex process;
                                # the supervisor continues owning the test deadline.
                                import threading
                                reviewer = threading.Thread(target=check_in, args=(night,), daemon=True)
                                reviewer.start()
                            next_check = time.monotonic() + 900
                        time.sleep(5)
                batch['status'], batch['completed'] = result(base)
                batch['exit'] = child.returncode
                aggregate['streak'] += batch['completed']
                if batch['status'] == 'failure':
                    aggregate['last_failure'] = {'night': state['date'], 'report': str(base)}
                    aggregate['streak'] = 0
                    state['status'] = 'product failure; halted'
                elif batch['status'] == 'stopped':
                    state['status'] = 'mouse stop; halted for tonight'
                elif child.returncode == 3 and batch['status'] == 'incomplete':
                    batch['status'] = 'not started: 06:00 cutoff'
                    state['status'] = 'complete: 06:00 cutoff'
                elif batch['status'] != 'pass' or child.returncode != 0:
                    state['status'] = 'infrastructure error; halted'
                save(aggregate_path, aggregate)
                report(night, state, aggregate)
                if state['status'] != 'running':
                    break
            if state['status'] == 'running':
                state['status'] = 'complete: 06:00 cutoff'
        except Exception as error:
            state['status'] = 'infrastructure error: ' + str(error)
        finally:
            state['finished'] = dt.datetime.now().isoformat()
            report(night, state, aggregate)
            # Restore ordinary app behavior only after the harness has exited.
            subprocess.run(['/usr/bin/osascript', '-e', 'tell application id "com.allcock.WeaWM" to quit'],
                           timeout=15, check=False, capture_output=True)
            subprocess.run(['/usr/bin/open', '-n', str(APP), '--env', 'WEAWM_GESTURE_DIAGNOSTICS=',
                            '--env', 'WEAWM_DIAGNOSTIC_SESSION=', '--env', 'WEAWM_DIAGNOSTIC_READY_FILE=',
                            '--env', 'WEAWM_PAUSE_SAMPLES=', '--env', 'WEAWM_TEST_OVERLAY='], check=False)
            power.terminate()
            power.wait(timeout=10)
            if reviewer is not None:
                reviewer.join(timeout=190)
            check_in(night, final=True)
            subprocess.run(['/usr/bin/osascript', '-e',
                            'display notification "Nightly tests finished; summary saved in build/nightly-tests." '
                            'with title "WeaWM nightly tests"'], check=False)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--dry-run', action='store_true')
    parser.add_argument('--start-now', action='store_true',
                        help='Explicitly start now and admit batches until the next local 06:00')
    args = parser.parse_args()
    if args.dry_run:
        allowed, end = window(dt.datetime.now(), args.start_now)
        print(json.dumps({'would_run_now': allowed, 'cutoff': end.isoformat(),
                          'baseline': BASELINE, 'batch_exercises': 2000,
                          'windows': [1, 20], 'check_seconds': 900}, indent=2))
    else:
        run(start_now=args.start_now)
