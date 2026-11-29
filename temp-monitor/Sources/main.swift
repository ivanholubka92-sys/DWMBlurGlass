// Температурний монітор для MacBook Pro (Intel, без T2).
// Читає датчики SMC напряму через IOKit (без sudo), показує температуру
// в рядку меню, пише CSV-лог і надсилає сповіщення при перегріві.

import Cocoa
import IOKit
import UserNotifications

// MARK: - Налаштування

enum Config {
    static let interval: TimeInterval = 10          // секунд між вимірами
    static let alertThreshold = 90.0                // °C
    static let alertAfter: TimeInterval = 60        // перегрів довше ніж 1 хв
    static let alertRepeat: TimeInterval = 600      // не частіше ніж раз на 10 хв
    static let yellowFrom = 70.0
    static let redAbove = 85.0
    static let keepLogDays = 30

    // Ключі SMC у порядку пріоритету (MacBookPro14,1 / 14,2, Kaby Lake).
    // TCXC — реальна температура кристала (PECI, найгарячіше ядро), як в Intel Power Gadget.
    // TC0E/TC0F — згладжені оцінки, на цьому MacBook на 3–4 °C нижчі; TC0P — датчик поруч із процесором.
    static let cpuKeys = ["TCXC", "TC0D", "TC0E", "TC0F", "TC0H", "TC0P"]
    static let cpuCoreKeys = (1...8).map { "TC\($0)C" }
    static let gpuKeys = ["TCGC", "TG0D", "TG0P", "TG0H", "TGDD"]
    static let batteryKeys = ["TB0T", "TB1T", "TB2T"]
}

/// Папка програми: там, де лежить TempMonitor.app (~/agent/temp-monitor).
let baseDir: URL = {
    let bundle = Bundle.main.bundleURL
    if bundle.pathExtension == "app" { return bundle.deletingLastPathComponent() }
    return FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("agent/temp-monitor")
}()
let logDir = baseDir.appendingPathComponent("logs")

// MARK: - SMC

final class SMC {
    private var conn: io_connect_t = 0
    private var infoCache: [String: (size: UInt32, type: String)] = [:]

