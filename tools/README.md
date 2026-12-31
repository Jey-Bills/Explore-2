# tools/ — Arena setup for REA

Scripts that take a fresh checkout of this repo to a working REA install, plus a
JavaScript smoke test. They live outside `scripts/` (REA's own) and never modify
REA's source.

Humans and future agents: run one command, then ask the user for the target.

```bash
bash tools/arena-setup.sh          # bootstrap + doctor, prints READY / NOT READY
source /tmp/rea-arena/env.sh       # put Node, JAVA_HOME and GHIDRA_INSTALL_DIR in your shell
bash tools/smoke-js.sh             # optional: JavaScript-lane smoke test
```

## What `arena-setup.sh` does

Each step checks whether its result already exists and skips it, so re-running is safe.

| Step | Action                                                                                                                                                                                                        | Skipped when                                                                                    |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| a    | Checks `node -v` against `engines.node` in `package.json`. If it is too old, installs `node-linux-x64@24.24.0` from the npm registry into `/tmp/node24`, outside the repo.                                    | system Node already satisfies the range, or `/tmp/node24` exists                                |
| b    | `npm ci --include=dev`, then `npm run build:cached`                                                                                                                                                           | `node_modules/.package-lock.json` exists (`build:cached` always runs; Turborepo makes it cheap) |
| c    | `node scripts/rea.mjs setup --yes --skill-client shared --skill`                                                                                                                                              | never (it updates the skill in place)                                                           |
| d    | If no JDK 25+ is found: Temurin 25 from GitHub releases, falling back to the `jdk4py` 25 wheel on PyPI. If `GHIDRA_INSTALL_DIR` is unset: Ghidra 12.2+ from the NSA GitHub release (or a local `GHIDRA_ZIP`). | a JDK 25+ or a valid Ghidra install is already present                                          |
| e    | `node scripts/rea.mjs doctor --json`, then a READY / NOT READY summary. Writes `/tmp/rea-arena/env.sh`.                                                                                                       | never                                                                                           |

The script exits 0 only when Ghidra is available. Other providers (Hopper, IDA,
Binary Ninja, JADX, Kuna) are optional and are listed but do not block READY.

## Runtime and disk (measured)

- Warm re-run (everything present): about 5–7 seconds measured. Cold run: `npm ci` about 16 seconds, first build about 18 seconds, plus the JDK and Ghidra downloads. Expect a few minutes overall when Ghidra is included.
- Node 24.24.0 (`/tmp/node24`): about 240 MB.
- JDK 25 (`jdk4py`, fallback): about 35 MB download. Temurin 25: about 141 MB download.
- Ghidra 12.2 release zip: about 570 MB download, about 1.2 GB extracted.
- `/tmp/rea-arena` (downloads, JDK, logs): about 140 MB without Ghidra; plus about 1.2 GB with Ghidra.
- Repo: `node_modules` about 760 MB and `dist` about 90 MB (both git-ignored).

Everything large goes to `/tmp`. Nothing binary is committed.

## Re-running

- `bash tools/arena-setup.sh` is always safe to repeat.
- To pick up a new REA version, run `git pull` first, then re-run. `build:cached` rebuilds what changed.
- To force a clean reinstall, delete `node_modules` and re-run (step b redoes `npm ci`).
- Logs are in `/tmp/rea-arena/`: `npm-ci.log`, `build.log`, `setup.log`, `doctor.json`.

## Pointing doctor at an engine the script does not install

The script only handles Ghidra and JDK. For any other engine, set its variable and re-run `doctor`:

| Engine           | Variable                      | Notes                                                                                  |
| ---------------- | ----------------------------- | -------------------------------------------------------------------------------------- |
| Ghidra           | `GHIDRA_INSTALL_DIR`          | Extracted 12.2+ release directory containing `support/analyzeHeadless`.                |
| Ghidra (offline) | `GHIDRA_ZIP`                  | Path to a local `ghidra_12.x_PUBLIC_*.zip`; the script unpacks it.                     |
| IDA              | `REA_IDA_MCP_CONFIG`          | Path to your upstream IDA MCP registration JSON. See `docs/providers/ida-provider.md`. |
| Binary Ninja     | `REA_BINARY_NINJA_MCP_CONFIG` | See `docs/providers/binary-ninja.md`.                                                  |
| JADX             | `REA_JADX_MCP_JAR`            | Absolute path to the `jadx-headless-mcp` 0.8.0 JAR (verify SHA-256 first).             |
| Kuna             | `REA_KUNA_COMMAND`            | Absolute path to a `kuna` executable.                                                  |
| Hopper           | `HOPPER_LAUNCHER_PATH`        | Supported hosts only; see `docs/getting-started/installation.md`.                      |

Example: `REA_JADX_MCP_JAR=/abs/path/jadx.jar node scripts/rea.mjs doctor`

REA never downloads or installs these engines itself. Get the user's approval
before installing any of them.

## Known limits in the sandbox this was built in

- The sandbox's Node is 22.22.3, below `engines` (`^22.23.4`). `.npmrc` sets `engine-strict=true`, so `npm ci` refuses to run on it. The script installs Node 24.24.0 to avoid this.
- Only GitHub API, `github.com` redirects to `codeload`, npm, and PyPI are reachable. GitHub release asset downloads redirect to `release-assets.githubusercontent.com`, which fails TLS here. This blocks both Temurin and Ghidra direct downloads. The JDK falls back to PyPI. Ghidra has no equivalent fallback, so supply `GHIDRA_ZIP`.
- Ghidra is not on npm or PyPI as a full distribution. Packages that claim to "provision Ghidra" download it at run time from the same blocked hosts.
