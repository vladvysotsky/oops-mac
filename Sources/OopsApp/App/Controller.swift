import AppKit
import Combine
import Foundation
import OopsCore

/// The coordinator. It installs the tap, keeps the settings, matches the
/// shortcuts, drives the engine and applies the result.
///
/// **What runs where matters.** The tap callback runs on the input thread and
/// may only decide "swallow or pass"; everything it starts is handed to the main
/// queue. Nothing here ever waits for the input thread from the main thread, and
/// nothing waits for the main thread from the input thread.
final class Controller: ObservableObject {

    static let shared = Controller()

    // What the interface watches.
    @Published private(set) var isEnabled = true
    @Published private(set) var pausedUntil: Date?
    @Published private(set) var hasAccessibility = false
    @Published private(set) var isRecording = false
    @Published private(set) var transcript = ""
    @Published private(set) var availableUpdate: UpdateChecker.Release?
    @Published private(set) var probeText = ""
    @Published var settings = AppSettings()

    private let sender = Sender()
    private lazy var selection = SelectionReader(sender: sender)
    private lazy var surface = SystemSurface(sender: sender, selection: selection,
                                             inputSources: inputSources, tracker: tracker)
    private lazy var engine = Engine(surface: surface)

    private let inputSources = InputSources()
    private let tracker = LayoutTracker()
    private let monitor = KeyboardMonitor()
    private var tap: EventTap?
    private var watchdog: Timer?
    private var updateTimer: Timer?
    private var pauseTimer: Timer?
    private var mouseMonitor: Any?
    private var layoutSignature = ""

    private lazy var dictation = Dictation(controller: self, sender: sender)
    private lazy var translator = Translator()

    private init() {}

    // MARK: - Starting up

    func start() {
        let loaded = AppSettings.load()
        settings = loaded.settings
        L10n.configure(language: settings.language,
                       systemLanguage: Locale.preferredLanguages.first ?? "en")
        Log.isEnabled = settings.verboseLog
        Log.write("starting oops \(AppInfo.version)")

        if let error = loaded.error {
            Notice.warn(title: L10n.t("settings.title"), body: L10n.t(error))
        }

        applySettings()
        hasAccessibility = Permissions.hasAccessibility

        monitor.delegate = self
        installTap()
        observeTheRestOfTheSystem()
        startWatchdog()
        scheduleUpdateCheck()
        warnAboutRivals()

        LayoutConverter.onSkippedWords = { count in
            Log.write("words left alone as already plausible: \(count)")
        }
    }

    /// Everything the settings touch, in one place, so that a change applies on
    /// the spot rather than at the next launch.
    func applySettings() {
        var pair = LayoutPair.builtIn
        let installed = inputSources.installed()
        layoutSignature = inputSources.signature()
        if let chosen = LayoutPair.choose(installed: installed,
                                          firstId: settings.layoutFirst,
                                          secondId: settings.layoutSecond) {
            pair = chosen
        }

        engine.apply(settings: settings, pair: pair)
        monitor.apply(settings: settings)
        sender.characterByCharacter = settings.charByCharTyping

        // The language and the appearance apply on the spot. SwiftUI asks for
        // every string again when the settings change, so a window already on
        // screen switches language with them — on Windows the texts live inside
        // already-created controls and the window has to be rebuilt by hand.
        L10n.configure(language: settings.language,
                       systemLanguage: Locale.preferredLanguages.first ?? "en")
        switch settings.theme {
        case "light": NSApp?.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp?.appearance = NSAppearance(named: .darkAqua)
        default: NSApp?.appearance = nil
        }
        Log.isEnabled = settings.verboseLog
        TextReplacer.timeoutMessage = L10n.t("replace.err.timeout")
        isEnabled = settings.enabled
        // Both switches feed the same flag: a program told to be off must be off
        // from the first keystroke after it was loaded, not from the next launch.
        monitor.paused = !settings.enabled || pausedUntil != nil
    }

    /// Layouts are added and removed without the program being restarted, so the
    /// pair is rebuilt whenever the installed set has changed. Checked before a
    /// conversion rather than on a timer: it costs a list walk, and only then.
    private func refreshPairIfNeeded() {
        // The cheap check first: the list of ids, with no key maps built.
        let signature = inputSources.signature()
        guard signature != layoutSignature else { return }
        layoutSignature = signature
        let installed = inputSources.installed()
        if let pair = LayoutPair.choose(installed: installed,
                                        firstId: settings.layoutFirst,
                                        secondId: settings.layoutSecond) {
            LayoutConverter.pair = pair
            engine.apply(settings: settings, pair: pair)
        }
        Log.write("input sources changed, pair rebuilt")
    }

