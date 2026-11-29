#!/usr/bin/env bash
# Godot Verify — headless matrix runner (macOS/Linux). The supported way to run the oracle.
#
# Usage:   ./run_matrix.sh [--unit A,B] [--require-red] [--tier quick|standard]
#          ./run_matrix.sh --lock | --relock --reason "<why>"
#   --unit A,B      run only these unit ids (an id no spec registers is RED)
#   --require-red   every fixture tagged "repro": true must have a recorded RED under
#                   .verify/redproof/ (the matrix writes one whenever such a fixture fails)
#   --tier          standard (default) needs verify/lock.json and is BLOCKED without it;
#                   quick runs without one. Lock drift is RED in both.
#   --lock          write verify/lock.json (sha256 of every contract, glue file, the
#                   policy override and the verifier list); refuses if a lock has drifted
#   --relock        a human re-lock: rewrite the lock and append {time, reason, changed}
#                   to verify/lock-history.jsonl
# Env:     GODOT_PATH  Godot executable (default: `godot` on PATH)
#          GV_TIMEOUT  seconds before the run is killed (default 300)
#          GV_EXIT_GRACE  seconds Godot may take to exit after writing its result before
#                      it is killed as frozen in teardown (default 10)
# Exit:    0 GREEN (or LOCKED) · 1 RED · 2 BLOCKED (no verdict to trust: Godot missing,
#          timed out, crashed before writing a result carrying this run's nonce, no lock in
#          the standard tier, or a refused lock)
#
# The verdict comes only from .verify/result.json, and only when it carries the random
# nonce this run passed in. Nothing the game prints and no stale file can make a run pass,
# and Godot's own exit code (unreliable on headless teardown) is ignored. Any SCRIPT ERROR,
# Parse Error or SHADER ERROR in the run's log makes it RED even if every cell passed.
# Output: one summary line, a "POLICY  ..." line when verify/policy.gd overrides any rule,
# then one "FAIL[unit/fixture] reason" line per bad cell. The full log is .verify/last.log.
# Keep .verify/ out of version control; commit verify/lock.json and lock-history.jsonl.
set -uo pipefail

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
godot="${GODOT_PATH:-godot}"
timeout_s="${GV_TIMEOUT:-300}"
exit_grace="${GV_EXIT_GRACE:-10}"
user_args=()
while [[ $# -gt 0 ]]; do
	case "$1" in
		--unit)
			[[ $# -ge 2 ]] || { echo "BLOCKED  --unit needs a comma-separated list of unit ids" >&2; exit 2; }
			user_args+=("--unit=$2")
			shift 2
			;;
		--require-red|--lock|--relock) user_args+=("$1"); shift ;;
		--tier)
			[[ $# -ge 2 && ( "$2" == quick || "$2" == standard ) ]] \
				|| { echo "BLOCKED  --tier needs quick or standard" >&2; exit 2; }
			user_args+=("--tier=$2")
			shift 2
			;;
		--reason)
			[[ $# -ge 2 ]] || { echo "BLOCKED  --reason needs the text of why the lock changed" >&2; exit 2; }
			user_args+=("--reason=$2")
			shift 2
			;;
		*) echo "BLOCKED  unknown argument '$1'" >&2; exit 2 ;;
	esac
done

if ! command -v "$godot" >/dev/null 2>&1 && [[ ! -x "$godot" ]]; then
	echo "BLOCKED  Godot not found. Set GODOT_PATH to the Godot executable." >&2
	exit 2
fi
# macOS ships no `timeout`; coreutils (brew install coreutils) provides gtimeout.
tmo="$(command -v timeout || command -v gtimeout)" \
	|| { echo "BLOCKED  needs 'timeout' (coreutils) to bound the run" >&2; exit 2; }

out_dir="$project_dir/.verify"
result="$out_dir/result.json"
log="$out_dir/last.log"
mkdir -p "$out_dir"
rm -f "$result"
: >"$log"
nonce="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
SECONDS=0

# First run in a fresh checkout, or after a kernel sync: build the import cache and
# class_name registry, or GV* classes fail to resolve. Import noise is logged, not scanned.
class_cache="$project_dir/.godot/global_script_class_cache.cfg"
if [[ ! -f "$class_cache" ]] \
	|| [[ -n "$(find "$project_dir/addons/godot_verify" -name '*.gd' -newer "$class_cache" -print -quit 2>/dev/null)" ]]; then
	"$tmo" "$timeout_s" "$godot" --headless --path "$project_dir" --import >>"$log" 2>&1
fi
scan_from=$(($(wc -l <"$log") + 1))

tab=$'\t'
# Godot sometimes freezes in engine teardown after the matrix has written its result. Once a
# complete result.json carrying this run's nonce exists, give it GV_EXIT_GRACE seconds to exit,
# then kill it and read the verdict from the file as usual.
"$tmo" -k 5 "$timeout_s" "$godot" --headless --fixed-fps 60 --path "$project_dir" \
	--script res://addons/godot_verify/harness/matrix.gd \
	-- --nonce="$nonce" ${user_args[@]+"${user_args[@]}"} >>"$log" 2>&1 &
gpid=$!
seen=-1
hung=0
while kill -0 "$gpid" 2>/dev/null; do
	if [[ $seen -lt 0 && -f "$result" ]] && [[ "$(tail -c 2 "$result")" == *"}"* ]] \
		&& grep -qE "^${tab}\"nonce\": \"${nonce}\",?$" "$result"; then
		seen=$SECONDS
	fi
	if [[ $seen -ge 0 && $((SECONDS - seen)) -ge $exit_grace ]]; then
		hung=1
		pkill -KILL -P "$gpid" 2>/dev/null
		kill -KILL "$gpid" 2>/dev/null
		break
	fi
	sleep 0.5
done
wait "$gpid" 2>/dev/null
status=$?
if [[ $hung -eq 1 ]]; then
	echo "note: Godot froze at exit after writing its result; killed after ${exit_grace}s" >>"$log"
elif [[ $status -eq 124 || $status -eq 137 ]]; then
	echo "BLOCKED  matrix timed out after ${timeout_s}s (raise GV_TIMEOUT) · log .verify/last.log"
	exit 2
fi

if [[ ! -f "$result" ]] || ! grep -qE "^${tab}\"nonce\": \"${nonce}\",?$" "$result"; then
	echo "BLOCKED  no .verify/result.json carrying this run's nonce (Godot exit $status) · log .verify/last.log"
	exit 2
fi

verdict="$(sed -nE "s/^${tab}\"verdict\": \"(GREEN|RED|BLOCKED|LOCKED)\",?$/\1/p" "$result")"
summary="$(sed -nE "s/^${tab}\"summary\": \"(.*)\",?$/\1/p" "$result")"
policy="$(sed -nE "s/^${tab}\"policy_overrides\": \"(.+)\",?$/\1/p" "$result")"
errors="$(tail -n +"$scan_from" "$log" | grep -E "SCRIPT ERROR|Parse Error|SHADER ERROR")"
[[ -n "$errors" ]] && verdict="RED"

