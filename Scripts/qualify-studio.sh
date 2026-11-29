#!/usr/bin/env bash
# Run the same qualification without GitHub Actions. The source travels as a
# Git bundle, so the VM needs no repository credentials or network checkout.
set -euo pipefail
root=$(git rev-parse --show-toplevel)
cd "$root"
candidate=${1:-}
mode=${2:-both}
if [[ ! "$candidate" =~ ^[0-9a-f]{40}$ ]] || ! git cat-file -e "$candidate^{commit}" 2>/dev/null; then
  echo "Usage: $0 <exact-40-character-commit> [macos|linux-arm64|both]" >&2; exit 2
fi
case "$mode" in macos|linux-arm64|both) ;; *) echo 'Unknown platform selection' >&2; exit 2 ;; esac
tree=$(git rev-parse "$candidate^{tree}")
local_tmp=$(mktemp -d "${TMPDIR:-/tmp}/scc-studio.XXXXXX")
trap 'rm -rf "$local_tmp"' EXIT
if git cat-file -e "$candidate:Scripts/qualify.sh" 2>/dev/null; then
  git show "$candidate:Scripts/qualify.sh" > "$local_tmp/qualify.sh"
  qualifier_origin=candidate
else
  # Baseline commits before this infrastructure change have no shared script.
  test -f "$root/Scripts/qualify.sh" || { echo 'Qualification script not found' >&2; exit 2; }
  cp "$root/Scripts/qualify.sh" "$local_tmp/qualify.sh"
  qualifier_origin=external
fi
qualifier_hash=$(shasum -a 256 "$local_tmp/qualify.sh" | awk '{print $1}')
# A temporary bare clone gives even an otherwise unreferenced commit a bundle
# ref without changing the caller's repository or its refs.
git clone --quiet --bare --shared "$root" "$local_tmp/source.git"
git -C "$local_tmp/source.git" update-ref refs/heads/scc-qualification "$candidate"
git -C "$local_tmp/source.git" bundle create "$local_tmp/source.bundle" refs/heads/scc-qualification

remote=$(ssh -o BatchMode=yes studio bash -s -- "$mode" <<'REMOTE'
set -euo pipefail
mode=$1
mount | grep -q ' on /Volumes/Backup (' || { echo 'Backup is not mounted' >&2; exit 1; }
base=/Volumes/Backup/GitHub-Runners/swift-content-collections
test -w "$base/_work" || { echo 'SCC Backup workspace is not writable' >&2; exit 1; }
free_kib=$(df -Pk /Volumes/Backup | awk 'NR == 2 { print $4 }')
minimum=20971520
[[ "$mode" != linux-arm64 ]] || minimum=1048576
[[ "$free_kib" =~ ^[0-9]+$ && "$free_kib" -ge "$minimum" ]] || {
  echo 'Studio Backup does not have enough free space for the selected run' >&2; exit 1;
}
mkdir -p "$base/direct" "$base/locks"
mktemp -d "$base/direct/run.XXXXXX"
REMOTE
)
cat > "$local_tmp/orchestrate.sh" <<'REMOTE'
set -euo pipefail
run_dir=$1
candidate=$2
tree=$3
mode=$4
qualifier_origin=$5
qualifier_hash=$6
base=/Volumes/Backup/GitHub-Runners/swift-content-collections
multipass=/usr/local/bin/multipass
mac_result=not-run
linux_result=not-run
summary_complete=0
finish_summary() {
  result=$?
  trap - EXIT
  if [[ "$summary_complete" != 1 ]]; then
    [[ "$result" != 0 ]] || result=1
    printf 'Setup or transport failed: exit %s; macOS=%s; Linux ARM64=%s\n' \
      "$result" "$mac_result" "$linux_result" | tee -a "$run_dir/summary.txt" || true
  fi
  exit "$result"
}
trap finish_summary EXIT
printf 'Commit: %s\nTree: %s\nSelection: %s\nQualification script: %s sha256=%s\n' \
  "$candidate" "$tree" "$mode" "$qualifier_origin" "$qualifier_hash" | tee "$run_dir/summary.txt"

if [[ "$mode" == macos || "$mode" == both ]]; then
  git clone --quiet --no-checkout "$run_dir/source.bundle" "$run_dir/source-macos"
  git -C "$run_dir/source-macos" checkout --quiet --detach "$candidate"
  [[ $(git -C "$run_dir/source-macos" rev-parse HEAD^{tree}) == "$tree" ]]
  set +e
  (cd "$run_dir/source-macos" && \
    DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
    SCC_EXPECT_ARCH=arm64 SCC_REQUIRE_STUDIO_VOLUME=1 SCC_QUALIFY_LOCK_ROOT="$base/locks" \
    SCC_SWIFT_JOBS=2 nice -n 10 bash "$run_dir/qualify.sh" "$candidate") 2>&1 | tee "$run_dir/macos.log"
  mac_result=${PIPESTATUS[0]}
  set -e