    func save() {
        settings.sanitize()
        if let error = settings.save() {
            Notice.error(title: L10n.t("settings.title"), body: L10n.t("settings.err.save", error))
        }
        applySettings()
    }

    // MARK: - The tap

    private func installTap() {
        let tap = EventTap(
            handler: { [weak self] event, type in
                self?.monitor.handle(event: event, type: type) ?? .pass
            },
            onDisabled: { [weak self] in
                Log.write("the system disabled the tap, switching it back on")
                DispatchQueue.main.async { self?.hasAccessibility = Permissions.hasAccessibility }
            }
        )
        self.tap = tap

        if !tap.install() {
            hasAccessibility = false
            Log.write("the tap could not be installed — no Accessibility permission")
            return
        }
        Log.write("the tap is installed")
    }

    /// The things that end a scope and clear the ribbon, and that no keyboard tap
    /// can see: a click somewhere else, another application coming forward, the
    /// layout switched by hand.
    private func observeTheRestOfTheSystem() {
        mouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        ) { [weak self] _ in
            self?.engine.resetAll()
        }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.engine.resetAll()
            self?.tracker.reset()
        }

        tracker.onManualSwitch = { [weak self] in
            // Typing continues in another layout now; a ribbon that mixes the
            // two describes nothing on screen.
            self?.engine.resetAll()
            Log.write("the layout was switched by hand, the ribbon is cleared")
        }
        tracker.start()
    }

    /// Every 20 seconds, the two things that silently stop the program.
    ///
    /// The tap can be disabled with no event to say so — while the program is
    /// stopped in a debugger, for instance. And a modifier whose key-up never
    /// arrived is considered held forever, after which no chord matches at all.
    private func startWatchdog() {
        watchdog = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            guard let self else { return }
            if self.tap?.reviveIfNeeded() == true {
                Log.write("the tap was disabled and has been switched back on")
            }
            self.monitor.dropStuckKeys()
            let trusted = Permissions.hasAccessibility
            if trusted != self.hasAccessibility { self.hasAccessibility = trusted }
            if trusted && self.tap?.isInstalled != true {
                // Permission arrived after startup — install it now rather than
                // asking for a restart.
                self.installTap()
            }
        }
    }

    /// Taking everything down in order, on the way out.
    ///
    /// The Windows version learned this the hard way: quitting the wrong way
    /// left the process alive holding its libraries, and an installer stuck on a
    /// locked file. Here the order matters for one reason — the tap lives on
    /// another thread, and that thread has to be let go before the process does.
    func shutdown() {
        dictation.stop(discard: true)
        watchdog?.invalidate()
        updateTimer?.invalidate()
        pauseTimer?.invalidate()
        if let mouseMonitor { NSEvent.removeMonitor(mouseMonitor) }
        mouseMonitor = nil
        tracker.stop()
        tap?.uninstall()
        tap = nil
        Log.write("stopped")
    }

    // MARK: - Enabled, paused

    func setEnabled(_ enabled: Bool) {
        settings.enabled = enabled
        isEnabled = enabled
        monitor.paused = !enabled || pausedUntil != nil
        save()
    }

    /// Pause is held here and never in the settings: a program switched off with
    /// a checkbox gets forgotten and then taken for broken, while a pause simply
    /// ends. After a restart the program works.
    func pause(minutes: Int) {
        let until = Date().addingTimeInterval(TimeInterval(minutes * 60))
        pausedUntil = until
        monitor.paused = true
        // A pause stops a running dictation: the voice chord is not heard while
        // paused, so nothing else could stop it.
        dictation.stop(discard: true)

        pauseTimer?.invalidate()
        pauseTimer = Timer.scheduledTimer(withTimeInterval: TimeInterval(minutes * 60),
                                          repeats: false) { [weak self] _ in
            self?.resume()
        }
        Log.write("paused for \(minutes) minutes")
    }

    func resume() {
        pauseTimer?.invalidate()
        pauseTimer = nil
        pausedUntil = nil
        monitor.paused = !settings.enabled
        Log.write("resumed")
    }

    // MARK: - Hotkey probing (the settings card)

    func setProbing(_ probing: Bool) {
        monitor.probing = probing
        if !probing { probeText = "" }
    }

    /// While a shortcut is being recorded, the hotkeys are off and the ribbon
    /// stays on: the layout gets mixed up in those fields like anywhere else.
    func setRecordingShortcut(_ recording: Bool) {
        monitor.hotkeysSuspended = recording
    }

    // MARK: - Updates and neighbours

    private func scheduleUpdateCheck() {
        checkForUpdatesIfDue()
        updateTimer = Timer.scheduledTimer(withTimeInterval: 60 * 60, repeats: true) { [weak self] _ in
            self?.checkForUpdatesIfDue()
        }
    }

    private func checkForUpdatesIfDue() {
        guard UpdateChecker.isDue(settings) else { return }
        checkForUpdates(announce: false)
    }

    /// A background check that finds a new version must NOT open a window: it
    /// would pop up mid-typing and take focus from the very field being typed
    /// into. It only turns the menu item into "Install update X", which survives
    /// a notification nobody saw.
    func checkForUpdates(announce: Bool) {
        settings.lastUpdateCheck = Date()
        UpdateChecker.check { [weak self] result in
            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let release):
                    self.availableUpdate = release
                    if announce {
                        if let release {
                            Notice.info(title: L10n.t("update.available", release.version),
                                        body: L10n.t("update.hint"),
                                        action: (L10n.t("update.open"), { NSWorkspace.shared.open(release.pageURL) }))
                        } else {
                            Notice.info(title: L10n.t("update.none"), body: "")
                        }
                    }
                case .failure(let failure):
                    if announce {
                        Notice.warn(title: L10n.t("menu.update"),
                                    body: L10n.t("update.failed", String(describing: failure)))
                    }
                }
            }
        }
    }

    private func warnAboutRivals() {
        // Off the main thread a moment after start: it walks the list of running
        // applications, and nothing about it is urgent.
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self else { return }
            let rivals = RivalSwitchers.unwarned(self.settings)
            guard let rival = rivals.first else { return }
            DispatchQueue.main.async {
                Notice.warn(title: L10n.t("rival.title"),
                            body: L10n.t("rival.body", rival.name) + "\n\n" + L10n.t("rival.hint"))
                self.settings.rivalsWarned.append(rival.name)
                self.save()
            }
        }
    }

    // MARK: - Actions

    private func report(_ outcome: Outcome) {
        switch outcome {
        case .edited(let erased, _):
            Log.write("the scope was rewritten, \(erased) characters erased")
        case .replacedSelection:
            Log.write("the selection was replaced")
        case .nothing:
            Log.write("nothing to do")
        case .refused(let key):
            Log.write("refused: \(key)")
            if key == "selection.empty" || key == "selection.readFailed" {
                // Said out loud: silence here is indistinguishable from a broken
                // program, which is the complaint this exists to answer.
                HUD.shared.flash(L10n.t(key))
            }
        }
    }

    private func translateSelection() {
        guard settings.translationEnabled else {
            HUD.shared.flash(L10n.t("translate.disabled"))
            return
        }
        guard let text = selection.read(), !text.isEmpty else {
            HUD.shared.flash(L10n.t("translate.noSelection"))
            return
        }
        guard text.count <= Engine.maxSelectionLength else {
            Notice.warn(title: L10n.t("hotkey.translate"),
                        body: L10n.t("selection.tooLong", text.count, Engine.maxSelectionLength))
            return
        }

        // Translation has NO expanding scope: it does not preserve length and is
        // not reversible, so a second press would translate the translation.
        engine.resetAll()
        translator.translate(text, settings: settings) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let translated):
                guard translated != text else { return }
                self.sender.waitForModifiersReleased()
                self.selection.replace(with: translated)
                self.engine.resetAll()
            case .failure(let message):
                Notice.warn(title: L10n.t("hotkey.translate"), body: message)
            }
        }
    }

    private func openReplace() {
        // The dialog takes focus, so the selection is read BEFORE it is shown and
        // the application it belongs to is remembered.
        let text = selection.read() ?? ""
        guard !text.isEmpty else {
            HUD.shared.flash(L10n.t("translate.noSelection"))
            return
        }
        guard text.count <= Engine.maxSelectionLength else {
            Notice.warn(title: L10n.t("replace.title"),
                        body: L10n.t("selection.tooLong", text.count, Engine.maxSelectionLength))
            return
        }
        surface.rememberFocus()
        Windows.shared.openReplace(selection: text) { [weak self] replaced in
            guard let self else { return }
            self.surface.typeIntoRememberedApplication(replaced)
            self.engine.resetAll()
        }
    }

    private func openSnippetPicker() {
        surface.rememberFocus()
        Windows.shared.openSnippetPicker(settings: settings) { [weak self] text in
            guard let self else { return }
            self.surface.typeIntoRememberedApplication(text)
            self.engine.resetAll()
        }
    }

    // MARK: - Dictation, called from the Dictation object

    func dictationStateChanged(recording: Bool, transcript: String) {
        self.isRecording = recording
        self.transcript = transcript
    }

    func resetRibbon() {
        engine.resetAll()
    }
}

