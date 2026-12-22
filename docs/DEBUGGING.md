# Debugging

[Project overview](../README.md) · [Testing](TESTING.md) · [Installation](INSTALL.md)

Use this guide when gestures stop working, overlays appear late, placements seem
constrained, or a live harness run pauses or fails. Begin with the symptom below;
enable detailed diagnostics only when ordinary checks do not explain it.

## Start with the symptom

| Symptom | First check | Next evidence |
| --- | --- | --- |
| No overlay or placement | WeaWM menu: Accessibility status and Secure Input help; release all keys and try a fresh gesture | Secure Input utility, then unified logs |
| Overlay or placement arrives late | Temporarily turn off Show Overlay in the menu and compare the same paced workload | Marked stage timings and automatic pause samples |
| Placement differs or reports size limits | Try a larger region; check the app's minimum size and usable display frame | Requested/actual frame records |
| `0` restores the wrong frame | Check whether an ordinary placement cleared that window's history | Focus matrix and native identity records |
| Harness stops making progress | Read its final records: PASS, STOP, FAIL, or PAUSE | Foreground app/Space, session, Secure Input, then paired app trace |

For ordinary application logs, run `./scripts/logs.sh` in a Terminal and reproduce
the issue. This streams the `com.allcock.WeaWM` unified-log subsystem at info
level; Control-C ends the stream. Permission recovery and signing checks are in
[Installation](INSTALL.md#accessibility). Avoid resetting permission before
checking that only the intended, consistently signed app is running.

## Secure Input and recovery

macOS Secure Event Input protects sensitive typing and can withhold selection
keys from WeaWM's event tap. Effects can depend on the focused application and
context; enabling it in Terminal need not prevent gestures in every other app.
A registry PID alone does not establish either active state or ownership.

Run this from an ordinary, unsandboxed Terminal while the symptom is present:

```bash
./scripts/secure-input-owner.sh
```

The utility queries the Carbon `IsSecureEventInputEnabled` API using Swift, then
prints registry PID hints with process names. Sandboxed API checks can incorrectly
report disabled. Registry hints can be stale, missing, or from another session;
do not treat them as proof or automatically terminate a hinted process. Exit 0
means the query succeeded, whether enabled or disabled; 2 means usage or query
failure. The result describes the instant of the check, not an earlier failure.

Recover in this order, stopping when a fresh gesture works:

1. Finish or dismiss authentication prompts and focus an ordinary document.
2. If Terminal's **Terminal → Secure Keyboard Entry** is checked, uncheck it when
   no longer needed. Test while Terminal is frontmost, then try another app.
3. If a particular app appears to retain Secure Input, save its work and quit and
   reopen that app.
4. Try locking and unlocking. If it persists, save work and log out and back in.
5. Restart only as a last resort.

WeaWM checks on input and every two seconds, cancels an active gesture when Secure
Input is detected, and resumes automatically after it clears. A blocked notice
is rate-limited to once per eight seconds when that path is reached; if macOS
withholds events entirely, absence of a notice does not rule out Secure Input.
Use the mouse-accessible Secure Input help item in the WeaWM menu. A fresh gesture
is required after recovery; partial selections are discarded.

## Harness pause, stop and failure

The harness controls real foreground keyboard gestures and only creates/closes
its own windows. It cannot exercise those gestures while you type in another
app. Focus/Space loss, an inactive login session or Secure Input pauses injection;
return to the test app through Mission Control, the Dock or Command-Tab. It
retries interrupted exercises after return. Sleep suspends execution.

A mouse click on the selected display stops continuous mode only while the test
Space is visible. Other-display clicks and keystrokes do not stop it. Read the
final record rather than infer a failure from missing windows:

- `PASS seed=… completed=…`: requested finite run completed.
- `STOP … reason=…`: deliberate stop, with completed count.
- `FAIL …`: failure, with the iteration, gesture and frame context where available.
- `PAUSE …`: waiting for focus/session/Secure Input; look for a later `RESUME`.

The runner prints `Full log path: …` after a completed invocation. Preserve the
report and its `.previous` segment before reusing paths. `SCREEN_CHANGE` records
report window screen notifications, not a complete recording of every transition.
See [Testing](TESTING.md) for coverage scopes, pacing, permissions and controls.

## Correlated placement diagnostics

Build the optimized diagnostics app first, then use the diagnostic runner from the repository root.
The following is a finite full-coverage run; choose the display index for your
empty test Space (`2` is an example):

```bash
./scripts/build.sh diagnostics
caffeinate -di ./scripts/run-diagnostic-placement-test.sh \
  "$PWD/build/WeaWM.app" \
  --seed 54321 --iterations 73 --windows 20 --display 2 \
  --key-delay 20 --key-settling 125 --idle 500-1500
```

The runner restarts WeaWM with tracing enabled by default and verifies a fresh startup readiness
record with an enabled tap and Accessibility permission before starting the test.
It leaves that WeaWM running after the test ends. `-di` prevents idle display and
system sleep while the runner is active; locking still pauses the harness.

Reports in the harness `build/` directory:

- `WeaWMPlacementTest.log`: epoch time and monotonic uptime on every line;
  SEND/SENT/PASS include a per-attempt gesture sequence, expected event counts,
  target test window and expected/observed frames.
- `WeaWMGestureDiagnostics.log`: received marked event kinds, activation,
  capture, selections, deferred batches, commit requests/results, tap recovery,
  and health snapshots. Match `gesture=N` and timestamps to the harness report.

Each report retains one 5 MiB current file and one 5 MiB `.previous` segment:
**20 MiB total for both report pairs**. Rotation retains the run/seed context.

Only debug and optimized diagnostics builds include harness acknowledgements and diagnostic hooks. Release builds omit both.

Detailed app tracing is opt-in through `WEAWM_GESTURE_DIAGNOSTICS`; ordinary
unmarked typing is excluded. Logs contain no key identities, text, window titles,
or document contents. Marked test stages include process IDs and local window identities and
geometry for target verification. App file writes run on a background serial
queue with at most 2048 pending entries; overload records TRACE_DROPPED, and a
write failure disables tracing and emits an error to the unified log. These
conditions limit conclusions and must not be mistaken for lost keyboard events.
No received entries for a sent gesture, activation without selection, a discarded
batch, and a completed frame mutation are distinguishable outcomes; the logs
alone do not establish why macOS withheld or redirected an event.

### Timeout stage timing

Marked gestures include `stage-begin`/`stage-end` around target capture,
validation, overlay show/update/draw/dismiss, and commit application. Individual
AX calls have `ax-begin`/`ax-end` entries naming the attribute or mutation (never
attribute contents). `batch-queue-delay` measures the wait before deferred work;
`tap-callback-end` measures the full callback apart from its final timing record.
A separate 250 ms probe reports main-queue delays >=50 ms and outstanding probes
>=250 ms (at most one report per second while blocked). It keeps only one pending
main-queue probe. These probes run only with diagnostics enabled, retain the
existing bounded writer, and do not perform disk I/O in the event callback.
A long stage or AX call localizes a delay; a probe delay alone does not identify
the operation responsible. The harness still fails missed placements normally.

### Trace controls and interpretation

For the post-cancellation rearming investigation, run:

```bash
bash scripts/run-rearming-reproduction.sh "$PWD/build/WeaWM.app"
```

This runs one full 73-exercise cycle with seed 54321 (including the observed
second-exercise failure), then 80 cancellation exercises, with the overlay on,
20 windows, display 2, and all three pacing values zero. Each phase starts a
fresh traced app and saves separate timestamped `rearming-*` logs and samples.
The second phase runs even if the first fails; the combined exit status preserves
either failure. It is finite. No rearming reset, timeout extension or replay is
performed to turn a failure into a pass.

`input-tracking` records before/after state counts, bypass state and whether each
configured chord is satisfied. Tagged harness events and untagged events while
bypassed are recorded. Completion and tap lifecycle records correlate timing
and health; input-state snapshots are recorded around gesture handling, avoiding
coordinator reads from native lifecycle callbacks. Key identities and typed text
are not included. These records help
distinguish a bypass held by unreleased mapped/unmapped keys from incomplete
modifier/chord recognition. Counts do not establish which physical key was held.

For a finite zero-delay comparison (2,000 exercises per overlay setting):

```bash
bash scripts/run-zero-overlay-comparison.sh "$PWD/build/WeaWM.app"
```

It runs overlay on, then off, with seed 54321, full coverage, 20 windows and
display 2. Both runs use tracing/sampling, separate timestamped bounded reports,
and the unchanged five-second completion timeout. Failures remain failures; the
second comparison runs even if the first fails. An optional second argument
changes the exercise count. Keep the harness focused; there are no gesture retries
on completion failure. The final app remains traced with overlay off.

The diagnostic runner's `--overlay on|off` overrides only that process via
`WEAWM_TEST_OVERLAY`; it does not edit configuration. Readiness records the
effective overlay state. Omit the option to use the configured setting.

Completion records correlate by random `token`: harness `SYNC_SEND`, app
`sync-marker-received`, app `sync-ack-post-begin/end`, harness
`SYNC_ACK_RECEIVED` and `SYNC`. `SYNC_TIMEOUT` preserves the token and elapsed
time. A missing marker receipt differs from an acknowledgement posted but not
received. `tap-observed-change` records where a health change was noticed;
`tap-native-*` and `tap-restart-request` distinguish native recovery and polling
restarts. Observation time is not necessarily the time macOS disabled the tap.

`--tracing on` and `--sampling on` are the diagnostic runner defaults. Use
`--sampling off` for stage records without stack samples. `--tracing off` disables
both detailed tracing and sampling; the readiness handshake remains. The ordinary
placement runner leaves the current app's diagnostic settings unchanged.

Set `WEAWM_PLACEMENT_REPORT` and `WEAWM_DIAGNOSTIC_REPORT` to distinct paths in
existing directories to preserve named runs. `WEAWM_PAUSE_SAMPLE_DIR` overrides
the sample directory. Every separate report pair has its own disk bound; named
historical copies accumulate independently. Existing report paths cause a warning
and ten-second cancellation window before replacement.

Correlate `gesture=N` and timestamps within one app run and harness invocation.
Harness `SEND` records intent, `SENT` confirms posting finished, and `PASS` or
`STEP_PASS` confirms observed frames. App `received`, `capture-target`, `handled`,
`batch-apply`, `commit-start` and `frame-result` locate progress. Cancellation
should show `effects=cancel,dismiss,release` without a commit. `batch-discarded`
can be correct after interruption. `tap-disabled`/`tap-recovery` show tap health.
Missing trace entries can reflect blocked delivery, writer overload or a write
failure; a trace alone cannot assign blame to macOS or another process.

To return to ordinary use, quit the diagnostic instance and launch the installed
app normally, without diagnostic environment variables. Stopping the harness
alone leaves diagnostic WeaWM running.

## Automatic pause stack samples

The diagnostic runner enables sampling with tracing on by default. Pass
`--sampling off` to keep stage logs without samples; tracing off always disables
sampling too. `WEAWM_PAUSE_SAMPLE_DIR` overrides the default harness
`build/WeaWMPauseSamples` directory. The app itself requires both trace and
`WEAWM_PAUSE_SAMPLES` paths; ordinary untraced use has no probe or sampler.

A background probe detects a main-queue request pending at least 250 ms. An
independent worker launches `/usr/bin/sample PID 1 10 -file /dev/stdout` (one
second, 10 ms interval). Only one sampler runs at a time, with 60 s cooldown and
at most one sample per stalled probe. An 8 s watchdog terminates a hung sampler,
then force-kills it after 2 s if necessary. No elevated helper or security setting
changes are made. Permission/launch failures are logged, not bypassed.

`sample-start`, `sample-finish`, `sample-error` and `sample-timeout` correlate
with trace timestamps. Three rotating `pause-0.txt` through `pause-2.txt` slots
retain at most 2 MiB each (6 MiB total). Output is drained but truncated in memory
at the cap; the trace reports truncation. Atomic replacement can temporarily
use one additional 2 MiB file. Combined retained default app/harness logs+samples
are at most 26 MiB; named historical copies are additional. Samples include thread
stacks, binary/module paths and process metadata. They are not text/key capture,
but should be reviewed before sharing externally.

A two-second deliberate validation pause is available only when sampling and
tracing are configured and `WEAWM_VALIDATE_PAUSE_SAMPLER=1` is set on app launch.
It runs once, two seconds after startup; do not use this flag in ordinary tests.
The runner explicitly clears it. Verify a sample overlaps validation-pause and
contains the sleeping main-thread stack, then relaunch without the flag.

Sampling adds overhead and startup latency; it may miss a short pause or alter
timing. A stack can localize what WeaWM is doing but does not by itself establish
whether endpoint security software, another process, or scheduling caused a wait.

## Overlay reuse and compositing

The overlay retains one nonactivating, mouse-transparent panel across gestures.
Static grid geometry and tight text layers are reused while mode, labels, size,
or backing scale stay unchanged. Selection updates mutate only layer colors,
outline path and focus/cancel state, with implicit animations disabled; duplicate
selections do not schedule visual updates. No custom full-screen bitmap draw is
performed per key. AppKit tests create views without displaying panels and cover
cache invalidation, neutral resets and stable layer identities.

Live checks: activate/release repeatedly in quarters and thirds modes; verify labels,
valid/invalid selection colors, outlines around adjacent quarters, Focus / Restore highlight
and cancellation notice. Reactivation must start neutral. Move between displays
and change configuration to verify scale/geometry/labels refresh. Trace should
show one `overlay-panel created` per app launch and `overlay-cache rebuilt=false`
on repeated same-layout gestures. Repeat the established long paced test with
Show Overlay enabled; a short pass does not establish long-term responsiveness.

## Window identity and Focus / Restore

Core tests verify fresh references after geometry changes, coincident windows,
intentional hash collisions, closure, PID reuse and capacity failure. Adapter
coverage verifies CFEqual across separately created native AX references. The
live harness's Focus cases must verify stable restore through fresh window
lookups, two expanded windows sharing geometry, manual adjustments, and
interleaved placements. After the test process closes its windows/exits, diagnostic
`identity-retired` records should show stale saved identities being cleared.
The private geometry-to-CG-number heuristic has been removed. App `identity=`
is now a local monotonic native-element token, not `targetWindowNumber=` from the
harness; do not compare their numeric values as if they were the same namespace.

## Privacy and storage

Normal use has no detailed diagnostic file writer, main-queue probe or sampler.
The trace records marked harness gestures plus lifecycle/health state; it does
not record ordinary typed key identities or text. Harness reports do name the
synthetic test selections and include geometry, PID and test window number.
Neither captures window titles or document contents. Stack samples contain
thread stacks, binary/module paths and process metadata; review these artifacts
before sharing them.

| Retained artifact | Default bound |
| --- | --- |
| Harness report + `.previous` | 10 MiB |
| App trace + `.previous` | 10 MiB |
| Three pause sample slots | 6 MiB |
| Combined active artifacts | 26 MiB |

Atomic sample replacement can temporarily use another 2 MiB. Historical copies,
unified logs, build products and any manually redirected console output are
outside this bound. No diagnostic data is uploaded by WeaWM.

## Implementation map and retained hooks

These tools remain available for local troubleshooting. They are opt-in and the
live harness is excluded from ordinary tests and CI. The deliberate pause hook
is retained to validate sampling, requires both tracing and sampling paths plus
its explicit flag, and is cleared by the diagnostic runner.

| Component | Responsibility |
| --- | --- |
| [scripts/secure-input-owner.sh](../scripts/secure-input-owner.sh) | API active-state check and advisory registry/process hints |
| [Sources/WeaWMCore/InputSafety.swift](../Sources/WeaWMCore/InputSafety.swift) | Secure Input, permission, tap and cancellation decisions |
| [Sources/WeaWM/KeyboardTap.swift](../Sources/WeaWM/KeyboardTap.swift) | Physical modifier decoding, marked event IDs, tap recovery |
| [Sources/WeaWM/AppController.swift](../Sources/WeaWM/AppController.swift) | Health polling, notices, deferred effects, readiness, trace stages |
| [Sources/WeaWM/GestureDiagnostics.swift](../Sources/WeaWM/GestureDiagnostics.swift) | Bounded async writer, main-queue probe, optional validation pause |
| [Sources/WeaWM/PauseSampler.swift](../Sources/WeaWM/PauseSampler.swift) | Sample process, independent worker, watchdog and rotation |
| [Sources/WeaWMCore/PauseSampling.swift](../Sources/WeaWMCore/PauseSampling.swift) | Cooldown/single-flight gate and bounded output buffer |
| [Sources/WeaWMCore/BoundedReport.swift](../Sources/WeaWMCore/BoundedReport.swift) | Current/previous report rotation |
| [Sources/WeaWM/Presentation.swift](../Sources/WeaWM/Presentation.swift) | Reused panel and layer overlay |
| [Sources/WeaWM/AccessibilityWindowIdentities.swift](../Sources/WeaWM/AccessibilityWindowIdentities.swift) | Native identity lifecycle and destruction observers |
| [Sources/WeaWMCore/NativeWindowIdentityStore.swift](../Sources/WeaWMCore/NativeWindowIdentityStore.swift) | Retained equality registry and monotonic tokens |
| [Sources/WeaWMPlacementTestApp/main.swift](../Sources/WeaWMPlacementTestApp/main.swift) | Owned windows, paced injection, frame assertions, pause/stop |
| [scripts/run-diagnostic-placement-test.sh](../scripts/run-diagnostic-placement-test.sh) | App restart, readiness handshake and diagnostic environment |

| App environment variable | Purpose |
| --- | --- |
| `WEAWM_GESTURE_DIAGNOSTICS` | Nonempty trace file path enables diagnostics and probe |
| `WEAWM_PAUSE_SAMPLES` | Nonempty sample directory, effective only with diagnostics |
| `WEAWM_VALIDATE_PAUSE_SAMPLER=1` | One deliberate two-second main-thread pause, only with sampler enabled |
| `WEAWM_DIAGNOSTIC_SESSION` | Runner's fresh readiness correlation ID |
| `WEAWM_DIAGNOSTIC_READY_FILE` | Atomic readiness output checked by runner |

The readiness variables also work when tracing is off. Use the runner for normal
diagnostic sessions; it sets these consistently. Stage and sample timestamps
localize work but do not establish that endpoint security software or another
process caused a wait. No security settings are changed by these tools.
