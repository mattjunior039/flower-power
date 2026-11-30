<p align="center">
 <img width=200px height=200px src="assets/app_icons/logo.svg"/>
</p>

<h1 align="center"> Flower Power </h1>

<div align="center">
Flower Power is a beautifully designed, open-source tool for parsing and rendering web media and local files across multiple platforms. Experience your favorite stories with a fresh, flower-themed aesthetic.
</div>

> [!WARNING]
> **Disclaimer**: Flower Power is an offline media utility, local library manager, and generic web parser. It does not host, provide, or link to any digital media or pre-installed extensions. All content is provided by the user. The developers have no affiliation with any third-party content providers.

## Features

* Read locally imported .cbz, .epub and .pdf files.
* Extensible: add extension repositories to parse and render media from the web sources you choose. Mihon/Aniyomi, JavaScript and other extension formats are supported.
* **Check extensions** (Settings → Browse): tests every installed extension and shows what's wrong with each one, with a one-tap fix (open the site to pass a Cloudflare check, open its settings, or start the extension server).
* A configurable reader with paged and continuous modes, reading directions, and page preloading that adapts to your connection.
* **Download ahead while reading**: the next chapters download in the background so they open instantly, even offline.
* Video player with subtitles, playback speed, skip buttons and mpv configuration.
* Categories, history, updates, light and dark themes.
* Local backups, including scheduled automatic backups, to restore or sync with your own cloud storage.
* Available in 18 languages.

## Download

Get the latest version from the [website](https://mattjunior039.github.io/flower-power/) or the [releases page](https://github.com/mattjunior039/flower-power/releases/latest).

| Platform | File | Notes |
|---|---|---|
| iPhone / iPad | `.ipa` | Sideload with SideStore or AltStore. Mihon extensions run on a built-in extension server. |
| macOS | `.dmg` | Not notarized: on first launch use System Settings → Privacy & Security → Open Anyway. |
| Windows | `.exe` / `.zip` | |
| Android | `.apk` | |

> **Upgrading on Android from a build before this release:** Flower Power now installs as its own app (`com.mattjunior039.flowerpower`), separate from earlier builds. Move your library with More → Data and storage → Create backup in the old app, then Restore backup in the new one.

## Extensions

Flower Power ships without extensions. Add repositories under **Settings → Browse → extension repositories**.

This repository also hosts a small extension repo with lightweight JavaScript extensions that run inside the app, with no extension server, so they also work on iPhone:

```
https://raw.githubusercontent.com/mattjunior039/flower-power/main/extensions/index.json
```

See [`extensions/`](extensions/) for details.

## Building

You need the [Flutter SDK](https://docs.flutter.dev/get-started/install) **3.47.5** (the version CI uses and the lock file resolves on) and the [Rust toolchain](https://www.rust-lang.org/tools/install).

```bash
rustc --version
flutter doctor
cargo install flutter_rust_bridge_codegen   # once
flutter_rust_bridge_codegen generate        # Rust bindings
flutter run
```

For iOS device builds that need a personal bundle id suffix, copy `ios/Flutter/Signing.example.xcconfig` to `ios/Flutter/Signing.xcconfig` (git-ignored) instead of editing the Xcode project.

## Contributing

Contributions are welcome. Before opening a pull request, run:

```bash
flutter analyze --no-fatal-infos
flutter test
```

CI runs both, plus debug builds for every platform, on each pull request.

## License

    Copyright 2023 Moustapha Kodjo Amadou (Original Work)
    Copyright 2026 Flower Power Contributors (Modifications)

    Licensed under the Apache License, Version 2.0 (the "License");
    you may not use this file except in compliance with the License.
    You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

    Unless required by applicable law or agreed to in writing, software
    distributed under the License is distributed on an "AS IS" BASIS,
    WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
    See the License for the specific language governing permissions and
    limitations under the License.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).
