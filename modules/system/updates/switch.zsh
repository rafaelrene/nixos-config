setopt ERR_EXIT NO_UNSET PIPE_FAIL

source "$1"
shift
upgrade=false
checkout_supplied=false
positional=false
for argument in "$@"; do
  if ! $positional; then
    case "$argument" in
      -u|--upgrade-packages) upgrade=true; continue ;;
      -h|--help)
        print -- 'Usage: ns [-u|--upgrade-packages] [checkout]'
        print -- 'Fast-forward the checkout when it has an upstream, build and switch, then activate staged coding agents and T3.'
        print -- 'With -u, refresh inputs and stage the newest official T3 nightly first.'
        exit 0 ;;
      --) positional=true; continue ;;
      -*) print -u2 -- "Unknown option: $argument"; exit 2 ;;
    esac
  fi
  if $checkout_supplied || [[ -z "$argument" ]]; then
    print -u2 -- 'Supply at most one nonempty checkout path.'
    exit 2
  fi
  checkout=$argument
  checkout_supplied=true
done
checkout=${checkout:A}

update_phase='checking the checkout upstream'
head_ref=$(git -C "$checkout" rev-parse --symbolic-full-name HEAD) || exit $?
upstream=$(git -C "$checkout" for-each-ref --format='%(upstream)' "$head_ref") || exit $?
if [[ -n "$upstream" ]]; then
  upstream_remote=$(git -C "$checkout" for-each-ref --format='%(upstream:remotename)' "$head_ref") || exit $?
  update_step 'fetching the checkout upstream' git -C "$checkout" fetch --no-write-fetch-head "$upstream_remote" || exit $?
  update_step 'fast-forwarding the checkout' git -C "$checkout" merge --ff-only "$upstream" || exit $?
else
  print -- 'Nix system update: checkout has no upstream; using the local checkout.'
fi

failures=()
if $upgrade; then
  if update_step 'refreshing inputs and staging releases' "$package_updater" "$checkout"; then
    :
  else
    code=$?
    # All other errors stop the switch, including failed input refreshes and logging.
    if (( code != 10 )); then exit "$code"; fi
    failures+=('package staging')
  fi
fi

update_step 'building and switching the system' "$github_auth" sudo --preserve-env=NIX_CONFIG "$rebuild" "$checkout" || exit $?
# Read the applied configuration so removed features are not activated by an old ns.
update_phase='reading the applied update commands'
targets=$(cat "$targets_file")
agent_updaters=("${(@f)$(jq -r '.agents[]' <<<"$targets")}")
t3_activator=$(jq -r '.t3.activate // empty' <<<"$targets")
update_phase='activating staged applications'
for agent_updater in "${agent_updaters[@]}"; do
  [[ -n "$agent_updater" ]] || continue
  start_update "activating ${agent_updater:t}" "$agent_updater" --activate
done
if [[ -n "$t3_activator" ]]; then
  start_update 'activating T3 Code' "$t3_activator"
fi
wait_updates
xcode_setup=$(jq -r '.xcode // empty' <<<"$targets")
if [[ -n "$xcode_setup" ]] && ! update_step 'configuring Xcode' "$xcode_setup"; then
  failures+=('Xcode')
fi
if (( ${#failures} )); then
  update_failure="System applied. Failed steps: ${(j:, :)failures}. Each updater reports its own result above."
  exit 1
fi
update_success='System applied. All configured application activations succeeded.'
