setopt ERR_EXIT NO_UNSET PIPE_FAIL

source "$1"
shift
update_phase='checking command arguments'
upgrade=false
checkout_supplied=false
positional=false
for argument in "$@"; do
  if ! $positional; then
    case "$argument" in
      -u|--upgrade-packages) upgrade=true; continue ;;
      -h|--help)
        print -- 'Usage: ns [-u|--upgrade-packages] [checkout]'
        print -- 'Fast-forward the checkout when it has an upstream, build and switch, then run setup from the new system.'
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

export NIX_UPDATE_NOTIFY=false
export NS_FAILURE_FILE="$update_report/failures"
progress plan "$host" "$upgrade" "$has_xcode" "$has_unreal"
progress phase checkout 'Checking upstream'
update_phase='checking the checkout upstream'
head_ref=$(git -C "$checkout" rev-parse --symbolic-full-name HEAD) || exit $?
upstream=$(git -C "$checkout" for-each-ref --format='%(upstream)' "$head_ref") || exit $?
if [[ -n "$upstream" ]]; then
  upstream_remote=$(git -C "$checkout" for-each-ref --format='%(upstream:remotename)' "$head_ref") || exit $?
  progress detail 'Fetching upstream'
  update_step 'fetching the checkout upstream' git -C "$checkout" fetch --no-write-fetch-head "$upstream_remote" || exit $?
  progress detail 'Fast-forwarding'
  update_step 'fast-forwarding the checkout' git -C "$checkout" merge --ff-only "$upstream" || exit $?
  progress done 'Synced'
else
  print -- 'Nix system update: checkout has no upstream; using the local checkout.'
  progress done 'Local checkout'
fi

failures=()
stop_switch() {
  local code=$1
  collect_failure "$update_phase"
  update_failure="${2-}Failed: ${(j:, :)failures}."
  exit "$code"
}

if $upgrade; then
  progress phase inputs 'Checking inputs'
  update_step 'refreshing inputs and staging releases' "$package_updater" "$checkout" || {
    code=$?
    # Only partial staging failures allow the switch to continue.
    (( code == 10 )) || stop_switch "$code"
    collect_failure "$update_phase"
  }
fi

progress phase system "$system_label"
update_step 'building and switching the system' "$github_auth" sudo --preserve-env=NIX_CONFIG "$rebuild" "$checkout" || stop_switch $?
progress done 'System applied'
progress phase apps 'Reading update targets'
update_phase='reading the applied post-switch command'
post_switch=$(jq -r '.postSwitch // empty' "$targets_file") || stop_switch $? 'System applied. '
# Older generations only publish individual application commands.
if [[ -n "$post_switch" ]]; then
  activation=("$post_switch")
else
  activation=("$fallback_post_switch" "$targets_file")
fi
if ! NS_UPGRADE=$upgrade update_step 'running post-switch commands' "${activation[@]}"; then
  collect_failure "$update_phase"
else
  progress done
fi
if (( ${#failures} )); then
  update_failure="System applied. Failed: ${(j:, :)failures}."
  exit 1
fi
update_success='System applied. All configured application activations succeeded.'
