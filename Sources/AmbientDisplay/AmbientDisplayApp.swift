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
    @AppStorage(AppLanguage.defaultsKey) private var appLanguage = AppLanguage.system.rawValue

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
        .frame(width: 344)
        .id(appLanguage)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: controller.snapshot.menuSymbol)
                .font(.title3.weight(.semibold))
                .foregroundStyle(controller.settings.enabled ? .blue : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Ambient Display")
                    .font(.headline)
                Text(localizedStatusMessage(controller.snapshot.statusMessage))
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
            .accessibilityLabel(L("Ambient display enabled", "Автояркость включена"))
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabeledContent(L("Display", "Монитор")) {
                TextField(L("Auto (External)", "Авто (внешний)"), text: Binding(
                    get: { controller.settings.displayName },
                    set: { controller.settings.displayName = $0 }
                ))
                .textFieldStyle(.roundedBorder)
                .frame(width: 165)
            }

            sliderRow(
                title: L("Sensitivity", "Чувствительность"),
                value: $controller.settings.maxDelta,
                range: 4...20,
                unit: "%"
            )

            sliderRow(
                title: L("Sample Interval", "Интервал опроса"),
                value: Binding(
                    get: { controller.settings.sampleInterval },
                    set: { controller.updateSampleInterval($0) }
                ),
                range: 5...30,
                unit: L("s", "с")
            )

            Toggle(L("Color temp estimate", "Оценка цветовой температуры"), isOn: $controller.settings.applyColorTemperature)
                .help(L("Experimental. BetterDisplay Pro may be required for software color temperature.", "Экспериментально. Для программной цветовой температуры может потребоваться BetterDisplay Pro."))

            Toggle(L("HDR in direct sun", "HDR при ярком солнце"), isOn: $controller.settings.allowHDRInBrightLight)
                .help(L("Optional. Requires a BetterDisplay-supported HDR monitor; turns off outside very bright daytime light.", "Опционально. Требуется HDR-монитор с поддержкой BetterDisplay; отключается вне яркого дневного света."))

            HStack(spacing: 8) {
                Button(L("Recalibrate base", "Перекалибровать базу")) {
                    controller.recalibrate()
                }
                .controlSize(.small)
                Spacer()
                Picker(L("Language", "Язык"), selection: $appLanguage) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.title).tag(lang.rawValue)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 112)
                .accessibilityLabel(L("Language", "Язык интерфейса"))
            }
        }
    }

    private func sliderRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Int>,
        unit: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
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
                metricCell(L("Ambient", "Свет"), "\(Int((controller.snapshot.sample.luminance * 100).rounded()))%")
                Divider().frame(height: 30)
                metricCell("CCT", "\(controller.snapshot.sample.estimatedKelvin)K")
                Divider().frame(height: 30)
                metricCell(L("Base", "База"), percent(controller.snapshot.baseBrightness))
                Divider().frame(height: 30)
                metricCell(L("Current", "Текущ."), percent(controller.snapshot.currentBrightness))
                Divider().frame(height: 30)
                metricCell(L("Target", "Цель"), percent(controller.snapshot.targetBrightness))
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
                statusItem(L("Cam", "Кам"), cameraLabel, ready: controller.snapshot.cameraStatus == .ready)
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
            Button(L("Quit", "Выйти")) {
                NSApplication.shared.terminate(nil)
            }
            .controlSize(.small)
            Spacer()
            Text("BetterDisplay DDC")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func localizedStatusMessage(_ raw: String) -> String {
        guard AppLanguage.current.isRussian else { return raw }
        switch raw {
        case "Paused": return "На паузе"
        case "Active": return "Активно"
        case "Waiting for camera permission": return "Ожидание доступа к камере"
        case "Camera access denied": return "Доступ к камере запрещён"
        case "Camera unavailable": return "Камера недоступна"
        case "Display unavailable": return "Монитор недоступен"
        default: return raw
        }
    }

    private func percent(_ value: Int?) -> String {
        guard let value else { return "—" }
        return "\(value)%"
    }

    private var cameraLabel: String {
        switch controller.snapshot.cameraStatus {
        case .idle: return L("idle", "ждёт")
        case .requesting: return L("asking", "запрос")
        case .ready: return L("ready", "ок")
        case .denied: return L("denied", "запрет")
        case .failed: return L("failed", "ошибка")
        }
    }

    private var displayLabel: String {
        switch controller.snapshot.displayStatus {
        case .unknown: return L("unknown", "нет")
        case .ready: return L("ready", "ок")
        case .unavailable: return L("unavailable", "нет")
        }
    }

    private var hdrLabel: String {
        guard controller.snapshot.hdrAvailable else { return L("unavailable", "нет") }
        guard controller.settings.allowHDRInBrightLight else { return L("off", "выкл") }
        if controller.snapshot.hdrEnabled == true { return L("on", "вкл") }
        return L("armed", "готов")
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
