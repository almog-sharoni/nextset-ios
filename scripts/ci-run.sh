#!/usr/bin/env bash
# Runs a build or test command in CI, keeps the full output in a log file, shows the output in the job
# log and, when the command fails, ends with the de-duplicated error summary.
#
#   scripts/ci-run.sh <name> <command> [<argument> ...]
#
# Environment:
#   CI_RUN_OUTPUT   "extract" (default): show diagnostics, test results and one line per build step.
#                   "full": show everything (used for test runs, whose output is short).
#   CI_LOG_DIR      folder of the full log, default build/logs; the file is <name>.log.
#
# The job log is the only thing that can be read from every machine (artifacts need a download host
# that sandboxes may block), so a failure prints the end of the full output and then the summary.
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
# Swift Testing starts some lines with an invisible character, hence ".{0,3}" before its symbols.
extract='(error|warning): |^ok: |^\*\* |^Test (Suite|Case|case|session|run) |^Testing |^Failing tests:|^Executed |^[[:space:]]+Executed |^.{0,3}(✔|✘|◇|↳|􁁛|􀢄|􀟈) |^\t|^(SwiftCompile|SwiftDriver|Ld|CodeSign|ProcessInfoPlistFile|ProcessProductPackaging|CompileAssetCatalogVariant|CompileXCStrings|LinkAssetCatalog|GenerateAssetSymbols|Touch|RegisterExecutionPolicyException|CreateBuildDirectory|ComputePackagePrebuildTargetDependencyGraph|Resolve Package Graph|Build description|note: |Build Succeeded|Compiling|Build complete|Building for|\[[0-9]+/[0-9]+\]|Test Suite)'

set -o pipefail
if [ "${CI_RUN_OUTPUT:-extract}" = "full" ]; then
    "$@" 2>&1 | tee "$log" | awk '{ print substr($0, 1, 1000); fflush() }'
    status="${PIPESTATUS[0]}"
else
    "$@" 2>&1 | tee "$log" | grep --line-buffered -a -E "$extract" | awk '{ print substr($0, 1, 400); fflush() }'
    status="${PIPESTATUS[0]}"
fi

if [ "$status" -ne 0 ]; then
    echo "Command failed with exit status $status: $*"
    if [ "${CI_RUN_OUTPUT:-extract}" != "full" ]; then
        echo "::group::Last 120 lines of the full output of $name"
        tail -n 120 "$log" | cut -c1-1000
        echo "::endgroup::"
    fi
    "$here/ci-error-summary.sh" "$log"
else
    echo "Command succeeded: $name"
fi
exit "$status"
