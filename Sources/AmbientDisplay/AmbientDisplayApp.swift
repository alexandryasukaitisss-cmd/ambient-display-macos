import AmbientDisplayCore
import AppKit
import SwiftUI

struct MenuBarStatusView: View {
    let snapshot: AppSnapshot

    var body: some View {
        Image(systemName: snapshot.menuSymbol)
            .symbolRenderingMode(.hierarchical)
    }
}

struct MenuContentView: View {
    @ObservedObject var controller: AmbientDisplayController
    @ObservedObject var updater: GitHubCommitUpdater

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider()
            controls
            Divider()
            readings
            Divider()
            CommitUpdateRowView(updater: updater)
            Divider()
            footer
        }
        .padding(14)
        .frame(width: 336)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: controller.snapshot.menuSymbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(controller.settings.enabled ? .blue : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Ambient Display")
                    .font(.headline)
                Text(controller.snapshot.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { controller.settings.enabled },
                set: { controller.setEnabled($0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .accessibilityLabel("Ambient display enabled")
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent("Display") {
                TextField("Auto (External)", text: Binding(
                    get: { controller.settings.displayName },
                    set: { controller.settings.displayName = $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(width: 165)
            }

            sliderRow(
                title: "Sensitivity",
                value: $controller.settings.maxDelta,
                range: 4...20,
                unit: ""
            )

            sliderRow(
                title: "Sample Interval",
                value: Binding(
                    get: { controller.settings.sampleInterval },
                    set: { controller.updateSampleInterval($0) }
                ),
                range: 5...30,
                unit: "s"
            )

            Toggle("Color temp estimate", isOn: $controller.settings.applyColorTemperature)
                .help("Experimental. BetterDisplay Pro may be required for software color temperature.")

            Toggle("HDR in direct sun", isOn: $controller.settings.allowHDRInBrightLight)
                .help("Optional. Requires a BetterDisplay-supported HDR monitor; turns off outside very bright daytime light.")

            Button("Recalibrate base") {
                controller.recalibrate()
            }
            .frame(minHeight: 28)
        }
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Int>,
        unit: String
    ) -> some View {
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.callout)
                Spacer()
                NumericField(value: value, range: range, width: 44, label: title)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            Slider(
                value: value,
                in: Double(range.lowerBound)...Double(range.upperBound),
                step: 1
            )
            .accessibilityLabel(title)
            .accessibilityValue("\(Int(value.wrappedValue.rounded()))\(unit)")
        }
    }

    private var readings: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                metricCell("Ambient", "\(Int((controller.snapshot.sample.luminance * 100).rounded()))%")
                Divider().frame(height: 30)
                metricCell("CCT", "\(controller.snapshot.sample.estimatedKelvin)K")
                Divider().frame(height: 30)
                metricCell("Base", percent(controller.snapshot.baseBrightness))
                Divider().frame(height: 30)
                metricCell("Current", percent(controller.snapshot.currentBrightness))
                Divider().frame(height: 30)
                metricCell("Target", percent(controller.snapshot.targetBrightness))
            }
            .padding(.vertical, 6)
            .background(
                Color.primary.opacity(0.04),
                in: RoundedRectangle(cornerRadius: 6, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
            )

            HStack(spacing: 6) {
                statusItem("HDR", hdrLabel, ready: controller.snapshot.hdrEnabled == true)
                Spacer(minLength: 2)
                statusItem("Cam", cameraLabel, ready: controller.snapshot.cameraStatus == .ready)
                Spacer(minLength: 2)
                statusItem("DDC", displayLabel, ready: controller.snapshot.displayStatus == .ready)
            }
            .font(.caption.monospacedDigit())
        }
    }

    private func metricCell(_ title: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Text(value)
                .font(.callout.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    private func statusItem(_ title: String, _ value: String, ready: Bool) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(ready ? Color.green : Color.secondary.opacity(0.5))
                .frame(width: 6, height: 6)
                .accessibilityHidden(true)
            Text("\(title):")
                .foregroundStyle(.secondary)
            Text(value)
                .fontWeight(.medium)
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }

    private var footer: some View {
        HStack {
            Button("Quit") {
                NSApplication.shared.terminate(nil)
            }
            Spacer()
            Text("BetterDisplay DDC")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func percent(_ value: Int?) -> String {
        guard let value else { return "n/a" }
        return "\(value)%"
    }

    private var cameraLabel: String {
        switch controller.snapshot.cameraStatus {
        case .idle: return "idle"
        case .requesting: return "asking"
        case .ready: return "ready"
        case .denied: return "denied"
        case .failed: return "failed"
        }
    }

    private var displayLabel: String {
        switch controller.snapshot.displayStatus {
        case .unknown: return "unknown"
        case .ready: return "ready"
        case .unavailable: return "unavailable"
        }
    }

    private var hdrLabel: String {
        guard controller.snapshot.hdrAvailable else { return "unavailable" }
        guard controller.settings.allowHDRInBrightLight else { return "off" }
        if controller.snapshot.hdrEnabled == true { return "on" }
        return "armed"
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
    }
}

@main
struct AmbientDisplayApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var controller: AmbientDisplayController
    @StateObject private var updater = GitHubCommitUpdater(
        repository: "alexandryasukaitisss-cmd/ambient-display-macos",
        bundleName: "AmbientDisplay.app",
        executableName: "AmbientDisplay"
    )

    init() {
        let controller = AmbientDisplayController()
        _controller = StateObject(wrappedValue: controller)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            controller.start()
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(controller: controller, updater: updater)
        } label: {
            MenuBarStatusView(snapshot: controller.snapshot)
        }
        .menuBarExtraStyle(.window)
    }
}

/// Commits a typed value on submit or focus loss, so a partially typed number is never clamped
/// mid-entry.
private struct NumericField: View {
    @Binding var value: Double
    let range: ClosedRange<Int>
    let width: CGFloat
    let label: String
    @State private var text: String
    @FocusState private var focused: Bool

    init(value: Binding<Double>, range: ClosedRange<Int>, width: CGFloat, label: String) {
        _value = value
        self.range = range
        self.width = width
        self.label = label
        _text = State(initialValue: String(Int(value.wrappedValue.rounded())))
    }

    var body: some View {
        TextField("", text: $text)
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .frame(width: width)
            .focused($focused)
            .accessibilityLabel(label)
            .onSubmit(commit)
            .onChange(of: focused) { _, isFocused in if !isFocused { commit() } }
            .onChange(of: value) { _, newValue in if !focused { text = String(Int(newValue.rounded())) } }
    }

    private func commit() {
        let parsed = Int(text.trimmingCharacters(in: .whitespaces)) ?? Int(value.rounded())
        let clamped = min(max(parsed, range.lowerBound), range.upperBound)
        value = Double(clamped)
        text = String(clamped)
    }
}
