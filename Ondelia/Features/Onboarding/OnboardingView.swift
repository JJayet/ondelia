import LibraryModels
import SwiftUI

/// The first launch: a welcome, the listener's colour, then their books, over a sea that answers
/// each step. Everything else is set as most people want it, and tips point out the rest where it
/// is needed (`AppTips`).
struct OnboardingView: View {
    static let completedKey = "onboarding.completed"

    /// UI tests and screenshots start on the library, never on this.
    static var suppressed: Bool {
        ProcessInfo.processInfo.arguments.contains("--uitesting")
    }

    static var appName: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Ondelia"
    }

    /// Given the audiobook to start with, or nil to show the Library.
    let onFinish: (AudiobookModel?) -> Void

    enum Step { case welcome, look, books, arrived, server }

    private let manager = AudiobookManager.shared
    private let catalog = AudiobookShelfCatalog.shared
    @State private var step = Step.welcome
    @State private var isDiving = false
    @State private var appIcon = AppIcon.current
    @State private var expandedSource: OnboardingBooksStep.Source?
    @State private var address = ""
    @State private var showingImporter = false
    @State private var showingSignIn = false
    @State private var isDropTargeted = false
    /// How many imports there were before this was shown: "Show Welcome Screen" opens it later too.
    @State private var formerImports = AudiobookManager.shared.importedIDs.count
    /// The middle of the left half when a fold divides the window, nil otherwise.
    @State private var bookCenter: CGFloat?
    @FocusState private var isAddressFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ZStack(alignment: .topLeading) {
            OnboardingScene(pose: pose, covers: covers, bookCenter: bookCenter, isPaused: isBusyElsewhere)

            // iPhone Duo: the book on the left, the words and buttons under the right thumb.
            FoldSplit(showsMiniPlayer: false) {
                Color.clear
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { bookCenter = $0 }
                    .onDisappear { bookCenter = nil }
            } secondary: {
                column
            } fallback: {
                column
            }
            .opacity(isDiving ? 0 : 1)
            .animation(.easeOut(duration: 0.3), value: isDiving)

            if step != .welcome, !isDiving { backButton }
        }
        .accessibilityAddTraits(.isModal)
        // The whole window, not only the area that says so: nobody aims a drop to the pixel.
        .onDrop(of: takesDrops ? DroppedFiles.types : [], isTargeted: $isDropTargeted) { providers in
            DroppedFiles.importAll(providers, into: manager)
            return true
        }
        .onChange(of: manager.importedIDs.count) {
            if step == .books, !arrivedBooks.isEmpty { go(to: .arrived) }
        }
        .sheet(isPresented: $showingImporter) {
            DocumentPickerView { urls in
                showingImporter = false
                guard !urls.isEmpty else { return }
                manager.handleImportRequest(urls: urls)
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showingSignIn) { signIn }
        .modifier(OnboardingImportAlert())
    }

    // MARK: - Steps

    /// At the server's form, or in a sheet: drawing the sea behind would only slow the keyboard down.
    private var isBusyElsewhere: Bool {
        step == .books && (expandedSource == .server || showingSignIn || showingImporter)
    }

    /// On a Mac, once it asks where the books are. An iPad's are picked in Files.
    private var takesDrops: Bool { Platform.isMac && step == .books && !manager.isImporting }

    private var pose: SeaPose {
        if isDiving { return .diving }
        return switch step {
        case .welcome: .open
        case .look: .choosing
        case .books: .finding
        case .arrived, .server: .arrived
        }
    }

    /// The words and buttons, from the bottom of the screen up. Larger text scrolls.
    private var column: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .background { ground }
                    .padding(.horizontal, 24)
                    .padding(.top, 64)
                    .padding(.bottom, step == .welcome || step == .look || coversTheBook ? 12 : 0)
                    // A narrow column in the middle of an iPad or a Mac.
                    .frame(maxWidth: 460)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .bottom)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
    }

    /// The words reach the book when the keyboard pushes them up, or at the largest text sizes.
    private var coversTheBook: Bool { isAddressFocused || dynamicTypeSize >= .accessibility3 }

    private var ground: some View {
        RoundedRectangle(cornerRadius: 28)
            .fill(Color.page.opacity(0.94))
            .padding(.horizontal, -16)
            .padding(.vertical, -12)
            .opacity(coversTheBook ? 1 : 0)
            .animation(.easeOut(duration: 0.25), value: coversTheBook)
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome:
            OnboardingWelcomeStep { go(to: .look) }
        case .look:
            OnboardingLookStep(appIcon: $appIcon) {
                appIcon.apply()
                // Books sent from a Mac may be what opened the app.
                go(to: arrivedBooks.isEmpty ? .books : .arrived)
            }
        case .books:
            OnboardingBooksStep(
                expanded: $expandedSource,
                address: $address,
                isAddressFocused: $isAddressFocused,
                isDropTargeted: isDropTargeted,
                onPickFiles: { showingImporter = true },
                onConnect: { showingSignIn = true },
                onLater: { onFinish(nil) }
            )
            .animation(.easeOut(duration: 0.25), value: manager.isImporting)
        case .arrived:
            OnboardingArrivedStep(books: arrivedBooks, onListen: listen) { onFinish(nil) }
        case .server:
            OnboardingServerStep(bookCount: catalog.items.count) { onFinish(nil) }
        }
    }

    private func go(to next: Step) { step = next }

    private var backButton: some View {
        Button {
            withHapticFeedback {
                go(to: step == .look ? .welcome : step == .books ? .look : .books)
            }
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.ink)
                .frame(width: 44, height: 44)
                .background(Color.quietFill, in: .circle)
                .background(coversTheBook ? Color.page : .clear, in: .circle)
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(NSLocalizedString("Back", comment: "Onboarding: previous step button"))
        .padding(.leading, 14)
    }

    // MARK: - Their books

    /// Those imported since this was shown, the first one first, however they came.
    private var arrivedBooks: [AudiobookModel] {
        var seen = Set<UUID>()
        let ids = manager.importedIDs.dropFirst(formerImports).filter { seen.insert($0).inserted }
        return ids.compactMap { id in manager.audiobooks.first { $0.id == id } }
    }

    private var covers: [OnboardingCover] {
        switch step {
        case .welcome, .look, .books: []
        case .arrived: arrivedBooks.prefix(3).map(OnboardingCover.book)
        case .server: catalog.sorted.byDateAdded.prefix(3).map { .server(item: $0.id, title: $0.title) }
        }
    }

    /// The water closes over the screen, then the player opens.
    private func listen() {
        guard let first = arrivedBooks.first, !isDiving else { return }
        guard !reduceMotion else { return onFinish(first) }
        isDiving = true
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            onFinish(first)
        }
    }

    // MARK: - Their server

    private var signIn: some View {
        NavigationStack {
            List {
                AudiobookShelfSignInSections(address: address) {
                    // They said this is where their books are: the Library shows them.
                    UserDefaults.standard.set(true, forKey: AudiobookShelfCatalog.enabledKey)
                    showingSignIn = false
                    go(to: .server)
                    Task { await catalog.refresh() }
                }
                .cardRows()
            }
            .navigationTitle("AudiobookShelf")
            .navigationBarTitleDisplayMode(.inline)
            .onPageBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { showingSignIn = false }
                }
            }
        }
        .presentationBackground(Color.sheet)
    }
}

