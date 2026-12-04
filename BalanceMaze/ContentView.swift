import SwiftUI
import SpriteKit

/// Shared neutral tokens. Theme accents come from `MazeTheme.palette`.
private enum UI {
    static let ink = Color(uiColor: Ink.primary)
    static let muted = Color(uiColor: Ink.secondary)
    static let gold = Color(uiColor: Ink.gold)
    static let goldDeep = Color(uiColor: Ink.goldDeep)
    static let card = Color.white.opacity(0.92)
    static let hairline = Color.white.opacity(0.9)
    static let shadow = Color(uiColor: Ink.primary).opacity(0.10)

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
    static func label(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

@main struct BalanceMazeApp: App {
    var body: some Scene { WindowGroup { ContentView().preferredColorScheme(.light) } }
}

struct ContentView: View {
    @StateObject private var game = GameModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var sheet: AppSheet?
    @State private var showRestart = false

    private var theme: MazeTheme { game.level.theme }

    var body: some View {
        GeometryReader { geometry in
            let landscape = geometry.size.width > geometry.size.height
            ZStack {
                ThemeBackground(theme: theme)
                if game.startFlow.inMenu {
                    MainMenu(game: game, present: present)
                        .transition(.opacity.combined(with: .scale(scale: 0.98)))
                } else {
                    playScreen(landscape: landscape)
                        .transition(.opacity)
                }
            }
            .animation(.easeInOut(duration: 0.3), value: game.startFlow.inMenu)
        }
        .tint(theme.accent)
        .foregroundStyle(UI.ink)
        .statusBarHidden(true)
        .onAppear {
            game.setActive(true)
            #if targetEnvironment(simulator)
            // Screenshot hooks: -level N, -autostart [-win|-pause], -sheet levels|settings|guide
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-level"), i + 1 < args.count, let n = Int(args[i + 1]), MazeLevel.all.indices.contains(n) {
                game.select(MazeLevel.all[n])
            }
            if args.contains("-autostart") { game.startGame() }
            if args.contains("-win") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { game.debugFinish(collected: true) }
            }
            if args.contains("-pause") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 4.5) { game.togglePause() }
            }
            if let i = args.firstIndex(of: "-sheet"), i + 1 < args.count, let s = AppSheet(rawValue: args[i + 1]) { present(s) }
            #endif
        }
        .onDisappear { game.setActive(false) }
        .onChange(of: scenePhase) { _, phase in game.setActive(phase == .active) }
        .sheet(item: $sheet, onDismiss: { game.setModal(false) }) { selection in
            sheetContent(selection)
                .presentationDetents(selection == .levels ? [.large] : [.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(32)
                .presentationBackground(Color(uiColor: theme.palette.skyTop))
        }
        .confirmationDialog("要从起点重新出发吗？", isPresented: $showRestart, titleVisibility: .visible) {
            Button("重新开始", role: .destructive) { game.restart() }
            Button("继续玩", role: .cancel) {}
        } message: { Text("计时将归零，本张地图和最佳成绩会保留。") }
        .onChange(of: showRestart) { _, open in game.setModal(open) }
    }

    // MARK: Play screen

    private func playScreen(landscape: Bool) -> some View {
        let columns = landscape ? game.level.rows : game.level.columns
        let rows = landscape ? game.level.columns : game.level.rows
        let boardAspect = 564.0 / (500.0 * Double(rows) / Double(columns) + 64.0)
        let dimmed = game.paused || game.won || game.startFlow.countdown != nil
        return VStack(spacing: 12) {
            topBar
            GoalStrip(game: game)
            ZStack {
                MazeSurface(scene: game.scene, landscape: landscape)
                    .aspectRatio(boardAspect, contentMode: .fit)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("玩具迷宫，从左上角出发，走到右下角的星星。倾斜设备或按住拖动控制玻璃小球。")
                    .overlay {
                        RoundedRectangle(cornerRadius: 26).fill(UI.ink.opacity(dimmed ? 0.18 : 0))
                            .allowsHitTesting(false)
                            .animation(.easeOut(duration: 0.25), value: dimmed)
                    }
                if let count = game.startFlow.countdown { CountdownBadge(count: count, theme: theme) }
                if game.paused || game.won {
                    ResultCard(game: game).transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: game.paused)
            .animation(.spring(response: 0.38, dampingFraction: 0.82), value: game.won)
            if !landscape { NoticeLine(text: game.notice) }
            controlBar.disabled(game.startFlow.countdown != nil)
        }
        .padding(.horizontal, landscape ? 24 : 16).padding(.top, 8).padding(.bottom, 10)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Button { present(.levels) } label: {
                HStack(spacing: 10) {
                    ArtThumb(asset: game.level.artAsset, theme: theme, size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(levelCaption).font(UI.label(11)).foregroundStyle(UI.muted)
                        Text(game.level.title).font(UI.label(16, .bold)).lineLimit(1).minimumScaleFactor(0.75)
                    }
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(UI.muted)
                }
                .padding(.leading, 6).padding(.trailing, 12).frame(height: 52)
                .surface(cornerRadius: 18)
            }
            .buttonStyle(PressStyle())
            .accessibilityLabel(String(format: NSLocalizedString("选择关卡，当前%@", comment: "Accessibility label for level selection"), game.level.title))
            Spacer(minLength: 0)
            ClockPill(clock: game.clockModel, best: game.best)
            Button { present(.settings) } label: {
                Image(systemName: "gearshape.fill").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(UI.muted).frame(width: 52, height: 52).surface(cornerRadius: 18)
            }
            .buttonStyle(PressStyle()).accessibilityLabel("设置")
        }
        .frame(maxWidth: 900)
    }

    private var levelCaption: String {
        game.level.isRandom ? game.level.subtitle
            : String(format: NSLocalizedString("第 %d 关 / %d 关", comment: "Level number and total"), game.level.id + 1, MazeLevel.all.count)
    }

    private var controlBar: some View {
        HStack(spacing: 6) {
            ControlButton(icon: "arrow.counterclockwise", title: "重来") { showRestart = true }
            ControlButton(icon: "lightbulb.fill", title: "提示") { game.hint() }.disabled(game.won)
            Button { game.calibrate() } label: {
                Label("校准", systemImage: "scope")
                    .font(UI.label(16, .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(AccentFill(theme: theme, cornerRadius: 18))
            }
            .buttonStyle(PressStyle()).accessibilityLabel("校准水平")
            ControlButton(icon: game.paused ? "play.fill" : "pause.fill", title: game.paused ? "继续" : "暂停") { game.togglePause() }
                .disabled(game.won)
        }
        .padding(6)
        .surface(cornerRadius: 24)
        .frame(maxWidth: 460)
    }

    // MARK: Sheets

    private func present(_ selection: AppSheet) { game.setModal(true); sheet = selection }

    @ViewBuilder private func sheetContent(_ selection: AppSheet) -> some View {
        NavigationStack {
            Group {
                switch selection {
                case .levels: LevelPicker(game: game) { sheet = nil }
                case .settings: SettingsForm(game: game) { sheet = .guide }
                case .guide: GuideView(theme: theme)
                }
            }
            .foregroundStyle(UI.ink)
            .navigationTitle(selection.title).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { sheet = nil }.fontWeight(.semibold) } }
        }
        .tint(theme.accent)
    }
}

