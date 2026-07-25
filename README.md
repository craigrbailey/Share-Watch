# Share Watch

ShareWatch is a macOS 14+ menu-bar utility that monitors SMB shares, retries
missing or stale connections, and sends one failure and recovery notification
per outage.

## Install

Download the latest universal macOS disk image from
[Releases](https://github.com/craigrbailey/Share-Watch/releases), open it, and
drag **ShareWatch** to **Applications**.

The current release is hardened and ad-hoc signed, but not Apple-notarized. On
first launch, Control-click ShareWatch in Applications, choose **Open**, and
confirm. This is a one-time step. ShareWatch requires macOS 14 or later and runs
natively on both Apple Silicon and Intel Macs.

## Build and run

Run:

```sh
./script/build_and_run.sh
```

The script builds the Xcode project, installs the development-signed app at
`/Applications/ShareWatch.app`, and launches it. It also supports `--debug`,
`--logs`, `--telemetry`, and `--verify`.

To build the release DMG and checksum, run:

```sh
./script/package_release.sh
```

On first launch, add mounted SMB shares or enter `smb://server/share` URLs.
ShareWatch never stores passwords. Use **Authenticate in Finder** and save the
credential in macOS Keychain when authentication is required.

Automatic stale-mount recovery uses only a normal unmount. ShareWatch never
force-unmounts a volume.

## Webhook notifications

Settings supports macOS notifications, webhook notifications, or both. Webhooks
send an HTTP `POST` with `Content-Type: application/json`. The default JSON
template includes event, status, timestamp, share, message, outage duration, and
retry interval fields.

The template can be replaced with any valid JSON. ShareWatch validates it before
saving or testing and safely substitutes the placeholders listed in Settings.
Webhook notifications are disabled by default.

## License

ShareWatch is free for noncommercial use under the
[PolyForm Noncommercial License 1.0.0](LICENSE.md). You may use, inspect,
modify, and redistribute it for noncommercial purposes. You must preserve the
license and the original creator attribution in [NOTICE](NOTICE). Commercial
distribution or other commercial use requires separate permission from Craig
Bailey.

This is a source-available license, not an OSI-approved open-source license.
