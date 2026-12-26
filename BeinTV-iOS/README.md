# BeinTV for iPhone — native source
Native SwiftUI / AVKit player, 28 original HLS playlist entries, single AVPlayer, channel search, favorites, M3U import, and editing. No web view.
The transport-security exception is limited to the original HTTP host. Imported HTTP links on other domains may fail. Use HTTPS for new sources where possible. This project does not proxy any streams. No playback was tested against live providers.
## Build
Use macOS with Xcode and XcodeGen (brew install xcodegen), then run xcodegen generate. Open BeinTV.xcodeproj and choose your signing team and unique bundle identifier.
The provided GitHub Actions workflow can compile and package an unsigned arm64 device IPA; that file must be signed and provisioned for your device before installing. For signed distribution use Xcode's Archive and Distribute workflow and your authorized Apple developer credentials.
iOS does not allow apps to exit programmatically; the exit action stops playback instead.
The Linux environment where this source was generated has no iOS SDK; compilation and device testing remain required.
