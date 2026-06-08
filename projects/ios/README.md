# VideoBrowser (iOS / iPadOS)

A native SwiftUI web browser for iPhone and iPad that:

- 🌐 **Browses any website** using a full-screen `WKWebView` with an address/search bar,
  back / forward / reload navigation, and a live loading indicator.
- 🎬 **Detects & downloads videos** playing on a page — both **direct files**
  (`.mp4`, `.webm`, `.mov`, …) and **HLS streams** (`.m3u8`). Downloads are saved to the
  app's Documents folder and are visible in the system **Files** app.
- 🛡️ **Blocks ads & trackers** while surfing using a bundled `WKContentRuleList`
  (network-level blocking) plus an optional cosmetic filter that hides leftover ad
  placeholders.

> ⚠️ **Use responsibly.** This app is intended for downloading videos for personal use or
> content you are permitted to download. Always respect each website's Terms of Service
> and applicable copyright law. DRM-protected (e.g. FairPlay) streams are intentionally
> not supported.

## Project layout

```
projects/ios/
├── project.yml                 # XcodeGen project definition (canonical)
└── VideoBrowser/
    ├── App/                    # @main entry + root TabView
    ├── Browser/                # WKWebView wrapper, view model, browser UI
    ├── AdBlock/                # content rule list compiler
    ├── MediaDetection/         # script message handler -> DetectedMedia
    ├── Download/               # direct + HLS downloaders, file store
    ├── Library/                # Downloads tab (play / share / delete)
    ├── Settings/               # preferences + data cleanup
    └── Resources/              # injected JS, ad-block rules, Info.plist, assets
```

## Building & running

A Mac with **Xcode 15+** is required (iOS apps cannot be built on Linux).

### Option A — XcodeGen (recommended)

```bash
brew install xcodegen
cd projects/ios
xcodegen generate
open VideoBrowser.xcodeproj
```

Select an iPhone simulator (iOS 16+) and press **Run** (⌘R).

### Option B — Manual Xcode project

1. In Xcode, **File ▸ New ▸ Project ▸ iOS ▸ App** (Interface: SwiftUI, name: `VideoBrowser`).
2. Delete the auto-generated `ContentView.swift` / `App.swift`.
3. Drag the `VideoBrowser/` folder from this directory into the project navigator
   ("Create groups", add to the app target).
4. In the target's **Build Settings**, set the Info.plist path to
   `VideoBrowser/Resources/Info.plist`, and set the bundle id to
   `com.gpt4free.videobrowser`.
5. Build & run.

## How it works

| Concern | Implementation |
|---|---|
| Web engine | `WKWebView` (`Browser/WebView.swift`) — the only embeddable engine on iOS. |
| Ad blocking | `Resources/adblock-rules.json` compiled into a cached `WKContentRuleList` by `AdBlock/ContentBlockerManager.swift`. |
| Cosmetic hiding | `Resources/cosmetic-filters.js` injected as a `WKUserScript`. |
| Video detection | `Resources/media-detector.js` hooks `fetch`/`XMLHttpRequest`, scans `<video>`/`<source>`, and patches the media `src` setter, posting finds to `MediaDetection/MediaDetector.swift`. |
| Direct download | `URLSessionDownloadTask` with progress (`Download/DirectDownloader.swift`). |
| HLS download | `Download/HLSDownloader.swift` parses the playlist (master → highest-bandwidth variant), downloads the fMP4 init segment + media segments, and concatenates them. |
| Storage | `Download/FileStore.swift` (app Documents dir, exposed via Files). |

### Testing the features

- **Browsing:** launch, type a URL or search term, navigate.
- **Ad blocking:** toggle in **Settings**, then load an ad-heavy page and compare.
- **Direct video:** open a page with a plain `<video src="…mp4">`; the download button
  in the bottom toolbar lights up. Tap it, pick the file, then watch it in **Downloads**.
- **HLS:** open Apple's public sample
  `https://devstreaming-cdn.apple.com/videos/streaming/examples/bipbop_16x9/bipbop_16x9_variant.m3u8`;
  it is detected as an HLS stream, downloaded as a single `.mp4`, and playable from
  **Downloads**.

## Extending it

- **Fuller ad lists:** replace `adblock-rules.json` with a full EasyList → WebKit
  Content-Blocker JSON conversion (the schema is Apple's
  [Content Blocker rule format](https://developer.apple.com/documentation/safariservices/creating_a_content_blocker)).
  Note WebKit's ~50k-rule limit per list.
- **Clean MP4 remux:** for MPEG-TS HLS streams that some players reject, integrate
  [`ffmpeg-kit-ios`](https://github.com/arthenica/ffmpeg-kit) to remux concatenated
  segments into a standard MP4 container.
- **Quality picker:** `HLSDownloader.resolveMediaPlaylist` currently auto-selects the
  highest-bandwidth variant; surface a picker to let the user choose.

## Limitations / out of scope (v1)

- DRM / encrypted (`#EXT-X-KEY`, FairPlay) streams are not downloadable.
- No tabs, bookmarks, or persisted history yet.
- Background downloads continue only while the app is foregrounded.
