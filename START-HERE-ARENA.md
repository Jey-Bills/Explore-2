# Start here (agents)

New agent? Run `bash tools/arena-setup.sh` first, then ask the user for the target.

One command takes a cold sandbox to READY. It installs Node 24, runs `npm ci`
and the build, and runs `rea setup --yes`. It gets a full JDK 25 (with `javac`)
from the public `Jey-Bills/jdk-dist` repo and Ghidra 12.2 from the public
`Jey-Bills/ghidra-dist` repo, both anonymously. Each artifact is reassembled from
split chunks and checked against `SHA256SUMS`. Last cold run: 1 min 34 s, exit 0,
doctor READY.

Details: `tools/README.md`. REA's own docs are in `README.md` and `docs/`.

Known sandbox issue: oxlint crashes (SIGABRT) in this sandbox on any JS plugin, so the pre-push hook fails. `git push --no-verify` is approved for non-JS-only changes; rerun `npm run lint:checks` locally afterwards.

Last rerun: `npm run lint:checks` after pushing the betpawa report commit (Markdown and PDF only) exits 1 with the same oxlint SIGABRT (`oxc_allocator` panic). The crash is sandbox-level, not a repo lint failure.

Ghidra status: READY. The Ghidra provider is available once `JAVA_HOME` points at a full JDK 25 with `javac`. The `jdk4py` runtime does not have `javac`, so the script no longer uses it.

## Where things live (filing architecture)

- **Explore-2 = motherboard.** REA machinery, tools, and docs only. It never holds case files. Current `reports/betpawa/` is pending migration (see below).
- **lab-cases = filing cabinet.** All investigation reports, findings, and decision logs, one folder per case: `lab-cases/<case-name>/`. Start at its `README.md`.
- **web-capture-lab = camera room.** The capture pipeline and the `captures` branch (evidence recordings).
- **ghidra-dist / jdk-dist = supply closets.** Fetched automatically by `tools/arena-setup.sh`.
- Future sessions borrow machinery from here, write reports to lab-cases, and captures to web-capture-lab. Heavy equipment (Ghidra, JDK, Node, `node_modules`) is assembled per session in `/tmp` and is never committed.

Migration status: `reports/betpawa/` has NOT yet moved to `Jey-Bills/lab-cases/betpawa/`. The sandbox token gets HTTP 403 on writes to lab-cases, so the copy and the pointer swap are pending. Do not delete `reports/betpawa/` until the copy is verified in lab-cases.
