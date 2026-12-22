import SwiftUI
import ServiceManagement

struct Panel: View {
    @ObservedObject var model: Model
    private var running: Bool { model.report.running }
    private var paused: Bool { model.report.paused != nil }

    private var subtitle: String {
        switch model.report.paused {
        case .heat: return "Cooling down"
        case .unplugged: return "Connect power to resume"
        case .lowBattery: return "Battery at or below \(model.options.cutoff)%"
        case .unknownPower: return "Waiting for battery data"
        case nil: return running ? "Lid-close sleep disabled" : "No active session"
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text("StayUp").foregroundStyle(Color.primary).font(.system(size: 16, weight: .bold, design: .rounded))
            Spacer()
            if let level = model.sample.percent {
                Label("\(level)%", systemImage: "battery.\(min(100, (level+12)/25*25))percent")
            }
            Text(model.sample.pluggedIn.map { $0 ? "Power adapter" : "Battery" } ?? "Power unknown")
            Divider().frame(height: 12)
            Menu {
                Toggle("Launch at login", isOn: Binding(get: { model.login }, set: model.setLogin))
                    .disabled(!model.liveBuild)
                #if !INSTALLER_BUILD
                if let updater = model.updater {
                    Button("Check for updates…") { updater.checkForUpdates(nil) }
                }
                #endif
                Button("About StayUp") { NSApp.orderFrontStandardAboutPanel(nil) }
                Divider()
                if model.installed && !Bridge.packaged {
                    Button("Remove helper") { model.removeHelper() }
                        .disabled(running || model.sending || model.registering)
                }
                Button("Login Items settings…") { SMAppService.openSystemSettingsLoginItems() }
                Divider()
                Button("Quit StayUp") { model.quit() }.keyboardShortcut("q")
            } label: { Image(systemName: "gearshape") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Settings")
        }.font(.caption).foregroundStyle(.secondary)
    }

    private var scene: some View {
        ZStack(alignment: .leading) {
            Horizon(active: running && !paused, paused: paused)
            VStack(alignment: .leading, spacing: 5) {
                Text(paused ? "Paused" : running ? "Staying awake" : "Standby")
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                Text(subtitle).font(.callout).opacity(0.9)
                Spacer()
                if let seconds = model.remaining {
                    Label(String(format: "%d:%02d:%02d left", seconds/3600, seconds/60%60, seconds%60),
                          systemImage: "timer").monospacedDigit()
                } else {
                    Label(running ? "Until switched off" : "Keep awake with lid closed",
                          systemImage: running ? "infinity" : "laptopcomputer")
                }
            }.foregroundStyle(.white).padding(16).font(.caption.weight(.medium))
        }.frame(height: 124).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var setup: some View {
        VStack(alignment: .leading, spacing: 8) {
            if Bridge.packaged {
                Text("Helper unavailable").font(.headline)
                Text("Quit StayUp and run the StayUp installer again to repair the background helper.")
            } else if model.liveBuild {
                Text("One-time setup").font(.headline)
                Text("StayUp needs a background helper to control sleep. Allow it in Login Items when prompted.")
                Button(model.status == .requiresApproval ? "Open Login Items" : "Enable helper") {
                    model.register()
                }.buttonStyle(.borderedProminent)
            } else {
                Text("Preview build").font(.headline)
                Text("Explore the controls here. A signed build is required to change sleep and launch at login.")
            }
        }.font(.callout).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private func timerName(_ minutes: Int) -> String {
        if minutes == 0 { return "Never" }
        if minutes % 60 == 0 { return "\(minutes / 60) hr" }
        return "\(minutes) min"
    }

    private func row<Control: View>(_ symbol: String, _ name: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).foregroundStyle(.secondary).frame(width: 18)
            Text(name)
            Spacer()
            control().labelsHidden().accessibilityLabel(name)
        }.frame(minHeight: 24)
    }

    var body: some View {
        VStack(spacing: 13) {
            header
            scene
            if !model.installed { setup }
            if let message = model.message {
                HStack(alignment: .top) {
                    Text(message).font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button { model.message = nil } label: { Image(systemName: "xmark") }
                        .buttonStyle(.plain).accessibilityLabel("Dismiss")
                }.foregroundStyle(.orange)
            }
            row("power", "Keep awake") {
                Toggle("Keep awake", isOn: Binding(get: { running }, set: { model.send($0 ? .start : .stop) }))
                    .disabled(!model.installed || model.sending || model.registering)
            }.font(.headline)
            row("timer", "Turn off after") {
                Picker("Turn off after", selection: $model.options.durationMinutes) {
                    ForEach(Settings.timers, id: \.self) { Text(timerName($0)).tag($0) }
                }.fixedSize()
            }.disabled(model.sending)
            Divider()
            VStack(spacing: 9) {
                Text("SAFETY").font(.caption2.weight(.semibold)).tracking(1.4)
                    .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                row("bolt", "Only on external power") {
                    Toggle("Only on external power", isOn: $model.options.powerRequired)
                }
                row("thermometer.medium", "Pause when hot") {
                    Toggle("Pause when hot", isOn: $model.options.pauseWhenHot)
                }.help("Critical temperatures always pause StayUp.")
                row("battery.25percent", "Battery cutoff") {
                    Picker("Battery cutoff", selection: $model.options.cutoff) {
                        ForEach(Settings.thresholds, id: \.self) { Text("\($0)%").tag($0) }
                    }.fixedSize()
                }.disabled(model.options.powerRequired)
            }.disabled(model.sending)
            Divider()
            HStack {
                Circle().fill(model.installed ? Color.green : Color.orange).frame(width: 7, height: 7)
                Text(model.installed ? "Helper enabled" : "Helper off")
                Spacer()
                Text(model.sample.heat == .normal ? "Temperature normal" :
                        model.sample.heat == .warm ? "Warm" : "High temperature")
            }.font(.caption).foregroundStyle(.secondary)
        }.toggleStyle(.switch).controlSize(.regular).padding(16).frame(width: 338)
            .onAppear { model.panelOpen = true; model.poll() }
            .onDisappear { model.panelOpen = false }
    }
}