// MARK: - Main menu

private struct MainMenu: View {
    @ObservedObject var game: GameModel
    let present: (AppSheet) -> Void
    @State private var float = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var theme: MazeTheme { game.level.theme }

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)
            ZStack {
                Circle().fill(theme.accent.opacity(0.16)).frame(width: 250, height: 250).blur(radius: 30)
                Ellipse().fill(UI.ink.opacity(0.12)).frame(width: 150, height: 22).blur(radius: 8)
                    .offset(y: 104).scaleEffect(float ? 0.92 : 1)
                Image(game.level.artAsset).resizable().scaledToFit()
                    .frame(width: 236, height: 236)
                    .offset(y: float ? -6 : 4)
            }
            .frame(height: 260)
            .accessibilityHidden(true)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) { float = true }
            }
            VStack(spacing: 8) {
                Text("迷宫走珠").font(UI.title(42)).tracking(2)
                Text("轻轻倾斜，开启一场小小冒险").font(UI.label(15, .medium)).foregroundStyle(UI.muted)
            }
            .padding(.top, 12)
            Spacer(minLength: 28)
            VStack(spacing: 14) {
                Button { present(.levels) } label: { currentLevelCard }.buttonStyle(PressStyle())
                Button { game.startGame() } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "play.fill").font(.system(size: 18, weight: .bold))
                        Text("开始游戏").font(UI.label(20, .bold))
                    }
                    .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 62)
                    .background(AccentFill(theme: theme, cornerRadius: 22))
                }
                .buttonStyle(PressStyle())
                HStack(spacing: 10) {
                    MenuTile(icon: "square.grid.2x2.fill", title: "选择关卡") { present(.levels) }
                    MenuTile(icon: "slider.horizontal.3", title: "设置") { present(.settings) }
                    MenuTile(icon: "questionmark.circle.fill", title: "怎么玩？") { present(.guide) }
                }
            }
            Spacer(minLength: 20)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: 440)
        .frame(maxWidth: .infinity)
    }

    private var currentLevelCard: some View {
        HStack(spacing: 12) {
            ArtThumb(asset: game.level.artAsset, theme: theme, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(game.level.isRandom ? game.level.subtitle : String(format: NSLocalizedString("第 %d 关", comment: "Level number"), game.level.id + 1))
                    .font(UI.label(12)).foregroundStyle(UI.muted)
                Text(game.level.title).font(UI.label(17, .bold))
            }
            Spacer()
            StarRow(count: savedStars(game.level), size: 14)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(UI.muted.opacity(0.6))
        }
        .padding(10).padding(.trailing, 6)
        .surface(cornerRadius: 20)
    }
}

