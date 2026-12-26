import SwiftUI
import AVKit
import Combine
import UniformTypeIdentifiers

struct Channel: Codable, Identifiable, Equatable {
    let id: String
    var name: String
    var url: String
    var group: String
}

final class PlayerModel: ObservableObject {
    let player = AVPlayer()
    @Published private(set) var selected: Channel?
    @Published private(set) var message = "اختار القناة باش تبدا المشاهدة"
    private var observers = Set<AnyCancellable>()
    private var itemObservers = Set<AnyCancellable>()
    private var generation = 0

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
        player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main).sink { [weak self] status in
                guard let self = self, self.selected != nil else { return }
                if status == .playing { self.message = "البث مباشر" }
                else if status == .waitingToPlayAtSpecifiedRate &&
                    self.player.currentItem?.status != .failed { self.message = "كيتحمّل البث…" }
            }.store(in: &observers)
    }

    func play(_ channel: Channel) {
        stop()
        guard let url = URL(string: channel.url),
              let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme),
              url.host != nil else {
            message = "رابط البث غير صالح"
            return
        }
        selected = channel
        message = "كيتحمّل البث…"
        let item = AVPlayerItem(url: url)
        let token = generation
        item.publisher(for: \.status).receive(on: DispatchQueue.main)
            .sink { [weak self, weak item] status in
                guard let self = self, self.generation == token else { return }
                if status == .failed {
                    self.message = "تعذّر تشغيل البث: " + (item?.error?.localizedDescription ?? "تأكد من المصدر")
                }
            }.store(in: &itemObservers)
        NotificationCenter.default.publisher(for: .AVPlayerItemFailedToPlayToEndTime, object: item)
            .receive(on: DispatchQueue.main).sink { [weak self] _ in
                guard let self = self, self.generation == token else { return }
                self.message = "توقف البث. جرّب القناة من جديد."
            }.store(in: &itemObservers)
        player.replaceCurrentItem(with: item)
        player.play()
    }

    func stop() {
        generation += 1
        itemObservers.removeAll()
        player.pause()
        player.replaceCurrentItem(with: nil)
        selected = nil
        message = "اختار القناة باش تبدا المشاهدة"
    }
}

struct NativeVideo: UIViewControllerRepresentable {
    let player: AVPlayer
    func makeUIViewController(context: Context) -> AVPlayerViewController {
        let vc = AVPlayerViewController()
        vc.player = player
        vc.allowsPictureInPicturePlayback = false
        vc.videoGravity = .resizeAspect
        return vc
    }
    func updateUIViewController(_ controller: AVPlayerViewController, context: Context) {
        if controller.player !== player { controller.player = player }
    }
    static func dismantleUIViewController(_ controller: AVPlayerViewController, coordinator: ()) {
        controller.player = nil
    }
}

@main struct BeinTVApp: App {
    var body: some Scene { WindowGroup { ChannelsView().preferredColorScheme(.dark) } }
}

