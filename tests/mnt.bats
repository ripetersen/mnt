#!/usr/bin/env bats

load test_helper

# ---- A failed mount leaves nothing behind ----

@test "failed sshfs mount: exit 1, no state, no mountpoint" {
  STUB_FAIL='^sshfs' run "$MNT" user@host.invalid
  [ "$status" -eq 1 ]
  [ ! -e .mnt.json ]
  [ ! -e user@host.invalid ]
}

@test "failed device mount: exit 1, no state, no mountpoint" {
  dev="$(any_block_device)" || skip "no block device here"
  STUB_FAIL='^sudo mount' run "$MNT" "$dev"
  [ "$status" -eq 1 ]
  [ ! -e .mnt.json ]
  [ ! -e "$dev" ]
}

@test "failed filesystem image mount: loop device is detached again" {
  make_ext4_image fs.img
  STUB_FAIL='^sudo mount' run "$MNT" fs.img
  [ "$status" -eq 1 ]
  called '^sudo losetup -d /dev/loop99$'
  [ ! -e .mnt.json ]
  [ ! -e fs ]
}

@test "a file that fails to mount is not tried as an SSH host" {
  touch backup.tar
  STUB_FAIL='^archivemount' run "$MNT" backup.tar
  [ "$status" -eq 1 ]
  ! called '^ssh '
}

# ---- Source types ----