private struct MenuTile: View {
    let icon: String
    let title: LocalizedStringKey
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(.tint)
                Text(title).font(UI.label(12)).foregroundStyle(UI.ink)
            }
            .frame(maxWidth: .infinity).frame(height: 70)
            .surface(cornerRadius: 18)
        }
        .buttonStyle(PressStyle())
    }
}

// MARK: - HUD pieces

/// Observes only the clock, so the 4 Hz tick never re-renders the rest of the screen.
private struct ClockPill: View {
    @ObservedObject var clock: GameClock
    let best: String
    var body: some View {
        VStack(spacing: 0) {
            Text(GameModel.format(clock.elapsed)).font(UI.label(20, .bold)).monospacedDigit()
                .contentTransition(.numericText()).animation(.snappy(duration: 0.2), value: Int(clock.elapsed))
            Text(String(format: NSLocalizedString("最佳 %@", comment: "Best time label"), best))
                .font(UI.label(10, .medium)).foregroundStyle(UI.muted)
        }
        .padding(.horizontal, 14).frame(height: 52).surface(cornerRadius: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: NSLocalizedString("用时 %d 秒，最佳 %@", comment: "Accessibility label for current and best time"), Int(clock.elapsed), best))
    }
}

private struct GoalStrip: View {
    @ObservedObject var game: GameModel
    var body: some View {
        let challenge = game.challenge
        let overLimit = game.impacts > challenge.impactLimit
        HStack(spacing: 8) {
            GoalChip(leading: Text(game.level.collectibleEmoji), text: Text(game.level.collectibleName),
                     done: game.collected, trailing: game.collected ? "checkmark" : nil)
            GoalChip(leading: Image(systemName: "timer"), text: Text(verbatim: "≤ " + GameModel.format(challenge.targetTime)), done: false)
            GoalChip(leading: Image(systemName: "square.dashed"),
                     text: Text(verbatim: "\(game.impacts)/\(challenge.impactLimit)"), done: false, warning: overLimit)
        }
        .frame(maxWidth: 460)
        .animation(.spring(response: 0.35, dampingFraction: 0.7), value: game.collected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: NSLocalizedString("三星目标：找到%@，用时不超过%@，碰墙不超过%d次。已碰墙%d次。", comment: "Goal strip accessibility"),
                                   game.level.collectibleName, GameModel.format(challenge.targetTime), challenge.impactLimit, game.impacts))
    }
}

private struct GoalChip<Leading: View>: View {
    let leading: Leading
    let text: Text
    let done: Bool
    var trailing: String? = nil
    var warning = false
    var body: some View {
        HStack(spacing: 5) {
            leading.font(.system(size: 12, weight: .semibold))
            text.font(UI.label(12, .semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
                .strikethrough(warning)
            if let trailing { Image(systemName: trailing).font(.system(size: 10, weight: .heavy)) }
        }
        .foregroundStyle(done ? UI.goldDeep : warning ? UI.muted.opacity(0.6) : UI.ink.opacity(0.8))
        .padding(.horizontal, 10).frame(maxWidth: .infinity).frame(height: 30)
        .background(Capsule().fill(done ? UI.gold.opacity(0.22) : Color.white.opacity(0.6)))
        .overlay(Capsule().strokeBorder(done ? UI.gold.opacity(0.6) : Color.white, lineWidth: 1))
    }
}

private struct NoticeLine: View {
    let text: String
    var body: some View {
        Text(text).font(UI.label(13, .medium)).foregroundStyle(UI.muted)
            .lineLimit(2).multilineTextAlignment(.center).frame(minHeight: 18)
            .id(text)
            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
            .animation(.easeOut(duration: 0.25), value: text)
    }
}

private struct ControlButton: View {
    let icon: String
    let title: LocalizedStringKey
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                Text(title).font(UI.label(11))
            }
            .foregroundStyle(UI.ink.opacity(enabled ? 0.82 : 0.3))
            .frame(width: 62, height: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle()).accessibilityLabel(title)
    }
}

