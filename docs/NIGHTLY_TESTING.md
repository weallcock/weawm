# Nightly placement tests

Before starting, run `./scripts/build.sh diagnostics` to prepare the optimized `build/WeaWM.app` for the harness. The supervisor restores the installed app afterward.

Testing starts only when the user explicitly asks to start at sign-off. The
previous automatic midnight LaunchAgent is disabled. Use
`python3 scripts/nightly-placement-tests.py --start-now` for that authorized
start; do not launch it merely because the user discussed testing. It runs
immediately until the next local 06:00. Each finite batch has 2,000 mixed exercises,
a fresh random seed, a uniformly selected connected NSScreen, and 1–20 randomly
selected windows. Pacing is 0/0/0; overlay, tracing and bounded sampling are on.
With one window, scenarios requiring two windows are omitted by the harness.

No new harness starts at or after 06:00, including when app readiness or build
startup crosses the cutoff. An already running batch can finish afterward.
Display lists are refreshed before each batch. Display changes during a batch
use the harness's existing focus/Space checks; no parallel injection occurs.

Click the selected test display while its test Space is visible to stop the
current batch **and all remaining batches that night**. Finite batches use
`--stop-on-click` to preserve this control. Keystrokes do not stop tests. Loss of
focus, lock or Secure Input pauses injection. Leave the Mac logged in, unlocked,
lid open and powered; caffeinate prevents idle display/system sleep while the
supervisor is active. A persistent `build/nightly-tests/STOP` file prevents new
batches until removed, but does not interrupt an active batch.

Every 15 minutes the local supervisor starts one bounded Codex check-in using
`--no-daemon exec --approve-for-me` and default model settings. These read-only
checks inspect status and failure evidence; they do not launch additional tests
or edit code. Failures and deliberate mouse stops halt testing for that night.
Approval review, authentication, usage limits or connectivity may prevent a
model check-in; shell testing and deterministic reporting remain independent.
No sandbox or approval restrictions are bypassed.

Reports live in `build/nightly-tests/YYYY-MM-DD/`: `state.json`, `summary.md`,
per-batch reports/app traces/samples, check-in reviews and a final Codex review.
The final local desktop notification announces that the summary is ready.
Delivery into a particular chat is not guaranteed by this local scheduler.
Active per-batch logs/sample slots are bounded; completed batch directories
accumulate as preserved evidence and are not automatically deleted.

`aggregate.json` stores completed exercises since the last observed product
failure, starting from 42,778 verified successes through November 7, 2026.
The current batch's completed count is included in live summaries and committed
once on exit. A product `FAIL` resets the streak; infrastructure errors, pauses,
missed schedules and deliberate stops do not. Partial successful exercises before
a user stop count. The nightly report lists all completed exercises that night,
even when a later failure resets the aggregate streak. An abnormal supervisor
termination may leave an uncommitted partial batch; reconcile its report before
restarting. Locks prevent simultaneous supervisors, and an existing night's
state is never silently restarted.

The old midnight LaunchAgent is disabled persistently. There is no automatic
start while the user is away. The Mac must be awake/unlocked when starting;
the supervisor does not wake or unlock it.

Run `python3 scripts/nightly-placement-tests.py --dry-run` to inspect the time
gate without launching anything. Do not run the supervisor manually during an
active test. The signed harness must support `--list-displays` and
`--stop-on-click`; build it with `bash scripts/build-placement-test-app.sh debug`.

## Before leaving for the evening

Tell the agent to start tests before leaving. Keep the Mac powered, unlocked,
lid open and the harness focused. Avoid the sleep hot corner. The screen saver
and immediate authentication are IT-managed; do not change or bypass those
settings. If the session locks despite test activity, injection pauses until the
user unlocks it. Manual starting does not guarantee that IT idle policy will
allow an unattended session all night.

The runner establishes and releases its own caffeinate assertion. It does not
change lock or sleep preferences. The old local LaunchAgent label is
`com.allcock.weawm.nightly-tests`; it is unloaded and persistently disabled.
Only re-enable scheduled starts on an explicit future user request.