struct ChannelsView: View {
    @StateObject private var playback = PlayerModel()
    @Environment(\.scenePhase) private var phase
    @AppStorage("favoriteIds") private var favoritesData = ""
    @AppStorage("customChannels") private var customData = Data()
    @AppStorage("editedChannels") private var editedData = Data()
    @State private var search = ""
    @State private var favoritesOnly = false
    @State private var showAdd = false
    @State private var showImport = false
    @State private var showStop = false
    @State private var notice: String?
    private let builtIn: [Channel] = {
        guard let url = Bundle.main.url(forResource: "channels", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Channel].self, from: data)) ?? []
    }()
    private var added: [Channel] { (try? JSONDecoder().decode([Channel].self, from: customData)) ?? [] }
    private var edits: [Channel] { (try? JSONDecoder().decode([Channel].self, from: editedData)) ?? [] }
    private var allChannels: [Channel] {
        let replacements = Dictionary(edits.map { ($0.id, $0) }, uniquingKeysWith: { _, new in new })
        return (builtIn + added).map { replacements[$0.id] ?? $0 }
    }
    private var favorites: Set<String> { Set(favoritesData.split(separator: "|").map(String.init)) }
    private var displayed: [Channel] {
        allChannels.filter { channel in
            (!favoritesOnly || favorites.contains(channel.id)) &&
            (search.isEmpty || channel.name.localizedCaseInsensitiveContains(search) ||
             channel.group.localizedCaseInsensitiveContains(search))
        }
    }
    @State private var draft: Channel?
    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                NativeVideo(player: playback.player)
                    .aspectRatio(16/9, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .background(.black)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal)
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(playback.selected?.name ?? "BeinTV").font(.headline)
                        Text(playback.message).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if playback.selected != nil {
                        Button { playback.stop() } label: { Image(systemName: "stop.circle.fill").font(.title2) }
                            .accessibilityLabel("وقف البث")
                    }
                }.padding(.horizontal)
                Picker("القنوات", selection: $favoritesOnly) {
                    Text("الكل").tag(false)
                    Text("المفضلة").tag(true)
                }.pickerStyle(.segmented).padding(.horizontal)
                List(displayed) { channel in
                    HStack(spacing: 12) {
                        Button { playback.play(channel) } label: {
                            HStack {
                                Image(systemName: "play.rectangle.fill")
                                    .foregroundStyle(playback.selected?.id == channel.id ? Color.green : Color.accentColor)
                                    .font(.title2).frame(width: 32)
                                VStack(alignment: .leading) {
                                    Text(channel.name).font(.headline).foregroundStyle(.primary)
                                    Text(channel.group).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 8)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        Button {
                            var next = favorites
                            if next.contains(channel.id) { next.remove(channel.id) } else { next.insert(channel.id) }
                            favoritesData = next.sorted().joined(separator: "|")
                        } label: {
                            Image(systemName: favorites.contains(channel.id) ? "star.fill" : "star")
                                .foregroundStyle(.yellow)
                        }.buttonStyle(.borderless).accessibilityLabel("المفضلة")
                    }.contextMenu {
                        Button { draft = channel } label: { Label("تعديل الرابط", systemImage: "pencil") }
                    }
                }.listStyle(.plain)
                .overlay {
                    if displayed.isEmpty { Text("ما كايناش قنوات").foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("BeinTV")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search, prompt: "قلب على قناة")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showStop = true } label: { Image(systemName: "rectangle.portrait.and.arrow.right") }
                        .accessibilityLabel("الخروج من المشاهدة")
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Menu {
                        Button { draft = Channel(id: UUID().uuidString, name: "", url: "", group: "قنواتي"); showAdd = true } label: {
                            Label("زيد قناة", systemImage: "plus")
                        }
                        Button { showImport = true } label: { Label("استيراد M3U", systemImage: "doc") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
            .sheet(item: $draft, onDismiss: { showAdd = false }) { channel in
                ChannelEditor(channel: channel, isNew: showAdd) { updated in
                    if showAdd { customData = (try? JSONEncoder().encode(added + [updated])) ?? customData }
                    else {
                        var next = edits.filter { $0.id != updated.id }
                        next.append(updated)
                        editedData = (try? JSONEncoder().encode(next)) ?? editedData
                        if playback.selected?.id == updated.id { playback.stop() }
                    }
                    draft = nil
                }
            }
            .fileImporter(isPresented: $showImport, allowedContentTypes: [.data], allowsMultipleSelection: false) { result in
                do {
                    guard let file = try result.get().first else { return }
                    let access = file.startAccessingSecurityScopedResource()
                    defer { if access { file.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: file)
                    guard data.count <= 5_000_000, let text = String(data: data, encoding: .utf8) else {
                        notice = "الملف غير مدعوم أو كبير بزاف"; return
                    }
                    let channels = parseM3U(text)
                    if channels.isEmpty { notice = "ما تلقات حتى قناة" }
                    else {
                        customData = (try? JSONEncoder().encode(added + channels)) ?? customData
                        notice = "تم استيراد \(channels.count) قناة"
                    }
                } catch { notice = "ما قدرناش نقراو الملف" }
            }
            .alert("BeinTV", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("حسنا") { notice = nil }
            } message: { Text(notice ?? "") }
            .confirmationDialog("توقف المشاهدة؟", isPresented: $showStop, titleVisibility: .visible) {
                Button("وقف البث", role: .destructive) { playback.stop() }
                Button("إلغاء", role: .cancel) {}
            }
            .onChange(of: phase) { state in
                if state == .background { playback.stop() }
            }
        }
        .tint(Color(red: 0.58, green: 0.47, blue: 0.99))
    }

    private func parseM3U(_ contents: String) -> [Channel] {
        var result: [Channel] = []
        var name = ""
        for line in contents.components(separatedBy: .newlines) {
            let value = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if value.hasPrefix("#EXTINF:") {
                name = value.split(separator: ",", maxSplits: 1).last.map(String.init) ?? ""
            } else if let url = URL(string: value), let scheme = url.scheme,
                      ["http", "https"].contains(scheme.lowercased()), url.host != nil {
                result.append(Channel(id: UUID().uuidString, name: name.isEmpty ? (url.host ?? "قناة") : name,
                                      url: value, group: "قنواتي"))
                name = ""
            }
            if result.count >= 500 { break }
        }
        return result
    }
}

struct ChannelEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var channel: Channel
    let isNew: Bool
    var onSave: (Channel) -> Void
    var valid: Bool {
        guard let url = URL(string: channel.url), let scheme = url.scheme else { return false }
        return !channel.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
               ["http", "https"].contains(scheme.lowercased()) && url.host != nil
    }
    var body: some View {
        NavigationStack {
            Form {
                TextField("اسم القناة", text: $channel.name)
                TextField("رابط البث M3U8", text: $channel.url)
                    .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.URL)
                TextField("المجموعة", text: $channel.group)
                if channel.url.lowercased().hasPrefix("http:") {
                    Text("روابط HTTP الجديدة قد تحتاج إعدادات إضافية من المطور.").font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle(isNew ? "زيد قناة" : "تعديل القناة")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("إلغاء") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("حفظ") { onSave(channel) }.disabled(!valid)
                }
            }
        }
    }
}