if [[ "$verdict" == "LOCKED" ]] || [[ "$verdict" == "BLOCKED" && "$summary" == BLOCKED* ]]; then
	# --lock / --relock: the summary is the whole message.
	echo "${summary//\\\"/\"}"
	[[ "$verdict" == "LOCKED" ]] && exit 0
	exit 2
fi
# summary is "GREEN ✓  N pass · ..."; print the counts after the final verdict.
echo "${verdict:-RED}  ${summary#*  } · ${SECONDS}s · log .verify/last.log"
[[ -n "$policy" ]] && echo "POLICY  $policy"
awk -v tab="$tab" '
	$0 == tab "\"cells\": [" { inside = 1; next }
	inside && $0 ~ "^" tab "]" { inside = 0 }
	inside && $0 ~ "^" tab tab tab "\"" {
		key = $0; sub("^" tab tab tab "\"", "", key); sub("\".*", "", key)
		val = $0; sub("^[^:]*: \"", "", val); sub("\",?$", "", val)
		cell[key] = val
	}
	inside && $0 ~ "^" tab tab "}" { printf "FAIL[%s/%s] %s\n", cell["unit"], cell["fixture"], cell["reason"] }
' "$result"
if [[ -n "$errors" ]]; then
	printf '%s\n' "$errors" | head -n 5 | sed 's/^/FAIL[log] /'
fi

[[ "$verdict" == "GREEN" ]] && exit 0
[[ "$verdict" == "BLOCKED" ]] && exit 2
exit 1
