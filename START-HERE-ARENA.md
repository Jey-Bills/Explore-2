# Start here (agents)

New agent? Run `bash tools/arena-setup.sh` first, then ask the user for the target.

Details: `tools/README.md`. REA's own docs are in `README.md` and `docs/`.

Known sandbox issue: oxlint crashes (SIGABRT) in this sandbox on any JS plugin, so the pre-push hook fails. `git push --no-verify` is approved for non-JS-only changes; rerun `npm run lint:checks` locally afterwards.
