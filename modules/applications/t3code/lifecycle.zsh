setopt NO_UNSET PIPE_FAIL

settings_file=$1
action=$2
shift 2
if [[ "$action" == --help || "$action" == -h ]]; then
  print -- 'Usage: t3-lifecycle <stage GENERATION | seed | request | request-rollback | activate | rollback | launch [ARGS...]>'
  exit 0
fi
keys=(state profile staged desktopApp desktopCommand spawn serviceCommand serviceFile healthUrl initial darwin processCommand serverConfiguration home)
for key in "${keys[@]}"; do
  IFS= read -r -d '' "$key" || exit 1
done < <(jq -j --args '. as $settings | $ARGS.positional[] | $settings[.] | (if . == null then "" else tostring end), "\u0000"' "${keys[@]}" < "$settings_file")
failure=''
fail() {
  failure=$1
  print -u2 -r -- "$failure"
  return 1
}
run() {
  "$@" || { fail "Command failed: $*"; return 1; }
}
generation() {
  if [[ -e "$1" ]]; then readlink -f "$1"; fi
}
active() {
  local target
  target=$(generation "$profile") || return
  print -r -- "${target:-$initial}"
}
stage_generation() {
  run nix build --no-link --profile "$staged" "$1" || return
  nix-env --profile "$staged" --delete-generations old || print -u2 -- 'Staged profile pruning failed; daily garbage collection will retry.'
}
install_executables() {
  [[ "$darwin" == true ]] || return 0
  run "$1/share/darwin-identity/install"
}
# Keep failed releases blocked across retries. Accept the old single-path record.
is_blocked() {
  jq -e --arg target "$1" '(if type == "array" then . else [.] end) | index($target) != null' \
    "$state/blocked.json" >/dev/null 2>&1
}
block() {
  local existing updated
  existing=$(cat "$state/blocked.json" 2>/dev/null) || existing='[]'
  updated=$(jq -cn --argjson existing "$existing" --arg target "$1" \
    '($existing | if type == "array" then . else [.] end) + [$target] | unique') || return
  save_state blocked.json "$updated"
}
profile_version() {
  nix-env --profile "$profile" --list-generations | awk '/\(current\)/ { version = $1 } END { print version }'
}
rollback_version() {
  local listing version target current
  current=$(active) || return
  listing=$(nix-env --profile "$profile" --list-generations | awk '/\(current\)/ { current = 1 } !current { print $1 }') || return
  local -a versions=("${(@f)listing}")
  for version in "${(@Oa)versions}"; do
    [[ -n "$version" ]] || continue
    target=$(generation "$profile-$version-link") || return
    if [[ -n "$target" && "$target" != "$current" ]] && ! is_blocked "$target"; then
      print -- "$version"
      return
    fi
  done
  fail 'No previous working T3 Code generation is available.'
}

