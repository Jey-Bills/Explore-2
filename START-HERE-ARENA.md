# Start here (agents)

New agent? Run `bash tools/arena-setup.sh` first, then ask the user for the target.

Details: `tools/README.md`. REA's own docs are in `README.md` and `docs/`.

Known sandbox issue: oxlint crashes (SIGABRT) in this sandbox on any JS plugin, so the pre-push hook fails. `git push --no-verify` is approved for non-JS-only changes; rerun `npm run lint:checks` locally afterwards.

Last rerun: `npm run lint:checks` after pushing `26c0d36` (markdown-only) still exits 1 with the same oxlint SIGABRT (`oxc_allocator` panic). The crash is sandbox-level, not a repo lint failure.

Ghidra status: `GHIDRA_ZIP` delivery works, but the Ghidra provider stays unavailable until a full JDK 25 with `javac` is set as `JAVA_HOME`. The `jdk4py` runtime lacks `javac`.
