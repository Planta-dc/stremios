<p align="center">
  <img src="assets/icon.png" width="88" height="88" alt="StremIOS app icon" />
</p>

<h1 align="center">StremIOS</h1>

<p align="center"><strong>Native streaming. A new life for older iPads.</strong></p>
<p align="center">An independent Stremio-compatible client with cinematic browsing and familiar playback controls.</p>

<p align="center">
  <a href="https://github.com/siiddhantt/stremios/releases/tag/v0.8.3-beta.1">Download beta</a> ·
  <a href="#features">Features</a> ·
  <a href="#get-started">Get started</a> ·
  <a href="#build">Build</a> ·
  <a href="https://github.com/siiddhantt/stremios/issues">Feedback</a> ·
  <a href="https://github.com/sponsors/siiddhantt">Support development</a>
</p>

<p align="center">
  <img width="850" height="610" alt="output_showcase4" src="https://github.com/user-attachments/assets/b54abcbb-3340-4e5e-89a3-b02e8c3b0703" />
</p>

<p align="center"><sub>Captured on an iPad mini 2 running iOS 12.5.8.</sub></p>

<details>
<summary>See the portrait layout</summary>

<p align="center">
  <img src="assets/title-portrait.png" width="420" alt="StremIOS title page adapted to portrait, with artwork, description and Play button" />
</p>

</details>

## Features

| Feature | Included |
| :--- | :--- |
| **Discover** | Artwork, title logos, IMDb ratings, seasons and episodes. Search and filter catalogs from your add-ons. |
| **Watch** | VideoLAN and native HLS playback, audio tracks, subtitles, tap-to-seek and pinch-to-zoom controls. |
| **Continue** | Save titles and resume your previous source. Library and viewing history stay on your device. |
| **Personalise** | Accent colours, subtitle styling, language preferences and a clearable artwork cache. |

No browser engine, analytics or background video downloads.

## Get started

**[Download the free beta](https://github.com/siiddhantt/stremios/releases/tag/v0.8.3-beta.1)** — IPA, Debian package, source archives and checksums.

- **New install on a rootful iOS 12 jailbreak:** [add the Sileo repository](https://siiddhantt.github.io/stremios/), then install StremIOS.
- **Already using the IPA:** update with the release IPA through Filza and AppSync; keep your existing app installed. The Sileo package deliberately refuses an automatic switch from an IPA.

The jailbreak must be active. Stock-device signing and rootless packages are not validated for this release.

Once installed:

1. Open **Settings → Add-ons & connections** and paste a configured `https://` or `stremio://` manifest link.
2. For TorBox, use **Connect TorBox**. Sharing your key with Torrentio, a separate provider, requires confirmation.
3. Choose a catalog in **Discover**, open a title and select a source.

Catalogs, filters and content come from your providers. Compatible metadata, source and subtitle add-ons are supported; Stremio account sync is not included. StremIOS supplies no films or subscriptions.

## Compatibility

| Device & media | Support |
| :--- | :--- |
| **Target** | armv7, armv7s and arm64 iPads, iOS 8.0 and later. No iPhone build. |
| **Tested** | The original app was tested on an iPad mini 2 · iOS 12.5.8. This iOS 8 port is not yet tested on an iOS 8 device. |
| **Recommended on mini 2** | 720p or 1080p H.264. HEVC, AV1 and 4K/HDR are outside the intended playback path. |

<details>
<summary>Playback and subtitle limits</summary>

- No torrent engine, transcoder or DRM bypass. A resolution preference cannot convert an incompatible file; provider links can expire or fail.
- External SRT/WebVTT captions support font, weight, colour, shadow, vertical offset and timing.
- Plain-text VideoLAN captions support live font, size, colour and weight changes. Reopen playback for shadow, background or position changes.
- Native HLS, styled ASS and bitmap subtitles may retain their own appearance. Embedded captions can crop when zoomed.

</details>

## Build

The easiest way to build is **GitHub Actions**. Open **Actions → Build StremIOS (iOS 8.0) → Run workflow**, choose the architecture set and package format, then download the `.ipa` or `.deb` from **Artifacts**. GitHub installs Theos, the Linux iOS toolchain, the iPhoneOS SDK and MobileVLCKit 3.1.5 for you. No Mac is needed.

For a local Linux build, see [docs/IOS8-PORT.md](docs/IOS8-PORT.md). In short:

```sh
export THEOS=/path/to/theos
export PATH="$THEOS/bin:$THEOS/toolchain/linux/iphone/bin:$PATH"
./scripts/prepare-vlckit-ios8.sh
make package DEPLOYMENT_TARGET=8.0 ARCHS="armv7 armv7s arm64" PACKAGE_FORMAT=ipa FINALPACKAGE=1
```

Output: `packages/`. The build **pseudo-signs** the app for jailbroken devices. Stock iPads need valid Apple signing and provisioning. The app requests no root, JIT or debugger entitlements.

The workflow checks the built slices, minimum iOS version, iPad metadata, icons, launch images, linked VLC playback engine and WebP decoder. These checks do not run the app on an iPad.

## Privacy & license

History and preferences stay local. Configured add-on links may contain credentials; they are stored with iOS Complete Data Protection and excluded from backups. Privileged jailbreak software can still access app data. When [reporting a bug](https://github.com/siiddhantt/stremios/issues), include your device, iOS version and media format—never keys or private stream URLs.

App code: **[MIT](LICENSE)**, © Siddhant Rai. MobileVLCKit 3.1.5 and other dependencies retain their own licenses. See [third-party notices](Resources/ThirdPartyNotices.txt) for attribution and [docs/IOS8-PORT.md](docs/IOS8-PORT.md) for the iOS 8 build.

<p align="center"><sub>Independent project, unaffiliated with Stremio. Title artwork belongs to its respective owners.</sub></p>
