# StremIOS for iOS 8

This tree builds StremIOS for **iOS 8.0 and later** on iPad. It uses the same
Theos + Linux iOS toolchain setup as
[IOS8PAP](https://github.com/Planta-dc/IOS8PAP).

The app is unchanged in purpose and layout. The port replaces newer UIKit and
AVFoundation calls with iOS 8 equivalents, and uses MobileVLCKit 3.1.5, the
newest VideoLAN release that supports iOS 8.

## GitHub Actions build

The workflow is [`.github/workflows/build.yml`](../.github/workflows/build.yml).
It runs only when started by hand:

1. Open **Actions → Build StremIOS (iOS 8.0) → Run workflow**.
2. Keep `all-three` to build `armv7 armv7s arm64`, or choose a smaller set.
3. Choose `ipa` for a normal app package or `deb` for a jailbroken device.
4. Download the package from the run's **Artifacts** section.

The first run installs Theos, the Linux iOS toolchain, `ldid`, the iPhoneOS
SDK and MobileVLCKit 3.1.5. Later runs reuse the caches.

The workflow checks the finished package before upload:

- every requested CPU slice exists and declares minimum iOS 8.0;
- `Info.plist` declares minimum iOS 8.0 and iPad-only support;
- iPad icons and launch images are in the app;
- the MobileVLCKit playback engine is linked into the app;
- the bundled WebP decoder is linked into the app;
- the package is a valid `.ipa` or `.deb` with the expected files.

## Local build

On Linux, install Theos with the Linux iOS toolchain, `ldid` and the
`iPhoneOS12.4` SDK, then run:

```sh
export THEOS=/path/to/theos
export PATH="$THEOS/bin:$THEOS/toolchain/linux/iphone/bin:$PATH"
./scripts/prepare-vlckit-ios8.sh
make package DEPLOYMENT_TARGET=8.0 ARCHS="armv7 armv7s arm64" PACKAGE_FORMAT=ipa FINALPACKAGE=1
```

The package is written to `packages/`. `PACKAGE_FORMAT=deb` creates a Debian
package for a rootful jailbroken device instead.

## What changed for iOS 8

- New Theos `Makefile` and `control` with deployment target 8.0.
- `Sources/MSCompat.h` and `Sources/MSCompat.m` add an iOS 8 compatibility
  layer for stack views, layout anchors, fonts, timers and newer UIKit
  properties.
- Pre-iOS 10 playback code: audio session setup, player waiting state,
  `timeControlStatus` fallback, resolution preference and VoiceOver
  notifications.
- Search bars use `navigationItem.titleView`; pull-to-refresh and layout guides
  use iOS 8 APIs.
- `scripts/prepare-vlckit-ios8.sh` verifies and thins the MobileVLCKit 3.1.5
  static framework to `armv7 armv7s arm64`. The linker puts VLC into the app
  binary, so no framework is copied into the app bundle.
- iPad icons and launch images are generated into `Resources/`.

## Limits

The build checks prove the package structure and architecture. They do not run
the app on a real iPad. Installation, login, catalog loading, playback and
subtitle behavior still need testing on an iOS 8 device.

Stock iPads need valid Apple signing and provisioning. The Theos build
pseudo-signs the app for jailbroken devices and adds no root, JIT or debugger
entitlements.
