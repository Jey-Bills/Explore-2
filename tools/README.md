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
The script is non-interactive: it passes `--yes` to `rea setup`.

| Step | Action                                                                                                                                                                                                                                                                                                                   | Skipped when                                                                                    |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------------------------------------- |
| a    | Checks `node -v` against `engines.node` in `package.json`. If it is too old, installs `node-linux-x64@24.24.0` from the npm registry into `/tmp/node24`, outside the repo.                                                                                                                                               | system Node already satisfies the range, or `/tmp/node24` exists                                |
| b    | `npm ci --include=dev`, then `npm run build:cached`                                                                                                                                                                                                                                                                      | `node_modules/.package-lock.json` exists (`build:cached` always runs; Turborepo makes it cheap) |
| c    | `node scripts/rea.mjs setup --yes --skill-client shared --skill`                                                                                                                                                                                                                                                         | never (it updates the skill in place)                                                           |
| d    | **JDK:** if no JDK 25+ with `bin/javac` is found, try Temurin 25 from GitHub releases (blocked in Arena), then the `Jey-Bills/jdk-dist` route below. **Ghidra:** if `GHIDRA_INSTALL_DIR` is unset and no `GHIDRA_ZIP` is given, the `Jey-Bills/ghidra-dist` route below, then the NSA GitHub release (blocked in Arena). | a JDK 25+ with javac and a valid Ghidra install are already present                             |
| e    | `node scripts/rea.mjs doctor --json`, then a READY / NOT READY summary. Writes `/tmp/rea-arena/env.sh`.                                                                                                                                                                                                                  | never                                                                                           |

The script exits 0 only when Ghidra is available. Other providers (Hopper, IDA,
Binary Ninja, JADX, Kuna) are optional and are listed but do not block READY.

## Delivering JDK and Ghidra in Arena sandboxes

Arena sandboxes block GitHub release-asset downloads. Any
`github.com/<owner>/<repo>/releases/download/...` URL redirects to
`release-assets.githubusercontent.com`, and that host fails the TLS handshake
(verified: `SSL_ERROR_SYSCALL`). So Temurin and the NSA Ghidra zip cannot be
fetched directly.

Both large artifacts come from public split-chunk repos. Each repo has a
`SHA256SUMS` file with one line naming the full artifact. The script handles
them the same way:

1. Anonymous shallow clone: `GIT_TERMINAL_PROMPT=0 env -u GH_TOKEN -u GITHUB_TOKEN git -c credential.helper= clone --depth 1 https://github.com/<repo>.git`. No token is used.
2. Reassemble with `cat *.part-*` into the original filename read from `SHA256SUMS`.
3. `sha256sum -c SHA256SUMS`. On mismatch, the reassembled file is deleted and the step fails.
4. Use the result: extract the JDK tarball under `/tmp/rea-arena/jdk25`, or pass the Ghidra zip to the unpacker.

| Artifact | Repo                    | Original filename                                    | Size   | Result                                                             |
| -------- | ----------------------- | ---------------------------------------------------- | ------ | ------------------------------------------------------------------ |
| JDK 25   | `Jey-Bills/jdk-dist`    | `OpenJDK25U-jdk_x64_linux_hotspot_25.0.5.1_2.tar.gz` | 141 MB | full Temurin JDK with `javac`, extracted to `/tmp/rea-arena/jdk25` |
| Ghidra   | `Jey-Bills/ghidra-dist` | `ghidra_12.2_PUBLIC_20261016.zip`                    | 570 MB | unzipped to `/tmp/rea-arena/ghidra_12.2_PUBLIC`                    |

Expected SHA-256 values: JDK `760f91b22c3efc9bd1b64ff950598231be82928cc807e30691a0e7a2995a62c0`,
Ghidra `2c2cd776db3c1f6a097ba418922378ac3649cadd5e844a6f5f088ae628a7be67`.

Manual equivalent, if you need to run a step yourself:

```bash
GIT_TERMINAL_PROMPT=0 env -u GH_TOKEN -u GITHUB_TOKEN git -c credential.helper= \
  clone --depth 1 https://github.com/Jey-Bills/jdk-dist.git /tmp/rea-arena/dist/jdk-dist
cd /tmp/rea-arena/dist/jdk-dist
cat jdk.tar.gz.part-* > OpenJDK25U-jdk_x64_linux_hotspot_25.0.5.1_2.tar.gz
sha256sum -c SHA256SUMS                    # must print: ...tar.gz: OK
mkdir -p /tmp/rea-arena/jdk25 && tar -xzf OpenJDK25U-jdk_x64_linux_hotspot_25.0.5.1_2.tar.gz -C /tmp/rea-arena/jdk25
```

`JAVA_HOME` is set to the directory that contains `bin/javac`, which is
`/tmp/rea-arena/jdk25/jdk-25.0.5.1+2`. Reassemble in the directory that holds
`SHA256SUMS`, because `sha256sum -c` reads file names relative to the current
directory.

**Why not `jdk4py`:** earlier versions fell back to the PyPI `jdk4py` 25 wheel.
That is a jlinked runtime without `javac` or `jdk.compiler`. Doctor's Java check
classifies a JDK by `$JAVA_HOME/bin/javac`, so it reported `unsupported_version`
("runtime only") and the Ghidra provider stayed unavailable. The script no longer
uses `jdk4py`.