// MARK: - Overlays

private struct CountdownBadge: View {
    let count: Int
    let theme: MazeTheme
    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle().fill(.white).frame(width: 136, height: 136)
                    .shadow(color: UI.shadow, radius: 20, y: 10)
                Circle().strokeBorder(theme.accent.opacity(0.25), lineWidth: 6).frame(width: 136, height: 136)
                Text(count == 0 ? "Go!" : "\(count)")
                    .font(UI.title(count == 0 ? 44 : 64)).monospacedDigit()
                    .foregroundStyle(count == 0 ? UI.goldDeep : theme.accentDeep)
                    .contentTransition(.numericText(countsDown: true))
            }
            .scaleEffect(count == 0 ? 1.08 : 1)
            Text(count == 0 ? "出发！" : "握好设备，准备出发")
                .font(UI.label(14)).foregroundStyle(.white)
                .padding(.horizontal, 14).padding(.vertical, 6)
                .background(Capsule().fill(UI.ink.opacity(0.45)))
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.6), value: count)
        .accessibilityElement(children: .combine)
    }
}

private struct ResultCard: View {
    @ObservedObject var game: GameModel
    @State private var shownStars = 0
    @State private var shareImage: Image?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var theme: MazeTheme { game.level.theme }

    private var shareText: String {
        let place = game.level.isRandom
            ? String(format: NSLocalizedString("随机地图 %@", comment: "Share: random map name"), String(game.level.seed))
            : String(format: NSLocalizedString("第 %d 关「%@」", comment: "Share: level name"), game.level.id + 1, game.level.title)
        return String(format: NSLocalizedString("我在《迷宫走珠》%@拿到 %d 颗星，%d 分，用时 %@！你也来试试？", comment: "Share message"),
                      place, game.stars, game.score, GameModel.format(game.elapsed))
    }

