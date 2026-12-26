# VideoGo Lite
An original, independent native iPhone/iPad video browser and direct media player. Built in SwiftUI, WebKit, AVKit and AVFoundation. No ads, subscription, paid features, analytics SDKs, or app account.

## What is included
- Native Xcode app project, Swift source, original app icon and launch assets.
- Web browser: address/search bar (DuckDuckGo), on-device suggestions, up to 12 tabs, private tabs, back/forward/reload, bookmarks, sharing, history, restored normal tabs, mobile/desktop mode and browser-data clearing.
- WebKit third-party ad/tracker content rule list, enabled by default. Scripted popup prevention; user-initiated links continue to work. Optional trusted HTTPS WebKit JSON rules can be combined with the built-in rules and checked weekly on app launch or return to foreground.
- Native HTTPS direct-media player (MP4, audio and HLS supported by AVFoundation), native full-screen controls, speed presets, seeking for seekable streams, lock-screen controls, and background audio/Picture-in-Picture capabilities. Direct media continues while browsing in the app until another WebKit media element starts playing or the user stops it.
- Browser requests for inline playback, Picture-in-Picture and AirPlay using public WebKit APIs. The app requests user interaction before playback and pauses media in other tabs.
- Arabic with RTL layout, French, English, and system/light/dark appearance. Preferences and browsing records are stored locally.

## Important limitations
- This is the **source project**, not a compiled or signed IPA. The creation environment did not include macOS, Xcode, Swift or an iOS SDK. Static structure and resources were checked; an actual Xcode compilation, simulator run and real-device testing are still required. Do not treat the source as a verified installable build.
- Video platforms are external websites. Their playback features, sign-in, quality settings, subtitles, ads, PiP and background audio depend on WebKit, the site, iOS, account status and media authorization. No site protection, DRM, paid access or subscription controls are bypassed. The filter does not promise removal of all video ads. Content blocking may cause a site to malfunction; disable it and reload if needed.
- The direct media player requires a direct authorized HTTPS MP4/HLS/audio URL, not a normal YouTube video-page link. AVFoundation selects HLS quality adaptively; there is no universal manual quality switch for third-party websites. Speed control and seeking depend on the format. Seeking position is maintained only during the current direct player's session.
- Private tabs use ephemeral WebKit stores and are not persisted in the app's history or tab restoration; this does not make a user anonymous to external websites. Bookmarks saved explicitly are retained. Browser data clearing also closes all tabs. The application has no external analytics; websites and the optional filter host have their own privacy practices.
- Filter refresh requires the user to optionally configure a valid WebKit JSON rule URL. The bundled list works without it and remains until an updated list compiles successfully. Lists are checked when the app is active, not by persistent background network tasks.
- No entitlements beyond the normal Apple provisioning/signing capabilities are necessary for this project. Background audio is declared in Info.plist. ATS permits plain HTTP solely for WebKit web content so ordinary links may be browsed; the app marks non-HTTPS pages and uses HTTPS for direct media and filter downloads.
- Actual signing, trusted provisioning, renewal and device policy depend on the Apple account and selected sideloading tool. There is no jailbreak or App Store distribution requirement for personal testing, but an unsigned IPA is not installable on a stock iPhone.

## Build and run on an iPhone
Requirements: Mac with full Xcode that supports iOS 16+, an iPhone/iPad on a supported iOS version, and an Apple ID/development team for on-device code signing.

1. Extract this ZIP and open `VideoGoLite.xcodeproj` in Xcode.
2. Choose the `VideoGoLite` scheme and an iOS simulator. Build with Product > Build (Command+B). Run with Product > Run and verify the checklist in TESTING.md.
3. For direct personal installation, connect your iPhone, select it as the destination, and open the app target's Signing & Capabilities tab.
4. Select your development team and leave Automatically manage signing enabled. If the bundle identifier is already in use, change `org.videogolite.browser` to a unique reverse-DNS identifier. Do not share your Apple ID/password with strangers.
5. Enable Developer Mode on the iPhone if Xcode/iOS prompts you. Run the app from Xcode.

## Build a device IPA for sideloading
On your Mac, open Terminal in the project directory:

```bash
chmod +x scripts/build-ipa.sh
./scripts/build-ipa.sh
```

The script builds the **device** target (not an iOS simulator) with Xcode and packages the app bundle in `dist/VideoGoLite.ipa`. It intentionally does not embed a signing certificate or provisioning profile.

Import the resulting IPA into your own compatible sideloading software (such as AltStore, SideStore, or Sideloadly) and follow that tool's account, device pairing, code-signing and refresh process. Use only the official distribution channel for the tool and a trusted computer. A personally signed app can expire and need periodic re-signing; the schedule depends on your account and signing tool. If signing or installation fails, check the tool's requirements for your exact iOS version and development account. Developer Mode may be required.

A Mac with Xcode is still necessary to compile this Swift source into an IPA even if you later sign/install from a Windows computer. The provided shell script does not pretend to create an IPA on Linux or Windows.

## Source overview
- VideoGoLiteApp.swift — dependency wiring and application lifecycle.
- Preferences.swift — settings, local data models and safe URL parsing.
- Browser.swift — tab management, WebKit navigation and media coordination.
- ContentBlocker.swift and ContentRules.json — built-in and optional content rules.
- DirectPlayer.swift — native AVPlayer, handling and Now Playing control.
- MainView.swift, BrowserScreen.swift, LibraryAndSettings.swift, PlayerScreen.swift — interface.
- Assets.xcassets, language resources, Info.plist and PrivacyInfo.xcprivacy — icons, localized interface, background mode and privacy configuration.