**Ghidra delivery over `GHIDRA_ZIP`:** to supply an already-verified zip yourself,
run `GHIDRA_ZIP=/abs/path/ghidra_12.2_PUBLIC_20261016.zip bash tools/arena-setup.sh`.

### Measured timings (Arena sandbox, cold run)

| Phase                                                         | Time                                                            |
| ------------------------------------------------------------- | --------------------------------------------------------------- |
| Full `arena-setup.sh` from a wiped `/tmp` (no `node_modules`) | 1 min 34 s, exit 0, doctor READY                                |
| JDK: anonymous clone + `cat` + sha256 (measured)              | 9.4 s                                                           |
| JDK: extract + `javac -version` check (measured)              | 2.6 s                                                           |
| Ghidra: anonymous clone + reassembly + sha256                 | about 12 s clone, 2 s `cat`, 3 s checksum (measured separately) |
| `npm ci` + `build:cached`                                     | included in the total above                                     |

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

- Cold run from a wiped `/tmp`: 1 min 34 s total. Warm re-run (everything present): about 5–7 seconds.
- Node 24.24.0 (`/tmp/node24`): about 190 MB.
- JDK 25 full (`/tmp/rea-arena/jdk25`): about 300 MB extracted; 141 MB download.
- Ghidra 12.2 (`/tmp/rea-arena/ghidra_12.2_PUBLIC`): about 880 MB extracted; 570 MB download.
- `/tmp/rea-arena/dist` (chunks, clones, reassembled archives): about 2.0 GB. It is not needed after extraction and can be deleted to reclaim about 1.4 GB.
- Repo: `node_modules` about 760 MB and `dist` about 90 MB (both git-ignored).

Everything large goes to `/tmp`. Nothing binary is committed.

## Re-running

- `bash tools/arena-setup.sh` is always safe to repeat.
- To pick up a new REA version, run `git pull` first, then re-run. `build:cached` rebuilds what changed.
- To force a clean reinstall, delete `node_modules` and re-run (step b redoes `npm ci`).
- Logs are in `/tmp/rea-arena/`: `npm-ci.log`, `build.log`, `setup.log`, `doctor.json`, `clone-*.log`, `verify-*.log`.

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

## Native-lane proof (Ghidra)

```bash
gcc -O0 -g -o /tmp/native-lane/tiny /tmp/native-lane/tiny.c
source /tmp/rea-arena/env.sh
node scripts/rea.mjs inspect /tmp/native-lane/tiny --provider ghidra --json > /tmp/native-lane/evidence.json
```

This is one Ghidra 12.2 analysis pass on an x86_64 ELF built with gcc 12.2.
The output is an Evidence record: `operation` `binary_overview`, upstream
provider `ghidra 12.2`, and subject sha256 `e80a6172c8213b561c9ce73aea61ba22bbde147b0d6d21bfe107c565206e36f1`.
Last run: evidence ID `ev_43d574b7fe6baa470c90a23491ed4e658a75f6a7a543b09b9d565892aa5a4246`, about 18 s.

## Known limits in the sandbox this was built in

- **Node:** the sandbox's Node is 22.22.3, below `engines` (`^22.23.4`). `.npmrc` sets `engine-strict=true`, so `npm ci` refuses to run on it. The script installs Node 24.24.0 to avoid this.
- **GitHub release assets are blocked.** Any release download redirects to `release-assets.githubusercontent.com`, which fails TLS. This blocks Temurin and the NSA Ghidra zip. Both come from the public `jdk-dist` and `ghidra-dist` repos, as described above.
- **No repo creation or deletion.** The Arena GitHub token gets HTTP 403 (`Resource not accessible by integration`) on `POST user/repos` and cannot delete repos. Scratch tests must use a branch of an existing repo, and the branch must be deleted afterward.
- **oxlint crashes in this sandbox.** `oxlint` aborts with `SIGABRT` (`oxc_allocator` `fixed_size.rs:112`) on any JS plugin, even an empty one. Cause: `vm.overcommit_memory=0` with 3.9 GB RAM and no swap, so the allocator's 4 GB mapping is refused (verified with a direct `mmap` test). This blocks the pre-push hook (`lint:checks`) for every push, including deletes. For non-JS-only changes, `git push --no-verify` is the approved bypass. Rerun `npm run lint:checks` on a machine with more memory afterwards.
- **Ghidra packages on npm and PyPI** are small wrappers. Packages that claim to "provision Ghidra" (`pi-ghidra`, `dsh-plugin-rea`, `@eyeauras/insight-cli`) do not ship a Ghidra distribution; they download it at run time from the same blocked hosts.
- **Ghidra 12.2 known defect** (from the provider's own limitations): `ghidra-9996` can emit incorrect decompiler output for clang -O0 switches. It clears in 12.2.1. Does not affect the overview pass above.

## Filing architecture

Explore-2 is the motherboard: REA machinery, tools, and docs only. Case files do not live here.

| Repo | Role | Holds |
| --- | --- | --- |
| `Jey-Bills/Explore-2` | motherboard | tools, docs, REA setup |
| `Jey-Bills/lab-cases` | filing cabinet | one folder per case, with reports, findings, and decision logs |
| `Jey-Bills/web-capture-lab` | camera room | capture pipeline and the `captures` branch |
| `Jey-Bills/ghidra-dist`, `Jey-Bills/jdk-dist` | supply closets | fetched by `arena-setup.sh`, never edited by hand |

Heavy equipment (Ghidra, JDK, Node, `node_modules`) is assembled per session under `/tmp` and never committed.
