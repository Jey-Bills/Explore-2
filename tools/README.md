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

| Step | Action                                                                                                                                                                                                       | Skipped when                                                                                    |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------- |
| a    | Checks `node -v` against `engines.node` in `package.json`. If it is too old, installs `node-linux-x64@24.24.0` from the npm registry into `/tmp/node24`, outside the repo.                                   | system Node already satisfies the range, or `/tmp/node24` exists                                |
| b    | `npm ci --include=dev`, then `npm run build:cached`                                                                                                                                                          | `node_modules/.package-lock.json` exists (`build:cached` always runs; Turborepo makes it cheap) |
| c    | `node scripts/rea.mjs setup --yes --skill-client shared --skill`                                                                                                                                             | never (it updates the skill in place)                                                           |
| d    | If no JDK 25+ is found: Temurin 25 from GitHub releases, falling back to the `jdk4py` 25 wheel on PyPI. If `GHIDRA_INSTALL_DIR` is unset: Ghidra 12.2+ from the NSA GitHub release, or a local `GHIDRA_ZIP`. | a JDK 25+ or a valid Ghidra install is already present                                          |
| e    | `node scripts/rea.mjs doctor --json`, then a READY / NOT READY summary. Writes `/tmp/rea-arena/env.sh`.                                                                                                      | never                                                                                           |

The script exits 0 only when Ghidra is available. Other providers (Hopper, IDA,
Binary Ninja, JADX, Kuna) are optional and are listed but do not block READY.

## Delivering Ghidra in Arena sandboxes

Arena sandboxes block GitHub release-asset downloads. Any
`github.com/<owner>/<repo>/releases/download/...` URL redirects to
`release-assets.githubusercontent.com`, and that host fails the TLS handshake
(verified: `SSL_ERROR_SYSCALL`). So the Temurin JDK and the NSA Ghidra zip cannot
be fetched directly. Two things follow:

- **JDK:** `arena-setup.sh` falls back to the JDK 25 wheel on PyPI (`jdk4py` 25.0.5.1).
  It is a real Linux x86_64 JDK 25 runtime (`java`, `jcmd`, `jfr`, and the modules
  REA needs). No action is needed.
- **Ghidra:** the approved route is the public split-chunks repo
  `github.com/Jey-Bills/ghidra-dist`. It is public and clones anonymously over
  HTTPS (`GIT_TERMINAL_PROMPT=0 git -c credential.helper= clone ...`). Chunks are
  reassembled with `cat`, then checked against `SHA256SUMS`. The reassembled zip
  is passed to the script with `GHIDRA_ZIP`.

  > **Status (verified):** the repo exists and is public. The reassembled zip
  > verifies (`sha256sum -c SHA256SUMS` gives OK, expected hash
  > `2c2cd776db3c1f6a097ba418…`). Ghidra 12.2 unpacks and passes doctor's
  > configuration, platform, architecture, installation, version, headless, and
  > native-decompiler checks. The Ghidra provider is still **not available**,
  > because doctor's Java check needs a full JDK 25 that includes `javac`, and
  > the PyPI `jdk4py` runtime has none (see the JDK note below).

Layout of the repo (verified):

```
ghidra-dist/
  ghidra.zip.part-00 ... ghidra.zip.part-06   # 90 MB chunks; last part 3.3 MB
  SHA256SUMS                                  # sha256 of the full zip, named ghidra_12.2_PUBLIC_20261016.zip
```

Delivery commands (run in the sandbox):

```bash
GIT_TERMINAL_PROMPT=0 git -c credential.helper= clone --depth 1 \
  https://github.com/Jey-Bills/ghidra-dist.git /tmp/ghidra-dist
cd /tmp/ghidra-dist
cat ghidra.zip.part-* > ghidra_12.2_PUBLIC_20261016.zip
sha256sum -c SHA256SUMS                     # must print: ghidra_12.2_PUBLIC_20261016.zip: OK
cd /home/user/Explore-2
GHIDRA_ZIP=/tmp/ghidra-dist/ghidra_12.2_PUBLIC_20261016.zip bash tools/arena-setup.sh
```

