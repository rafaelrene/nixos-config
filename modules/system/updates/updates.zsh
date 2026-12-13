set -euo pipefail

default_checkout=$1
skill_updater=$2
targets=$(cat "$3")
shift 3
checkout=${1:-$default_checkout}

update_nodejs_checksums() {
  local manifest="$checkout/modules/applications/nodejs/SHASUMS256.txt" temporary version
  version=$(curl --fail --silent --show-error --location --retry 3 https://nodejs.org/dist/index.json \
    | jq -er 'map(select(.lts)) | max_by(.version | ltrimstr("v") | split(".") | map(tonumber)) | .version') || return
  [[ "$version" =~ '^v[0-9]+[.][0-9]+[.][0-9]+$' ]] || return 1
  temporary=$(mktemp "${manifest}.XXXXXX") || return
  if curl --fail --silent --show-error --location --retry 3 \
    --output "$temporary" "https://nodejs.org/dist/$version/SHASUMS256.txt" \
    && mv -- "$temporary" "$manifest"; then
    return 0
  fi
  rm -f -- "$temporary"
  return 1
}

update_modern_web_guidance() {
  local manifest="$checkout/modules/applications/modern-web-guidance/release.json" temporary release
  release=$(curl --fail --silent --show-error --location --retry 3 https://registry.npmjs.org/modern-web-guidance/latest \
    | jq -e 'select(.version | test("^[0-9]+[.][0-9]+[.][0-9]+$")) | select(.dist.integrity | test("^sha512-[A-Za-z0-9+/]{86}==$")) | {version, integrity: .dist.integrity}') || return
  temporary=$(mktemp "${manifest}.XXXXXX") || return
  if print -r -- "$release" >"$temporary" && mv -- "$temporary" "$manifest"; then
    return 0
  fi
  rm -f -- "$temporary"
  return 1
}

# Let Nix resolve disjoint groups in private lock files. Only Nix writes the checkout, once, for groups that changed.
refresh_inputs() {
  local names work width start i
  local -a inputs pids changed
  if ! names=$(jq -er '.nodes[.root].inputs | keys[]' "$checkout/flake.lock" 2>/dev/null); then
    nix flake update --refresh --flake "$checkout"
    return
  fi
  inputs=("${(@f)names}")
  width=$(( (${#inputs} + 7) / 8 ))
  work=$(mktemp -d) || return
  {
    for ((start = 1; start <= ${#inputs}; start += width)); do
      nix flake update --refresh --flake "$checkout" --output-lock-file "$work/$start" \
        -- "${(@)inputs[start,start+width-1]}" &
      pids+=($!)
    done
    for ((i = 1; i <= ${#pids}; i++)); do
      start=$(( (i - 1) * width + 1 ))
      if ! wait "${pids[i]}" || ! cmp -s "$work/$start" "$checkout/flake.lock"; then
        changed+=("${(@)inputs[start,start+width-1]}")
      fi
    done
  } always {
    rm -rf -- "$work"
  }
  if (( ${#changed} )); then
    nix flake update --refresh --flake "$checkout" -- "${changed[@]}"
  fi
}

failures=()
update_phase='refreshing inputs'
t3_updater=$(jq -r '.t3.stage // empty' <<<"$targets")
start_update 'refreshing Node.js checksums' update_nodejs_checksums
start_update 'refreshing Flake inputs' refresh_inputs
guidance_pid=''
t3_pid=''
if [[ -f "$checkout/modules/applications/modern-web-guidance/release.json" ]]; then
  update_job 'refreshing Modern Web Guidance' update_modern_web_guidance &
  guidance_pid=$!
fi
if [[ -n "$t3_updater" ]]; then
  update_job 'resolving T3 nightly' "$t3_updater" --resolve-only --flake "$checkout" &
  t3_pid=$!
fi
wait_updates
required_failures=${#failures}
if [[ -n "$guidance_pid" ]] && ! wait "$guidance_pid"; then
  failures+=('Modern Web Guidance')
fi
if [[ -n "$t3_pid" ]] && ! wait "$t3_pid"; then
  failures+=('resolving the T3 Code nightly')
  t3_updater=''
fi
if (( required_failures )); then
  report_failures
  update_failure="Input refresh failed: ${(j:, :)failures}."
  exit 2
fi

# Finish checkout writes using the new lock before any of the builds evaluate it.
if ! update_job 'syncing frontend-design' zsh -f "$skill_updater" "$checkout"; then
  failures+=('frontend-design skill')
fi
update_phase='staging application releases'
progress phase stage 'Preparing builds'
agent_updaters=("${(@f)$(jq -r '.agents[]' <<<"$targets")}")
release_output=$(jq -r '.releases // empty' <<<"$targets")
staging=$(mktemp -d)
stage_release() {
  local label=$1
  shift
  if [[ -n "$releases" ]]; then
    start_update "$label" "$@" --flake "$checkout" --releases "$releases"
  elif ! update_job "$label" "$@" --flake "$checkout"; then
    failures+=("$label")
  fi
}
{
  # Let Nix parallelize builds in one evaluation. Retry separately on older checkouts or partial failures.
  releases=''
  progress detail 'Building application releases'
  if [[ -n "$release_output" && ( -n "$t3_updater" || ( -z "$t3_pid" && -n "${agent_updaters[1]-}" ) ) ]] &&
    update_step 'building application releases' nix build --keep-going --no-write-lock-file --no-accept-flake-config \
      --out-link "$staging/releases" "$checkout#$release_output"; then
    releases="$staging/releases"
  fi
  for agent_updater in "${agent_updaters[@]}"; do
    [[ -n "$agent_updater" ]] || continue
    stage_release "staging $(agent_title "$agent_updater")" "$agent_updater" --stage
  done
  if [[ -n "$t3_updater" ]]; then
    stage_release 'staging T3 Code' "$t3_updater" --skip-resolve
  fi
  wait_updates
} always {
  rm -rf -- "$staging"
}
if (( ${#failures} )); then
  report_failures
  update_failure="Inputs refreshed. Failed: ${(j:, :)failures}. Other independent stages were attempted."
  exit 10
fi
update_success='Inputs refreshed and configured application releases staged.'