// MARK: - The input thread talks to the controller here

extension Controller: KeyboardMonitorDelegate {

    func hotkeyPressed(_ action: HotkeyAction) {
        // The moment of the press is what the scope is timed by, and it is taken
        // HERE — not after waiting for modifiers and typing character by
        // character, or our own delay would eat the expansion window.
        let now = Date()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            switch action {
            case .layout:
                self.refreshPairIfNeeded()
                self.sender.waitForModifiersReleased()
                self.report(self.engine.fixLayout(now: now))
            case .letterCase:
                self.sender.waitForModifiersReleased()
                self.report(self.engine.switchCase(now: now))
            case .translate:
                self.translateSelection()
            case .voice:
                self.dictation.hotkeyPressed(pushToTalk: self.settings.voicePushToTalk)
            case .replace:
                self.openReplace()
            case .snippets:
                self.openSnippetPicker()
            }
        }
    }

    func hotkeyReleased(_ action: HotkeyAction) {
        guard action == .voice else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.dictation.hotkeyReleased(pushToTalk: self.settings.voicePushToTalk)
        }
    }

    func keyTyped(_ character: Character) {
        engine.buffer.append(character)
    }

    func keyBackspace() {
        engine.buffer.backspace()
        engine.scope.resetSession()
    }

    func keyReset() {
        engine.resetAll()
    }

    func spaceConsumedBySnippet() -> Bool {
        // Runs on the input thread: it only reads a locked buffer and a map, and
        // the rewrite itself is handed to the main queue.
        guard let expansion = engine.snippetOnSpace() else { return false }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.sender.waitForModifiersReleased()
            self.engine.expand(snippet: expansion)
        }
        return true
    }

    func probe(keyCode: UInt16, modifiers: String, matched: HotkeyAction?) {
        let text = matched.map { L10n.t("settings.probe.match", L10n.t($0.titleKey)) }
            ?? L10n.t("settings.probe.noMatch")
        let line = "\(modifiers) \(KeyCode.name(keyCode)) — \(text)"
        DispatchQueue.main.async { [weak self] in
            self?.probeText = line
        }
    }
}

