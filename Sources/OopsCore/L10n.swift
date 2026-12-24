import Foundation

/// The interface strings, in Russian and English.
///
/// They live in Swift rather than in a resource bundle on purpose: an executable
/// built by SwiftPM has no bundle of its own until it is assembled into an
/// `.app`, and a missing `.lproj` shows up as an interface full of key names.
/// Here a forgotten string cannot go missing — `L10nTests` fails when the two
/// tables disagree about their keys or their placeholders.
///
/// **Add new strings only through `L10n.t` — and into both tables at once.**
/// An unknown key is returned as it is: visible on screen, but it does not bring
/// the window down.
public enum L10n {

    public static let auto = "auto"

    private static let state = L10nState()

    /// "auto", "ru" or "en". With "auto" the system language decides, and the
    /// value is fixed once at startup — a language that changes under a window
    /// already on screen is worse than one that waits for a restart.
    public static func configure(language: String, systemLanguage: String) {
        let resolved: String
        if language == "ru" || language == "en" {
            resolved = language
        } else {
            resolved = systemLanguage.hasPrefix("ru") ? "ru" : "en"
        }
        state.language = resolved
    }

    public static var language: String { state.language }

    public static func t(_ key: String) -> String {
        let table = state.language == "ru" ? russian : english
        if let text = table[key] { return text }
        // A gap in English falls back to Russian, which is where the strings are
        // written first.
        if let text = russian[key] { return text }
        return key
    }

    /// The same, with `{0}`, `{1}`… replaced.
    public static func t(_ key: String, _ arguments: CustomStringConvertible...) -> String {
        t(key, arguments: arguments)
    }

    /// The same, for a caller that already holds the arguments in an array.
    public static func t(_ key: String, arguments: [CustomStringConvertible]) -> String {
        var text = t(key)
        for (index, argument) in arguments.enumerated() {
            text = text.replacingOccurrences(of: "{\(index)}", with: argument.description)
        }
        return text
    }

    public static var keysRussian: Set<String> { Set(russian.keys) }
    public static var keysEnglish: Set<String> { Set(english.keys) }
    public static func text(_ key: String, in language: String) -> String? {
        (language == "ru" ? russian : english)[key]
    }

