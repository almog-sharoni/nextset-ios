#!/usr/bin/env bash
# Fetches the screenshots (and text attachments) that the UI tests of a CI run saved.
#
#   scripts/ci-screenshots.sh [<branch>] [--run <run id>] [--out <folder>] [--artifact]
#
#   <branch>          branch whose newest CI run is used; default: the current branch
#   --run <run id>    use this run instead
#   --out <folder>    where the files go; default: ci-artifacts/screenshots (ignored by git)
#   --artifact        download the "screenshots" artifact (original PNG files) instead of reading the
#                     job logs. Needs access to GitHub's artifact storage, which sandboxes may block.
#
# By default the files are rebuilt from the job logs of the UI-test jobs, where CI prints them between
# marker lines (scripts/ci-export-attachments.sh). Large images arrive as reduced JPEG files.
# The UI tests run on main, on manual runs, and on branches named ui/<anything>; the whole suite runs
# in several jobs (shards), and the files of all of them land in the one folder. Jobs that are still
# running or were skipped are left out, and a line says so.
#
# Exit status: 0 files written, 1 the run has no UI-test attachments, 2 usage or GitHub error.
set -u

repo="${NEXTSET_REPO:-almog-sharoni/nextset-ios}"
workflow="${CI_WORKFLOW:-ci.yml}"
job_pattern="${CI_UI_JOB_PATTERN:-UI tests}"
branch=""
run_id=""
out="ci-artifacts/screenshots"
use_artifact=0

while [ "$#" -gt 0 ]; do
    case "$1" in
        --run) run_id="${2:-}"; shift 2 || { echo "ci-screenshots: --run needs a value" >&2; exit 2; } ;;
        --out) out="${2:-}"; shift 2 || { echo "ci-screenshots: --out needs a value" >&2; exit 2; } ;;
        --artifact) use_artifact=1; shift ;;
        -h|--help) sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        -*) echo "ci-screenshots: unknown option $1" >&2; exit 2 ;;
        *) branch="$1"; shift ;;
    esac
done

# Runs gh; retries when GitHub or the proxy asks to slow down. Output of the last attempt on stdout.
gh_retry() {
    local attempt output status
    for attempt in 1 2 3 4 5 6; do
        output="$(gh "$@" 2>"$error_file")"
        status=$?
        if [ "$status" -eq 0 ]; then
            printf '%s\n' "$output"
            return 0
        fi
        echo "ci-screenshots: gh $1 $2 failed (attempt $attempt of 6: $(tr '\n' ' ' < "$error_file" | cut -c1-200)); retrying in 10 s" >&2
        sleep 10
    done
    return 1
}

error_file="$(mktemp)"
log_file="$(mktemp)"
trap 'rm -f "$error_file" "$log_file"' EXIT

if [ -z "$run_id" ]; then
    if [ -z "$branch" ]; then
        branch="$(git rev-parse --abbrev-ref HEAD 2>/dev/null)" || { echo "ci-screenshots: no branch given" >&2; exit 2; }
    fi
    run_id="$(gh_retry run list -R "$repo" -w "$workflow" -b "$branch" -L 1 --json databaseId --jq '.[0].databaseId // empty')" || exit 2
    if [ -z "$run_id" ]; then
        echo "ci-screenshots: no CI run found for branch $branch" >&2
        exit 2
    fi
fi
echo "ci-screenshots: run $run_id  https://github.com/$repo/actions/runs/$run_id"
mkdir -p "$out"

if [ "$use_artifact" -eq 1 ]; then
    # "screenshots" is the merged artifact of all UI-test jobs. While the run is in progress, or when
    # the merge did not happen, the artifacts of the single jobs are "screenshots-<n>".
    if gh run download "$run_id" -R "$repo" -n screenshots -D "$out"; then
        ls -1 "$out"
        exit 0
    fi
    parts="$(mktemp -d)"
    if gh run download "$run_id" -R "$repo" -p 'screenshots-*' -D "$parts"; then
        find "$parts" -type f -exec mv -f {} "$out/" \;
        rm -rf "$parts"
        ls -1 "$out"
        exit 0
    fi
    rm -rf "$parts"
    echo "ci-screenshots: the artifact could not be downloaded; run again without --artifact" >&2
    exit 2
