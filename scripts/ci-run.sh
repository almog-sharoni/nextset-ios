#!/usr/bin/env bash
# Runs a build or test command in CI, keeps the full output in a log file, shows a readable extract in
# the job log and, when the command fails, ends with the de-duplicated error summary.
#
#   scripts/ci-run.sh <name> <command> [<argument> ...]
#
# The full log is written to build/logs/<name>.log (uploaded as an artifact by the workflow).
# The exit status is the exit status of the command.
set -u

if [ "$#" -lt 2 ]; then
    echo "usage: $0 <name> <command> [<argument> ...]" >&2
    exit 2
fi

name="$1"
shift
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
log_dir="${CI_LOG_DIR:-$(pwd)/build/logs}"
log="$log_dir/$name.log"
mkdir -p "$log_dir"

echo "+ $*"
echo "(full output: $log)"

# What is worth seeing live: diagnostics, test progress and results, and one line per major build step.
extract='(error|warning): |^ok: |^\*\* |^Test (Suite|Case|case|session|run) |^Testing |^Failing tests:|^Executed |^[[:space:]]+Executed |^[[:space:]]*(✔|✘|◇|↳|􁁛|􀢄|􀟈) |^\t|^(SwiftCompile|SwiftDriver|Ld|CodeSign|ProcessInfoPlistFile|ProcessProductPackaging|CompileAssetCatalogVariant|CompileXCStrings|LinkAssetCatalog|GenerateAssetSymbols|Touch|RegisterExecutionPolicyException|CreateBuildDirectory|ComputePackagePrebuildTargetDependencyGraph|Resolve Package Graph|Build description|note: |Build Succeeded|Compiling|Build complete|Building for|\[[0-9]+/[0-9]+\]|Test Suite)'

set -o pipefail
"$@" 2>&1 | tee "$log" | grep --line-buffered -E "$extract" | cut -c1-400
status="${PIPESTATUS[0]}"

if [ "$status" -ne 0 ]; then
    echo "Command failed with exit status $status: $*"
    "$here/ci-error-summary.sh" "$log"
else
    echo "Command succeeded: $name"
fi
exit "$status"