    static let russian: [String: String] = [
        "common.ok": "ОК",
        "common.cancel": "Отмена",
        "common.save": "Сохранить",
        "common.done": "Готово",
        "common.next": "Дальше",
        "common.back": "Назад",
        "common.close": "Закрыть",
        "common.copy": "Скопировать",
        "common.beta": "бета",
        "common.open": "Открыть",
        "common.notNow": "Не сейчас",

        "menu.state.on": "Работает",
        "menu.state.off": "Выключено",
        "menu.state.paused": "Пауза до {0}",
        "menu.enabled": "Включено",
        "menu.pause": "Приостановить",
        "menu.pause.15": "На 15 минут",
        "menu.pause.60": "На час",
        "menu.pause.180": "На 3 часа",
        "menu.resume": "Возобновить",
        "menu.settings": "Настройки…",
        "menu.snippets": "Сниппеты…",
        "menu.news": "Что нового",
        "menu.about": "О программе",
        "menu.feedback": "Сообщить о проблеме…",
        "menu.update": "Проверить обновления",
        "menu.update.install": "Установить обновление {0}",
        "menu.quit": "Выход",
        "menu.recording": "Идёт запись",

        "settings.title": "Настройки oops",
        "settings.tab.general": "Общее",
        "settings.tab.hotkeys": "Сочетания",
        "settings.tab.behaviour": "Поведение",
        "settings.language": "Язык интерфейса",
        "settings.language.auto": "Как в системе",
        "settings.theme": "Оформление",
        "settings.theme.auto": "Как в системе",
        "settings.theme.light": "Светлое",
        "settings.theme.dark": "Тёмное",
        "settings.launchAtLogin": "Запускать при входе в систему",
        "settings.launchAtLogin.hint": "Программа живёт в строке меню и ничего не делает, пока не нажать сочетание.",
        "settings.idleTimeout": "Забывать набранное через",
        "settings.idleTimeout.hint": "Лента набранного живёт только в памяти и очищается сама.",
        "settings.expandWindow": "Окно расширения области",
        "settings.expandWindow.hint": "Сколько секунд следующее нажатие продолжает ту же область. Если после правки ничего не набрано, нажатие продолжает её в любом случае.",
        "settings.charByChar": "Печатать по одному символу",
        "settings.charByChar.hint": "Медленнее, но надёжнее в приложениях, которые теряют быстрый ввод.",
        "settings.verboseLog": "Подробный журнал",
        "settings.verboseLog.hint": "Набранный текст в журнал не попадает никогда — только коды клавиш.",
        "settings.smartWords": "Не трогать слова, похожие на настоящие",
        "settings.smartWords.hint": "«password» не станет «зфыыцщкв». Выключите, если сочетание молчит там, где не должно.",
        "settings.autoUpdate": "Проверять обновления",
        "settings.layoutPair": "Пара раскладок",
        "settings.layoutPair.hint": "Между этими двумя раскладками программа и переводит текст. Третью выбрать нельзя: у слова, набранного латиницей, стало бы два варианта — и это ровно то угадывание, от которого программа отказалась.",
        "settings.layoutPair.same": "Выберите две разные раскладки.",
        "settings.layoutPair.one": "В системе одна раскладка — переводить не между чем. Добавьте вторую в «Клавиатура → Источники ввода».",
        "settings.translation": "Перевод выделенного",
        "settings.translation.hint": "Переводит выделенный текст на месте, целиком на устройстве. Требует macOS 15.",
        "settings.voice": "Голосовой ввод",
        "settings.voice.pushToTalk": "Зажать и говорить",
        "settings.voice.pushToTalk.hint": "Отпустили — распознали и напечатали. Выключите, чтобы сочетание включало и выключало запись.",
        "settings.voice.liveText": "Печатать по ходу речи",
        "settings.voice.max": "Предел длины записи",
        "settings.probe": "ПРОБА",
        "settings.probe.hint": "Нажмите сочетание — здесь видно, что именно дошло до программы и совпало ли оно.",
        "settings.probe.waiting": "ждём нажатия…",
        "settings.probe.match": "совпало: {0}",
        "settings.probe.noMatch": "не совпало ни с одним сочетанием",
        "settings.seconds": "{0} с",
        "settings.minutes": "{0} мин",

        "hotkey.layout": "Исправить раскладку",
        "hotkey.layout.hint": "Первое нажатие — последнее слово, второе — весь набранный текст.",
        "hotkey.case": "Сменить регистр",
        "hotkey.case.hint": "Есть заглавные — всё в строчные, иначе всё в заглавные.",
        "hotkey.translate": "Перевести выделенное",
        "hotkey.case.translate.hint": "Перевод не расширяется областью: он не обратим.",
        "hotkey.voice": "Голосовой ввод",
        "hotkey.voice.hint": "Зажать, сказать, отпустить.",
        "hotkey.replace": "Замена в выделенном",
        "hotkey.snippets": "Список сниппетов",
        "hotkey.change": "Изменить…",
        "hotkey.recording": "Нажмите сочетание…",
        "hotkey.err.empty": "Пустое сочетание сработать не может.",
        "hotkey.err.oneModifier": "Один модификатор — слишком мало: сочетание срабатывало бы на каждое нажатие этой клавиши.",
        "hotkey.err.inputSourceSwitch": "Это сочетание система забирает себе под смену источника ввода — до программы оно не дойдёт.",
        "hotkey.err.systemShortcut": "Это системное сочетание macOS, до программы оно не дойдёт.",
        "hotkey.clash.title": "Сочетания совпадают",
        "hotkey.clash.body": "Два действия на одном сочетании — второе молчит без единого признака. Выберите разные.",

        "welcome.title": "Добро пожаловать в oops",
        "welcome.subtitle": "Правит раскладку и регистр текста, который вы только что набрали. Работает во всех приложениях macOS.",
        "welcome.section.how": "КАК ЭТО РАБОТАЕТ",
        "welcome.how.p1": "Программа не угадывает, где вы сбились с раскладки — границу задаёте вы количеством нажатий сочетания:",
        "welcome.example.typed": "набрали:        ghjdthrf njuj rfr 'nj hf,jnftn",
        "welcome.example.first": "1-е нажатие:    ghjdthrf njuj rfr 'nj работает",
        "welcome.example.second": "2-е нажатие:    проверка того как это работает",
        "welcome.how.p2": "Первое нажатие правит последнее слово, второе — весь набранный текст. Если после правки вы ничего не набрали, второе нажатие продолжает ту же область, сколько бы времени ни прошло.",
        "welcome.how.selection": "Если текст выделен, сочетание преобразует всё выделение целиком.",
        "welcome.how.clipboard": "Исправленный текст печатается эмуляцией клавиатуры и в буфер обмена не попадает.",
        "welcome.section.access": "ДОСТУП К КЛАВИАТУРЕ",
        "welcome.access.body": "Без разрешения «Универсальный доступ» программа не получает ни одного нажатия и выглядит сломанной. Это единственное, что нужно настроить руками.",
        "welcome.access.open": "Открыть настройки доступа",
        "welcome.access.granted": "Доступ есть — всё готово.",
        "welcome.access.missing": "Доступа пока нет.",
        "welcome.access.restart": "После выдачи доступа macOS требует перезапустить программу.",
        "welcome.section.hotkeys": "СОЧЕТАНИЯ",
        "welcome.hotkeys.subtitle": "Сочетание может быть из одних модификаторов (⌃⌘), а может включать обычную клавишу. Всё меняется потом в настройках.",
        "welcome.section.startup": "ЗАПУСК",
        "welcome.note.menubar": "Программа живёт в строке меню. Нажатие на значок открывает меню, настройки — оттуда.",

        "permission.title": "Нет доступа к клавиатуре",
        "permission.body": "macOS не отдаёт программе нажатия клавиш, пока она не внесена в «Конфиденциальность и безопасность → Универсальный доступ».",
        "permission.hint": "Без этого ни одно сочетание не сработает.",
        "permission.open": "Открыть настройки",
        "permission.lost": "Доступ к клавиатуре отозван — сочетания не работают.",

        "selection.tooLong": "Выделено слишком много: {0} символов при пределе {1}. Сочетание правит фразу, а не документ.",
        "selection.empty": "Нечего исправлять: ни набранного текста, ни выделения.",
        "selection.readFailed": "Не удалось прочитать выделение в этом приложении.",

        "translate.unavailable": "Перевод требует macOS 15 или новее — на этой версии системы он недоступен.",
        "translate.disabled": "Перевод выключен в настройках.",
        "translate.downloading": "macOS скачивает языковой пакет…",
        "translate.failed": "Перевести не удалось: {0}",
        "translate.noSelection": "Выделите текст, который нужно перевести.",

        "voice.err.noModel": "Модель распознавания речи не установлена.",
        "voice.err.noEngine": "Движок распознавания не собран в этой сборке.",
        "voice.err.noMicrophone": "Нет доступа к микрофону.",
        "voice.listening": "Слушаю…",
        "voice.limit": "Предел длины записи достигнут.",
        "voice.model.download": "Скачать модель ({0})",
        "voice.model.remove": "Удалить модель",
        "voice.model.ready": "Модель установлена.",
        "voice.model.progress": "Скачано {0}%",

        "replace.title": "Замена в выделенном",
        "replace.find": "Найти",
        "replace.replace": "Заменить на",
        "replace.regex": "Регулярное выражение",
        "replace.caseSensitive": "Учитывать регистр",
        "replace.wholeWord": "Целые слова",
        "replace.preview": "Предпросмотр",
        "replace.apply": "Заменить",
        "replace.count": "Совпадений: {0}",
        "replace.recipes": "Готовые правила",
        "replace.blocks": "Кирпичики",
        "replace.err.timeout": "Поиск занял слишком много времени и был остановлен. Упростите выражение.",
        "replace.err.pattern": "Ошибка в выражении: {0}",

        "regex.block.digits": "цифры",
        "regex.block.letters": "буквы",
        "regex.block.spaces": "пробелы",
        "regex.block.any": "что угодно",
        "regex.block.lineStart": "начало строки",
        "regex.block.lineEnd": "конец строки",
        "regex.block.group": "группа",
        "regex.block.optional": "необязательно",
        "regex.block.either": "или",
        "regex.recipe.doubleSpaces": "убрать двойные пробелы",
        "regex.recipe.trimLines": "убрать пробелы в конце строк",
        "regex.recipe.blankLines": "убрать лишние пустые строки",
        "regex.recipe.lineBreaks": "склеить строки в одну",
        "regex.recipe.quotes": "кавычки «ёлочками»",
        "regex.recipe.dashes": "дефис между словами — в тире",
        "regex.recipe.htmlTags": "убрать HTML-теги",
        "regex.recipe.emails": "убрать адреса почты",

        "snippets.title": "Сниппеты",
        "snippets.hint": "Сокращение, набранное и закрытое пробелом, заменяется текстом. Сравнение идёт по клавишам: «!ee», «!уу» и «!EE» — один и тот же сниппет.",
        "snippets.trigger": "Сокращение",
        "snippets.text": "Текст",
        "snippets.add": "Добавить",
        "snippets.remove": "Удалить",
        "snippets.empty": "Пока ни одного сниппета.",
        "snippets.err.whitespace": "В сокращении не может быть пробелов: раскрытие срабатывает именно на пробеле.",
        "snippets.err.duplicate": "Такое сокращение уже есть — по тем же клавишам.",
        "snippets.picker.title": "Вставить сниппет",
        "snippets.picker.search": "Поиск по сокращению или тексту",
        "snippets.picker.empty": "Ничего не найдено.",

        "update.available": "Вышла версия {0}.",
        "update.none": "У вас последняя версия.",
        "update.failed": "Проверить обновления не удалось: {0}",
        "update.open": "Открыть страницу загрузки",
        "update.hint": "Программа не устанавливает обновления сама: на macOS это делает подписанный пакет, который проверяет сама система.",

        "rival.title": "Рядом работает другой переключатель раскладки",
        "rival.body": "Обнаружен {0}. Две программы, перехватывающие клавиатуру, мешают друг другу молча: сочетания не срабатывают, текст вставляется с пропусками.",
        "rival.hint": "Если это сделано намеренно — просто закройте это окно, второй раз оно не появится.",

        "settings.err.recovered": "Файл настроек не читался — взята резервная копия. Испорченный файл сохранён рядом.",
        "settings.err.unreadable": "Файл настроек не читался. Взяты значения по умолчанию, а испорченный файл сохранён рядом.",
        "settings.err.save": "Не удалось сохранить настройки: {0}",

        "tap.failed.title": "Не удалось перехватить клавиатуру",
        "tap.failed.body": "macOS не дала установить обработчик событий клавиатуры.",
        "tap.disabled": "Система отключила перехват по таймауту и он был включён заново.",

        "about.body": "oops правит раскладку и регистр уже набранного текста. Ничего не отправляет в сеть: набранное живёт только в памяти, на диск попадают одни настройки.",
        "about.version": "Версия {0}",

        "whatsnew.title": "Что нового",
        "whatsnew.hint": "Каждый пункт отвечает на «как этим пользоваться», а не «что сделано».",

        "crash.title": "oops упал",
        "crash.body": "Программа столкнулась с ошибкой, которую не умеет обрабатывать.",
        "crash.hint": "Подробности можно скопировать и приложить к сообщению о проблеме."
    ]

