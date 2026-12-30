#!/usr/bin/env bats

load test_helper

setup_file() {
  export STUB_CURL_SOURCE="$BATS_TEST_DIRNAME/../src/mnt"
}

@test "from a checkout: installs that checkout's mnt and the umnt symlink" {
  PREFIX="$WORK/prefix" run "$REPO_ROOT/install.sh"
  [ "$status" -eq 0 ]
  [ -x "$WORK/prefix/bin/mnt" ]
  [ "$(readlink "$WORK/prefix/bin/umnt")" = "mnt" ]
  cmp "$REPO_ROOT/src/mnt" "$WORK/prefix/bin/mnt"
  ! called '^curl'
}

@test "piped to sh: downloads mnt from the main branch" {
  PREFIX="$WORK/prefix" run sh < "$REPO_ROOT/install.sh"
  [ "$status" -eq 0 ]
  called '^curl -fsSL https://raw.githubusercontent.com/ripetersen/mnt/main/src/mnt '
  [ -x "$WORK/prefix/bin/mnt" ]
  [ "$(readlink "$WORK/prefix/bin/umnt")" = "mnt" ]
}

@test "downloaded on its own, without a checkout around it: downloads mnt" {
  cp "$REPO_ROOT/install.sh" "$WORK/install.sh"
  PREFIX="$WORK/prefix" run sh "$WORK/install.sh"
  [ "$status" -eq 0 ]
  called '^curl -fsSL https://raw.githubusercontent.com/ripetersen/mnt/main/src/mnt '
  [ -x "$WORK/prefix/bin/mnt" ]
}

@test "piped to sh: MNT_REF selects a tag" {
  PREFIX="$WORK/prefix" MNT_REF="v0.1.0" run sh < "$REPO_ROOT/install.sh"
  [ "$status" -eq 0 ]
  called '/ripetersen/mnt/v0.1.0/src/mnt '
}

@test "a download that is not the script is not installed" {
  echo "<html>Not Found</html>" > "$WORK/not-found"
  STUB_CURL_SOURCE="$WORK/not-found" PREFIX="$WORK/prefix" run sh < "$REPO_ROOT/install.sh"
  [ "$status" -eq 1 ]
  [ ! -e "$WORK/prefix/bin/mnt" ]
}

@test "a failed download installs nothing" {
  STUB_FAIL='^curl' PREFIX="$WORK/prefix" run sh < "$REPO_ROOT/install.sh"
  [ "$status" -eq 1 ]
  [ ! -e "$WORK/prefix/bin/mnt" ]
}

@test "installing again replaces the previous install" {
  PREFIX="$WORK/prefix" "$REPO_ROOT/install.sh"
  PREFIX="$WORK/prefix" run "$REPO_ROOT/install.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Installed mnt "* ]]
}