    // Розмітка структури SMCKeyData_t (80 байт), як у smcFanControl / osx-cpu-temp.
    private enum Off {
        static let key = 0, dataSize = 28, dataType = 32, result = 40
        static let command = 42, data32 = 44, bytes = 48, total = 80
    }
    private enum Cmd: UInt8 { case readKey = 5, keyFromIndex = 8, keyInfo = 9 }

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &conn) == kIOReturnSuccess else { return nil }
    }

    deinit { IOServiceClose(conn) }

    private static func fourCC(_ s: String) -> UInt32 {
        s.utf8.prefix(4).reduce(0) { ($0 << 8) | UInt32($1) }
    }

    private static func string(_ v: UInt32) -> String {
        let b = [UInt8(v >> 24 & 0xff), UInt8(v >> 16 & 0xff), UInt8(v >> 8 & 0xff), UInt8(v & 0xff)]
        return String(decoding: b, as: UTF8.self)
    }

    private static func put32(_ buf: inout [UInt8], _ off: Int, _ v: UInt32) {
        for i in 0..<4 { buf[off + i] = UInt8((v >> (8 * UInt32(i))) & 0xff) } // little-endian (x86)
    }

    private static func get32(_ buf: [UInt8], _ off: Int) -> UInt32 {
        (0..<4).reduce(UInt32(0)) { $0 | UInt32(buf[off + $1]) << (8 * UInt32($1)) }
    }

    private func call(_ input: [UInt8]) -> [UInt8]? {
        var out = [UInt8](repeating: 0, count: Off.total)
        var outSize = Off.total
        let r = input.withUnsafeBytes { ip in
            out.withUnsafeMutableBytes { op in
                IOConnectCallStructMethod(conn, 2, ip.baseAddress, Off.total, op.baseAddress, &outSize)
            }
        }
        guard r == kIOReturnSuccess, out[Off.result] == 0 else { return nil }
        return out
    }

    private func info(_ key: String) -> (size: UInt32, type: String)? {
        if let c = infoCache[key] { return c }
        var inp = [UInt8](repeating: 0, count: Off.total)
        SMC.put32(&inp, Off.key, SMC.fourCC(key))
        inp[Off.command] = Cmd.keyInfo.rawValue
        guard let out = call(inp) else { return nil }
        let i = (size: SMC.get32(out, Off.dataSize), type: SMC.string(SMC.get32(out, Off.dataType)))
        guard i.size > 0, i.size <= 32 else { return nil }
        infoCache[key] = i
        return i
    }

    func readRaw(_ key: String) -> (type: String, bytes: [UInt8])? {
        guard let i = info(key) else { return nil }
        var inp = [UInt8](repeating: 0, count: Off.total)
        SMC.put32(&inp, Off.key, SMC.fourCC(key))
        SMC.put32(&inp, Off.dataSize, i.size)
        inp[Off.command] = Cmd.readKey.rawValue
        guard let out = call(inp) else { return nil }
        return (i.type, Array(out[Off.bytes..<(Off.bytes + Int(i.size))]))
    }

    func read(_ key: String) -> Double? {
        guard let r = readRaw(key) else { return nil }
        return SMC.decode(type: r.type, bytes: r.bytes)
    }

    static func decode(type: String, bytes b: [UInt8]) -> Double? {
        func be16() -> UInt16? { b.count >= 2 ? UInt16(b[0]) << 8 | UInt16(b[1]) : nil }
        func be32() -> UInt32? {
            b.count >= 4 ? UInt32(b[0]) << 24 | UInt32(b[1]) << 16 | UInt32(b[2]) << 8 | UInt32(b[3]) : nil
        }
        switch type {
        case "sp78": return be16().map { Double(Int16(bitPattern: $0)) / 256 }
        case "sp87": return be16().map { Double(Int16(bitPattern: $0)) / 128 }
        case "sp96": return be16().map { Double(Int16(bitPattern: $0)) / 64 }
        case "spa5": return be16().map { Double(Int16(bitPattern: $0)) / 32 }
        case "sp5a": return be16().map { Double(Int16(bitPattern: $0)) / 1024 }
        case "fp88": return be16().map { Double($0) / 256 }
        case "fpe2": return be16().map { Double($0) / 4 }
        case "fp2e": return be16().map { Double($0) / 16384 }
        case "ui8 ": return b.first.map { Double($0) }
        case "ui16": return be16().map { Double($0) }
        case "ui32": return be32().map { Double($0) }
        case "flt ":
            guard b.count >= 4 else { return nil }
            let u = UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24
            return Double(Float(bitPattern: u))
        default: return nil
        }
    }

    /// Усі ключі SMC (для діагностики `--dump`).
    func allKeys() -> [String] {
        guard let n = read("#KEY"), n > 0 else { return [] }
        var keys: [String] = []
        for i in 0..<UInt32(n) {
            var inp = [UInt8](repeating: 0, count: Off.total)
            inp[Off.command] = Cmd.keyFromIndex.rawValue
            SMC.put32(&inp, Off.data32, i)
            if let out = call(inp) { keys.append(SMC.string(SMC.get32(out, Off.key))) }
        }
        return keys
    }
}

// MARK: - Вимірювання

struct Reading {
    var date = Date()
    var cpu: Double?
    var cpuKey: String?
    var gpu: Double?
    var battery: Double?
    var fans: [Double] = []
    var source = "—"
}

final class Sensors {
    private let smc = SMC()

    var smcAvailable: Bool { smc != nil }

    private static func validTemp(_ v: Double?) -> Double? {
        guard let v = v, v.isFinite, v > 5, v < 130 else { return nil }
        return v
    }

    private func first(_ keys: [String]) -> (Double, String)? {
        guard let smc = smc else { return nil }
        for k in keys { if let v = Sensors.validTemp(smc.read(k)) { return (v, k) } }
        return nil
    }

