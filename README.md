# mnt

One command to mount almost anything into the current directory, and one to
undo it.

```console
$ mnt sdb1                    # a USB stick             -> ./sdb1
$ mnt backup.tar.gz           # a tar archive           -> ./backup
$ mnt user@server:/var/www    # a remote directory      -> ./user@server
$ mnt                         # what is mounted here?
/dev/sdb1 on /home/me/work/sdb1 type vfat (rw,relatime)
user@server:/var/www on /home/me/work/user@server type fuse.sshfs (rw,nosuid,nodev)
$ umnt sdb1
```

`mnt` works out what the source is, creates the mountpoint, and remembers what
it mounted. `umnt` unmounts it, detaches any loop device, and removes the
mountpoint again. No `mkdir`, no `losetup`, no remembering which of `umount`,
`fusermount -u` or `losetup -d` applies.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/ripetersen/mnt/main/install.sh | sh
```

This puts `mnt` and `umnt` in `~/.local/bin`. Variations:

```bash
# Read the installer before running it
curl -fsSLO https://raw.githubusercontent.com/ripetersen/mnt/main/install.sh
less install.sh && sh install.sh

# For all users
curl -fsSL https://raw.githubusercontent.com/ripetersen/mnt/main/install.sh | sudo PREFIX=/usr/local sh

# A specific version
curl -fsSL https://raw.githubusercontent.com/ripetersen/mnt/main/install.sh | MNT_REF=v0.1.0 sh

# From a checkout
git clone https://github.com/ripetersen/mnt && ./mnt/install.sh
```

To uninstall, delete `~/.local/bin/mnt` and `~/.local/bin/umnt`.

**Requirements:** Linux, `bash`, `jq`, and `sudo` for kernel mounts. Each
source type may need one more tool; see the table below.

## Usage

```
mnt SOURCE [MOUNT OPTIONS]   mount SOURCE in the current directory
mnt                          list the mounts tracked in the current directory
mnt -u SOURCE                unmount (same as: umnt SOURCE)
mnt --help | --version
```

### Supported sources

The first row that fits the source is used.

| Source             | What it is                              | Mounted at             | Needs          |
| ------------------ | --------------------------------------- | ---------------------- | -------------- |
| `//server/share`   | SMB/CIFS share (also `smb://server/…`)  | `./share`              | `cifs-utils`   |
| `sda1`             | block device `/dev/sda1`                | `./sda1`               |                |
| `/path/to/dir`     | directory (bind mount)                  | `./dir`                |                |
| `backup.tar.gz`    | tar archive, compressed or not          | `./backup`             | `archivemount` |
| `disk.img`         | image with a partition table            | `./disk_p1`, `_p2`, …  | `parted`       |
| `fs.img`           | image of a single filesystem            | `./fs`                 |                |
| `remote:[path]`    | [rclone](https://rclone.org) remote     | `./remote`             | `rclone`       |
| `user@host[:path]` | SSH host; no path means the remote home | `./user@host`          | `sshfs`        |

A `name:path` source is an rclone remote if `name` is configured in rclone,
and an SSH host otherwise.

### Mount options

Anything after the source is passed to the underlying mount command:

```bash
mnt sdb1 -o ro
mnt user@server:/srv -o reconnect,ServerAliveInterval=15
mnt //nas/media -o username=alice
mnt gdrive: -o ro --vfs-cache-mode writes
```

### Unmounting

`umnt` accepts the mountpoint name or the source as it was given to `mnt`:

```bash
umnt backup               # by mountpoint name
umnt backup.tar.gz        # by source
umnt user@server:/srv     # unmounts ./user@server
umnt disk.img             # unmounts every partition of the image
```

It only unmounts what `mnt` mounted from the same directory.

## How it keeps track

Each directory you mount in gets a `.mnt.json`, created by the first
successful mount and deleted when the last one is unmounted:

```json
{
  "fs": {
    "type": "loop",
    "device": "/dev/loop12",
    "created": true,
    "backing": "/home/me/work/fs.img"
  }
}
```

A few rules follow from it:

- A mount that fails records nothing and leaves no empty directory behind.
- `mnt` refuses a path that is already a mountpoint, rather than stacking a
  second mount on top.
- `umnt` removes the mountpoint only if `mnt` created it (`created`). A
  directory you made yourself is left alone.
- `umnt` detaches a loop device only while it is still attached to the recorded
  image (`backing`). State survives a reboot; loop device numbers do not.

## SMB credentials

Passwords are never stored by `mnt` itself. In order of preference:

1. A per-server credentials file, used automatically when no credentials are
   given on the command line:

   ```bash
   mkdir -p ~/.config/mnt/credentials
   cat > ~/.config/mnt/credentials/nas.example.com.cred <<'EOF'
   username=alice
   password=YOUR_SMB_PASSWORD
   EOF
   chmod 600 ~/.config/mnt/credentials/nas.example.com.cred
   ```

2. `-o username=USER`, which prompts for the password.
3. `-o credentials=/path/to/file`.

Files are owned by your local user (`uid` and `gid` are set for you). Your own
`-o` options come last and win on conflicts.

## Development

```
src/mnt          the script; umnt is a symlink to it
install.sh       installer
tests/*.bats     tests, run with bats
tests/stubs/     stand-ins for sudo, ssh, sshfs, rclone, …
```

The tests replace `sudo`, `ssh`, `sshfs`, `rclone`, `archivemount` and `curl`
with a stub that logs the call, so they need no root and mount nothing.

```bash
sudo apt install bats shellcheck jq dosfstools
bats tests
shellcheck src/mnt install.sh tests/stubs/stub
```

## Versioning

`mnt` follows [Semantic Versioning](https://semver.org). Releases are tagged
`vMAJOR.MINOR.PATCH` and described in [CHANGELOG.md](CHANGELOG.md). While the
version is `0.y.z`, the command line and the state file format may still
change between minor versions.

## License

[MIT](LICENSE)
