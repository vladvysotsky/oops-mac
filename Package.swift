// swift-tools-version: 5.9
import Foundation
import PackageDescription

// OopsCore не зависит ни от одного системного фреймворка — только Foundation.
// Это не аккуратность ради аккуратности: ядро так собирается и проверяется
// командой `swift test` за секунды, без Xcode и без запуска приложения,
// которому нужны разрешения Accessibility.
//
// Платформенный слой живёт в OopsApp и собирается только на Маке. Если он
// почему-то не компилируется, ядро всё равно можно проверить:
//
//     OOPS_CORE_ONLY=1 swift test
//
// Тогда приложение из сборки просто исключается — обещание «ядро проверяется
// за секунды» не должно зависеть от состояния платформенного слоя.
let coreOnly = ProcessInfo.processInfo.environment["OOPS_CORE_ONLY"] != nil

var products: [Product] = [
    .library(name: "OopsCore", targets: ["OopsCore"])
]
var targets: [Target] = [
    .target(name: "OopsCore"),
    .testTarget(name: "OopsCoreTests", dependencies: ["OopsCore"])
]

if !coreOnly {
    products.append(.executable(name: "oops", targets: ["OopsApp"]))
    targets.append(.executableTarget(
        name: "OopsApp",
        // Распознавание речи — whisper.cpp с Metal. Зависимость не прописана
        // намеренно: её нужно закрепить на теге и собрать большой C++-таргет, а
        // это делается и проверяется на Маке. Весь остальной голосовой ввод —
        // хоткей, запись, дописывание текста по ходу речи — уже здесь, а
        // WhisperRecognizer под `#if canImport(whisper)` честно говорит, что
        // движок не собран. Чтобы его добавить:
        //
        //   dependencies: [.package(url: "https://github.com/ggml-org/whisper.cpp", from: "<тег>")]
        //   ... и "whisper" в dependencies этого таргета.
        dependencies: ["OopsCore"]
    ))
}

let package = Package(
    name: "Oops",
    platforms: [.macOS(.v13)],
    products: products,
    targets: targets
)
