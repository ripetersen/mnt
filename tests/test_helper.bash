# Each test runs in an empty directory with the stubs first in PATH.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  MNT="$REPO_ROOT/src/mnt"
  WORK="$(mktemp -d)"

  export HOME="$WORK/home"
  export STUB_LOG="$WORK/stub.log"
  export PATH="$REPO_ROOT/tests/stubs:$PATH:/usr/sbin:/sbin"

  mkdir -p "$HOME" "$WORK/cwd"
  : > "$STUB_LOG"
  cd "$WORK/cwd"
}

teardown() {
  cd "$REPO_ROOT"
  rm -rf "$WORK"
}

# called REGEX: a stubbed command matching REGEX was run
called() {
  grep -qE -- "$1" "$STUB_LOG"
}

# state FILTER: jq FILTER over the state file
state() {
  jq -r "$1" .mnt.json
}

make_ext4_image() {
  truncate -s 16M "$1"
  mkfs.ext4 -q -F "$1"
}

make_fat_image() {
  truncate -s 16M "$1"
  mkfs.fat "$1" > /dev/null
}

make_partitioned_image() {
  truncate -s 8M "$1"
  echo ',,L' | sfdisk -q "$1"
}

# Prints the name of some block device under /dev
any_block_device() {
  local dev
  for dev in /dev/*; do
    if [ -b "$dev" ]; then
      basename "$dev"
      return 0
    fi
  done
  return 1
}

# Prints the name of some loop device that is attached to a file
any_attached_loop() {
  local file
  for file in /sys/block/loop*/loop/backing_file; do
    if [ -r "$file" ]; then
      basename "$(dirname "$(dirname "$file")")"
      return 0
    fi
  done
  return 1
}
