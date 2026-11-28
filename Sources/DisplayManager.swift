import AppKit
import Combine
import ServiceManagement

enum ControlMode: String {
    case hardware = "DDC"
    case builtIn = "Built-in"
    case software = "Software"
}

final class Monitor: ObservableObject, Identifiable {
    let id: CGDirectDisplayID
    let name: String
    let isBuiltIn: Bool
    let key: String
    let ddc: DDCService?

    @Published var brightness: Double = 100
    @Published var contrast: Double = 50
    @Published var useSoftware: Bool = false
    @Published var hardwareVerified = false

    var maxBrightness: UInt16 = 100
    var maxContrast: UInt16 = 100

    /// When the user last moved a slider; polling leaves the display alone for a moment after.
    var lastUserChange = Date.distantPast
    var isPolling = false
    var recentlyChanged: Bool { Date().timeIntervalSince(lastUserChange) < 2.0 }

    let queue: DispatchQueue
    let brightnessThrottle: Throttle
    let contrastThrottle: Throttle

    init(id: CGDirectDisplayID, name: String, isBuiltIn: Bool, key: String, ddc: DDCService?) {
        self.id = id
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.key = key
        self.ddc = ddc
        queue = DispatchQueue(label: "luma.display.\(id)")
        brightnessThrottle = Throttle(queue: queue)
        contrastThrottle = Throttle(queue: queue)
    }

    var brightnessMode: ControlMode {
        if useSoftware { return .software }
        if isBuiltIn && BuiltInDisplay.isAvailable { return .builtIn }
        if ddc != nil { return .hardware }
        return .software
    }

    var contrastMode: ControlMode {
        (!useSoftware && ddc != nil) ? .hardware : .software
    }

    var hasHardwareOption: Bool { ddc != nil || (isBuiltIn && BuiltInDisplay.isAvailable) }
}

