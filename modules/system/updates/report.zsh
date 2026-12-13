update_step() {
  update_phase=$1
  shift
  print -- "$update_title: $update_phase..."
  "$@"
}

update_pids=()
update_labels=()
start_update() {
  local label=$1
  shift
  print -- "$update_title: $label..."
  "$@" &
  update_pids+=($!)
  update_labels+=("$label")
}

# Reap every job before the next phase can read the checkout or switch profiles.
wait_updates() {
  local index
  for ((index = 1; index <= ${#update_pids}; index++)); do
    if ! wait "${update_pids[index]}"; then
      failures+=("${update_labels[index]}")
    fi
  done
  update_pids=()
  update_labels=()
}

if [[ ${1-} == --functions ]]; then return; fi

# Run the command in a child so tee preserves its full output and exit status.
setopt NO_UNSET PIPE_FAIL
if [[ ${1-} != --run ]]; then
  log=$2
  umask 077
  if ! mkdir -p -- "${log:h}"; then
    print -u2 -- "ERROR: $1 could not create its log directory: ${log:h}"
    "$3" "$1" error "Cannot create the update log: $log" || true
    exit 1
  fi
  zsh -f "$0" --run "$@" 2>&1 | tee -a -- "$log"
  results=("${pipestatus[@]}")
  if (( results[2] != 0 )); then
    print -u2 -- "ERROR: $1 could not save its output to $log"
    "$3" "$1" error "Cannot save update output: $log" || true
    exit 1
  fi
  exit "$results[1]"
fi
shift
update_title=$1
update_log=$2
update_notify=$3
update_script=$4
shift 4
update_phase=initialization
update_success=''
update_failure=''
update_failure_marker=''
update_background=false
update_notifications=${NIX_UPDATE_NOTIFY:-true}

TRAPEXIT() {
  local result=$? outcome=success message
  # zsh also runs EXIT traps in command substitutions; keep their stdout intact.
  (( ZSH_SUBSHELL == 0 )) || return "$result"
  if (( result != 0 )); then
    outcome=error
    message=${update_failure:-"Step failed: $update_phase (exit $result)."}
    print -u2 -- "ERROR: $update_title: $message"
    print -u2 -- "Log: $update_log"
  else
    message=${update_success:-Completed without changes.}
    print -- "$update_title: $message"
    if [[ -n "$update_failure_marker" ]]; then
      rm -f -- "$update_failure_marker"
    fi
  fi
  if [[ "$outcome" == error && "$update_background" == true &&
    -n "$update_failure_marker" && -e "$update_failure_marker" ]]; then
    return "$result"
  fi
  if [[ "$update_notifications" == true && ( "$outcome" == error || -n "$update_success" ) ]]; then
    if "$update_notify" "$update_title" "$outcome" "$message Log: $update_log"; then
      if [[ "$outcome" == error && "$update_background" == true && -n "$update_failure_marker" ]]; then
        touch -- "$update_failure_marker"
      fi
    else
      print -u2 -- "WARNING: $update_title could not deliver its $outcome notification."
    fi
  fi
  return "$result"
}
print -- "$(date '+%Y-%m-%d %H:%M:%S %Z') $update_title started."
source "$update_script" "$@"