/// What an import has to ask or say, while this covers the Library that usually does.
private struct OnboardingImportAlert: ViewModifier {
    private let manager = AudiobookManager.shared
    @State private var alert: LibraryView.ActiveAlert?

    func body(content: Content) -> some View {
        content
            .onChange(of: manager.mergePrompt?.id, initial: true) { update() }
            .onChange(of: manager.importErrorMessage, initial: true) { update() }
            .alert(
                alert?.title ?? "",
                isPresented: Binding(get: { alert != nil }, set: { if !$0 { dismiss() } }),
                presenting: alert
            ) { alert in
                if case .merge(let prompt) = alert {
                    MergeAnswers(prompt: prompt)
                } else {
                    Button(NSLocalizedString("OK", comment: "Dismiss alert button"), role: .cancel) {}
                }
            } message: { alert in
                switch alert {
                case .merge(let prompt): Text(prompt.message)
                case .importFailed(let message): Text(message)
                default: EmptyView()
                }
            }
    }

    /// The question first: the import waits for its answer.
    private func update() {
        if let prompt = manager.mergePrompt {
            alert = .merge(prompt)
        } else if let message = manager.importErrorMessage {
            alert = .importFailed(message)
        } else {
            alert = nil
        }
    }

    private func dismiss() {
        switch alert {
        case .merge(let prompt): prompt.respond(false)
        case .importFailed: manager.importErrorMessage = nil
        default: break
        }
        update()
    }
}

#Preview("Onboarding") {
    OnboardingView { _ in }
}
