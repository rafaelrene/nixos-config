progress() {
  if [[ -n ${NS_PROGRESS-} ]]; then
    print -r -- "${(pj:\t:)@}" >>"$NS_PROGRESS" || true
  fi
}

update_step() {
  update_phase=$1
  shift
  print -- "$update_title: $update_phase..."
  "$@"
}

# Report completion from the worker, even while the parent is waiting on a slower sibling.
update_job() {
  local name=${1#* } code=0
  progress job "$name" "${1%% *}"
  update_step "$@" || code=$?
  progress job "$name" "$code"
  return "$code"
}

update_pids=()
update_labels=()
start_update() {
  update_job "$@" &
  update_pids+=($!)
  update_labels+=("$1")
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

agent_title() {
  case "${1:t}" in
    update-agy) print 'Antigravity' ;;
    update-claude) print 'Claude Code' ;;
    update-codex) print 'Codex' ;;
    *) print -r -- "${1:t}" ;;
  esac
}

# Hand the failed steps to the caller without scraping logs or exposing command output.
report_failures() {
  if [[ -n ${NS_FAILURE_FILE-} ]]; then
    print -r -- "${(j:, :)failures}" >"$NS_FAILURE_FILE"
  fi
}

collect_failure() {
  local detail=''
  if [[ -s ${NS_FAILURE_FILE-} ]]; then
    detail=$(<"$NS_FAILURE_FILE")
    : >"$NS_FAILURE_FILE"
  fi
  failures+=("${detail:-$1}")
}

if [[ ${1-} == --functions ]]; then return; fi

notify_update() {
  [[ ${NIX_UPDATE_NOTIFY:-true} == true ]] || return 0
  "$update_notify" "$update_title" "$1" "$2" || {
    print -u2 -- "WARNING: $update_title could not deliver its $1 notification."
    return 1
  }
}

interrupt_update() {
  trap '' INT TERM HUP
  print -u2 -- $'\nUpdate interrupted.'
  notify_update error "Update interrupted. Log: $log"
  exit "$1"
}

# Run the command in a child so tee preserves its full output and exit status.
setopt NO_UNSET PIPE_FAIL
if [[ ${1-} != --run ]]; then
  summary=false
  watcher=()
  if [[ $1 == --summary ]]; then
    summary=true
    renderer=("$2" "$3")
    shift 3
  fi
  if [[ ${1-} == --watch-password ]]; then
    watcher=("$2" "$3")
    shift 3
  fi
  update_title=$1
  log=$2
  update_notify=$3
  umask 077
  if ! mkdir -p -- "${log:h}"; then
    print -u2 -- "ERROR: $1 could not create its log directory: ${log:h}"
    notify_update error "Cannot create the update log: $log"
    exit 1
  fi
  report=''
  if $summary; then
    if ! report=$(mktemp -d); then
      notify_update error 'Cannot create the update report.'
      exit 1
    fi
    trap 'rm -rf -- "$report"' EXIT
    trap 'interrupt_update 130' INT
    trap 'interrupt_update 143' TERM
    trap 'interrupt_update 129' HUP
  fi
  if (( ${#watcher} )) && [[ ${NIX_UPDATE_NOTIFY:-true} == true ]] && { true </dev/tty; } 2>/dev/null; then
    "${watcher[@]}" "$$" "$update_notify" "${report:+$report/password-notified}" </dev/tty &
  fi
  run=(zsh -f "$0" --run "$report" "$@")
  if $summary && [[ -t 0 && -t 1 && ${TERM-} != dumb ]]; then
    export NS_PROGRESS="$report/progress"
    : >"$NS_PROGRESS"
    "${run[@]}" 2>&1 | tee -a -- "$log" 2>"$report/log-error" | "${renderer[@]}" "$report" "$log"
    results=("${pipestatus[@]}")
  else
    "${run[@]}" 2>&1 | tee -a -- "$log"
    results=("${pipestatus[@]}")
  fi
  if (( results[2] != 0 )); then
    print -u2 -- "ERROR: $1 could not save its output to $log"
    notify_update error "Cannot save update output: $log"
    exit 1
  fi
  if $summary; then
    if (( results[1] != 0 )); then
      message="Update stopped (exit $results[1])."
      if [[ -s $report/result ]]; then message=$(<"$report/result"); fi
      notify_update error "$message"
    elif [[ -s $report/result ]]; then
      notify_update success 'Succeeded.'
    fi
  fi
  exit "$results[1]"
fi
update_report=$2
shift 2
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

TRAPEXIT() {
  local result=$? message
  # zsh also runs EXIT traps in command substitutions; keep their stdout intact.
  (( ZSH_SUBSHELL == 0 )) || return "$result"
  if (( $+functions[update_on_exit] )); then
    update_on_exit "$result" || true
  fi
  if (( result != 0 )); then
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
  if [[ -n "$update_report" ]]; then
    if (( result != 0 )) || [[ -n "$update_success" ]]; then
      print -r -- "$message" >"$update_report/result"
    fi
    progress exit "$result"
  elif (( result != 0 )) && [[ ${NIX_UPDATE_NOTIFY:-true} == true ]]; then
    if [[ "$update_background" == true && -e "$update_failure_marker" ]]; then
      return "$result"
    fi
    if notify_update error "$message Log: $update_log" &&
      [[ "$update_background" == true && -n "$update_failure_marker" ]]; then
      touch -- "$update_failure_marker"
    fi
  fi
  return "$result"
}
print -- "$(date '+%Y-%m-%d %H:%M:%S %Z') $update_title started."
source "$update_script" "$@"
