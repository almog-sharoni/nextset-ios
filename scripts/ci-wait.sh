#!/usr/bin/env bash
# Waits for the CI run of a branch and prints its result: status, jobs, URL and, if it failed, the
# de-duplicated error lines of the failed steps.
#
#   scripts/ci-wait.sh [<branch>] [--sha <commit>] [--timeout <minutes>] [--no-wait]
#
#   <branch>     branch to look at; default: the branch checked out where you run the script
#   --sha        commit whose run is wanted; default: the local tip of <branch> (what you just pushed).
#                If the branch does not exist locally, the newest run of the branch is used.
#   --timeout    give up after this many minutes (default 60)
#   --no-wait    report the current state and exit, do not wait for the run to finish
#
# Typical use, right after `git push`:
#   scripts/ci-wait.sh            # or: scripts/ci-wait.sh my-branch
#
# Exit status: 0 = run succeeded, 1 = run failed or was cancelled, 2 = no run found / timeout / gh error,
#              3 = still running (only with --no-wait).
#
# Needs the GitHub CLI (gh), authenticated for the repository. Calls that fail (rate limit, HTTP 429,
# network) are retried up to 6 times, 10 s apart. Environment: NEXTSET_REPO (default
# almog-sharoni/nextset-ios), CI_WORKFLOW (default ci.yml), CI_POLL_SECONDS (default 15).
set -u

REPO="${NEXTSET_REPO:-almog-sharoni/nextset-ios}"
WORKFLOW="${CI_WORKFLOW:-ci.yml}"
POLL="${CI_POLL_SECONDS:-15}"
FIND_RUN_SECONDS="${CI_FIND_RUN_SECONDS:-180}"

branch=""
sha=""
timeout_minutes=60
wait_for_end=1

while [ "$#" -gt 0 ]; do
    case "$1" in
        --sha) sha="${2:-}"; shift 2 ;;
        --timeout) timeout_minutes="${2:-60}"; shift 2 ;;
        --no-wait) wait_for_end=0; shift ;;
        -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        -*) echo "ci-wait: unknown option $1" >&2; exit 2 ;;
        *) branch="$1"; shift ;;
    esac
done

if ! command -v gh >/dev/null 2>&1; then
    echo "ci-wait: the GitHub CLI (gh) is not installed" >&2
    exit 2
fi

if [ -z "$branch" ]; then
    branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || true)"
    if [ -z "$branch" ] || [ "$branch" = "HEAD" ]; then
        echo "ci-wait: no branch given and no branch is checked out here" >&2
        exit 2
    fi
fi

if [ -z "$sha" ]; then
    sha="$(git rev-parse --verify --quiet "refs/heads/$branch" 2>/dev/null || true)"
fi

# gh with retries. Prints the output of the first successful call; fails after 6 attempts.
gh_retry() {
    local attempt=1 out err status
    err="$(mktemp)"
    while :; do
        out="$(gh "$@" 2>"$err")"
        status=$?
        if [ "$status" -eq 0 ]; then
            rm -f "$err"
            printf '%s\n' "$out"
            return 0
        fi
        if [ "$attempt" -ge 6 ]; then
            echo "ci-wait: gh $1 $2 failed 6 times: $(head -c 400 "$err" | tr '\n' ' ')" >&2
            rm -f "$err"
            return 1
        fi
        echo "ci-wait: gh $1 $2 failed (attempt $attempt of 6: $(head -c 160 "$err" | tr '\n' ' ')); retrying in 10 s" >&2
        attempt=$((attempt + 1))
        sleep 10
    done
}

# Prints "<run id>" of the run for $sha (or the newest run of the branch when $sha is empty); nothing if none.
find_run() {
    local filter
    if [ -n "$sha" ]; then
        filter="[.[] | select(.headSha == \"$sha\")] | .[0].databaseId // empty"
    else
        filter=".[0].databaseId // empty"
    fi
    gh_retry run list -R "$REPO" --workflow "$WORKFLOW" --branch "$branch" --limit 20 \
        --json databaseId,headSha --jq "$filter"
}

echo "ci-wait: repository $REPO, branch $branch${sha:+, commit ${sha:0:9}}"

run_id=""
waited=0
while :; do
    run_id="$(find_run)" || exit 2
    [ -n "$run_id" ] && break
    if [ "$wait_for_end" -eq 0 ] || [ "$waited" -ge "$FIND_RUN_SECONDS" ]; then
        break
    fi
    [ "$waited" -eq 0 ] && echo "ci-wait: no run for this commit yet; waiting for GitHub to start one (did you push?)"
    sleep 10
    waited=$((waited + 10))
done

if [ -z "$run_id" ] && [ -n "$sha" ]; then
    # Nothing for this commit: fall back to the newest run of the branch, and say so.
    sha_wanted="$sha"
    sha=""
    run_id="$(find_run)" || exit 2
    if [ -n "$run_id" ]; then
        echo "ci-wait: WARNING: no CI run for commit ${sha_wanted:0:9}. Showing the newest run of $branch instead."
        echo "ci-wait: WARNING: push the branch (git push -u origin $branch) if this is not what you want."
    fi
