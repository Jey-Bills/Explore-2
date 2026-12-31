#!/usr/bin/env bash
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="${REA_ARENA_WORK:-/tmp/rea-arena}"
NODE_VERSION="24.24.0"
NODE_DIR="/tmp/node24"
DL="$WORK/downloads"
DIST="$WORK/dist"
ENV_FILE="$WORK/env.sh"
GHIDRA_DIST_REPO="Jey-Bills/ghidra-dist"
JDK_DIST_REPO="Jey-Bills/jdk-dist"

mkdir -p "$WORK" "$DL" "$DIST"
cd "$REPO" || exit 1

say()  { printf '\n==> %s\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '    WARNING: %s\n' "$*" >&2; }

say "a. Node runtime"
if [[ "$(uname -s)" != "Linux" || "$(uname -m)" != "x86_64" ]]; then
  warn "this script installs Linux x86_64 binaries; host is $(uname -s) $(uname -m)."
  warn "Install Node $NODE_VERSION yourself, then run the remaining steps by hand."
fi

node_required="$(python3 -c 'import json;print(json.load(open("package.json"))["engines"]["node"])')"
node_satisfies() {
  "$1" -e '
    const range = process.argv[1], v = process.versions.node.split(".").map(Number);
    const ok = range.split("||").some(c => {
      const m = /^(\^|>=)\s*(\d+)\.(\d+)\.(\d+)$/.exec(c.trim()); if (!m) return false;
      const [op, M, N, P] = [m[1], +m[2], +m[3], +m[4]];
      if (v[0] !== M) return op === ">=" && v[0] > M;
      if (v[1] !== N) return v[1] > N;
      return v[2] >= P;
    });
    process.exit(ok ? 0 : 1);' "$node_required"
}

if [[ -x "$NODE_DIR/package/bin/node" ]] && node_satisfies "$NODE_DIR/package/bin/node"; then
  info "already present: $($NODE_DIR/package/bin/node -v) at $NODE_DIR"
elif command -v node >/dev/null && node_satisfies "$(command -v node)"; then
  info "system node $(node -v) satisfies engines ($node_required)"
else
  info "system node $(node -v 2>/dev/null || echo none) does not satisfy engines ($node_required)"
  info "installing node-linux-x64@$NODE_VERSION from the npm registry into $NODE_DIR"
  rm -rf "$NODE_DIR" && mkdir -p "$NODE_DIR"
  if ( cd "$DL" && npm pack "node-linux-x64@$NODE_VERSION" --silent >/dev/null 2>&1 ) &&
     tar -xzf "$DL/node-linux-x64-$NODE_VERSION.tgz" -C "$NODE_DIR"; then
    info "installed $("$NODE_DIR/package/bin/node" -v)"
  else
    echo "FATAL: could not install Node $NODE_VERSION from npm." >&2
    exit 1
  fi
fi
if [[ -x "$NODE_DIR/package/bin/node" ]] && ! node_satisfies "$(command -v node)"; then
  export PATH="$NODE_DIR/package/bin:$PATH"
fi
node_satisfies "$(command -v node)" || { echo "FATAL: node $(node -v) still does not satisfy $node_required" >&2; exit 1; }
info "using node $(node -v), npm $(npm -v)"

say "b. npm ci --include=dev && npm run build:cached"
if [[ -f node_modules/.package-lock.json ]]; then
  info "node_modules present, skipping npm ci"
else
  npm ci --include=dev >"$WORK/npm-ci.log" 2>&1 || { echo "FATAL: npm ci failed; see $WORK/npm-ci.log" >&2; tail -30 "$WORK/npm-ci.log" >&2; exit 1; }
  info "npm ci ok"
fi
npm run build:cached >"$WORK/build.log" 2>&1 || { echo "FATAL: build failed; see $WORK/build.log" >&2; tail -40 "$WORK/build.log" >&2; exit 1; }
info "build ok (log: $WORK/build.log)"

say "c. node scripts/rea.mjs setup --yes --skill-client shared --skill"
node scripts/rea.mjs setup --yes --skill-client shared --skill >"$WORK/setup.log" 2>&1 \
  && info "skill installed/updated (log: $WORK/setup.log)" \
  || warn "setup returned non-zero; see $WORK/setup.log (doctor will report the skill state)"

say "d. JDK 25+ with javac and Ghidra 12.2+ (GHIDRA_INSTALL_DIR)"

java_major() {
  "$1" -version 2>&1 | python3 -c 'import sys,re;m=re.search(r"version \"(\d+)",sys.stdin.read());print(m.group(1) if m else 0)' 2>/dev/null || echo 0
}

find_jdk() {
  local cand
  for cand in "${JAVA_HOME:-}/bin/java" "$WORK/jdk25/"*/bin/java "$WORK/jdk/bin/java" "$(command -v java 2>/dev/null)"; do
    [[ -n "$cand" && -x "$cand" && -x "${cand%java}javac" ]] || continue
    if (( $(java_major "$cand") >= 25 )); then
      echo "$(cd "$(dirname "$cand")/.." && pwd)"
      return 0
    fi
  done
  return 1
}

fetch_dist() {
  local repo="$1" name dir
  dir="$DIST/$(basename "$repo")"
  FETCHED_FILE=""
  if [[ ! -f "$dir/SHA256SUMS" ]]; then
    rm -rf "$dir"
    GIT_TERMINAL_PROMPT=0 env -u GH_TOKEN -u GITHUB_TOKEN git -c credential.helper= \
      clone --depth 1 "https://github.com/$repo.git" "$dir" >"$WORK/clone-$(basename "$repo").log" 2>&1 \
      || { warn "anonymous clone of $repo failed (see $WORK/clone-$(basename "$repo").log)"; return 1; }
    info "cloned $repo anonymously"
  fi
  name="$(awk 'NF>=2 {sub(/^\*/, "", $2); print $2; exit}' "$dir/SHA256SUMS")"
  [[ -n "$name" ]] || { warn "$repo SHA256SUMS has no entry"; return 1; }
  if [[ ! -f "$dir/$name" ]] || ! (cd "$dir" && sha256sum -c --status SHA256SUMS); then
    (cd "$dir" && cat ./*.part-* > "$name") || { warn "could not reassemble $name from $repo"; return 1; }
    (cd "$dir" && sha256sum -c SHA256SUMS) >"$WORK/verify-$(basename "$repo").log" 2>&1 \
      || { warn "sha256 mismatch for $name (see $WORK/verify-$(basename "$repo").log)"; rm -f "$dir/$name"; return 1; }
  fi
  info "$name reassembled and sha256 verified ($repo)"
  FETCHED_FILE="$dir/$name"
}

install_jdk() {
  local jdk_home tgz
  if jdk_home="$(find_jdk)"; then info "JDK 25+ with javac already present: $jdk_home"; JAVA_HOME="$jdk_home"; return 0; fi
  info "no JDK 25 with javac found; trying Temurin from GitHub releases"
  local url
  url="$(curl -fsSL --max-time 30 https://api.github.com/repos/adoptium/temurin25-binaries/releases/latest 2>/dev/null |
    python3 -c 'import sys,json,re
d=json.load(sys.stdin)
for a in d.get("assets",[]):
    if re.match(r"^OpenJDK25U-jdk_x64_linux_hotspot_.*\.tar\.gz$", a["name"]):
        print(a["browser_download_url"]); break' 2>/dev/null)"
  if [[ -n "$url" ]] && curl -fL --retry 2 --max-time 900 -o "$DL/temurin25.tar.gz" "$url" 2>"$WORK/temurin.err" &&
     mkdir -p "$WORK/jdk" && tar -xzf "$DL/temurin25.tar.gz" -C "$WORK/jdk" --strip-components=1; then
    info "Temurin JDK installed"
  else
    info "Temurin unavailable here ($(tail -1 "$WORK/temurin.err" 2>/dev/null || echo 'no URL')); using $JDK_DIST_REPO"
    if fetch_dist "$JDK_DIST_REPO"; then
      tgz="$FETCHED_FILE"
      rm -rf "$WORK/jdk25" && mkdir -p "$WORK/jdk25" && tar -xzf "$tgz" -C "$WORK/jdk25" || { warn "could not extract $tgz"; return 1; }
      info "extracted $(basename "$tgz") to $WORK/jdk25"
    else
      warn "no JDK 25 with javac could be fetched"; return 1
    fi
  fi
  jdk_home="$(find_jdk)" || { warn "JDK install finished but no java >= 25 with javac was found"; return 1; }
  JAVA_HOME="$jdk_home"
}

ghidra_ok() { [[ -n "${GHIDRA_INSTALL_DIR:-}" && -x "${GHIDRA_INSTALL_DIR}/support/analyzeHeadless" ]]; }

install_ghidra() {
  if ghidra_ok; then info "GHIDRA_INSTALL_DIR already set: $GHIDRA_INSTALL_DIR"; return 0; fi
  local existing
  existing="$(ls -d "$WORK"/ghidra_*/ 2>/dev/null | head -1)"
  if [[ -n "$existing" && -x "${existing}support/analyzeHeadless" ]]; then
    GHIDRA_INSTALL_DIR="${existing%/}"; export GHIDRA_INSTALL_DIR; info "found $GHIDRA_INSTALL_DIR"; return 0
  fi
  local zip="${GHIDRA_ZIP:-}"
  if [[ -z "$zip" ]] && fetch_dist "$GHIDRA_DIST_REPO"; then zip="$FETCHED_FILE"; fi
  if [[ -z "$zip" ]]; then
    info "fetching Ghidra 12.2+ from the NSA GitHub release"
    local url
    url="$(curl -fsSL --max-time 30 https://api.github.com/repos/NationalSecurityAgency/ghidra/releases/latest 2>/dev/null |
      python3 -c 'import sys,json,re
d=json.load(sys.stdin)
for a in d.get("assets",[]):
    if re.match(r"^ghidra_.*_PUBLIC_.*\.zip$", a["name"]): print(a["browser_download_url"]); break' 2>/dev/null)"
    if [[ -n "$url" ]] && curl -fL --retry 2 --max-time 1200 -o "$DL/ghidra.zip" "$url" 2>"$WORK/ghidra.err"; then
      zip="$DL/ghidra.zip"
    else
      warn "Ghidra download failed ($(tail -1 "$WORK/ghidra.err" 2>/dev/null || echo 'no URL')). Place the release zip and re-run with GHIDRA_ZIP=/abs/path/ghidra_12.x_PUBLIC_*.zip"
      return 1
    fi
  fi
  [[ -f "$zip" ]] || { warn "GHIDRA_ZIP does not exist: $zip"; return 1; }
  unzip -q -o "$zip" -d "$WORK" || { warn "could not unzip $zip"; return 1; }
  existing="$(ls -d "$WORK"/ghidra_*/ 2>/dev/null | head -1)"
  [[ -n "$existing" ]] || { warn "no ghidra_* directory after unzip"; return 1; }
  chmod +x "${existing}support/"* "${existing}ghidraRun" 2>/dev/null || true
  GHIDRA_INSTALL_DIR="${existing%/}"; export GHIDRA_INSTALL_DIR
  info "Ghidra installed at $GHIDRA_INSTALL_DIR"
}

install_jdk || true
if [[ -n "${JAVA_HOME:-}" ]]; then export JAVA_HOME; export PATH="$JAVA_HOME/bin:$PATH"; fi
install_ghidra || true

{
  echo "export PATH=\"$NODE_DIR/package/bin:\$PATH\""
  [[ -n "${JAVA_HOME:-}" ]] && echo "export JAVA_HOME=\"$JAVA_HOME\"" && echo "export PATH=\"\$JAVA_HOME/bin:\$PATH\""
  ghidra_ok && echo "export GHIDRA_INSTALL_DIR=\"$GHIDRA_INSTALL_DIR\""
} >"$ENV_FILE"
info "environment written to $ENV_FILE (source it in new shells)"

say "e. node scripts/rea.mjs doctor"
doctor_json="$WORK/doctor.json"
node scripts/rea.mjs doctor --json >"$doctor_json" 2>"$WORK/doctor.err"
doctor_exit=$?
python3 - "$doctor_json" "$doctor_exit" <<'PY'
import json, sys
path, exit_code = sys.argv[1], int(sys.argv[2])
try:
    d = json.load(open(path))
except Exception as e:
    print(f"NOT READY: could not parse doctor output ({e}); see {path}")
    sys.exit(1)
payload = d.get("data", d) if isinstance(d, dict) else d
providers = {p.get("id"): p for p in payload.get("providerInspections", [])}
ghidra = providers.get("ghidra", {})
ghidra_ok = bool(ghidra.get("available"))
print()
print("=" * 60)
print(f"doctor exit code : {exit_code}")
print(f"doctor healthy   : {payload.get('healthy')}")
print(f"ghidra available : {ghidra_ok}")
for pid, p in providers.items():
    print(f"  provider {pid:<18} available={p.get('available')} configured={p.get('configured')}")
print("-" * 60)
if ghidra_ok:
    print("READY: REA is set up with Ghidra. Run analyses with `node scripts/rea.mjs <command>`.")
    print("Other providers (Hopper, IDA, Binary Ninja, JADX, Kuna) are optional and listed above.")
    sys.exit(0)
print("NOT READY: Ghidra is not available, so native analysis cannot run.")
print("Check the ghidra and java checks in doctor.json; a full JDK 25 with javac and Ghidra 12.2+ are both required.")
sys.exit(1)
PY
summary_exit=$?
echo "Env for this shell:  source $ENV_FILE"
exit $summary_exit
