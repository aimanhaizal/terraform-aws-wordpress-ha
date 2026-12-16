#!/bin/bash
# Caller holds the cross-instance lock. Both arguments are directories.
set -euo pipefail
shopt -s dotglob nullglob
source_dir=$1
root=$2
[[ -d "$source_dir/themes" && -d "$source_dir/plugins" && -d "$root" ]]
stage=$(mktemp -d "$root/.school-stage.XXXXXXXX")
trap 'rm -rf -- "$stage"' EXIT
umask 022

publish() {
  local src dest expected actual
  for src in "$1"/*; do
    dest="$2/${src##*/}"
    [[ ! -L "$src" && ! -L "$dest" ]] || return 1
    if [[ -d "$src" ]]; then
      mkdir -p -- "$dest"
      publish "$src" "$dest"
    else
      [[ -f "$src" ]] || return 1
      if [[ ! -e "$dest" ]]; then
        # Link only a complete copy. Existing files are never truncated.
        cp -- "$src" "$stage/file"
        ln -T -- "$stage/file" "$dest"
        unlink "$stage/file"
      fi
      [[ -f "$dest" ]] || return 1
      expected=$(sha256sum <"$src")
      actual=$(sha256sum <"$dest")
      [[ "$expected" == "$actual" ]] || return 1
    fi
  done
}

publish "$source_dir" "$root"
printf 'ready\n' >"$stage/marker"
mv -T -- "$stage/marker" "$root/.school-ready"