    var body: some View {
        VStack(spacing: 16) {
            if game.won { stars } else {
                Image(systemName: "pause.circle.fill").font(.system(size: 52)).foregroundStyle(theme.accent)
                    .symbolRenderingMode(.hierarchical)
            }
            VStack(spacing: 4) {
                Text(game.won ? String(localized: "星星找到你啦！") : String(localized: "休息一下吧！")).font(UI.title(24))
                Text(game.won ? String(format: NSLocalizedString("%d 分", comment: "Score"), game.score) : String(localized: "准备好了，就继续冒险"))
                    .font(UI.label(15, .semibold)).foregroundStyle(game.won ? theme.accentDeep : UI.muted)
            }
            if game.won { stats }
            VStack(spacing: 10) {
                Button {
                    if game.won { game.nextLevel() } else { game.togglePause() }
                } label: {
                    Text(primaryTitle).font(UI.label(17, .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 52)
                        .background(AccentFill(theme: theme, cornerRadius: 18))
                }
                .buttonStyle(PressStyle())
                if game.won {
                    HStack(spacing: 10) {
                        secondary("再玩这张地图", icon: "arrow.counterclockwise") { game.restart() }
                        shareButton
                    }
                }
                secondary("返回主菜单", icon: "house.fill") { game.returnToMenu() }
            }
        }
        .padding(24)
        .frame(maxWidth: 340)
        .background(RoundedRectangle(cornerRadius: 30, style: .continuous).fill(.white))
        .shadow(color: UI.ink.opacity(0.18), radius: 30, y: 16)
        .padding(.horizontal, 20)
        .task(id: game.won) {
            shareImage = game.won ? renderShareCard() : nil
            await revealStars()
        }
    }

    @ViewBuilder private var shareButton: some View {
        let label = Label("分享成绩", systemImage: "square.and.arrow.up").font(UI.label(14, .semibold)).foregroundStyle(theme.accentDeep)
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity).frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 14).fill(theme.accent.opacity(0.12)))
        if let shareImage {
            ShareLink(item: shareImage, subject: Text("迷宫走珠"), message: Text(shareText),
                      preview: SharePreview(Text(shareText), image: shareImage)) { label }
                .buttonStyle(PressStyle())
        } else {
            ShareLink(item: shareText) { label }.buttonStyle(PressStyle())
        }
    }

    private func renderShareCard() -> Image? {
        let renderer = ImageRenderer(content: ShareCard(level: game.level, stars: game.stars, score: game.score,
                                                        time: GameModel.format(game.elapsed), collected: game.collected))
        renderer.scale = 3
        return renderer.uiImage.map { Image(uiImage: $0) }
    }

    private var primaryTitle: String {
        guard game.won else { return String(localized: "继续玩") }
        if game.level.isRandom { return String(localized: "再来一张随机地图") }
        return game.level.id == MazeLevel.all.count - 1 ? String(localized: "再玩一轮") : String(localized: "下一关")
    }

    private var stars: some View {
        HStack(alignment: .bottom, spacing: 6) {
            ForEach(0..<3) { index in
                let earned = index < shownStars
                Image(systemName: "star.fill")
                    .font(.system(size: index == 1 ? 50 : 38, weight: .bold))
                    .foregroundStyle(earned ? AnyShapeStyle(LinearGradient(colors: [Color(uiColor: Ink.goldLight), UI.gold, UI.goldDeep], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(UI.ink.opacity(0.08)))
                    .shadow(color: earned ? UI.goldDeep.opacity(0.35) : .clear, radius: 6, y: 3)
                    .scaleEffect(earned ? 1 : 0.86)
                    .rotationEffect(.degrees(index == 0 ? -10 : index == 2 ? 10 : 0))
                    .offset(y: index == 1 ? -6 : 0)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: NSLocalizedString("获得 %d 颗星", comment: "Stars earned"), game.stars))
    }

    private var stats: some View {
        VStack(spacing: 0) {
            statRow("timer", String(localized: "用时"), GameModel.format(game.elapsed), good: game.elapsed <= game.challenge.targetTime,
                    target: "≤ " + GameModel.format(game.challenge.targetTime))
            Divider().opacity(0.5)
            statRow("square.dashed", String(localized: "碰墙"), "\(game.impacts)", good: game.impacts <= game.challenge.impactLimit,
                    target: "≤ \(game.challenge.impactLimit)")
            Divider().opacity(0.5)
            statRow("gift.fill", game.level.collectibleName, game.collected ? "+300" : String(localized: "未找到"), good: game.collected, target: nil)
        }
        .padding(.horizontal, 14)
        .background(RoundedRectangle(cornerRadius: 16).fill(theme.floorColor.opacity(0.7)))
    }

    private func statRow(_ icon: String, _ title: String, _ value: String, good: Bool, target: String?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(UI.muted).frame(width: 18)
            Text(title).font(UI.label(14, .medium)).foregroundStyle(UI.muted)
            Spacer()
            if let target { Text(target).font(UI.label(12, .medium)).foregroundStyle(UI.muted.opacity(0.7)).monospacedDigit() }
            Text(value).font(UI.label(15, .bold)).monospacedDigit()
            Image(systemName: good ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(good ? UI.gold : UI.ink.opacity(0.2))
        }
        .frame(height: 40)
    }

    private func secondary(_ title: LocalizedStringKey, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon).font(UI.label(14, .semibold)).foregroundStyle(theme.accentDeep)
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity).frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 14).fill(theme.accent.opacity(0.12)))
        }
        .buttonStyle(PressStyle())
    }

    private func revealStars() async {
        shownStars = 0
        guard game.won else { return }
        guard !reduceMotion else { shownStars = game.stars; return }
        try? await Task.sleep(for: .milliseconds(250))
        for index in 0..<game.stars {
            guard !Task.isCancelled else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.5)) { shownStars = index + 1 }
            try? await Task.sleep(for: .milliseconds(180))
        }
    }
}