/// `TextSurface` as the system provides it.
final class SystemSurface: TextSurface {

    private let sender: Sender
    private let selection: SelectionReader
    private let inputSources: InputSources
    private let tracker: LayoutTracker
    private let focus = FocusKeeper()

    init(sender: Sender, selection: SelectionReader, inputSources: InputSources, tracker: LayoutTracker) {
        self.sender = sender
        self.selection = selection
        self.inputSources = inputSources
        self.tracker = tracker
    }

    func selectedText() -> String? {
        selection.read()
    }

    func replaceSelection(with text: String) -> Bool {
        selection.replace(with: text)
    }

    func erase(_ count: Int) -> Bool {
        sender.backspaces(count)
    }

    func type(_ text: String) -> Bool {
        sender.type(text)
    }

    func switchInputSource(to layout: KeyboardLayout) {
        inputSources.select(layout, tracker: tracker)
    }

    func notify(_ key: String, _ arguments: [String]) {
        let message = L10n.t(key, arguments: arguments)
        Notice.warn(title: L10n.t("menu.settings"), body: message)
    }

    /// Remembers which application the text belongs to before one of our windows
    /// takes focus.
    func rememberFocus() {
        focus.remember()
    }

    /// Brings that application back and types into it. Without the pause the
    /// first characters go to the still-closing window of ours and vanish.
    func typeIntoRememberedApplication(_ text: String) {
        guard !text.isEmpty else { return }
        if focus.restore() {
            sender.waitForModifiersReleased()
            _ = sender.type(text)
        }
    }
}

extension Controller {
    /// The input sources installed right now, for the pair picker in the settings.
    func installedLayouts() -> [KeyboardLayout] {
        inputSources.installed()
    }

    /// Dictation's state, for the settings window.
    var dictationRefusalKey: String? { WhisperRecognizer.shared.refusalKey }
}
