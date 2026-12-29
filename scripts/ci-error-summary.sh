#!/usr/bin/env bash
# Prints a de-duplicated list of the errors found in build and test logs.
#
#   scripts/ci-error-summary.sh <log file> [<log file> ...]
#
# Every printed line contains the text "error:", so that engineers can read the failures of a CI run with
#   gh run view <run id> --log-failed | grep -E "error:"
# Compiler errors keep their file:line:column. Lines that are failures but do not say "error:" themselves
# (linker errors, failed tests, Swift Testing issues, crashed test runs) get an "error: " prefix.
# Always exits 0: this script reports, it does not judge.
set -u

if [ "$#" -eq 0 ]; then
    echo "usage: $0 <log file> [<log file> ...]" >&2
    exit 0
fi

root="${GITHUB_WORKSPACE:-$(pwd)}"
max_lines="${ERROR_SUMMARY_MAX_LINES:-150}"

summary="$(
    cat -- "$@" 2>/dev/null | tr -d '\r' | awk -v root="$root/" -v private_root="/private$root/" '
        function clean(line) {
            # Drop ANSI colours, the checkout prefix and leading white space.
            gsub(/\033\[[0-9;]*[A-Za-z]/, "", line)
            while ((i = index(line, private_root)) > 0) line = substr(line, 1, i - 1) substr(line, i + length(private_root))
            while ((i = index(line, root)) > 0) line = substr(line, 1, i - 1) substr(line, i + length(root))
            sub(/^[ \t]+/, "", line)
            return line
        }
        function emit(line) {
            line = clean(line)
            if (line == "") return
            if (line !~ /error:/) line = "error: " line
            if (!(line in seen)) { seen[line] = 1; print line }
        }
        # Lists that xcodebuild prints after "Failing tests:" / "Testing failed:" / "The following build
        # commands failed:" are indented; the list ends at the first line that is not.
        in_list {
            if ($0 ~ /^[ \t]+[^ \t]/) {
                item = $0
                sub(/^[ \t]+/, "", item)
                emit(list_title " " item)
                next
            }
            in_list = 0
        }
        /^Failing tests:/ { in_list = 1; list_title = "failing test:"; next }
        /^Testing failed:/ { in_list = 1; list_title = "testing failed:"; next }
        /^The following build commands failed:/ { in_list = 1; list_title = "failed build command:"; next }

        /(^|[^A-Za-z])error: / { emit($0); next }
        /(^|[^A-Za-z])error:$/ { emit($0); next }
        /^ld: / { emit($0); next }
        /^Undefined symbols? / { emit($0); in_list = 1; list_title = "undefined symbol:"; next }
        /^clang(\+\+)?: error/ { emit($0); next }
        /recorded an issue/ { emit($0); next }
        /^Test [Cc]ase .* failed/ { emit($0); next }
        /(✘|􀢄) (Test|Suite) / { emit($0); next }
        /^\*\* (BUILD|TEST|TEST BUILD|TEST EXECUTE|ARCHIVE) FAILED \*\*/ { emit($0); next }
        /Restarting after unexpected exit, crash, or test timeout/ { emit($0); next }
        /^Fatal error: / { emit($0); next }
        /Thread [0-9]+: Fatal error/ { emit($0); next }
    '
)"

echo
echo "==================== ERROR SUMMARY ===================="
if [ -z "$summary" ]; then
    echo "error: the command failed, but no error line was recognised in: $*"
    echo "error: read the output of this step above the summary"
else
    total="$(printf '%s\n' "$summary" | wc -l | tr -d ' ')"
    printf '%s\n' "$summary" | head -n "$max_lines" | cut -c1-1000
    if [ "$total" -gt "$max_lines" ]; then
        echo "error: ... and $((total - max_lines)) more lines; see the output of this step"
    fi
fi
echo "================ END OF ERROR SUMMARY ================="
echo

# The same list on the summary page of the run.
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    {
        echo "### Errors"
        echo
        echo '```'
        if [ -z "$summary" ]; then echo "no error line recognised; see the job log"; else printf '%s\n' "$summary" | head -n 50 | cut -c1-600; fi
        echo '```'
    } >> "$GITHUB_STEP_SUMMARY"
fi
exit 0