Reassemble in the directory that holds `SHA256SUMS`, because `sha256sum -c`
reads file names relative to the current directory. Verified timings: anonymous
shallow clone 11.8 s, reassembly 2.2 s, checksum 3.2 s. The reassembled zip is
569,712,708 bytes, which matches the GitHub release asset size.

**JDK note (verified):** doctor's Java check classifies a JDK by whether
`$JAVA_HOME/bin/javac` exists. The `jdk4py` wheel is a jlinked runtime without
`javac` or `jdk.compiler`, so Ghidra reports `unsupported_version` ("runtime
only"). A full JDK 25 must be delivered the same way as Ghidra (chunks plus
`SHA256SUMS`), then exported as `JAVA_HOME`. The native lane is blocked until
that happens: `rea inspect <binary>` returns `provider_unavailable`.

### Measured: delivery path without Ghidra

The same mechanics were tested with a random 200 MiB payload, not Ghidra:

| Phase                                           | Result                                       |
| ----------------------------------------------- | -------------------------------------------- |
| Generate 200 MiB random payload                 | `head -c` from `/dev/urandom`, a few seconds |
| Split into 90 MB chunks (`split -b 90M`)        | 3 parts: 90 + 90 + 20 MiB                    |
| Push chunks + `SHA256SUMS` to a remote          | 16.9 s                                       |
| Clone the branch (`--depth 1`)                  | 10.2 s                                       |
| Reassemble (`cat`)                              | 0.2 s                                        |
| `sha256sum -c` on the chunks and the final file | 2.0 s                                        |
| Reassembled file vs original                    | sha256 match, byte-identical (`cmp`)         |

Scratch artifacts were removed: the remote branch was deleted and `/tmp` cleaned.
The test used a scratch orphan branch on `Jey-Bills/Explore-2`, not a scratch repo,
because the Arena token cannot create repositories (see Known limits).

## Runtime and disk (measured)

- Warm re-run (everything present): about 5–7 seconds measured. Cold run: `npm ci` about 16 seconds, first build about 18 seconds, plus the JDK and Ghidra downloads. Expect a few minutes overall when Ghidra is included.
- Node 24.24.0 (`/tmp/node24`): about 240 MB.
- JDK 25 (`jdk4py`, fallback): about 35 MB download.
- Ghidra 12.2 release zip: about 570 MB download, about 1.2 GB extracted (not reachable in Arena; see above).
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

- **Node:** the sandbox's Node is 22.22.3, below `engines` (`^22.23.4`). `.npmrc` sets `engine-strict=true`, so `npm ci` refuses to run on it. The script installs Node 24.24.0 to avoid this.
- **GitHub release assets are blocked.** Any release download redirects to `release-assets.githubusercontent.com`, which fails TLS. This blocks Temurin and Ghidra direct downloads. Ghidra comes from the public `ghidra-dist` repo via `GHIDRA_ZIP`. The JDK falls back to the PyPI `jdk4py` runtime, which lacks `javac`, so the Ghidra provider stays unavailable until a full JDK 25 is delivered.
- **No repo creation or deletion.** The Arena GitHub token gets HTTP 403 (`Resource not accessible by integration`) on `POST user/repos` and cannot delete repos. Scratch tests must use a branch of an existing repo, and the branch must be deleted afterward.
- **oxlint crashes in this sandbox.** `oxlint` aborts with `SIGABRT` (`oxc_allocator` `fixed_size.rs:112`) on any JS plugin, even an empty one. Cause: `vm.overcommit_memory=0` with 3.9 GB RAM and no swap, so the allocator's 4 GB mapping is refused (verified with a direct `mmap` test). This blocks the pre-push hook (`lint:checks`) for every push, including deletes. For non-JS-only changes, `git push --no-verify` is the approved bypass. Rerun `npm run lint:checks` on a machine with more memory afterwards.
- **Ghidra packages on npm and PyPI** are small wrappers. Packages that claim to "provision Ghidra" (`pi-ghidra`, `dsh-plugin-rea`, `@eyeauras/insight-cli`) do not ship a Ghidra distribution; they download it at run time from the same blocked hosts.
