import AVKit
import SwiftUI

@MainActor
struct PlayerScreen: View {
    @EnvironmentObject private var prefs: Preferences
    @EnvironmentObject private var player: DirectPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var invalidAddress = false
    @FocusState private var focused: Bool
    private let speeds: [Float] = [0.25, 0.5, 0.75, 1, 1.25, 1.5, 2]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if player.source != nil {
                    ZStack {
                        NativePlayerSurface(player: player.player)
                            .aspectRatio(16.0 / 9.0, contentMode: .fit)
                            .clipShape(RoundedRectangle(cornerRadius: 20))
                        if player.loading {
                            ProgressView().tint(.white).padding(14)
                                .background(.ultraThinMaterial, in: Circle())
                                .allowsHitTesting(false)
                        }
                    }
                    Text(player.title).font(.headline).lineLimit(2)
                    if let error = player.errorKey {
                        Label(prefs.t(error), systemImage: "exclamationmark.triangle")
                            .font(.subheadline).foregroundStyle(.orange)
                    }
                    HStack(spacing: 18) {
                        Button { player.skip(-15) } label: {
                            Image(systemName: "gobackward.15").font(.title2)
                        }
                        .disabled(player.duration == 0)
                        .accessibilityLabel(prefs.t("player.back15"))
                        Button { player.toggle() } label: {
                            Image(systemName: player.playing ? "pause.fill" : "play.fill").font(.title2)
                                .foregroundStyle(.white).frame(width: 58, height: 58)
                                .background(Theme.teal, in: Circle())
                        }
                        .accessibilityLabel(prefs.t(player.playing ? "action.pause" : "action.play"))
                        Button { player.skip(15) } label: {
                            Image(systemName: "goforward.15").font(.title2)
                        }
                        .disabled(player.duration == 0)
                        .accessibilityLabel(prefs.t("player.forward15"))
                        Spacer()
                        Menu {
                            ForEach(speeds, id: \.self) { speed in
                                Button {
                                    player.changeSpeed(speed)
                                } label: {
                                    if speed == player.speed {
                                        Label(speedLabel(speed), systemImage: "checkmark")
                                    } else { Text(speedLabel(speed)) }
                                }
                            }
                        } label: {
                            Label(speedLabel(player.speed), systemImage: "speedometer")
                                .font(.subheadline.weight(.semibold))
                                .padding(10)
                                .background(Color(uiColor: .secondarySystemBackground), in: Capsule())
                        }
                        .accessibilityLabel(prefs.t("player.speed"))
                    }
                    .buttonStyle(.plain)
                    if player.duration > 0 {
                        HStack {
                            Text(time(player.position))
                            Spacer()
                            Text(time(player.duration))
                        }
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    }
                    Button(role: .destructive) { player.stop() } label: {
                        Label(prefs.t("action.stop"), systemImage: "stop.circle")
                    }
                    Divider()
                } else {
                    HStack(spacing: 15) {
                        Image(systemName: "play.rectangle.fill").font(.system(size: 33)).foregroundStyle(Theme.mint)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(prefs.t("home.player")).font(.title2.bold())
                            Text(prefs.t("home.playerSubtitle")).font(.subheadline).foregroundStyle(.white.opacity(0.75))
                        }
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(.white)
                    .padding(22)
                    .background(Theme.deep, in: RoundedRectangle(cornerRadius: 21))
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text(prefs.t("player.link")).font(.headline)
                    TextField("https://example.com/video.mp4", text: $address)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textFieldStyle(.roundedBorder)
                        .focused($focused)
                        .submitLabel(.go)
                        .onSubmit(open)
                    if invalidAddress {
                        Text(prefs.t("player.invalid")).font(.footnote).foregroundStyle(.red)
                    }
                    Button(action: open) {
                        Label(prefs.t("action.play"), systemImage: "play.fill")
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Text(prefs.t("player.linkNote")).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .padding(20)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(prefs.t("home.player"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(prefs.t("action.done")) { dismiss() }
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func open() {
        guard let url = AddressParser.mediaURL(address) else { invalidAddress = true; return }
        invalidAddress = false
        focused = false
        player.open(url)
        address = ""
    }

    private func speedLabel(_ value: Float) -> String {
        String(format: "%g×", Double(value))
    }

    private func time(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0, seconds < 1_000_000_000 else { return "—" }
        let value = Int(seconds)
        return String(format: "%d:%02d", value / 60, value % 60)
    }
}