/// The picture that goes out with a shared result: level art, stars and the run's numbers.
private struct ShareCard: View {
    let level: MazeLevel
    let stars: Int
    let score: Int
    let time: String
    let collected: Bool
    var body: some View {
        let theme = level.theme
        VStack(spacing: 14) {
            Image(level.artAsset).resizable().scaledToFit().frame(height: 170)
            Text(level.isRandom ? level.subtitle : String(format: NSLocalizedString("第 %d 关", comment: "Level number"), level.id + 1))
                .font(UI.label(14, .semibold)).foregroundStyle(UI.muted)
            Text(level.title).font(UI.title(28))
            HStack(spacing: 6) {
                ForEach(0..<3) { index in
                    Image(systemName: "star.fill").font(.system(size: index == 1 ? 40 : 32, weight: .bold))
                        .foregroundStyle(index < stars ? UI.gold : UI.ink.opacity(0.1))
                }
            }
            HStack(spacing: 18) {
                Label(time, systemImage: "timer")
                Label(String(format: NSLocalizedString("%d 分", comment: "Score"), score), systemImage: "trophy.fill")
                if collected { Text(level.collectibleEmoji) }
            }
            .font(UI.label(16, .bold)).foregroundStyle(theme.accentDeep)
            Text("迷宫走珠 · 轻轻倾斜，开启一场小小冒险").font(UI.label(12, .medium)).foregroundStyle(UI.muted)
        }
        .padding(28)
        .frame(width: 360)
        .background(LinearGradient(colors: [theme.floorColor, .white], startPoint: .top, endPoint: .bottom))
        .foregroundStyle(UI.ink)
    }
}

// MARK: - Level picker

private struct LevelPicker: View {
    @ObservedObject var game: GameModel
    let dismiss: () -> Void
    @State private var randomDifficulty: RandomDifficulty = .medium
    @State private var randomTheme: MazeTheme = .candy

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("今天，去哪里探险？").font(UI.title(26))
                    Text(String(format: NSLocalizedString("已收集 %d / %d 颗星", comment: "Total stars"), totalStars, MazeLevel.all.count * 3))
                        .font(UI.label(14, .medium)).foregroundStyle(UI.muted)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 12)], spacing: 12) {
                    ForEach(MazeLevel.all) { level in
                        let unlocked = MazeLevel.isUnlocked(level, stars: savedStars)
                        Button { game.select(level); dismiss() } label: {
                            LevelCard(level: level, current: !game.level.isRandom && game.level.id == level.id, locked: !unlocked)
                        }
                        .buttonStyle(PressStyle())
                        .disabled(!unlocked)
                    }
                }
                randomSection
            }
            .padding(20)
        }
    }

    private var totalStars: Int { MazeLevel.all.map(savedStars).reduce(0, +) }

    private var randomSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "dice.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(randomTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("随机探险岛").font(UI.label(19, .bold))
                    Text("每次都是新迷宫，每张都有路可走！").font(UI.label(13, .medium)).foregroundStyle(UI.muted)
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MazeTheme.allCases, id: \.self) { item in
                        let selected = item == randomTheme
                        Button { randomTheme = item } label: {
                            Label(item.title, systemImage: item.symbol).font(UI.label(13, .semibold))
                                .foregroundStyle(selected ? Color.white : item.accentDeep)
                                .padding(.horizontal, 12).frame(height: 34)
                                .background(Capsule().fill(selected ? item.accent : item.accent.opacity(0.12)))
                        }
                        .buttonStyle(PressStyle())
                    }
                }
            }
            .animation(.snappy(duration: 0.2), value: randomTheme)
            Picker("随机难度", selection: $randomDifficulty) {
                ForEach(RandomDifficulty.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Button {
                game.newRandom(randomDifficulty, theme: randomTheme); dismiss()
            } label: {
                Label("生成新迷宫", systemImage: "sparkles").font(UI.label(16, .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 52)
                    .background(AccentFill(theme: randomTheme, cornerRadius: 18))
            }
            .buttonStyle(PressStyle())
            if game.level.isRandom {
                Text(String(format: NSLocalizedString("当前地图编号：%@\n「重来」保留地图，「生成新迷宫」更换地图。", comment: "Current random maze seed and instructions"), String(game.level.seed)))
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(UI.muted).textSelection(.enabled)
            }
        }
        .padding(18)
        .surface(cornerRadius: 24)
    }
}