fi

# "<job id>|<status>|<conclusion>|<name>" of every UI-test job of the run.
jobs="$(gh_retry run view "$run_id" -R "$repo" --json jobs --jq ".jobs[] | select(.name | contains(\"$job_pattern\")) | \"\(.databaseId)|\(.status)|\(.conclusion // \"\")|\(.name)\"")" || exit 2
if [ -z "$jobs" ]; then
    echo "ci-screenshots: run $run_id has no job named \"$job_pattern…\" (it runs on main, manual runs and ui/*)" >&2
    exit 1
fi

: > "$log_file"
read_jobs=0
while IFS='|' read -r job_id job_status job_conclusion job_name; do
    [ -n "$job_id" ] || continue
    if [ "$job_status" != "completed" ]; then
        echo "ci-screenshots: \"$job_name\" is still $job_status; its screenshots are left out" >&2
        continue
    fi
    if [ "$job_conclusion" = "skipped" ]; then
        continue
    fi
    one_log="$(mktemp)"
    if gh_retry run view "$run_id" -R "$repo" --job "$job_id" --log > "$one_log"; then
        echo "ci-screenshots: reading \"$job_name\" ($job_conclusion)"
        cat "$one_log" >> "$log_file"
        read_jobs=$((read_jobs + 1))
    else
        # The log of a finished job of a run that is still in progress is served by the API.
        if gh api "repos/$repo/actions/jobs/$job_id/logs" > "$one_log" 2>/dev/null; then
            echo "ci-screenshots: reading \"$job_name\" ($job_conclusion)"
            cat "$one_log" >> "$log_file"
            read_jobs=$((read_jobs + 1))
        else
            echo "ci-screenshots: the log of \"$job_name\" is not available" >&2
        fi
    fi
    rm -f "$one_log"
done <<EOF_JOBS
$jobs
EOF_JOBS

if [ "$read_jobs" -eq 0 ]; then
    echo "ci-screenshots: no UI-test job of run $run_id has finished yet" >&2
    exit 2
fi

python3 - "$log_file" "$out" <<'PY'
import base64, os, re, sys

log_path, out = sys.argv[1], sys.argv[2]
# A log line is "<job>\t<step>\t<timestamp> <text>"; plain text (a saved log) is accepted too.
stamp = re.compile(r"^\ufeff?\d{4}-\d\d-\d\dT[\d:.]+Z ?")
begin = re.compile(r"^<<<<< ATTACHMENT (.+) (base64|text)$")
count = 0
name = kind = None
body = []
with open(log_path, encoding="utf-8", errors="replace") as f:
    for raw in f:
        line = raw.rstrip("\n").rstrip("\r")
        parts = line.split("\t", 2)
        text = stamp.sub("", parts[2] if len(parts) == 3 else line)
        if name is None:
            found = begin.match(text)
            if found:
                name, kind, body = os.path.basename(found.group(1)), found.group(2), []
            continue
        if text.startswith(">>>>> END ATTACHMENT"):
            target = os.path.join(out, name)
            try:
                if kind == "base64":
                    data = base64.b64decode("".join(body))
                else:
                    data = ("\n".join(l[2:] if l.startswith("| ") else l for l in body) + "\n").encode("utf-8")
                with open(target, "wb") as g:
                    g.write(data)
                count += 1
                print(f"{target}  ({len(data)} bytes)")
            except Exception as problem:
                print(f"ci-screenshots: {name} could not be decoded: {problem}", file=sys.stderr)
            name = None
            continue
        body.append(text.strip() if kind == "base64" else text)
if count == 0:
    print("ci-screenshots: the log contains no attachments", file=sys.stderr)
    sys.exit(1)
print(f"ci-screenshots: {count} file(s) in {out}")
PY
