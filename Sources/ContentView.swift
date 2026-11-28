import SwiftUI

struct ContentView: View {
    @ObservedObject var manager: DisplayManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Luma").font(.system(size: 14, weight: .semibold))
                Spacer()
                Button {
                    manager.reload()
                    manager.readHardwareValues()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Rescan displays and read their current values")
            }

            if manager.monitors.isEmpty {
                Text("No displays found").foregroundStyle(.secondary)
            }

            ForEach(manager.monitors) { monitor in
                MonitorRow(monitor: monitor, manager: manager)
            }

            Divider()

            HStack {
                Toggle("Open at login", isOn: $manager.launchAtLogin)
                    .toggleStyle(.checkbox)
                    .font(.system(size: 12))
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12))
            }
        }
        .padding(14)
        .frame(width: 330)
    }
}

struct MonitorRow: View {
    @ObservedObject var monitor: Monitor
    let manager: DisplayManager

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: monitor.isBuiltIn ? "laptopcomputer" : "display")
                    .foregroundStyle(.secondary)
                Text(monitor.name)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer()
                Menu {
                    if monitor.hasHardwareOption {
                        Toggle("Use software dimming", isOn: Binding(
                            get: { monitor.useSoftware },
                            set: { manager.setSoftware(monitor, $0) }))
                    }
                    Button("Reset values") { manager.reset(monitor) }
                } label: {
                    Text(badge)
                        .font(.system(size: 10, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help(badgeHelp)
            }

            ValueSlider(icon: "sun.max", help: "Brightness (\(monitor.brightnessMode.rawValue))",
                        value: Binding(get: { monitor.brightness }, set: { manager.setBrightness(monitor, $0) }))
            ValueSlider(icon: "circle.lefthalf.filled",
                        help: monitor.contrastMode == .software
                            ? "Contrast (software, 50 is neutral)"
                            : "Contrast (DDC)",
                        value: Binding(get: { monitor.contrast }, set: { manager.setContrast(monitor, $0) }))
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
    }

    private var badge: String {
        switch monitor.brightnessMode {
        case .hardware: return monitor.hardwareVerified ? "DDC" : "DDC ?"
        case .builtIn: return "Built-in"
        case .software: return "Software"
        }
    }

    private var badgeHelp: String {
        switch monitor.brightnessMode {
        case .hardware:
            return monitor.hardwareVerified
                ? "Controlling the monitor's own backlight over DDC/CI"
                : "The monitor did not answer a DDC read. If the sliders do nothing, switch to software dimming."
        case .builtIn: return "System brightness. Contrast is applied in software."
        case .software: return "Dimming with color tables. Works on any display."
        }
    }
}

struct ValueSlider: View {
    let icon: String
    let help: String
    @Binding var value: Double

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .frame(width: 16)
                .foregroundStyle(.secondary)
            Slider(value: $value, in: 0...100)
                .controlSize(.small)
            Text("\(Int(value.rounded()))")
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 26, alignment: .trailing)
        }
        .help(help)
    }
}
