# Sleep Manager Agent Notes

## Project overview

Two-machine sleep/wake control over HTTP on a trusted LAN. One machine is the **waker** (always on), the other is the **sleeper** (can be suspended). Both run the same Flask app; only one blueprint (`waker_bp` or `sleeper_bp`) is registered per process, determined at startup by role resolution.

## Role resolution

Role is determined by matching the current hostname (and FQDN) against `[waker].name` / `[sleeper].name` in the config. A `ConfigurationError` is raised if the hostname matches neither or both. See `__init__.py:_resolve_role`.

## Configuration

- **Format:** TOML, loaded with `tomllib`
- **Path resolution:** `SLEEP_MANAGER_CONFIG_PATH` env var → `/etc/sleep-manager/sleep-manager-config.toml` → repo example fallback
- **Sections:** `[common]`, `[waker]`, `[sleeper]` (keys are lowercased at load time)
- **Required common key:** `api_key`
- **Optional common keys (have defaults):** `heartbeat_interval` (60s), `wake_timeout` (120s), `heartbeat_miss_threshold` (3)
- Both machines can share the same config file; role is resolved from the hostname at runtime.

## State machine (waker role only)

`SleeperStateMachine` (`sleep_manager/state_machine.py`) tracks sleeper reachability on the waker:

- States: `OFF → WAKING → ON`, `FAILED` if wake times out
- Transitions: `wake_requested()`, `heartbeat_received()`, `suspend_requested()`, `check_timeouts()`
- `check_timeouts()` is called every 10s by a daemon thread started in `create_app()`
- Stored at `app.extensions["state_machine"]`
- `_time_fn` is injectable for testing (pass `lambda: clock[0]` with a mutable list)

## Heartbeat protocol

The sleeper POSTs to `POST /waker/heartbeat` every `heartbeat_interval` seconds via a background thread started by `_start_heartbeat_sender(app)`. After `suspend_requested()`, the waker suppresses incoming heartbeats for `2 × heartbeat_interval` to prevent bounce-back to ON state.

## Authentication

All operational endpoints require `X-API-Key` matching `common.api_key`. Only `GET /` and `GET /health` are unauthenticated.

## Logging safety

- Never log `api_key`, `X-API-Key` header, or full request headers.
- Redact MAC addresses if they appear in log output.
- Do not log full config contents or raw exception messages that could reveal secrets or paths.
- Return generic error messages to clients; log detail server-side only.

## Testing

- Tests use the `make_config` fixture (`tests/conftest.py`), which writes a temp TOML and sets `SLEEP_MANAGER_CONFIG_PATH`. Any new config keys must be added to the template inside `_write_config`.
- `app.extensions["state_machine"]` is accessible in tests for state inspection/manipulation.
- Unit tests: `@pytest.mark.unit` in `test_sleeper.py`, `test_waker.py`, and others.
- Integration tests: `@pytest.mark.integration` in `test_integration.py`.
- Run all: `uv run tox -e test` | unit only: `uv run pytest -m unit`
- After changing dependencies in `pyproject.toml`, regenerate `uv.lock` and `requirements.txt` with `uv run tox -e deps` (do not run `uv lock` directly)
- Coverage threshold: 85%

## Commit messages and release notes

Short and factual. One to two sentences per change. No filler or marketing language.

## Pull requests

- `main` takes no direct pushes; every change arrives through a pull request. No review is required to merge.
- One pull request, one change. It's squash-merged, so it becomes one commit on `main` whose subject is the pull request's title. That commit is what the release is built from.
- Merges go through the merge queue: it puts a pull request on top of the latest `main`, runs the checks there, and merges it if they pass.
- The `ci` workflow checks a pull request, again in the merge queue, and `main` once more after the merge. Each area runs only when its paths changed (a change to `ci.yml` runs them all): `test` (tox and the release scripts) and `deb` (builds the package and runs `scripts/tests/deb-smoke.sh`). `gate` passes only if every job that ran passed; it's the one check the ruleset requires.

## Releases

- **One version, only in git tags `vX.Y.Z`.** Nothing in the repository holds it: builds read it from git (`scripts/version`; hatch-vcs for the Python package and `scripts/build-deb.sh`), so a release never edits a file. On a release tag a build reports `X.Y.Z`; anywhere else, `scripts/version` reports `X.Y.Z-dev.N+g<commit>` (N commits after the last release) and the Python and Debian packages `X.Y.(Z+1).devN`.
- **The pull request's labels pick the bump:**

  | Label | Bump | Example |
  |---|---|---|
  | none | minor | 2.2.0 → 2.3.0 |
  | `patch` | patch | 2.2.0 → 2.2.1 |
  | `major` | major | 2.2.0 → 3.0.0 |

  `major` wins over `patch` on one pull request. Dependabot's pull requests never count as `major` (it labels semver-major dependency updates that way); `.github/dependabot.yml` labels them `patch`. Labels are read when the release runs, so they can be changed up to the merge.
- **Every merge to `main` is a release.** The `release` workflow runs on each push to `main`:
  1. Pick the version (`scripts/release-version`): the last release's version, bumped once by the largest bump among the pull requests merged since.
  2. Tag the merge commit `vX.Y.Z`, locally.
  3. Build the Debian package (`scripts/build-deb.sh`) and smoke-test it (`scripts/tests/deb-smoke.sh`).
  4. Push the tag, and create the GitHub Release `vX.Y.Z` with the `.deb` attached and notes generated from the merged pull requests.
  5. Notify [debian-repo](https://github.com/honkeandpastrami/debian-repo), which publishes the `.deb` to the apt repository. This uses the `RELEASE_PUBLISH_TOKEN` secret.
- The tag is pushed only after everything is built and tested, so a failed release leaves no tag behind. Running the failed workflow again picks the same version; a run on a commit already tagged reuses its tag. Releases run one at a time.

## Tooling

- Python 3.11+, uv
- Lint: Ruff (`tox -e lint`)
- Type check: Ty (`tox -e typecheck`)
- Docs: Sphinx (`tox -e docs`)