    func read() -> Reading {
        var r = Reading()
        if let smc = smc {
            if let (v, k) = first(Config.cpuKeys) {
                r.cpu = v; r.cpuKey = k
            } else {
                let cores = Config.cpuCoreKeys.compactMap { Sensors.validTemp(smc.read($0)) }
                if !cores.isEmpty { r.cpu = cores.reduce(0, +) / Double(cores.count); r.cpuKey = "TCxC" }
            }
            r.gpu = first(Config.gpuKeys)?.0
            r.battery = first(Config.batteryKeys)?.0
            let fanCount = Int(smc.read("FNum") ?? 1)
            for i in 0..<max(1, min(fanCount, 4)) {
                if let rpm = smc.read("F\(i)Ac"), rpm.isFinite, rpm >= 0, rpm < 10000 { r.fans.append(rpm) }
            }
            if r.cpu != nil { r.source = "SMC (\(r.cpuKey ?? "?"))" }
        }
        if r.cpu == nil, let p = Sensors.powermetrics() {
            r.cpu = p.cpu; r.gpu = r.gpu ?? p.gpu
            if r.fans.isEmpty, let f = p.fan { r.fans = [f] }
            r.source = "powermetrics"
        }
        return r
    }

    /// Запасний варіант. Працює лише якщо sudo дозволено без пароля (sudo -n).
    static func powermetrics() -> (cpu: Double?, gpu: Double?, fan: Double?)? {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        p.arguments = ["-n", "/usr/bin/powermetrics", "--samplers", "smc", "-i", "1000", "-n", "1"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        let deadline = Date().addingTimeInterval(5)
        while p.isRunning && Date() < deadline { usleep(100_000) }
        if p.isRunning { p.terminate(); return nil }
        guard p.terminationStatus == 0 else { return nil }
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        func num(_ prefix: String) -> Double? {
            for line in text.split(separator: "\n") where line.hasPrefix(prefix) {
                let s = line.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
                if let v = Double(s.split(separator: " ").first ?? "") { return v }
            }
            return nil
        }
        let cpu = num("CPU die temperature:")
        guard cpu != nil else { return nil }
        return (cpu, num("GPU die temperature:"), num("Fan:"))
    }
}

// MARK: - CSV-лог

final class CSVLogger {
    private let fm = FileManager.default
    private let dayFmt: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"; return f
    }()
    private let timeFmt: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"; return f
    }()
    static let header = "час,CPU °C,GPU °C,вентилятор RPM\n"

    init() { try? fm.createDirectory(at: logDir, withIntermediateDirectories: true) }

    func file(for date: Date = Date()) -> URL {
        logDir.appendingPathComponent("temp-\(dayFmt.string(from: date)).csv")
    }

    private func fmt(_ v: Double?, _ digits: Int = 1) -> String {
        v.map { String(format: "%.\(digits)f", $0) } ?? ""
    }

    func append(_ r: Reading) {
        let url = file(for: r.date)
        if !fm.fileExists(atPath: url.path) {
            try? fm.createDirectory(at: logDir, withIntermediateDirectories: true)
            fm.createFile(atPath: url.path, contents: Data(CSVLogger.header.utf8))
        }
        let fan = r.fans.isEmpty ? nil : r.fans.reduce(0, +) / Double(r.fans.count)
        let line = "\(timeFmt.string(from: r.date)),\(fmt(r.cpu)),\(fmt(r.gpu)),\(fmt(fan, 0))\n"
        guard let h = try? FileHandle(forWritingTo: url) else { return }
        defer { try? h.close() }
        _ = try? h.seekToEnd()
        try? h.write(contentsOf: Data(line.utf8))
    }

    /// Видаляє файли temp-YYYY-MM-DD.csv, старші за Config.keepLogDays днів.
    func cleanup() {
        let cal = Calendar.current
        guard let limit = cal.date(byAdding: .day, value: -Config.keepLogDays, to: cal.startOfDay(for: Date())),
              let names = try? fm.contentsOfDirectory(atPath: logDir.path) else { return }
        for name in names where name.hasPrefix("temp-") && name.hasSuffix(".csv") {
            let day = String(name.dropFirst(5).dropLast(4))
            if let d = dayFmt.date(from: day), d < limit {
                try? fm.removeItem(at: logDir.appendingPathComponent(name))
            }
        }
    }

    /// Максимум CPU за сьогодні з уже записаного файлу (щоб не губився після перезапуску).
    func todayMax() -> (value: Double, time: String)? {
        guard let text = try? String(contentsOf: file(), encoding: .utf8) else { return nil }
        var best: (value: Double, time: String)?
        for line in text.split(separator: "\n").dropFirst() {
            let cols = line.split(separator: ",", omittingEmptySubsequences: false)
            guard cols.count >= 2, let v = Double(cols[1]) else { continue }
            if best == nil || v > best!.value { best = (value: v, time: String(cols[0].suffix(8).prefix(5))) }
        }
        return best
    }
}

