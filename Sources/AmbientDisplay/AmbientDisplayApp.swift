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
        VStack(alignment: .leading, spacing: 14) {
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
        .padding(16)
        .frame(width: 320)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: controller.snapshot.menuSymbol)
                .font(.title2)
                .foregroundStyle(controller.settings.enabled ? .blue : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text("Ambient Display")
                    .font(.headline)
                Text(controller.snapshot.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { controller.settings.enabled },
                set: { controller.setEnabled($0) }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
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
                .frame(width: 155)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Sensitivity")
                    Spacer()
                    Text("\(Int(controller.settings.maxDelta))")
                        .foregroundStyle(.secondary)
                }
                Slider(value: $controller.settings.maxDelta, in: 4...20, step: 1)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Sample Interval")
                    Spacer()
                    Text("\(Int(controller.settings.sampleInterval))s")
                        .foregroundStyle(.secondary)
                }
                Slider(
                    value: Binding(
                        get: { controller.settings.sampleInterval },
                        set: { controller.updateSampleInterval($0) }
                    ),
                    in: 5...30,
                    step: 1
                )
            }

            Toggle("Color temp estimate", isOn: $controller.settings.applyColorTemperature)
                .help("Experimental. BetterDisplay Pro may be required for software color temperature.")

            Toggle("HDR in direct sun", isOn: $controller.settings.allowHDRInBrightLight)
                .help("Optional. Requires a BetterDisplay-supported HDR monitor; turns off outside very bright daytime light.")

            Button("Recalibrate base") {
                controller.recalibrate()
            }
        }
    }

    private var readings: some View {
        VStack(alignment: .leading, spacing: 8) {
            reading("Ambient", "\(Int((controller.snapshot.sample.luminance * 100).rounded()))%")
            reading("Estimated CCT", "\(controller.snapshot.sample.estimatedKelvin)K")
            reading("Base", percent(controller.snapshot.baseBrightness))
            reading("Current", percent(controller.snapshot.currentBrightness))
            reading("Target", percent(controller.snapshot.targetBrightness))
            reading("HDR", hdrLabel)
            reading("Camera", cameraLabel)
            reading("Display", displayLabel)
        }
        .font(.callout)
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

    private func reading(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value)
                .foregroundStyle(.secondary)
                .lineLimit(1)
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