    static let english: [String: String] = [
        "common.ok": "OK",
        "common.cancel": "Cancel",
        "common.save": "Save",
        "common.done": "Done",
        "common.next": "Next",
        "common.back": "Back",
        "common.close": "Close",
        "common.copy": "Copy",
        "common.beta": "beta",
        "common.open": "Open",
        "common.notNow": "Not now",

        "menu.state.on": "Working",
        "menu.state.off": "Disabled",
        "menu.state.paused": "Paused until {0}",
        "menu.enabled": "Enabled",
        "menu.pause": "Pause",
        "menu.pause.15": "For 15 minutes",
        "menu.pause.60": "For an hour",
        "menu.pause.180": "For 3 hours",
        "menu.resume": "Resume",
        "menu.settings": "Settings…",
        "menu.snippets": "Snippets…",
        "menu.news": "What's new",
        "menu.about": "About",
        "menu.feedback": "Report a problem…",
        "menu.update": "Check for updates",
        "menu.update.install": "Install update {0}",
        "menu.quit": "Quit",
        "menu.recording": "Recording",

        "settings.title": "oops Settings",
        "settings.tab.general": "General",
        "settings.tab.hotkeys": "Shortcuts",
        "settings.tab.behaviour": "Behaviour",
        "settings.language": "Interface language",
        "settings.language.auto": "Same as the system",
        "settings.theme": "Appearance",
        "settings.theme.auto": "Same as the system",
        "settings.theme.light": "Light",
        "settings.theme.dark": "Dark",
        "settings.launchAtLogin": "Launch at login",
        "settings.launchAtLogin.hint": "The program lives in the menu bar and does nothing until a shortcut is pressed.",
        "settings.idleTimeout": "Forget what was typed after",
        "settings.idleTimeout.hint": "The ribbon of typed characters lives in memory only and clears itself.",
        "settings.expandWindow": "Scope expansion window",
        "settings.expandWindow.hint": "How many seconds a following press keeps expanding the same scope. If nothing was typed after an edit, a press continues it anyway.",
        "settings.charByChar": "Type one character at a time",
        "settings.charByChar.hint": "Slower, but more reliable in applications that lose fast input.",
        "settings.verboseLog": "Detailed log",
        "settings.verboseLog.hint": "Typed text never reaches the log — only key codes.",
        "settings.smartWords": "Leave words that look real alone",
        "settings.smartWords.hint": "\"password\" will not become \"зфыыцщкв\". Turn it off if the shortcut falls silent where it should not.",
        "settings.autoUpdate": "Check for updates",
        "settings.layoutPair": "Layout pair",
        "settings.layoutPair.hint": "These are the two layouts the program converts between. A third cannot be chosen: a word typed in Latin would then have two candidates — and that is exactly the guessing this program refuses to do.",
        "settings.layoutPair.same": "Choose two different layouts.",
        "settings.layoutPair.one": "There is one input source in the system — nothing to convert between. Add a second one in Keyboard → Input Sources.",
        "settings.translation": "Translate the selection",
        "settings.translation.hint": "Translates the selected text in place, entirely on the device. Requires macOS 15.",
        "settings.voice": "Dictation",
        "settings.voice.pushToTalk": "Hold to talk",
        "settings.voice.pushToTalk.hint": "Release and it is recognised and typed. Turn it off to have the shortcut start and stop the recording.",
        "settings.voice.liveText": "Type as the phrase is spoken",
        "settings.voice.max": "Recording length limit",
        "settings.probe": "PROBE",
        "settings.probe.hint": "Press a shortcut — this shows what actually reached the program and whether it matched.",
        "settings.probe.waiting": "waiting for a press…",
        "settings.probe.match": "matched: {0}",
        "settings.probe.noMatch": "matched no shortcut",
        "settings.seconds": "{0} s",
        "settings.minutes": "{0} min",

        "hotkey.layout": "Fix the layout",
        "hotkey.layout.hint": "The first press takes the last word, the second takes everything typed.",
        "hotkey.case": "Switch the case",
        "hotkey.case.hint": "Any capitals — everything goes lower, otherwise everything goes upper.",
        "hotkey.translate": "Translate the selection",
        "hotkey.case.translate.hint": "Translation has no expanding scope: it cannot be undone.",
        "hotkey.voice": "Dictation",
        "hotkey.voice.hint": "Hold, speak, release.",
        "hotkey.replace": "Replace in the selection",
        "hotkey.snippets": "Snippet list",
        "hotkey.change": "Change…",
        "hotkey.recording": "Press a combination…",
        "hotkey.err.empty": "An empty combination cannot fire.",
        "hotkey.err.oneModifier": "One modifier is too few: the combination would fire on every press of that key.",
        "hotkey.err.inputSourceSwitch": "The system keeps this combination for switching input sources — it will never reach the program.",
        "hotkey.err.systemShortcut": "This is a system shortcut of macOS, it will never reach the program.",
        "hotkey.clash.title": "The shortcuts clash",
        "hotkey.clash.body": "Two actions on one combination means the second one stays silent without a single sign. Choose different ones.",

        "welcome.title": "Welcome to oops",
        "welcome.subtitle": "Fixes the layout and case of text you just typed. Works in every macOS app.",
        "welcome.section.how": "HOW IT WORKS",
        "welcome.how.p1": "The program does not guess where you slipped into the wrong layout — you set the boundary by how many times you press the shortcut:",
        "welcome.example.typed": "typed:        ghjdthrf njuj rfr 'nj hf,jnftn",
        "welcome.example.first": "1st press:    ghjdthrf njuj rfr 'nj работает",
        "welcome.example.second": "2nd press:    проверка того как это работает",
        "welcome.how.p2": "The first press fixes the last word, the second fixes everything you typed. If you typed nothing after an edit, the second press continues the same scope however long you took.",
        "welcome.how.selection": "If text is selected, the shortcut converts the whole selection.",
        "welcome.how.clipboard": "Fixed text is typed by emulating the keyboard and never reaches the clipboard.",
        "welcome.section.access": "KEYBOARD ACCESS",
        "welcome.access.body": "Without Accessibility permission the program receives no key presses at all and looks broken. It is the only thing that has to be set up by hand.",
        "welcome.access.open": "Open Accessibility settings",
        "welcome.access.granted": "Access granted — everything is ready.",
        "welcome.access.missing": "No access yet.",
        "welcome.access.restart": "macOS requires the program to be restarted after access is granted.",
        "welcome.section.hotkeys": "SHORTCUTS",
        "welcome.hotkeys.subtitle": "A combination can be modifiers only (⌃⌘) or include a regular key. All of it can be changed later in settings.",
        "welcome.section.startup": "STARTUP",
        "welcome.note.menubar": "The program lives in the menu bar. Click the icon for the menu; settings open from there.",

        "permission.title": "No keyboard access",
        "permission.body": "macOS does not hand key presses to the program until it is listed in Privacy & Security → Accessibility.",
        "permission.hint": "Without it no shortcut will work.",
        "permission.open": "Open Settings",
        "permission.lost": "Keyboard access was revoked — the shortcuts do not work.",

        "selection.tooLong": "The selection is too large: {0} characters against a limit of {1}. The shortcut fixes a phrase, not a document.",
        "selection.empty": "Nothing to fix: no typed text and no selection.",
        "selection.readFailed": "Could not read the selection in this application.",

        "translate.unavailable": "Translation requires macOS 15 or newer — it is not available on this version of the system.",
        "translate.disabled": "Translation is turned off in the settings.",
        "translate.downloading": "macOS is downloading a language pack…",
        "translate.failed": "Could not translate: {0}",
        "translate.noSelection": "Select the text you want translated.",

        "voice.err.noModel": "The speech recognition model is not installed.",
        "voice.err.noEngine": "The recognition engine is not built into this build.",
        "voice.err.noMicrophone": "No access to the microphone.",
        "voice.listening": "Listening…",
        "voice.limit": "The recording length limit was reached.",
        "voice.model.download": "Download the model ({0})",
        "voice.model.remove": "Remove the model",
        "voice.model.ready": "The model is installed.",
        "voice.model.progress": "Downloaded {0}%",

        "replace.title": "Replace in the selection",
        "replace.find": "Find",
        "replace.replace": "Replace with",
        "replace.regex": "Regular expression",
        "replace.caseSensitive": "Match case",
        "replace.wholeWord": "Whole words",
        "replace.preview": "Preview",
        "replace.apply": "Replace",
        "replace.count": "Matches: {0}",
        "replace.recipes": "Ready-made rules",
        "replace.blocks": "Building blocks",
        "replace.err.timeout": "The search took too long and was stopped. Simplify the expression.",
        "replace.err.pattern": "Error in the expression: {0}",

        "regex.block.digits": "digits",
        "regex.block.letters": "letters",
        "regex.block.spaces": "spaces",
        "regex.block.any": "anything",
        "regex.block.lineStart": "start of line",
        "regex.block.lineEnd": "end of line",
        "regex.block.group": "group",
        "regex.block.optional": "optional",
        "regex.block.either": "either",
        "regex.recipe.doubleSpaces": "remove double spaces",
        "regex.recipe.trimLines": "remove trailing spaces",
        "regex.recipe.blankLines": "remove extra blank lines",
        "regex.recipe.lineBreaks": "join the lines into one",
        "regex.recipe.quotes": "quotes to «guillemets»",
        "regex.recipe.dashes": "hyphen between words to an em dash",
        "regex.recipe.htmlTags": "remove HTML tags",
        "regex.recipe.emails": "remove email addresses",

        "snippets.title": "Snippets",
        "snippets.hint": "An abbreviation typed and followed by Space is replaced with its text. It is matched by keys: \"!ee\", \"!уу\" and \"!EE\" are one and the same snippet.",
        "snippets.trigger": "Abbreviation",
        "snippets.text": "Text",
        "snippets.add": "Add",
        "snippets.remove": "Remove",
        "snippets.empty": "No snippets yet.",
        "snippets.err.whitespace": "An abbreviation cannot hold spaces: expansion fires on the space itself.",
        "snippets.err.duplicate": "There is already an abbreviation on the same keys.",
        "snippets.picker.title": "Insert a snippet",
        "snippets.picker.search": "Search by abbreviation or text",
        "snippets.picker.empty": "Nothing found.",

        "update.available": "Version {0} is out.",
        "update.none": "You have the latest version.",
        "update.failed": "Could not check for updates: {0}",
        "update.open": "Open the download page",
        "update.hint": "The program does not install updates by itself: on macOS that is done by a signed package the system verifies itself.",

        "rival.title": "Another layout switcher is running",
        "rival.body": "{0} was found. Two programs intercepting the keyboard get in each other's way silently: shortcuts do not fire, inserted text arrives with gaps.",
        "rival.hint": "If this is on purpose, just close this window — it will not appear a second time.",

        "settings.err.recovered": "The settings file could not be read — the backup was used. The damaged file was kept next to it.",
        "settings.err.unreadable": "The settings file could not be read. The defaults were used, and the damaged file was kept next to it.",
        "settings.err.save": "Could not save the settings: {0}",

        "tap.failed.title": "Could not intercept the keyboard",
        "tap.failed.body": "macOS did not allow a keyboard event tap to be installed.",
        "tap.disabled": "The system disabled the tap on timeout and it was switched back on.",

        "about.body": "oops fixes the layout and case of text you have already typed. It sends nothing over the network: what you type lives in memory only, and the settings are all that reaches the disk.",
        "about.version": "Version {0}",

        "whatsnew.title": "What's new",
        "whatsnew.hint": "Every item answers \"how do I use this\", not \"what was done\".",

        "crash.title": "oops has crashed",
        "crash.body": "The program hit an error it does not know how to handle.",
        "crash.hint": "The details can be copied and attached to a problem report."
    ]
}

private final class L10nState {
    private let lock = NSLock()
    private var stored = "ru"

    var language: String {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); defer { lock.unlock() }; stored = newValue }
    }
}
