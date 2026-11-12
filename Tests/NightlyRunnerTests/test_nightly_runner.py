import datetime as dt
import importlib.util
from pathlib import Path
import tempfile
import unittest
from unittest.mock import MagicMock, patch

spec = importlib.util.spec_from_file_location('nightly', Path(__file__).resolve().parents[2] / 'scripts/nightly-placement-tests.py')
nightly = importlib.util.module_from_spec(spec)
spec.loader.exec_module(nightly)


class NightlyTests(unittest.TestCase):
    def test_exact_local_time_boundaries(self):
        for hour, minute, second, allowed in [(0, 0, 0, True), (5, 59, 59, True),
                                              (6, 0, 0, False), (23, 59, 59, False)]:
            now = dt.datetime(2026, 11, 11, hour, minute, second)
            actual, end = nightly.window(now)
            self.assertEqual(actual, allowed)
            self.assertEqual(end, dt.datetime(2026, 11, 11, 6))

    def test_manual_evening_start_finishes_next_morning(self):
        now = dt.datetime(2026, 11, 10, 20, 30)
        allowed, end = nightly.window(now, start_now=True)
        self.assertTrue(allowed)
        self.assertEqual(end, dt.datetime(2026, 11, 11, 6))
        allowed, end = nightly.window(dt.datetime(2026, 11, 11, 2), start_now=True)
        self.assertTrue(allowed)
        self.assertEqual(end, dt.datetime(2026, 11, 11, 6))

    def test_rotation_preserves_count_and_failure_verdict(self):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory) / 'batch'
            Path(str(base) + '.log.previous').write_text('PASS iteration=1700 gesture=4000\n')
            Path(str(base) + '.log').write_text('CONTINUE seed=42 completed=1701 log rotated\nFAIL seed=42: ACK timed out\n')
            self.assertEqual(nightly.result(base), ('failure', 1701))

    def test_stop_and_pause_are_not_failures(self):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory) / 'batch'
            path = Path(str(base) + '.log')
            path.write_text('PASS iteration=9 gesture=35\nPAUSE focus changed\nSTOP seed=42 completed=9 reason=mouse\n')
            self.assertEqual(nightly.result(base), ('stopped', 9))
            path.write_text('PASS iteration=9 gesture=35\nPAUSE focus changed\n')
            self.assertEqual(nightly.result(base), ('incomplete', 9))
            path.write_text('PASS iteration=73 gesture=160\nPASS seed=42 completed=73\n')
            self.assertEqual(nightly.result(base), ('pass', 73))

    def test_missing_report_does_not_invent_failure_or_success(self):
        with tempfile.TemporaryDirectory() as directory:
            self.assertEqual(nightly.result(Path(directory) / 'missing'), ('incomplete', 0))

    def test_atomic_state_and_summary_keep_partial_counts(self):
        with tempfile.TemporaryDirectory() as directory:
            night = Path(directory)
            state = dict(date='2026-11-11', timezone='CST', status='running', batches=[
                dict(display=0, windows=1, seed=7, completed=9, status='stopped')])
            nightly.report(night, state, dict(streak=42787))
            self.assertIn('42,787', (night / 'summary.md').read_text())
            self.assertEqual(state['completed'], 9)
            self.assertFalse((night / 'state.json.tmp').exists())


    def simulate_night(self, log, exit_code):
        class Clock(dt.datetime):
            calls = 0
            @classmethod
            def now(cls):
                cls.calls += 1
                return cls(2026, 11, 11, 0 if cls.calls <= 3 else 6)
        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory)
            night = data / '2026-11-11'
            night.mkdir()
            if log is not None:
                (night / 'batch-1.log').write_text(log)
            power, child = MagicMock(), MagicMock()
            child.poll.return_value = exit_code
            child.returncode = exit_code
            with patch.object(nightly, 'DATA', data), \
                 patch.object(nightly.dt, 'datetime', Clock), \
                 patch.object(nightly.subprocess, 'Popen', side_effect=[power, child]) as popen, \
                 patch.object(nightly.subprocess, 'check_output', return_value='[{"index": 0}]'), \
                 patch.object(nightly.subprocess, 'run'), patch.object(nightly, 'check_in'):
                nightly.run()
                self.assertEqual(popen.call_count, 2, 'No new batch admitted at 06:00')
                command = popen.call_args_list[1].args[0]
                self.assertIn('--stop-on-click', command)
                windows = int(command[command.index('--windows') + 1])
                self.assertTrue(1 <= windows <= 20)
            return (nightly.json.loads((night / 'state.json').read_text()),
                    nightly.json.loads((data / 'aggregate.json').read_text()))

    def test_full_night_admission_and_streak_accounting(self):
        state, aggregate = self.simulate_night('PASS seed=7 completed=2000\n', 0)
        self.assertEqual(state['status'], 'complete: 06:00 cutoff')
        self.assertEqual(aggregate['streak'], 44778)
        self.assertEqual(state['completed'], 2000)

    def test_product_failure_resets_streak_and_halts(self):
        state, aggregate = self.simulate_night('PASS iteration=9 gesture=35\nFAIL seed=7: timeout\n', 1)
        self.assertEqual(state['status'], 'product failure; halted')
        self.assertEqual(state['completed'], 9)
        self.assertEqual(aggregate['streak'], 0)

    def test_mouse_stop_counts_partial_success_and_halts(self):
        state, aggregate = self.simulate_night('STOP seed=7 completed=9 reason=mouse\n', 0)
        self.assertEqual(state['status'], 'mouse stop; halted for tonight')
        self.assertEqual(aggregate['streak'], 42787)

    def test_delayed_start_cutoff_preserves_streak(self):
        state, aggregate = self.simulate_night(None, 3)
        self.assertEqual(state['status'], 'complete: 06:00 cutoff')
        self.assertEqual(aggregate['streak'], 42778)

    def test_infrastructure_error_does_not_reset_streak(self):
        state, aggregate = self.simulate_night(None, 1)
        self.assertEqual(state['status'], 'infrastructure error; halted')
        self.assertEqual(aggregate['streak'], 42778)


if __name__ == '__main__':
    unittest.main()
