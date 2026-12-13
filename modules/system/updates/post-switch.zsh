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
xcode_setup=$(jq -r '.xcode // empty' <<<"$targets")
if [[ -n "$xcode_setup" ]]; then
  progress phase xcode 'Checking Xcode'
  if update_step 'configuring Xcode' "$xcode_setup"; then
    progress done 'Metal verified'
  else
    collect_failure 'configuring Xcode'
  fi
fi
if (( ${#failures} )); then
  report_failures
  print -u2 -- "Failed activations: ${(j:, :)failures}."
  exit 1
fi