private struct LevelCard: View {
    let level: MazeLevel
    let current: Bool
    var locked = false
    var body: some View {
        let theme = level.theme
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(LinearGradient(colors: [theme.floorColor, theme.frameColor.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                Image(level.artAsset).resizable().scaledToFit().padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).accessibilityHidden(true)
                Text(String(format: "%02d", level.id + 1)).font(UI.label(13, .heavy)).monospacedDigit()
                    .foregroundStyle(.white).padding(.horizontal, 8).frame(height: 24)
                    .background(Capsule().fill(theme.accentDeep)).padding(8)
            }
            .frame(height: 118)
            .saturation(locked ? 0 : 1).opacity(locked ? 0.55 : 1)
            .overlay {
                if locked {
                    VStack(spacing: 6) {
                        Image(systemName: "lock.fill").font(.system(size: 20, weight: .bold))
                            .frame(width: 40, height: 40).background(Circle().fill(.white.opacity(0.92)))
                        Text("上一关拿 1 颗星解锁").font(UI.label(11, .bold)).multilineTextAlignment(.center)
                            .lineLimit(2).minimumScaleFactor(0.8)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(.white.opacity(0.92)))
                    }
                    .foregroundStyle(UI.ink.opacity(0.75)).padding(.horizontal, 6)
                }
            }
            .overlay(alignment: .topTrailing) {
                if current {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(.white, theme.accent)
                        .padding(8)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(level.title).font(UI.label(15, .bold)).lineLimit(1).minimumScaleFactor(0.8)
                HStack {
                    Text(String(format: NSLocalizedString("%d × %d · %@", comment: "Maze dimensions and level subtitle"), level.columns, level.rows, level.subtitle))
                        .font(UI.label(11, .medium)).foregroundStyle(UI.muted).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    StarRow(count: savedStars(level), size: 11)
                }
            }
            .padding(.horizontal, 4)
        }
        .padding(8).padding(.bottom, 4)
        .surface(cornerRadius: 22)
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(current ? theme.accent : .clear, lineWidth: 2))
        .accessibilityElement(children: .combine)
        .accessibilityHint(locked ? Text("上一关拿 1 颗星解锁") : Text(""))
    }
}

// MARK: - Settings & guide

private struct SettingsForm: View {
    @ObservedObject var game: GameModel
    let openGuide: () -> Void
    var body: some View {
        Form {
            Section {
                Toggle(isOn: $game.musicEnabled) { Label("轻快钢琴曲", systemImage: "music.note") }
                Toggle(isOn: $game.soundEffects) { Label("柔和滚珠音效", systemImage: "speaker.wave.2.fill") }
                Toggle(isOn: $game.haptics) { Label("碰撞与过关震动", systemImage: "iphone.radiowaves.left.and.right") }
            } header: { Text("声音与触感") } footer: { Text("音乐与音效均为本项目原创合成，跟随设备静音设置。") }
            Section("滚珠手感") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("倾斜灵敏度")
                        Spacer()
                        Text(String(format: "%.1f×", game.sensitivity)).font(UI.label(16, .bold)).monospacedDigit().foregroundStyle(.tint)
                    }
                    Slider(value: $game.sensitivity, in: 0.5...2.5, step: 0.1) {
                        Text("倾斜灵敏度")
                    } minimumValueLabel: {
                        Image(systemName: "tortoise.fill").foregroundStyle(UI.muted)
                    } maximumValueLabel: {
                        Image(systemName: "hare.fill").foregroundStyle(UI.muted)
                    }
                }
                .padding(.vertical, 6)
                Button("恢复推荐灵敏度 · 1.6×") { game.sensitivity = 1.6 }.disabled(abs(game.sensitivity - 1.6) < 0.05)
            }
            Section {
                Button(action: openGuide) { Label("怎么玩？", systemImage: "questionmark.circle") }
            } footer: { Text("无广告、无账号。成绩和偏好只保存在本机。") }
        }
        .scrollContentBackground(.hidden)
    }
}