fi

if [[ "$mode" == linux-arm64 || "$mode" == both ]]; then
  vm_dir=$($multipass exec swift-ci-linux -- bash -lc \
    'mkdir -p "$HOME/actions-runners/swift-content-collections/direct"; mktemp -d "$HOME/actions-runners/swift-content-collections/direct/run.XXXXXX"')
  $multipass transfer "$run_dir/source.bundle" "swift-ci-linux:$vm_dir/source.bundle"
  $multipass transfer "$run_dir/qualify.sh" "swift-ci-linux:$vm_dir/qualify.sh"
  $multipass exec swift-ci-linux -- git clone --quiet --no-checkout "$vm_dir/source.bundle" "$vm_dir/source"
  $multipass exec swift-ci-linux -- git -C "$vm_dir/source" checkout --quiet --detach "$candidate"
  vm_tree=$($multipass exec swift-ci-linux -- git -C "$vm_dir/source" rev-parse 'HEAD^{tree}')
  [[ "$vm_tree" == "$tree" ]]
  $multipass exec swift-ci-linux -- mkdir -p "$vm_dir/home"
  set +e
  $multipass exec swift-ci-linux -- docker run --rm --cpus=2 --memory=6g --user 1000:1000 \
    --volume "$vm_dir/source:/workspace" --volume "$vm_dir/home:/qualification-home" \
    --volume "$vm_dir/qualify.sh:/qualify.sh:ro" \
    --volume /home/ubuntu/actions-runners/swift-content-collections/locks:/scc-locks \
    --workdir /workspace --env HOME=/qualification-home --env SCC_EXPECT_ARCH=aarch64 \
    --env SCC_QUALIFY_LOCK_ROOT=/scc-locks --env SCC_SWIFT_JOBS=2 \
    swift@sha256:23d9b28ad97fb1cf1999edc3a0cb265ee915ed42299a9344e7173d5a6d2b05f4 \
    bash /qualify.sh "$candidate" 2>&1 | tee "$run_dir/linux-arm64.log"
  linux_result=${PIPESTATUS[0]}
  set -e
  printf 'Linux workspace: %s\n' "$vm_dir" | tee -a "$run_dir/summary.txt"
fi

printf 'macOS exit: %s\nLinux ARM64 exit: %s\nLinux x86_64: not run (native qualification required)\n' \
  "$mac_result" "$linux_result" | tee -a "$run_dir/summary.txt"
for platform in macos linux-arm64; do
  if [[ -f "$run_dir/$platform.log" ]]; then
    counts=$(grep -E 'Test run with [0-9]+ tests? in ' "$run_dir/$platform.log" | \
      sed -E 's/.*Test run with ([0-9]+) tests? in.*/\1/' | tr '\n' ' ' || true)
    printf '%s Swift Testing counts, in run order: %s\n' "$platform" "${counts:-unavailable}" | tee -a "$run_dir/summary.txt"
  fi
done
echo "Logs and summary: $run_dir"
summary_complete=1
if [[ "$mac_result" != not-run && "$mac_result" != 0 ]]; then
  echo 'QUALIFICATION FAILED' | tee -a "$run_dir/summary.txt"; exit "$mac_result"
fi
if [[ "$linux_result" != not-run && "$linux_result" != 0 ]]; then
  echo 'QUALIFICATION FAILED' | tee -a "$run_dir/summary.txt"; exit "$linux_result"
fi
echo 'PARTIAL: native Linux x86_64 is not included' | tee -a "$run_dir/summary.txt"
REMOTE
scp -q "$local_tmp/source.bundle" "studio:$remote/source.bundle"
scp -q "$local_tmp/qualify.sh" "studio:$remote/qualify.sh"
scp -q "$local_tmp/orchestrate.sh" "studio:$remote/orchestrate.sh"
echo "Studio qualification workspace: $remote"
# Run the saved script as a file: VM commands must not consume the script's
# remaining input from the SSH connection. Keep SSH attached for VM access.
ssh -o BatchMode=yes studio bash "$remote/orchestrate.sh" "$remote" "$candidate" "$tree" "$mode" "$qualifier_origin" "$qualifier_hash" < /dev/null
