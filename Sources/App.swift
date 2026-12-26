import SwiftUI
import UniformTypeIdentifiers

@main struct LennyApp: App {
    @StateObject private var player = Player()
    var body: some Scene { WindowGroup { RootView().environmentObject(player) } }
}

struct Glass: ViewModifier {
    let radius: CGFloat
    @Environment(\.accessibilityReduceTransparency) private var reduce
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if reduce {
            content.background(Color(.secondarySystemBackground), in: shape)
        } else if #available(iOS 26.0, *) {
            content.glassEffect(.regular.interactive(), in: shape)
        } else {
            content.background(.ultraThinMaterial, in: shape)
        }
    }
}
extension View { func glass(_ r: CGFloat = 24) -> some View { modifier(Glass(radius: r)) } }

struct Backdrop: View {
    let color: Color
    let level: Int
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var move = false
    var body: some View {
        ZStack {
            Color.black
            Circle().fill(color).frame(width: 340).offset(x: move ? 110 : -90, y: move ? -180 : -300)
            Circle().fill(color.opacity(0.7)).hueRotation(.degrees(70)).frame(width: 300).offset(x: move ? -120 : 100, y: move ? 320 : 220)
        }
        .blur(radius: 80)
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 1), value: color)
        .onAppear {
            guard level > 0, !still else { return }
            withAnimation(.easeInOut(duration: [12.0, 12, 7, 3.5][level]).repeatForever(autoreverses: true)) { move = true }
        }
    }
}

struct Cover: View {
    let image: UIImage?
    let size: CGFloat
    var body: some View {
        ZStack {
            LinearGradient(colors: [.purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
            else { Image(systemName: "music.note").foregroundStyle(.white) }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.18, style: .continuous))
    }
}

struct RootView: View {
    @EnvironmentObject private var p: Player
    @AppStorage("lang") private var lang = Lang.ar
    @AppStorage("fx") private var fx = 1
    @AppStorage("follow") private var follow = true
    @AppStorage("hue") private var hue = 0.75
    @State private var importing = false
    @State private var showPlayer = false
    @State private var query = ""

    private var tint: Color { follow ? p.tint : Color(hue: hue, saturation: 0.7, brightness: 0.95) }
    private var direction: LayoutDirection { lang.rtl ? .rightToLeft : .leftToRight }
    private func t(_ k: K) -> String { tr(k, lang) }

    var body: some View {
        TabView {
            page(.home) {
                Button { importing = true } label: {
                    Label(t(.add), systemImage: "plus").frame(maxWidth: .infinity).padding().glass()
                }
                if p.songs.isEmpty { Text(t(.empty)).foregroundStyle(.secondary) }
                else { list(Array(p.songs.prefix(8))) }
            }
            .tabItem { Label(t(.home), systemImage: "house.fill") }

            page(.library) {
                TextField(t(.search), text: $query).padding().glass()
                list(p.songs.filter { query.isEmpty || $0.title.localizedStandardContains(query) || $0.artist.localizedStandardContains(query) })
            }
            .tabItem { Label(t(.library), systemImage: "music.note.list") }

            page(.settings) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(t(.language)).font(.headline)
                    Picker(t(.language), selection: $lang) { ForEach(Lang.allCases) { Text($0.name).tag($0) } }
                    Text(t(.effects)).font(.headline)
                    Picker(t(.effects), selection: $fx) {
                        ForEach(0..<4, id: \.self) { Text(["Minimal", "Balanced", "Cinematic", "Extreme"][$0]).tag($0) }
                    }.pickerStyle(.segmented)
                    Toggle(t(.follow), isOn: $follow)
                    Text(t(.color)).font(.headline)
                    Slider(value: $hue).disabled(follow)
                }
                .padding().glass()
            }
            .tabItem { Label(t(.settings), systemImage: "gearshape.fill") }
        }
        .tint(tint)
        .preferredColorScheme(.dark)
        .environment(\.layoutDirection, direction)
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result { p.add(urls) }
        }
        .sheet(isPresented: $showPlayer) {
            NowPlaying(tint: tint, fx: fx).environmentObject(p).environment(\.layoutDirection, direction)
        }
        .task { await p.scan() }
    }

    private func page<C: View>(_ title: K, @ViewBuilder content: () -> C) -> some View {
        ZStack {
            Backdrop(color: tint, level: fx).id(fx)
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(t(title)).font(.largeTitle.bold())
                    content()
                }.padding()
            }
        }
        .safeAreaInset(edge: .bottom) { mini }
    }

    @ViewBuilder private var mini: some View {
        if let s = p.current {
            HStack(spacing: 12) {
                Button { showPlayer = true } label: {
                    HStack { Cover(image: s.art, size: 44); Text(s.title).lineLimit(1); Spacer() }.contentShape(Rectangle())
                }.buttonStyle(.plain)
                Button { p.toggle() } label: {
                    Image(systemName: p.playing ? "pause.fill" : "play.fill").font(.title2).frame(width: 44, height: 44)
                }
            }
            .padding(8).glass(28).padding(.horizontal).padding(.bottom, 6)
        }
    }

    private func list(_ songs: [Song]) -> some View {
        LazyVStack(spacing: 8) {
            ForEach(songs) { s in
                Button { p.play(s) } label: {
                    HStack(spacing: 12) {
                        Cover(image: s.art, size: 52)
                        VStack(alignment: .leading) {
                            Text(s.title).lineLimit(1)
                            Text(s.artist).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(8).contentShape(Rectangle()).glass(18)
                }.buttonStyle(.plain)
            }
        }
    }
}

struct NowPlaying: View {
    @EnvironmentObject private var p: Player
    let tint: Color
    let fx: Int
    var body: some View {
        ZStack {
            Backdrop(color: tint, level: fx)
            VStack(spacing: 22) {
                Cover(image: p.current?.art, size: 270)
                    .scaleEffect(p.playing ? 1 : 0.82)
                    .shadow(color: tint.opacity(0.7), radius: 40, y: 20)
                    .animation(fx == 0 ? nil : .spring(response: 0.5, dampingFraction: 0.6), value: p.playing)
                VStack {
                    Text(p.current?.title ?? "").font(.title2.bold()).lineLimit(2)
                    Text(p.current?.artist ?? "").foregroundStyle(.secondary)
                }
                VStack {
                    Slider(value: Binding(get: { p.time }, set: { p.seek($0) }), in: 0...max(p.duration, 1))
                    HStack { Text(clock(p.time)); Spacer(); Text(clock(p.duration)) }.font(.caption).monospacedDigit()
                }.environment(\.layoutDirection, .leftToRight)
                HStack(spacing: 28) {
                    control("backward.fill") { p.next(-1) }
                    control(p.playing ? "pause.fill" : "play.fill") { p.toggle() }
                    control("forward.fill") { p.next() }
                }.environment(\.layoutDirection, .leftToRight)
                HStack(spacing: 28) {
                    control("shuffle", on: p.shuffle) { p.shuffle.toggle() }
                    control(p.repeatMode == 2 ? "repeat.1" : "repeat", on: p.repeatMode > 0) { p.repeatMode = (p.repeatMode + 1) % 3 }
                }
            }.padding(28)
        }
        .presentationDragIndicator(.visible)
    }
    private func clock(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }
    private func control(_ icon: String, on: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.title).foregroundStyle(on ? tint : Color.white).frame(width: 66, height: 66).glass(33)
        }
    }
}
