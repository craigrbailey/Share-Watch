# ShareWatch 1.0.0

The first public release of ShareWatch, a native macOS menu-bar monitor for SMB shares.

## Highlights

- Monitor multiple SMB shares independently.
- Automatically reconnect missing shares using credentials stored by Finder and Keychain.
- Detect stale mounts with bounded file-system probes and recover without force-unmounting.
- Send one macOS and/or JSON webhook notification per failure and recovery incident.
- Customize and validate the webhook JSON payload.
- Launch automatically at login.

## Installation

1. Download `ShareWatch-1.0.0-macOS-universal.dmg`.
2. Open the disk image and drag **ShareWatch** to **Applications**.
3. On first launch, Control-click ShareWatch in Applications, choose **Open**, and confirm.

ShareWatch requires macOS 14 or later and supports both Apple Silicon and Intel Macs.

This build is hardened and ad-hoc signed, but is not Apple-notarized because the project does not yet have a Developer ID distribution certificate. macOS may therefore require the one-time Control-click **Open** step.

## License

Free for noncommercial use under the PolyForm Noncommercial License 1.0.0. Redistributions must preserve the license and the original creator attribution in `NOTICE`. Commercial distribution or other commercial use requires separate permission from Craig Bailey.
