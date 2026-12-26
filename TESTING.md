# Validation and device testing

## Completed in the source-only environment
- Checked all JSON and XML property lists.
- Checked the static references in the OpenStep Xcode project and shared scheme.
- Checked that every localization key is covered in English, French and Arabic.
- Verified app icon format and dimensions.
- Checked the build script for valid Bash syntax.
- Checked ZIP integrity.

## Still required on Mac / real iPhone
- [ ] Xcode resolves/builds the target with no compilation errors.
- [ ] Simulator launch, Home, Browser, Favorites, History and Settings work.
- [ ] Search query, typed URL, invalid links, TLS/network failures, retry and back/forward navigation.
- [ ] Open, select and close tabs; check normal restoration and no restoration of private tabs.
- [ ] Private pages do not enter app history. Save/delete bookmarks and clear website data.
- [ ] Verify normal and dark appearance, Dynamic Type, iPhone/iPad layout and Arabic RTL.
- [ ] Use an authorized test page whose third-party advertising/tracking requests match ContentRules.json; confirm requests are blocked. Disable, reload and confirm behavior. Verify a valid list refresh and invalid-list failure preserving previous filters.
- [ ] Test HTTPS MP4/audio/HLS URL and invalid/unsupported URL. Verify native full-screen, supported subtitles, adaptive HLS, playback speed and seek controls.
- [ ] Start media in one browser tab and switch to a second; old media should stop. Start direct media then WebKit media and confirm only one is playing.
- [ ] Test background/lock-screen audio, remote controls and PiP with supported direct media on a physical device; web playback capabilities must be evaluated independently for each site.
- [ ] Test memory and battery behavior using Instruments and several tabs.
- [ ] Build unsigned device IPA via scripts/build-ipa.sh; sign on a trusted tool with your own Apple account and install on a compatible physical iPhone.

Do not describe an unchecked item as tested. Fix build/runtime issues on the target SDK before considering a release.
