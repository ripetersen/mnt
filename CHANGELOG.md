# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.0] - 2026-12-30

First public release.

### Added

- `mnt` mounts block devices, directories, tar archives, disk images,
  filesystem images, SMB/CIFS shares, rclone remotes and SSH hosts into the
  current directory.
- `umnt` (or `mnt -u`) unmounts by mountpoint name or by the original source.
- Mounts are tracked per directory in `.mnt.json`; `mnt` without arguments
  lists them.
- `install.sh`, usable from a checkout or piped from `curl`.

[0.1.0]: https://github.com/ripetersen/mnt/releases/tag/v0.1.0