@test "block device" {
  dev="$(any_block_device)" || skip "no block device here"
  run "$MNT" "$dev" -o ro
  [ "$status" -eq 0 ]
  called "^sudo mount -o ro /dev/$dev ./$dev\$"
  [ "$(state ".[\"$dev\"].type")" = "device" ]
}

@test "a directory under /dev is not a device" {
  STUB_FAIL='^ssh' run "$MNT" shm
  [ "$status" -eq 1 ]
  called '^ssh .* shm true$'
  ! called '^sudo mount'
}

@test "directory is bind mounted" {
  mkdir "$WORK/data"
  run "$MNT" "$WORK/data"
  [ "$status" -eq 0 ]
  called "^sudo mount --bind $WORK/data ./data\$"
  [ "$(state '.data.type')" = "directory" ]
}

@test "a leftover mountpoint named like a host is mounted over SSH, not onto itself" {
  mkdir user@host.invalid
  run "$MNT" user@host.invalid
  [ "$status" -eq 0 ]
  called '^sshfs user@host.invalid: ./user@host.invalid$'
  ! called '^sudo mount --bind'
}

@test "tar archive mounts without its extension" {
  touch backup.tar.gz
  run "$MNT" backup.tar.gz
  [ "$status" -eq 0 ]
  called '^archivemount backup.tar.gz ./backup$'
  [ "$(state '.backup.type')" = "tar" ]
}

@test "ext4 image is a filesystem image; its backing file is recorded" {
  make_ext4_image fs.img
  run "$MNT" fs.img
  [ "$status" -eq 0 ]
  called '^sudo mount /dev/loop99 ./fs$'
  [ "$(state '.fs.type')" = "loop" ]
  [ "$(state '.fs.backing')" = "$PWD/fs.img" ]
}

@test "FAT image is a filesystem image, not a partitioned disk" {
  command -v mkfs.fat > /dev/null || skip "mkfs.fat not installed"
  make_fat_image fat.img
  run "$MNT" fat.img
  [ "$status" -eq 0 ]
  [ "$(state '.fat.type')" = "loop" ]
}

@test "disk image: each partition mounts to NAME_pN, failures are skipped" {
  make_partitioned_image disk.img
  touch "$WORK/loop7p1" "$WORK/loop7p2"
  STUB_LOOP_DEV="$WORK/loop7" STUB_FAIL='^sudo mount .*loop7p2' run "$MNT" disk.img
  [ "$status" -eq 0 ]
  [ "$(state '.disk_p1.type')" = "disk_partition" ]
  [ "$(state 'has("disk_p2")')" = "false" ]
  [ -d disk_p1 ]
  [ ! -e disk_p2 ]
}

@test "a file that is neither archive nor image is rejected" {
  echo "hello" > notes.txt
  run "$MNT" notes.txt
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not appear to be"* ]]
}

@test "SSH host without a path mounts the remote home directory" {
  run "$MNT" user@host.invalid
  [ "$status" -eq 0 ]
  called '^sshfs user@host.invalid: ./user@host.invalid$'
}

@test "SSH host with a trailing colon mounts the remote home directory" {
  run "$MNT" user@host.invalid:
  [ "$status" -eq 0 ]
  called '^sshfs user@host.invalid: ./user@host.invalid$'
}

@test "SSH host:path mounts at ./host and passes options to sshfs" {
  run "$MNT" user@host.invalid:/etc -o reconnect
  [ "$status" -eq 0 ]
  called '^sshfs -o reconnect user@host.invalid:/etc ./user@host.invalid$'
  [[ "$output" != *rclone* ]]
}

@test "an option with spaces or wildcards reaches the mount command as given" {
  touch somefile
  run "$MNT" user@host.invalid:/etc -o 'ssh_command=ssh -F *'
  [ "$status" -eq 0 ]
  called '^sshfs -o ssh_command=ssh -F \* user@host.invalid:/etc ./user@host.invalid$'
}

@test "rclone remote: ro becomes --read-only, other options pass through" {
  run "$MNT" gdrive: -o ro,allow_other -v
  [ "$status" -eq 0 ]
  called '^rclone mount gdrive:/ ./gdrive --read-only -o allow_other -v --daemon$'
  [ "$(state '.gdrive.type')" = "rclone" ]
}

@test "rclone remote with a path" {
  run "$MNT" gdrive:/Documents
  [ "$status" -eq 0 ]
  called '^rclone mount gdrive:/Documents ./gdrive --daemon$'
}

@test "SMB share, in both spellings" {
  run "$MNT" //nas.invalid/share -o ro
  [ "$status" -eq 0 ]
  called '^sudo mount -t cifs -o uid=.* -o ro //nas.invalid/share ./share$'
  [ "$(state '.share.device')" = "//nas.invalid/share" ]

  run "$MNT" smb://nas.invalid/other
  [ "$status" -eq 0 ]
  called ' //nas.invalid/other ./other$'
}

@test "SMB share uses the per-server credentials file" {
  mkdir -p "$HOME/.config/mnt/credentials"
  touch "$HOME/.config/mnt/credentials/nas.invalid.cred"
  run "$MNT" //nas.invalid/share
  [ "$status" -eq 0 ]
  called "credentials=$HOME/.config/mnt/credentials/nas.invalid.cred"
}

# ---- Mountpoints ----

@test "refuses a path that is already a mountpoint" {
  ln -s /proc user@host.invalid
  run "$MNT" user@host.invalid
  [ "$status" -eq 1 ]
  [[ "$output" == *"already a mountpoint"* ]]
  ! called '^sshfs'
}

@test "refuses a mountpoint path that is a file" {
  make_ext4_image image
  run "$MNT" image
  [ "$status" -eq 1 ]
  [[ "$output" == *"not a directory"* ]]
}

@test "unmount removes a mountpoint it created" {
  "$MNT" user@host.invalid
  [ -d user@host.invalid ]
  "$MNT" -u user@host.invalid
  [ ! -e user@host.invalid ]
}

@test "unmount keeps a mountpoint that already existed" {
  mkdir user@host.invalid
  "$MNT" user@host.invalid
  [ "$(state '.["user@host.invalid"].created')" = "false" ]
  "$MNT" -u user@host.invalid
  [ -d user@host.invalid ]
}

@test "a mountpoint left by a dropped mount is still removed after remounting" {
  "$MNT" user@host.invalid
  "$MNT" user@host.invalid
  "$MNT" -u user@host.invalid
  [ ! -e user@host.invalid ]
}

# ---- Unmount ----

@test "unmount by the source it was mounted from" {
  touch backup.tar.gz
  "$MNT" backup.tar.gz
  "$MNT" user@host.invalid:/etc

  "$MNT" -u backup.tar.gz
  "$MNT" -u user@host.invalid:/etc
  [ ! -e .mnt.json ]
}

@test "unmounting a disk image unmounts all its partitions and nothing else" {
  cat > .mnt.json <<'EOF'
{
  "disk_p1": {"type": "disk_partition", "device": "/dev/loop98"},
  "disk_p2": {"type": "disk_partition", "device": "/dev/loop98"},
  "disk_p2x": {"type": "sshfs", "device": ""}
}
EOF
  run "$MNT" -u disk.img
  [ "$status" -eq 0 ]
  [ "$(state 'keys | join(",")')" = "disk_p2x" ]
}

@test "unmounting something this script did not mount fails" {
  run "$MNT" -u nothing
  [ "$status" -eq 1 ]
  [[ "$output" == *"was not mounted by this script"* ]]
}

@test "umnt is the unmount command" {
  ln -s "$MNT" "$WORK/umnt"
  "$MNT" user@host.invalid
  run "$WORK/umnt" user@host.invalid
  [ "$status" -eq 0 ]
  [ ! -e .mnt.json ]
}

@test "a loop device that now belongs to something else is not detached" {
  loop="$(any_attached_loop)" || skip "no attached loop device here"
  echo "{\"fs\": {\"type\": \"loop\", \"device\": \"/dev/$loop\", \"backing\": \"/not/this/file.img\"}}" > .mnt.json
  run "$MNT" -u fs
  [ "$status" -eq 0 ]
  ! called '^sudo losetup -d'
}

@test "a loop device still attached to the recorded image is detached" {
  loop="$(any_attached_loop)" || skip "no attached loop device here"
  backing="$(cat "/sys/block/$loop/loop/backing_file")"
  echo "{\"fs\": {\"type\": \"loop\", \"device\": \"/dev/$loop\", \"backing\": \"$backing\"}}" > .mnt.json
  run "$MNT" -u fs
  [ "$status" -eq 0 ]
  called "^sudo losetup -d /dev/$loop\$"
}

# ---- State file and command line ----

@test "listing or a failed unmount does not create a state file" {
  run "$MNT"
  [ "$status" -eq 0 ]
  run "$MNT" -u nothing
  [ ! -e .mnt.json ]
}

@test "lists tracked mounts" {
  "$MNT" user@host.invalid
  run "$MNT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"$PWD/user@host.invalid (not currently mounted)"* ]]
}

@test "--version prints the semantic version at the top of the changelog" {
  run "$MNT" --version
  [ "$status" -eq 0 ]
  [[ "$output" =~ ^mnt\ ([0-9]+\.[0-9]+\.[0-9]+)$ ]]
  grep -m 1 '^## \[' "$REPO_ROOT/CHANGELOG.md" | grep -qF "[${BASH_REMATCH[1]}]"
}

@test "--help lists the supported sources" {
  run "$MNT" --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Supported sources"* ]]
}