final class DisplayManager: ObservableObject {
    @Published var monitors: [Monitor] = []
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled {
        didSet {
            guard launchAtLogin != (SMAppService.mainApp.status == .enabled) else { return }
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                NSLog("Luma: launch at login failed: \(error)")
            }
        }
    }

    private let defaults = UserDefaults.standard
    private var gammaTouched = false
    private var pollTimer: Timer?

    // MARK: Discovery

    func reload() {
        let ids = activeDisplayIDs()
        let signature = Set(ids.map { "\($0)-\(identity(for: $0))" })
        if !monitors.isEmpty, signature == Set(monitors.map { "\($0.id)-\($0.key)" }) {
            refreshGamma()
            return
        }

        var pool = DDCService.externalServices()
        var assigned: [CGDirectDisplayID: DDCService] = [:]
        let externals = ids.filter { CGDisplayIsBuiltin($0) == 0 }

        // First pass: match by vendor, product and serial from the IORegistry.
        for id in externals {
            let v = CGDisplayVendorNumber(id), p = CGDisplayModelNumber(id), s = CGDisplaySerialNumber(id)
            var best: (index: Int, score: Int)?
            for (i, svc) in pool.enumerated() {
                guard svc.vendor == v, svc.product == p else { continue }
                let score = 2 + (svc.serial == s ? 1 : 0)
                if best == nil || score > best!.score { best = (i, score) }
            }
            if let best { assigned[id] = pool.remove(at: best.index) }
        }
        // Second pass: whatever is left, in order.
        for id in externals where assigned[id] == nil && !pool.isEmpty {
            assigned[id] = pool.removeFirst()
        }

        let screenNames = Dictionary(NSScreen.screens.compactMap { screen -> (CGDirectDisplayID, String)? in
            guard let n = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return (n.uint32Value, screen.localizedName)
        }, uniquingKeysWith: { a, _ in a })

        monitors = ids.enumerated().map { index, id in
            let builtIn = CGDisplayIsBuiltin(id) != 0
            let m = Monitor(id: id,
                            name: screenNames[id] ?? (builtIn ? "Built-in Display" : "Display \(index + 1)"),
                            isBuiltIn: builtIn,
                            key: identity(for: id),
                            ddc: assigned[id])
            restore(m)
            return m
        }
        // Built-in first, then externals.
        monitors.sort { $0.isBuiltIn && !$1.isBuiltIn }

        refreshGamma()
        readHardwareValues()
    }

    private func activeDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        return ids.filter { CGDisplayMirrorsDisplay($0) == kCGNullDirectDisplay }
    }

    private func identity(for id: CGDirectDisplayID) -> String {
        "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(CGDisplaySerialNumber(id))"
    }

    // MARK: Reading current values

    func readHardwareValues() {
        for m in monitors { readHardware(m) }
    }

    private func readHardware(_ m: Monitor) {
        if m.brightnessMode == .builtIn, let b = BuiltInDisplay.brightness(m.id) {
            m.brightness = Double(b) * 100
            m.hardwareVerified = true
        }
        guard let ddc = m.ddc, !m.useSoftware else { return }
        m.queue.async {
            let b = ddc.read(.brightness)
            let c = ddc.read(.contrast)
            DispatchQueue.main.async {
                if let b {
                    m.maxBrightness = b.max
                    m.brightness = Double(b.current) / Double(b.max) * 100
                }
                if let c {
                    m.maxContrast = c.max
                    m.contrast = Double(c.current) / Double(c.max) * 100
                }
                m.hardwareVerified = b != nil || c != nil
                self.save(m)
            }
        }
    }

    // MARK: Live sync (picks up changes made with the monitor's own buttons or the Mac's brightness keys)

    func startPolling() {
        pollOnce()
        guard pollTimer == nil else { return }
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in self?.pollOnce() }
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
    }

    private func pollOnce() {
        for m in monitors where !m.recentlyChanged {
            if m.brightnessMode == .builtIn, let b = BuiltInDisplay.brightness(m.id) {
                updateIfChanged(m, brightness: Double(b) * 100, contrast: nil)
            }
            guard let ddc = m.ddc, !m.useSoftware, !m.isPolling else { continue }
            m.isPolling = true
            m.queue.async {
                let b = ddc.read(.brightness)
                let c = ddc.read(.contrast)
                DispatchQueue.main.async {
                    m.isPolling = false
                    guard !m.recentlyChanged, !m.useSoftware else { return }
                    if let b { m.maxBrightness = b.max }
                    if let c { m.maxContrast = c.max }
                    if b != nil || c != nil { m.hardwareVerified = true }
                    self.updateIfChanged(m,
                                         brightness: b.map { Double($0.current) / Double($0.max) * 100 },
                                         contrast: c.map { Double($0.current) / Double($0.max) * 100 })
                }
            }
        }
    }

    private func updateIfChanged(_ m: Monitor, brightness: Double?, contrast: Double?) {
        var changed = false
        if let brightness, abs(brightness - m.brightness) > 0.5 { m.brightness = brightness; changed = true }
        if let contrast, abs(contrast - m.contrast) > 0.5 { m.contrast = contrast; changed = true }
        if changed { save(m) }
    }

    // MARK: Setting values

    func setBrightness(_ m: Monitor, _ value: Double) {
        let v = max(0, min(100, value))
        m.brightness = v
        m.lastUserChange = Date()
        switch m.brightnessMode {
        case .builtIn:
            let id = m.id
            m.brightnessThrottle.submit { BuiltInDisplay.setBrightness(id, Float(v / 100)) }
        case .hardware:
            guard let ddc = m.ddc else { break }
            let raw = UInt16((v / 100 * Double(m.maxBrightness)).rounded())
            m.brightnessThrottle.submit { ddc.write(.brightness, value: raw) }
        case .software:
            applyGamma(m)
        }
        save(m)
    }

    func setContrast(_ m: Monitor, _ value: Double) {
        let v = max(0, min(100, value))
        m.contrast = v
        m.lastUserChange = Date()
        switch m.contrastMode {
        case .hardware:
            guard let ddc = m.ddc else { break }
            let raw = UInt16((v / 100 * Double(m.maxContrast)).rounded())
            m.contrastThrottle.submit { ddc.write(.contrast, value: raw) }
        case .builtIn, .software:
            applyGamma(m)
        }
        save(m)
    }

    func setSoftware(_ m: Monitor, _ on: Bool) {
        m.useSoftware = on
        m.hardwareVerified = false
        if on {
            m.contrast = 50
        }
        save(m)
        refreshGamma()
        if !on { readHardware(m) }
        objectWillChange.send()
    }

    func reset(_ m: Monitor) {
        setBrightness(m, m.brightnessMode == .software ? 100 : 75)
        setContrast(m, m.contrastMode == .software ? 50 : 75)
    }

    // MARK: Software dimming (gamma tables)

    private func needsGamma(_ m: Monitor) -> Bool {
        (m.brightnessMode == .software && m.brightness < 100) || (m.contrastMode == .software && m.contrast != 50)
    }

    private func applyGamma(_ m: Monitor) {
        if !needsGamma(m) {
            refreshGamma()
            return
        }
        let bf = m.brightnessMode == .software ? 0.15 + 0.85 * m.brightness / 100 : 1
        let k = m.contrastMode == .software ? 0.5 + m.contrast / 100 : 1
        var table = [CGGammaValue](repeating: 0, count: 256)
        for i in 0..<256 {
            let x = Double(i) / 255
            table[i] = CGGammaValue(min(1, max(0, 0.5 + (x - 0.5) * k)) * bf)
        }
        CGSetDisplayTransferByTable(m.id, 256, table, table, table)
        gammaTouched = true
    }

    /// Restores system color profiles, then re-applies software dimming where it is in use.
    func refreshGamma() {
        if gammaTouched {
            CGDisplayRestoreColorSyncSettings()
            gammaTouched = false
        }
        for m in monitors where needsGamma(m) { applyGamma(m) }
    }

    // MARK: Persistence

    private func save(_ m: Monitor) {
        defaults.set(m.brightness, forKey: "\(m.key).brightness")
        defaults.set(m.contrast, forKey: "\(m.key).contrast")
        defaults.set(m.useSoftware, forKey: "\(m.key).software")
    }

    private func restore(_ m: Monitor) {
        m.useSoftware = defaults.bool(forKey: "\(m.key).software")
        if defaults.object(forKey: "\(m.key).brightness") != nil {
            m.brightness = defaults.double(forKey: "\(m.key).brightness")
            m.contrast = defaults.double(forKey: "\(m.key).contrast")
        } else {
            m.brightness = m.brightnessMode == .software ? 100 : 75
            m.contrast = m.contrastMode == .software ? 50 : 75
        }
    }
}
