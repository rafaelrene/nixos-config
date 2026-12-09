() {
  local directory checksum hash_command=$1
  local signature="$ZSH_VERSION" dump="${ZDOTDIR:-$HOME}/.zcompdump"
  local immutable=1
  local -a resolved_fpath=()
  for directory in "${fpath[@]}"; do
    [[ -d "$directory" ]] || continue
    directory=${directory:A}
    resolved_fpath+=("$directory")
    signature+=$'\n'"$directory"
    [[ "$directory" == /nix/store/* ]] || immutable=0
  done

  autoload -Uz compinit
  if (( immutable )) && checksum=$(print -r -- "$signature" | "$hash_command"); then
    local -a fpath=("${resolved_fpath[@]}")
    dump+=".${checksum%% *}"
    if [[ -s "$dump" ]]; then
      compinit -C -d "$dump"
      return
    fi
  fi
  compinit -d "$dump"
} "$@"
