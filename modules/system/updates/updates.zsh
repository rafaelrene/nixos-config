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

failures=()
update_phase='refreshing inputs'
t3_updater=$(jq -r '.t3.stage // empty' <<<"$targets")
start_update 'refreshing Node.js checksums' update_nodejs_checksums
start_update 'refreshing flake inputs' nix flake update --refresh --flake "$checkout"
guidance_pid=''
t3_pid=''
if [[ -f "$checkout/modules/applications/modern-web-guidance/release.json" ]]; then
  update_step 'refreshing Modern Web Guidance' update_modern_web_guidance &
  guidance_pid=$!
fi
if [[ -n "$t3_updater" ]]; then
  update_step 'resolving the official T3 nightly' "$t3_updater" --resolve-only --flake "$checkout" &
  t3_pid=$!
fi
wait_updates
required_failures=${#failures}
if [[ -n "$guidance_pid" ]] && ! wait "$guidance_pid"; then
  failures+=('Modern Web Guidance')
fi
if [[ -n "$t3_pid" ]] && ! wait "$t3_pid"; then
  failures+=('T3 Code')
  t3_updater=''
fi
if (( required_failures )); then
  update_failure="Input refresh failed: ${(j:, :)failures}."
  exit 2
fi

# Finish checkout writes using the new lock before any of the builds evaluate it.
if ! update_step 'syncing the frontend-design skill' zsh -f "$skill_updater" "$checkout"; then
  failures+=('frontend-design skill')
fi
update_phase='staging application releases'
agent_updaters=("${(@f)$(jq -r '.agents[]' <<<"$targets")}")
for agent_updater in "${agent_updaters[@]}"; do
  [[ -n "$agent_updater" ]] || continue
  start_update "staging ${agent_updater:t}" "$agent_updater" --stage --flake "$checkout"
done
if [[ -n "$t3_updater" ]]; then
  start_update 'staging the official T3 nightly' "$t3_updater" --skip-resolve --flake "$checkout"
fi
wait_updates
if (( ${#failures} )); then
  update_failure="Inputs refreshed. Failed: ${(j:, :)failures}. Other independent stages were attempted."
  exit 10
fi
update_success='Inputs refreshed and configured application releases staged.'