// MARK: - Сповіщення

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private var allowed = false
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : UNUserNotificationCenter.current()
    }

    func setup() {
        guard let c = center else { return }
        c.delegate = self
        c.requestAuthorization(options: [.alert, .sound]) { ok, _ in self.allowed = ok }
    }

    func send(title: String, body: String) {
        if allowed, let c = center {
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            content.sound = .default
            let req = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
            c.add(req) { err in if err != nil { Notifier.appleScript(title, body) } }
        } else {
            Notifier.appleScript(title, body)
        }
    }

    /// Запасний шлях, якщо системні сповіщення для програми вимкнені.
    static func appleScript(_ title: String, _ body: String) {
        func esc(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "display notification \"\(esc(body))\" with title \"\(esc(title))\" sound name \"Sosumi\""]
        try? p.run()
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }
}

// MARK: - Застосунок у рядку меню

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let sensors = Sensors()
    private let logger = CSVLogger()
    private let notifier = Notifier()
    private let queue = DispatchQueue(label: "temp-monitor.sensors")
    private var timer: Timer?

    private let cpuItem = NSMenuItem(), gpuItem = NSMenuItem(), batItem = NSMenuItem(), fanItem = NSMenuItem()
    private let maxItem = NSMenuItem(), srcItem = NSMenuItem(), updItem = NSMenuItem()

    private var todayMax: (value: Double, time: String)?
    private var currentDay = Calendar.current.startOfDay(for: Date())
    private var hotSince: Date?
    private var lastAlert: Date?

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)
        menu.appearance = NSAppearance(named: .darkAqua)
        notifier.setup()
        logger.cleanup()
        todayMax = logger.todayMax()
        buildMenu()
        setTitle("🌡 …", color: .labelColor)
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: Config.interval, repeats: true) { [weak self] _ in self?.sample() }
        timer?.tolerance = 1
    }

    private func info(_ item: NSMenuItem) -> NSMenuItem { item.isEnabled = false; menu.addItem(item); return item }

    private func buildMenu() {
        menu.autoenablesItems = false
        let header = NSMenuItem(title: "Температура MacBook", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        [cpuItem, gpuItem, batItem, fanItem].forEach { _ = info($0) }
        menu.addItem(.separator())
        _ = info(maxItem)
        _ = info(srcItem)
        _ = info(updItem)
        menu.addItem(.separator())
        add("Відкрити лог", #selector(openLog), "l")
        add("Відкрити папку логів", #selector(openLogFolder), "")
        add("Тестове сповіщення", #selector(testNotification), "")
        menu.addItem(.separator())
        add("Вийти", #selector(quit), "q")
        statusItem.menu = menu
    }

    private func add(_ title: String, _ sel: Selector, _ key: String) {
        let i = NSMenuItem(title: title, action: sel, keyEquivalent: key)
        i.target = self
        menu.addItem(i)
    }

    private func setTitle(_ text: String, color: NSColor) {
        let font = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        statusItem.button?.attributedTitle = NSAttributedString(string: text, attributes: [.foregroundColor: color, .font: font])
    }

    private static func color(for t: Double) -> NSColor {
        t > Config.redAbove ? .systemRed : (t >= Config.yellowFrom ? .systemYellow : .systemGreen)
    }

    private func sample() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let r = self.sensors.read()
            self.logger.append(r)
            DispatchQueue.main.async { self.update(with: r) }
        }
    }

    private func t(_ v: Double?) -> String { v.map { String(format: "%.1f °C", $0) } ?? "недоступно" }

    private func update(with r: Reading) {
        // Новий день: скидаємо максимум і чистимо старі логи.
        let day = Calendar.current.startOfDay(for: r.date)
        if day != currentDay { currentDay = day; todayMax = nil; logger.cleanup() }

        if let c = r.cpu {
            setTitle(String(format: "🌡 %.0f°C", c), color: AppDelegate.color(for: c))
            if todayMax == nil || c > todayMax!.value {
                let f = DateFormatter(); f.dateFormat = "HH:mm"
                todayMax = (value: c, time: f.string(from: r.date))
            }
            checkAlert(c, at: r.date)
        } else {
            setTitle("🌡 —", color: .secondaryLabelColor)
        }

        cpuItem.title = "Процесор (CPU): \(t(r.cpu))"
        gpuItem.title = "Графіка (GPU): \(t(r.gpu))"
        batItem.title = "Батарея: \(t(r.battery))"
        fanItem.title = r.fans.isEmpty ? "Вентилятор: недоступно"
            : "Вентилятор: " + r.fans.map { String(format: "%.0f об/хв", $0) }.joined(separator: " / ")
        maxItem.title = todayMax.map { String(format: "Максимум сьогодні: %.1f °C о %@", $0.value, $0.time) }
            ?? "Максимум сьогодні: —"
        srcItem.title = "Джерело: \(r.source)"
        let f = DateFormatter(); f.dateFormat = "HH:mm:ss"
        updItem.title = "Оновлено: \(f.string(from: r.date))"
    }

    private func checkAlert(_ c: Double, at now: Date) {
        guard c > Config.alertThreshold else { hotSince = nil; return }
        if hotSince == nil { hotSince = now }
        let hotFor = now.timeIntervalSince(hotSince!)
        let canRepeat = lastAlert.map { now.timeIntervalSince($0) >= Config.alertRepeat } ?? true
        if hotFor >= Config.alertAfter && canRepeat {
            lastAlert = now
            notifier.send(title: "⚠️ Процесор перегрівається",
                          body: String(format: "CPU %.0f °C — вище %.0f °C уже %.0f хв. Закрийте важкі програми або дайте ноутбуку охолонути.",
                                       c, Config.alertThreshold, max(1, hotFor / 60)))
        }
    }

    @objc private func openLog() {
        let url = logger.file()
        if FileManager.default.fileExists(atPath: url.path) {
            NSWorkspace.shared.open(url)
        } else {
            openLogFolder()
        }
    }

    @objc private func openLogFolder() { NSWorkspace.shared.open(logDir) }

    @objc private func testNotification() {
        notifier.send(title: "Температурний монітор", body: "Тестове сповіщення: усе працює ✅")
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

// MARK: - Точка входу

func printOnce() {
    let s = Sensors()
    print("SMC доступний: \(s.smcAvailable ? "так" : "ні")")
    let r = s.read()
    func t(_ v: Double?) -> String { v.map { String(format: "%.1f °C", $0) } ?? "недоступно" }
    print("Джерело:     \(r.source)")
    print("CPU:         \(t(r.cpu))")
    print("GPU:         \(t(r.gpu))")
    print("Батарея:     \(t(r.battery))")
    print("Вентилятор:  \(r.fans.isEmpty ? "недоступно" : r.fans.map { String(format: "%.0f об/хв", $0) }.joined(separator: " / "))")
}

func dumpKeys() {
    guard let smc = SMC() else { print("SMC недоступний"); return }
    for k in smc.allKeys() where k.hasPrefix("T") || k.hasPrefix("F") {
        guard let raw = smc.readRaw(k) else { continue }
        let v = SMC.decode(type: raw.type, bytes: raw.bytes).map { String(format: "%.2f", $0) } ?? "?"
        print("\(k)  [\(raw.type)]  \(v)")
    }
}

let args = CommandLine.arguments
if args.contains("--once") {
    printOnce()
} else if args.contains("--dump") {
    dumpKeys()
} else {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
