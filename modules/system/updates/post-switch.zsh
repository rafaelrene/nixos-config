setopt ERR_EXIT NO_UNSET PIPE_FAIL

update_title='Nix system update'
failures=()
source "$1" --functions
targets=$(cat "$2")
agent_updaters=("${(@f)$(jq -r '.agents[]' <<<"$targets")}")
t3_activator=$(jq -r '.t3.activate // empty' <<<"$targets")
for agent_updater in "${agent_updaters[@]}"; do
  [[ -n "$agent_updater" ]] || continue
  start_update "activating $(agent_title "$agent_updater")" "$agent_updater" --activate
done
if [[ -n "$t3_activator" ]]; then
  start_update 'activating T3 Code' "$t3_activator"
fi
wait_updates
setup_application() {
  local key=$1 name=$2 result=$3 command
  command=$(jq -r --arg key "$key" '.[$key] // empty' <<<"$targets")
  [[ -n "$command" ]] || return 0
  progress phase "$key" "Checking $name"
  if update_step "configuring $name" "$command"; then
    progress done "$result"
  else
    progress failed
    collect_failure "configuring $name"
  fi
}
setup_application xcode Xcode 'Metal verified'
setup_application unreal 'Unreal Engine' 'Editor verified'
if (( ${#failures} )); then
  report_failures
  print -u2 -- "Failed activations: ${(j:, :)failures}."
  exit 1
fi