fi

if [ -z "$run_id" ]; then
    echo "ci-wait: no CI run found for branch $branch. Push it first: git push -u origin $branch" >&2
    exit 2
fi

url="https://github.com/$REPO/actions/runs/$run_id"
echo "ci-wait: run $run_id  $url"

# Prints "status|conclusion|headSha" and then one line per job: "  <conclusion or status>  <name>  (<minutes>)".
describe_run() {
    gh_retry run view "$run_id" -R "$REPO" --json status,conclusion,headSha,jobs --jq '
        "\(.status)|\(.conclusion // "")|\(.headSha)",
        (.jobs[] |
            "  \((if .status == "completed" then .conclusion else .status end) | . + "            " | .[0:12])  \(.name)" +
            (if .startedAt != null and .completedAt != null and .status == "completed" and .conclusion != "skipped"
             then "  (\(((.completedAt | fromdateiso8601) - (.startedAt | fromdateiso8601)) as $s | "\($s / 60 | floor) min \($s % 60) s"))"
             else "" end)),
        (.jobs[] | select(.status == "completed" and .conclusion == "failure") | "#failed|\(.databaseId)|\(.name)")'
}

# Reads a job log on stdin and prints its de-duplicated error lines: drops the "job<TAB>step<TAB>" prefix,
# the timestamp, colours and the checkout folder, and keeps the lines that contain "error:".
error_lines() {
    sed -E $'s/^[^\t]*\t[^\t]*\t//' \
        | sed -E 's/^(\xef\xbb\xbf)?[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9:.]+Z //' \
        | sed -E $'s/\x1b\\[[0-9;]*[A-Za-z]//g' \
        | sed -E 's/^##\[error\]/error: /' \
        | sed -E 's#(/Users/runner/work|/__w)/[^/ ]+/[^/ ]+/##g' \
        | grep -a -E "error:" \
        | awk '!seen[$0]++' \
        | head -n 120 | cut -c1-1000
}

deadline=$(( $(date +%s) + timeout_minutes * 60 ))
last_jobs=""
reported_jobs=""
while :; do
    description="$(describe_run)" || exit 2
    head_line="$(printf '%s\n' "$description" | head -n 1)"
    jobs="$(printf '%s\n' "$description" | tail -n +2 | grep -v '^#failed|')"
    failed_jobs="$(printf '%s\n' "$description" | grep '^#failed|' || true)"
    status="${head_line%%|*}"
    rest="${head_line#*|}"
    conclusion="${rest%%|*}"

    if [ "$jobs" != "$last_jobs" ]; then
        echo "ci-wait: $(date +%H:%M:%S) run is $status"
        [ -n "$jobs" ] && printf '%s\n' "$jobs"
        last_jobs="$jobs"
    fi

    [ "$status" = "completed" ] && break

    # A job failed while others still run: show its errors now. (The log of a single finished job can
    # be read before the run ends; the complete list follows at the end.)
    while IFS='|' read -r _ job_id job_name; do
        [ -n "$job_id" ] || continue
        case " $reported_jobs " in *" $job_id "*) continue ;; esac
        reported_jobs="$reported_jobs $job_id"
        if job_log="$(gh api "repos/$REPO/actions/jobs/$job_id/logs" 2>/dev/null)"; then
            echo "---- errors of \"$job_name\" (the run is still in progress) ----"
            printf '%s\n' "$job_log" | error_lines
            echo "----"
        fi
    done <<EOF_FAILED
$failed_jobs
EOF_FAILED

    if [ "$wait_for_end" -eq 0 ]; then
        echo "ci-wait: still running: $url"
        exit 3
    fi
    if [ "$(date +%s)" -ge "$deadline" ]; then
        echo "ci-wait: gave up after $timeout_minutes minutes; the run is still $status: $url" >&2
        exit 2
    fi
    sleep "$POLL"
done

echo
echo "ci-wait: RESULT: $conclusion   $url"

if [ "$conclusion" = "success" ]; then
    exit 0
fi

if [ "$conclusion" = "cancelled" ]; then
    echo "ci-wait: the run was cancelled, most likely because a newer push to $branch started a new run."
    echo "ci-wait: run the script again to follow the newest run."
fi

# Error lines of the failed steps: drop the "job<TAB>step<TAB>timestamp" prefix, keep lines with "error:".
echo
echo "==================== ERRORS (failed steps) ===================="
if failed_log="$(gh_retry run view "$run_id" -R "$REPO" --log-failed)"; then
    errors="$(printf '%s\n' "$failed_log" | error_lines)"
    if [ -n "$errors" ]; then
        printf '%s\n' "$errors"
    else
        echo "(no line with \"error:\" in the failed steps; read the log:  gh run view $run_id -R $REPO --log-failed | less)"
    fi
else
    echo "(could not download the log of the failed steps)"
fi
echo "==============================================================="
echo "Everything the failed steps printed:  gh run view $run_id -R $REPO --log-failed | less"
echo "Screenshots and UI hierarchies:        scripts/ci-screenshots.sh --run $run_id"
exit 1