# Read process names and arguments separately because executable names may contain
# spaces. A process disappearing between snapshots is simply omitted.
desktop_processes() {
  local names arguments uid
  uid=$(id -u) || return
  names=$("$processCommand" -wwaxo pid=,ppid=,uid=,comm=) || return
  arguments=$("$processCommand" -wwaxo pid=,args=) || return
  printf '%s\0%s' "$names" "$arguments" | jq -Rsc --argjson uid "$uid" \
    --arg profile "$profile" --arg app "$desktopApp" --arg retained "$home/Applications/.T3 Code.next.app" --argjson darwin "$darwin" '
    split("\u0000") as [$names, $arguments] |
    ($arguments | split("\n") | map(try capture("^\\s*(?<pid>[0-9]+)\\s+(?<command>.*)$") catch empty)
      | map({key: .pid, value: .command}) | from_entries) as $commands |
    [$names | split("\n")[] | try capture("^\\s*(?<pid>[0-9]+)\\s+(?<ppid>[0-9]+)\\s+(?<uid>[0-9]+)\\s+(?<name>.*)$") catch empty |
      .command = $commands[.pid] | .pid |= tonumber | .ppid |= tonumber | .uid |= tonumber |
      select(.uid == $uid and .command != null) |
      (.name | split("/") | last) as $name |
      select(($name | test("^T3 Code \\(")) or $name == "t3code" or $name == "t3code-desktop") |
      select((.command | test("^/nix/store/[^/]+-t3code-desktop[^/]*/")) or
        (.command | startswith($profile + "/")) or
        ($darwin and ((.command | startswith($app + "/Contents/")) or
          (.command | startswith($retained + "/Contents/")))))]'
}
desktops() {
  jq '[.[] | select(.command | contains(" --type=") | not)] | . as $clients | [.[] | select(.ppid as $parent | $clients | any(.pid == $parent) | not)]'
}
desktop_current() {
  local pid=$1 target=$2 result version mapped
  if [[ "$darwin" == true ]]; then
    result=$("$desktopCommand" "$settings_file" process-current "$target" "$pid") || return 1
    [[ "$result" == true ]]
  else
    version=$(jq -er '.version' "$target/share/t3code/release.json") || return 1
    mapped=$(lsof -a -p "$pid" -d txt -Fn) || return 1
    print -r -- "$mapped" | jq -Rse --arg version "$version" 'split("\n") | any(startswith("n/nix/store/") and (contains("-t3code-desktop-" + $version + "/") or contains("-t3code-desktop-" + $version + "-extracted/")))' >/dev/null
  fi
}
server_pid() {
  local result
  if [[ "$darwin" == true ]]; then
    result=$("$serviceCommand" print "gui/$(id -u)/org.nixos.t3code") || return 1
    print -r -- "$result" | jq -Rsr 'try capture("(?m)^\\s*pid = (?<pid>[0-9]+)\\s*$").pid catch "0"'
  else
    "$serviceCommand" --user show t3code.service --property MainPID --value
  fi
}
server_running() {
  local target=$1 pid=$2 running executable configuration
  running=$(cat "$state/running.json" 2>/dev/null) || return 1
  jq -e --arg pid "$pid" '(.pid | tostring) == $pid' <<<"$running" >/dev/null || return 1
  configuration=$(readlink -f "$serverConfiguration") || return 1
  if ! jq -e --arg generation "$target" --arg configuration "$configuration" \
    '.generation == $generation and .configuration == $configuration' <<<"$running" >/dev/null; then
    [[ "$darwin" == true ]] && "$desktopCommand" "$settings_file" same-server "$target" <<<"$running" || return 1
  fi
  if [[ "$darwin" == true ]]; then
    executable=$("$processCommand" -p "$pid" -o comm=) || return 1
    [[ "$executable" == "${profile}-executables/bin/"* ]] || return 1
  fi
}
healthy() {
  local target=$1 pid listener descriptor version
  pid=$(server_pid) || return 1
  server_running "$target" "$pid" || return 1
  listener=$(lsof -nP -a -p "$pid" -iTCP:3773 -sTCP:LISTEN -t) || return 1
  [[ "$listener" == "$pid" ]] || return 1
  descriptor=$(curl --fail --silent --max-time 2 "$healthUrl") || return 1
  version=$(jq -er '.version' "$target/share/t3code/release.json") || return 1
  jq -e --arg version "$version" '.serverVersion == $version' <<<"$descriptor" >/dev/null
}
wait_ready() {
  local target=$1 deadline=$(( SECONDS + 180 ))
  while (( SECONDS < deadline )); do
    if healthy "$target"; then return; fi
    sleep 0.2 || return
  done
  fail 'T3 Code did not become ready. The desktop stays closed; inspect the server logs before retrying t3-activate.'
}
wait_stopped() {
  local service=$1 pid=$2 result code deadline=$(( SECONDS + 30 ))
  while (( SECONDS < deadline )); do
    result=$("$serviceCommand" print "$service" 2>&1)
    code=$?
    if ((code == 113)) && { [[ -z "$pid" || "$pid" == 0 ]] || ! kill -0 "$pid" 2>/dev/null; }; then return; fi
    if ((code != 0 && code != 113)); then fail "Cannot inspect the stopping T3 Code service: $result"; return; fi
    sleep 0.2 || return
  done
  fail 'T3 Code did not stop. The active profile is unchanged; inspect the server logs before retrying t3-activate.'
}
request() {
  local rollback=$1 name=t3code-restart service result pid exit_status deadline=$(( SECONDS + 900 ))
  [[ "$rollback" != true ]] || name=t3code-rollback
  print -- 'T3 Code: waiting for coordinated activation...'
  if [[ "$darwin" == true ]]; then
    service="gui/$(id -u)/org.nixos.$name"
    run "$serviceCommand" kickstart -p "$service" >/dev/null || return
    while (( SECONDS < deadline )); do
      result=$("$serviceCommand" print "$service" 2>&1) || { fail "Cannot inspect T3 Code activation: $result"; return; }
      pid=$(print -r -- "$result" | jq -Rsr 'try capture("(?m)^\\s*pid = (?<pid>[0-9]+)\\s*$").pid catch ""') || return
      if [[ -z "$pid" ]]; then
        exit_status=$(print -r -- "$result" | jq -Rser 'capture("(?m)^\\s*last exit code = (?<code>-?[0-9]+)\\s*$").code') || return
        if [[ "$exit_status" != 0 ]]; then fail "T3 Code activation failed. See $home/.local/state/nix-darwin/t3code-activation.log."; return; fi
        print -- 'T3 Code: activation completed.'
        return
      fi
      sleep 0.2 || return
    done
    fail 'T3 Code activation is still running after fifteen minutes. Inspect the activation log.'
  else
    run "$serviceCommand" --user start "$name.service" || return
    print -- 'T3 Code: activation completed.'
  fi
}
launch() {
  local target existing clients pid deadline
  target=$(active) || return
  if [[ "$darwin" == true ]]; then
    if [[ -z "$target" ]]; then fail 'No T3 Code release is installed.'; return; fi
    wait_ready "$target" || return
  elif [[ -z "$target" ]] || ! healthy "$target"; then
    fail "T3 Code's active server is not ready. Run t3-activate, then reopen the desktop."
    return
  fi
  existing=$(desktop_processes | desktops) || return
  if (( $(jq 'length' <<<"$existing") > 1 )); then fail 'An outdated or duplicate T3 Code desktop is running. Run t3-activate to replace it.'; return; fi
  for pid in ${(f)"$(jq -r '.[].pid' <<<"$existing")"}; do
    if ! desktop_current "$pid" "$target"; then fail 'An outdated or duplicate T3 Code desktop is running. Run t3-activate to replace it.'; return; fi
  done
  run "$spawn" "$@" || return
  deadline=$(( SECONDS + 30 ))
  while (( SECONDS < deadline )); do
    clients=$(desktop_processes | desktops) || return
    if [[ "$(jq 'length' <<<"$clients")" == 1 ]] && desktop_current "$(jq -r '.[0].pid' <<<"$clients")" "$target"; then return; fi
    sleep 0.2 || return
  done
  fail "T3 Code desktop did not start. See $state/desktop.log."
}
retained_processes() {
  desktop_processes | jq --argjson original "$1" '[.[] | select(.pid as $pid | $original | any(.pid == $pid))]'
}
stop_desktops() {
  local original=$1 current remaining pid attempt
  [[ "$original" != '[]' ]] || return 0
  print -u2 -- 'T3 Code: closing desktop clients...'
  current=$(retained_processes "$original") || return
  # Main clients shut down their workers before any survivors are forced closed.
  for pid in ${(f)"$(jq -r '. as $clients | .[] | select(.ppid as $parent | $clients | any(.pid == $parent) | not) | .pid' <<<"$current")"}; do
    kill -TERM "$pid" 2>/dev/null || true
  done
  for ((attempt = 1; attempt <= 5; attempt++)); do
    remaining=$(retained_processes "$original") || return
    [[ "$remaining" != '[]' ]] || return 0
    sleep 1 || return
  done
  # Recheck ownership before signalling a PID that may have been reused.
  remaining=$(retained_processes "$original") || return
  if [[ "$remaining" != '[]' ]]; then
    print -u2 -- 'T3 Code: force-stopping unresponsive desktop processes...'
    for pid in ${(f)"$(jq -r '.[].pid' <<<"$remaining")"}; do kill -KILL "$pid" 2>/dev/null || true; done
  fi
  for ((attempt = 1; attempt <= 5; attempt++)); do
    remaining=$(retained_processes "$original") || return
    [[ "$remaining" != '[]' ]] || return 0
    sleep 1 || return
  done
  fail 'T3 Code desktop did not quit. Activation stopped before changing the server.'
}
# Every journal write reaches disk before its corresponding mutation.
save_state() {
  local file="$state/$1" temporary="$state/$1.tmp"
  print -r -- "$2" >"$temporary" || return
  run sync "$temporary" || return
  run mv -f "$temporary" "$file" || return
  run sync "$state"
}
clear_journal() {
  run rm -f "$state/activation.json" "$state/recovery" || return
  run sync "$state"
}
desktop_action() {
  if [[ "$darwin" == true ]]; then run "$desktopCommand" "$settings_file" "$1" "$2"; fi
}
app_current() {
  [[ "$darwin" == true ]] || return 0
  local result
  result=$("$desktopCommand" "$settings_file" current "$1") || return 1
  [[ "$result" == true ]]
}
stop_server() {
  local domain pid result code
  if [[ "$darwin" == true ]]; then
    domain="gui/$(id -u)"
    pid=$(server_pid) || pid=''
    result=$("$serviceCommand" print "$domain/org.nixos.t3code" 2>&1)
    code=$?
    if ((code == 0)); then run "$serviceCommand" bootout "$domain/org.nixos.t3code" || return; fi
    wait_stopped "$domain/org.nixos.t3code" "$pid"
  else
    run "$serviceCommand" --user stop t3code.service
  fi
}
start_server() {
  if [[ "$darwin" == true ]]; then
    run "$serviceCommand" bootstrap "gui/$(id -u)" "$serviceFile"
  else
    run "$serviceCommand" --user start t3code.service
  fi
}
# Once the new server starts it can commit migrations the previous release cannot read.
apply_generation() {
  local target=$1 version=${2-} processes remaining
  processes=$(desktop_processes) || return
  stop_desktops "$processes" || return
  remaining=$(desktop_processes) || return
  if [[ "$remaining" != '[]' ]]; then fail 'A T3 Code desktop appeared during shutdown.'; return; fi
  stop_server || return
  install_executables "$target" || return
  if [[ -n "$version" && -e "$profile-$version-link" ]]; then
    run nix profile rollback --profile "$profile" --to "$version" || return
  else
    run nix build --no-link --profile "$profile" "$target" || return
  fi
  desktop_action install "$target" || return
  start_server
}
finish_generation() {
  local target=$1 reopen=$2
  wait_ready "$target" || return
  desktop_action dock "$target" || return
  if [[ "$reopen" == true ]]; then launch || return; fi
}
recover() {
  local journal old target reopen version
  journal=$(cat "$state/activation.json") || return
  old=$(jq -er '.previous' <<<"$journal") || return
  target=$(jq -er '.target' <<<"$journal") || return
  reopen=$(jq -r '.reopen' <<<"$journal") || return
  version=$(jq -r '.previousVersion // empty' <<<"$journal") || return
  print -- 'T3 Code: restoring the previous release after an incomplete activation...'
  # Old journals have no generation number. Nix can still restore their store path.
  desktop_action prepare "$old" || return
  apply_generation "$old" "$version" || return
  finish_generation "$old" "$reopen" || return
  stage_generation "$old" || return
  if [[ "$target" != "$old" ]]; then block "$target" || return; fi
  clear_journal || return
  print -- 'T3 Code: the previous release is running. Database files were left untouched.'
}
restore_after_failure() {
  local reason=${failure:-'A lifecycle command failed'}
  if ! recover; then
    fail "Activation failed: $reason Recovery also failed: ${failure:-A lifecycle command failed}. The previous release and recovery journal are retained; retry t3-activate."
    return
  fi
  fail "Activation failed: $reason The previous release was restored."
}
can_keep_running() {
  local old=$1 target=$2 rollback=$3
  [[ "$old" == "$target" ]] && return 0
  [[ "$darwin" == true && "$rollback" == false && -n "$old" &&
    "$old/share/darwin-identity/manifest.json" -ef "$target/share/darwin-identity/manifest.json" ]]
}
activate() {
  local rollback=$1 old target old_version target_version='' processes clients clients_current=true reopen=${2:-false}
  old=$(active) || return
  update_phase='checking the staged release and active server'
  if [[ "$rollback" == true ]]; then
    target_version=$(rollback_version) || return
    target=$(generation "$profile-$target_version-link") || return
  else
    target=$(generation "$staged") || return
    target=${target:-$old}
  fi
  if [[ -z "$target" ]]; then fail 'No T3 Code release is available for this operation.'; return; fi
  if is_blocked "$target"; then fail 'This T3 Code generation failed or was rolled back. Stage a different release before activating it.'; return; fi
  processes=$(desktop_processes) || return
  clients=$(desktops <<<"$processes") || return
  if [[ "$processes" != '[]' ]]; then
    if [[ "$(jq 'length' <<<"$clients")" != 1 ]]; then clients_current=false
    elif ! desktop_current "$(jq -r '.[0].pid' <<<"$clients")" "$target"; then clients_current=false; fi
  fi
  if [[ -e "$state/activation.json" && "$old" == "$target" ]] && server_running "$target" "$(server_pid)"; then
    wait_ready "$target" || return
  fi
  if [[ "$clients_current" == true ]] && can_keep_running "$old" "$target" "$rollback" &&
    healthy "$target" && app_current "$target"; then
    install_executables "$target" || return
    if [[ "$old" != "$target" ]]; then
      desktop_action install "$target" || return
      run nix build --no-link --profile "$profile" "$target" || return
    fi
    desktop_action dock "$target" || return
    if [[ "$reopen" == true && "$clients" == '[]' ]]; then launch || return; fi
    if [[ -e "$state/activation.json" ]]; then clear_journal || return; fi
    print -- 'T3 Code: the active server and desktop are current.'
    return
  fi
  if [[ -z "$old" ]]; then fail 'No previous T3 Code release exists. Bootstrap it before activation.'; return; fi
  desktop_action prepare "$target" || return
  update_phase='promoting the release and checking server readiness'
  # Profile history owns rollback. This temporary root also protects recovery if
  # scheduled garbage collection prunes old generations during activation.
  if [[ ! -e "$profile" ]]; then run nix build --no-link --profile "$profile" "$old" || return; fi
  old_version=$(profile_version) || return
  run nix build --out-link "$state/recovery" "$old" || return
  [[ "$clients" == '[]' ]] || reopen=true
  save_state activation.json "$(jq -cn --arg previous "$old" --arg previousVersion "$old_version" --arg target "$target" --argjson reopen "$reopen" --argjson rollback "$rollback" '$ARGS.named')" || return
  if ! apply_generation "$target" "$target_version"; then
    restore_after_failure
    return
  fi
  if ! finish_generation "$target" "$reopen"; then
    [[ "$rollback" == true ]] || return 1
    restore_after_failure
    return
  fi
  if [[ "$rollback" == true ]]; then
    stage_generation "$target" || return
    if [[ "$old" != "$target" ]]; then block "$old" || return; fi
  fi
  clear_journal || return
  local version
  version=$(jq -er '.version' "$target/share/t3code/release.json") || return
  print -- "T3 Code: activated $version."
  update_success="Server and desktop $version activated; server readiness verified."
}
perform() {
  local target
  case "$action" in
    stage)
      target=${1:?A release generation is required}
      if is_blocked "$target"; then fail 'This T3 Code generation failed or was rolled back; leaving the working release installed.'; return; fi
      stage_generation "$target"
      ;;
    seed)
      target=$(generation "$profile") || return
      if [[ -z "$target" ]]; then
        target=$(generation "$staged") || return
        target=${target:-$initial}
        if [[ -z "$target" ]]; then fail 'No T3 Code bootstrap release is available.'; return; fi
        install_executables "$target" || return
        run nix build --no-link --profile "$profile" "$target" || return
      else
        install_executables "$target" || return
      fi
      ;;
    request) request false ;;
    request-rollback) request true ;;
    activate|rollback|launch)
      local reopen=false
      if [[ -e "$state/activation.json" ]]; then
        if jq -e '.rollback' "$state/activation.json" >/dev/null; then
          recover || return
        else
          reopen=$(jq -r '.reopen' "$state/activation.json") || return
          if [[ "$action" == launch ]]; then activate false || return; fi
        fi
      fi
      case "$action" in
        launch) launch "$@" ;;
        activate) activate false "$reopen" ;;
        rollback) activate true "$reopen" ;;
      esac
      ;;
    *) fail "Unknown T3 Code lifecycle action: $action" ;;
  esac
}
run mkdir -p "${profile:h}" || exit
if ! perform "$@"; then
  update_failure=$failure
  exit 1
fi