private struct GuideView: View {
    let theme: MazeTheme
    private let steps: [(String, LocalizedStringKey, LocalizedStringKey)] = [
        ("scope", "握好设备，点一下校准", "用舒服的姿势拿住手机或 iPad，再点底部「校准」，把当前角度设为水平。"),
        ("iphone.gen3.radiowaves.left.and.right", "向哪边倾斜，就往哪边滚", "慢慢倾斜，转弯时轻轻放平。模拟器或不方便倾斜时，也可以在迷宫上按住并拖动。"),
        ("star.fill", "把玻璃小球送到星星里", "碰到右下角星星周围的光圈就立即过关！「提示」可以短暂显示路线，不会扣分。"),
        ("gift.fill", "寻找主题收藏物", "收藏物只领取一次，加 300 分；通关得一星，找到收藏物得二星，再满足本关时间和碰墙目标得三星。贴墙滑行和轻碰不计数，用力撞墙每次扣 20 分，最多扣 400 分。提示不扣分。"),
        ("arrow.down.right", "跟着箭头认识小坡道", "箭头指向下坡：顺着箭头滚会加速，逆着箭头滚需要多倾斜一点。坡道没有挡路的台阶，可以自由通过。"),
        ("road.lanes", "穿过长长的地下隧道", "隧道有两三格长，里面没有岔路。小球被顶棚遮住时，白色小标记显示它的位置，滑到另一头就会出来。"),
        ("figure.jumprope", "认识小机关", "弹簧会把小球弹过一小段路，加速带让它冲得更快；泥地会变慢，冰面很滑，洋流会推着小球走。"),
        ("key.fill", "开关门与传送门", "红色栅栏挡住了路？先去找同色的钥匙开关滚过去，栅栏就会降下。紫色漩涡是传送门，滚进去会从前方的出口冒出来。"),
        ("sparkles", "每个世界都不一样", "动物小镇的栅栏会定时开合；糖果墙撞三下会碎，打开近路；森林里有小坑，掉进去回到最近的旗子；海底和太空有会吸住小球的漩涡；云朵城堡有逆风风扇和停留太久会塌的云桥。"),
        ("lock.open.fill", "一关一关解锁", "每关拿到至少 1 颗星，就能解锁下一关。随机探险岛随时都能玩。通关后可以点「分享成绩」把成绩卡发给朋友。"),
        ("map.fill", "每次都有新冒险", "点左上角选关。随机探险岛有六个主题、三档难度；「重来」会保留当前地图。横竖屏切换会保留小球位置。")
    ]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("小球球，出发！").font(UI.title(28)).padding(.bottom, 4)
                ForEach(steps.indices, id: \.self) { index in
                    let step = steps[index]
                    HStack(alignment: .top, spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(theme.accent.opacity(0.14)).frame(width: 40, height: 40)
                            Image(systemName: step.0).font(.system(size: 17, weight: .semibold)).foregroundStyle(theme.accentDeep)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text(step.1).font(UI.label(16, .bold))
                            Text(step.2).font(.system(size: 14)).foregroundStyle(UI.muted).lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .surface(cornerRadius: 18)
                }
            }
            .padding(20)
        }
    }
}

private enum AppSheet: String, Identifiable {
    case levels, settings, guide
    var id: String { rawValue }
    var title: String {
        switch self {
        case .levels: return String(localized: "玩具探险地图")
        case .settings: return String(localized: "小小设置")
        case .guide: return String(localized: "玩法指南")
        }
    }
}

// MARK: - Building blocks

private func savedStars(_ level: MazeLevel) -> Int { GameModel.savedStars(level) }

private struct StarRow: View {
    let count: Int
    let size: CGFloat
    var body: some View {
        HStack(spacing: 1) {
            ForEach(0..<3) { index in
                Image(systemName: "star.fill").font(.system(size: size, weight: .bold))
                    .foregroundStyle(index < count ? UI.gold : UI.ink.opacity(0.12))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(format: NSLocalizedString("获得 %d 颗星", comment: "Stars earned"), count))
    }
}

private struct ArtThumb: View {
    let asset: String
    let theme: MazeTheme
    let size: CGFloat
    var body: some View {
        Image(asset).resizable().scaledToFit().padding(size * 0.06)
            .frame(width: size, height: size)
            .background(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(theme.floorColor))
            .accessibilityHidden(true)
    }
}

/// Theme accent with a light top edge and a coloured drop shadow, like a moulded key.
private struct AccentFill: View {
    let theme: MazeTheme
    let cornerRadius: CGFloat
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        shape.fill(LinearGradient(colors: [theme.accent, theme.accentDeep], startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
            .shadow(color: theme.accentDeep.opacity(0.35), radius: 10, y: 6)
    }
}

private struct ThemeBackground: View {
    let theme: MazeTheme
    var body: some View {
        let palette = theme.palette
        ZStack {
            LinearGradient(colors: [Color(uiColor: palette.skyTop), Color(uiColor: palette.skyBottom)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [theme.accent.opacity(0.10), .clear], center: .topTrailing, startRadius: 10, endRadius: 420)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.4), value: theme)
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .brightness(configuration.isPressed ? -0.02 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

private extension View {
    func surface(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return background(shape.fill(UI.card))
            .overlay(shape.strokeBorder(UI.hairline, lineWidth: 1))
            .shadow(color: UI.shadow, radius: 14, y: 6)
    }
}

private struct MazeSurface: UIViewRepresentable {
    let scene: MazeScene
    let landscape: Bool
    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        // Follow the display: 120 Hz on ProMotion devices, 60 Hz elsewhere.
        view.preferredFramesPerSecond = 120
        view.ignoresSiblingOrder = true
        view.allowsTransparency = true
        view.backgroundColor = .clear
        scene.setLandscape(landscape)
        view.presentScene(scene)
        return view
    }
    func updateUIView(_ view: SKView, context: Context) { scene.setLandscape(landscape) }
}
