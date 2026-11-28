import SwiftUI
import UIKit

/// SETTINGS — every setting lives here (her settings law:
/// never in a Me/Profile place; there is no Me screen in
/// Pace). Her name, the morning check-in time, the theme,
/// the notification switches, and her account. Every change
/// writes through the one settings door (write kind 11).
/// Text budget: 15 app words — labels only, values are data.
struct SettingsView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var theme: ThemeStore
    @State private var nameDraft: String = ""
    @State private var pause: Int = 0
    @State private var showDeleteConfirmation = false
    @State private var activeSheet: SettingsSheetRoute?
    @State private var exportMessage: String?
    @AppStorage("pace.tour.replay") private var replayCount = 0
    @AppStorage("pace.plan") private var savedPlan = "free"
    @AppStorage("pace.notif.start") private var startNudge = true
    @AppStorage("pace.notif.leaveBy") private var leaveBy = true
    @AppStorage("pace.notif.moveLeftovers") private var moveLeftovers = true
    @AppStorage("pace.notif.soundBuzz") private var soundBuzz = true
    @AppStorage("pace.notif.buddyTicks") private var buddyTicks = true
    @AppStorage("pace.notif.bodyDouble") private var bodyDouble = true
    @AppStorage("pace.notif.starter") private var starter = true
    @AppStorage("pace.notif.buffers") private var buffers = true
    @AppStorage("pace.notif.celebrate") private var celebrate = true
    @AppStorage("pace.notif.digest") private var digests = false
    @AppStorage("pace.notif.done") private var dayDone = false
    @AppStorage("pace.leaveby.on") private var legacyLeaveBy = true
    @AppStorage("pace.buffer.on") private var legacyBuffers = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Settings")
                        .font(.paceBody(12)).fontWeight(.bold)
                        .textCase(.uppercase).tracking(1.2)
                        .foregroundStyle(PaceColor.waterDeep)
                    Text("Yours to change.")
                        .font(.paceHeading(28)).fontWeight(.semibold)
                        .foregroundStyle(theme.inkOnBackground)
                        .accessibilityIdentifier("settings.title")
                }

                lookCard
                helperCard
                reminderCard
                planCard
                accountCard

                NotificationCheckCard()

                PaceCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Pause reminders", selection: $pause) {
                            Text("Off").tag(0)
                            Text("1 hour").tag(1)
                            Text("Today").tag(2)
                            Text("3 days").tag(3)
                        }
                        .font(.paceBody(14))
                        .accessibilityIdentifier("settings.pause")
                        .onChange(of: pause) { _, value in
                            let seconds: Double = value == 1 ? 3600 : value == 2 ? 86400 : value == 3 ? 259200 : 0
                            UserDefaults.standard.set(seconds == 0 ? 0 : Date().timeIntervalSince1970 + seconds,
                                                      forKey: "pace.pauseUntil")
                            refreshNotifications()
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(ThemedBackground())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("settings.screen")
        .onAppear {
            nameDraft = session.state?.profileName ?? ""
            if let state = session.state {
                if UserDefaults.standard.object(forKey: "pace.notif.start") == nil {
                    startNudge = state.settings.notifStart
                }
                if UserDefaults.standard.object(forKey: "pace.notif.morning") == nil {
                    UserDefaults.standard.set(state.settings.notifCheckin, forKey: "pace.notif.morning")
                }
                if UserDefaults.standard.object(forKey: "pace.notif.digest") == nil {
                    digests = state.settings.notifDigest
                }
                if UserDefaults.standard.object(forKey: "pace.notif.done") == nil {
                    dayDone = state.settings.notifDone
                }
            }
            if UserDefaults.standard.object(forKey: "pace.notif.leaveBy") == nil {
                leaveBy = legacyLeaveBy
            }
            if UserDefaults.standard.object(forKey: "pace.notif.buffers") == nil {
                let oldValue = UserDefaults.standard.object(forKey: "pace.buffer.on") as? Bool ?? true
                buffers = oldValue
                legacyBuffers = oldValue
            }
            if let until = UserDefaults.standard.object(forKey: "pace.pauseUntil") as? Double,
               until > Date().timeIntervalSince1970 {
                let remaining = until - Date().timeIntervalSince1970
                pause = remaining <= 3600 ? 1 : remaining <= 86400 ? 2 : 3
            }
        }
        .task(id: session.stateLoaded) {
            guard session.stateLoaded, let state = session.state else { return }
            _ = await NotificationScheduler.requestPermission()
            await NotificationScheduler.reschedule(state: state)
        }
        .onChange(of: startNudge) { _, _ in refreshNotifications() }
        .onChange(of: leaveBy) { _, value in
            legacyLeaveBy = value
            refreshNotifications()
        }
        .onChange(of: moveLeftovers) { _, _ in refreshNotifications() }
        .onChange(of: soundBuzz) { _, _ in refreshNotifications() }
        .onChange(of: buddyTicks) { _, _ in refreshNotifications() }
        .onChange(of: buffers) { _, value in
            legacyBuffers = value
            refreshNotifications()
        }
        .onChange(of: digests) { _, value in
            if session.state?.settings.notifDigest == value {
                UserDefaults.standard.set(value, forKey: "pace.notif.digest")
                refreshNotifications()
            } else {
                setSyncedNotif("digest", value)
            }
        }
        .onChange(of: dayDone) { _, value in
            if session.state?.settings.notifDone == value {
                UserDefaults.standard.set(value, forKey: "pace.notif.done")
                refreshNotifications()
            } else {
                setSyncedNotif("done", value)
            }
        }
        .onChange(of: session.state?.checkinTime) { _, _ in refreshNotifications() }
        .sheet(item: $activeSheet) { route in
            switch route {
            case .delete:
                DeleteAccountSheet()
            case .share(let url):
                ActivityShareSheet(items: [url])
            case .safari(let url):
                SafariView(url: url).ignoresSafeArea()
            }
        }
        .confirmationDialog("Delete everything?", isPresented: $showDeleteConfirmation) {
            Button("Continue to delete", role: .destructive) {
                activeSheet = .delete
            }
            Button("Keep my account", role: .cancel) { }
        } message: {
            Text("This removes your account and saved data.")
        }
    }

    private var lookCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeading("Look")
            HStack(spacing: 12) {
                themeChoice("White", key: "white", color: PaceColor.porcelain)
                themeChoice("Night", key: "dark", color: Color(hex: ThemeStore.darkSwatches[0]))
                themeChoice("Water", key: "brand", color: PaceColor.stillWater)
            }
            .accessibilityIdentifier("settings.theme")
            if theme.key == "dark" {
                HStack(spacing: 10) {
                    ForEach(Array([ThemeStore.darkSwatches[0], ThemeStore.darkSwatches[1], ThemeStore.darkSwatches[2], ThemeStore.darkSwatches[5]].enumerated()), id: \.offset) { index, hex in
                        Button { theme.setBackground(hex) } label: {
                            Circle().fill(Color(hex: hex)).frame(width: 28, height: 28)
                                .overlay(Circle().stroke(PaceColor.waterMid, lineWidth: 1))
                                .overlay(Circle().stroke(PaceColor.stillWater,
                                                         lineWidth: theme.background == Color(hex: hex) ? 3 : 0).padding(-4))
                        }
                        .buttonStyle(.plain).frame(minWidth: 40, minHeight: 40)
                        .accessibilityLabel("Background colour \(index + 1)")
                        .accessibilityIdentifier("settings.bg.\(index)")
                    }
                }
            }
        }
        .padding(16)
        .background(PaceColor.white)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(PaceColor.waterMid, lineWidth: 1))
    }

    private var helperCard: some View {
        settingsGroup("ADHD helpers") {
            SettingsToggleRow(title: "Body double", detail: "Skip sails beside you", isOn: $bodyDouble,
                              identifier: "settings.helper.bodyDouble")
            SettingsToggleRow(title: "5-minute starter", detail: "A small first step", isOn: $starter,
                              identifier: "settings.helper.starter")
            SettingsToggleRow(title: "Breathing gaps", detail: "10 min between blocks", isOn: $buffers,
                              identifier: "settings.helper.buffers")
            SettingsToggleRow(title: "Celebrate wins", detail: "Confetti + points", isOn: $celebrate,
                              identifier: "settings.helper.celebrate")
        }
    }

    private var reminderCard: some View {
        settingsGroup("Reminders") {
            HStack {
                Text("Morning check-in")
                    .font(.paceBody(14)).fontWeight(.semibold).foregroundStyle(PaceColor.pine)
                Spacer(minLength: 8)
                DatePicker("Check-in", selection: checkinBinding, displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .accessibilityLabel("Check-in time")
                    .accessibilityIdentifier("settings.checkinTime")
            }
            .frame(minHeight: 48)
            SettingsToggleRow(title: "Morning check-in", detail: "How do you feel?",
                              isOn: notifBinding("checkin", fallback: true),
                              identifier: "settings.notifCheckin")
            SettingsToggleRow(title: "Start in 5 min nudge", detail: "Before a planned step",
                              isOn: $startNudge, identifier: "settings.notifStart")
            SettingsToggleRow(title: "Leave-by alerts", detail: "For fixed things you cannot move",
                              isOn: $leaveBy, identifier: "settings.notifLeaveBy")
            SettingsToggleRow(title: "Move leftovers at night", detail: "A gentle wrap-up at 7:30 pm",
                              isOn: $moveLeftovers, identifier: "settings.notifMoveLeftovers")
            SettingsToggleRow(title: "Sound + buzz on tick", detail: nil, isOn: $soundBuzz,
                              identifier: "settings.notifSoundBuzz")
            SettingsToggleRow(title: "Buddy ticks", detail: "A friend finished a step",
                              isOn: $buddyTicks, identifier: "settings.notifBuddyTicks")
            Divider().overlay(PaceColor.lineMist)
            SettingsToggleRow(title: "Digests", detail: "A calm look at what is left",
                              isOn: $digests, identifier: "settings.notifDigest")
            SettingsToggleRow(title: "Day done", detail: "An evening note",
                              isOn: $dayDone, identifier: "settings.notifDone")
            NavigationLink {
                LeaveBySettingsView()
            } label: {
                HStack {
                    Text("Travel time and buffer").font(.paceBody(13)).foregroundStyle(PaceColor.waterDeep)
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(PaceColor.waterMid)
                }
                .frame(minHeight: 40)
            }
            .accessibilityIdentifier("settings.leaveByDetails")
        }
    }

    private var planCard: some View {
        PaceCard {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    sectionHeading("Plan")
                    Text(planSummary)
                        .font(.paceBody(14)).fontWeight(.semibold).foregroundStyle(PaceColor.pine)
                    Text("First month free")
                        .font(.paceBody(12)).foregroundStyle(PaceColor.softInk)
                }
                Spacer(minLength: 4)
                NavigationLink {
                    PlansView()
                } label: {
                    Text("Plans")
                        .font(.paceBody(14)).fontWeight(.bold).foregroundStyle(PaceColor.white)
                        .padding(.horizontal, 16).frame(minHeight: 42)
                        .background(PaceColor.pine)
                        .clipShape(Capsule())
                }
                .accessibilityIdentifier("settings.plans")
            }
        }
    }

    private var accountCard: some View {
        settingsGroup("Account") {
            HStack(spacing: 10) {
                Text("Name").font(.paceBody(14)).fontWeight(.semibold).foregroundStyle(PaceColor.pine)
                Spacer()
                TextField("Name", text: $nameDraft)
                    .font(.paceBody(14)).multilineTextAlignment(.trailing)
                    .textInputAutocapitalization(.words)
                    .accessibilityIdentifier("settings.name")
                Button("Save") { session.setProfileName(nameDraft) }
                    .font(.paceBody(13)).fontWeight(.semibold).foregroundStyle(PaceColor.waterDeep)
                    .accessibilityIdentifier("settings.saveName")
            }
            .frame(minHeight: 48)
            accountAction("Replay Skip's tour", icon: "play.circle") { replayCount += 1 }
                .accessibilityIdentifier("settings.tour")
            accountAction("Download my data", icon: "arrow.down.circle") { exportData() }
                .accessibilityIdentifier("settings.downloadData")
            if let exportMessage {
                Text(exportMessage).font(.paceBody(12)).foregroundStyle(PaceColor.softInk)
            }
            accountAction("Privacy policy", icon: "hand.raised") { activeSheet = .safari(PaceLinks.privacy) }
                .accessibilityIdentifier("settings.privacy")
            accountAction("Help and support", icon: "questionmark.circle") { activeSheet = .safari(PaceLinks.support) }
                .accessibilityIdentifier("settings.support")
            NavigationLink {
                ArchiveView()
            } label: {
                accountLabel("Archive", icon: "archivebox")
            }
            .accessibilityIdentifier("settings.archive")
            accountAction("Sign out", icon: "rectangle.portrait.and.arrow.right") { session.signOut() }
                .accessibilityIdentifier("settings.signOut")
            Button { showDeleteConfirmation = true } label: {
                accountLabel("Delete everything", icon: "trash")
                    .foregroundStyle(PaceColor.pine)
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .accessibilityIdentifier("settings.deleteAccount")
        }
    }

    private var planSummary: String {
        switch savedPlan {
        case "monthly": return "Pace Plus · A$4.99/month"
        case "yearly": return "Pace Plus · A$39.99/year"
        case "lifetime": return "Pace Plus · A$99.99 lifetime"
        default: return "Free forever"
        }
    }

    private var themeBinding: Binding<String> {
        Binding(
            get: { session.state?.theme ?? theme.key },
            set: { newKey in
                theme.apply(newKey)
                session.setTheme(newKey)
            }
        )
    }

    private var checkinBinding: Binding<Date> {
        Binding(
            get: {
                let parts = (session.state?.checkinTime ?? "08:00").split(separator: ":").compactMap { Int($0) }
                var comps = Calendar.current.dateComponents([.year, .month, .day], from: Date())
                comps.hour = parts.first ?? 8
                comps.minute = parts.count > 1 ? parts[1] : 0
                return Calendar.current.date(from: comps) ?? Date()
            },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                UserDefaults.standard.set(true, forKey: "pace.notif.morning")
                session.setCheckinTime(String(format: "%02d:%02d", c.hour ?? 8, c.minute ?? 0))
                refreshNotifications()
            }
        )
    }

    private func notifBinding(_ field: String, fallback: Bool) -> Binding<Bool> {
        Binding(
            get: {
                let localKey = field == "checkin" ? "pace.notif.morning" : "pace.notif.\(field)"
                if let localValue = UserDefaults.standard.object(forKey: localKey) as? Bool {
                    return localValue
                }
                guard let state = session.state else { return fallback }
                switch field {
                case "checkin": return state.settings.notifCheckin
                case "start": return state.settings.notifStart
                case "digest": return state.settings.notifDigest
                case "done": return state.settings.notifDone
                default: return fallback
                }
            },
            set: { on in
                let localKey = field == "checkin" ? "pace.notif.morning" : "pace.notif.\(field)"
                UserDefaults.standard.set(on, forKey: localKey)
                session.setNotif(field, on)
                refreshNotifications()
            }
        )
    }

    private func setSyncedNotif(_ field: String, _ on: Bool) {
        UserDefaults.standard.set(on, forKey: "pace.notif.\(field)")
        session.setNotif(field, on)
        refreshNotifications()
    }

    private func refreshNotifications() {
        guard let state = session.state else { return }
        Task { await NotificationScheduler.reschedule(state: state) }
    }

    @MainActor
    private func exportData() {
        guard let uid = session.userID else {
            exportMessage = "Sign in to download your data."
            return
        }
        exportMessage = nil
        Task {
            guard let data = await StateStore.exportStateJSON(uid: uid) else {
                exportMessage = "Could not prepare your data."
                return
            }
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Pace-data.json")
            do {
                try data.write(to: url, options: .atomic)
                activeSheet = .share(url)
            } catch {
                exportMessage = "Could not prepare your data."
            }
        }
    }

    private func themeChoice(_ title: String, key: String, color: Color) -> some View {
        Button { themeBinding.wrappedValue = key } label: {
            VStack(spacing: 5) {
                Circle().fill(color).frame(width: 38, height: 38)
                    .overlay(Circle().stroke(PaceColor.waterMid, lineWidth: 1))
                    .overlay(Circle().stroke(PaceColor.stillWater,
                                             lineWidth: themeBinding.wrappedValue == key ? 3 : 0).padding(-4))
                Text(title).font(.paceBody(10)).foregroundStyle(PaceColor.softInk)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }

    private func settingsGroup<Content: View>(_ title: String,
                                               @ViewBuilder content: () -> Content) -> some View {
        let built = content()
        return PaceCard {
            VStack(alignment: .leading, spacing: 6) {
                sectionHeading(title)
                built
            }
        }
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title).font(.paceBody(15)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
    }

    private func accountAction(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            accountLabel(title, icon: icon)
        }
        .buttonStyle(.plain)
    }

    private func accountLabel(_ title: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(PaceColor.waterMid)
            Text(title).font(.paceBody(14)).foregroundStyle(PaceColor.pine)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PaceColor.waterMid)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private enum SettingsSheetRoute: Identifiable {
    case delete
    case share(URL)
    case safari(URL)

    var id: String {
        switch self {
        case .delete: return "delete"
        case .share(let url): return "share.\(url.absoluteString)"
        case .safari(let url): return "safari.\(url.absoluteString)"
        }
    }
}

private struct SettingsToggleRow: View {
    let title: String
    let detail: String?
    @Binding var isOn: Bool
    let identifier: String

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.paceBody(14)).fontWeight(.semibold).foregroundStyle(PaceColor.pine)
                if let detail {
                    Text(detail).font(.paceBody(11)).foregroundStyle(PaceColor.softInk)
                }
            }
            Spacer(minLength: 6)
            Toggle(title, isOn: $isOn)
                .labelsHidden()
                .tint(PaceColor.stillWater)
                .accessibilityIdentifier(identifier)
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
    }
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) { }
}
