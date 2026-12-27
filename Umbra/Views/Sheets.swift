import SwiftUI
import UmbraKit

/// Opens when you tap the date. Each day shows a dot in its recovery colour.
struct CalendarSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var month: DayKey?

    var body: some View {
        let shownMonth = month ?? model.selectedDay.firstOfMonth
        let calendar = model.calendar

        VStack(spacing: 20) {
            HStack {
                Button { month = shownMonth.adding(months: -1, calendar: calendar) } label: {
                    Image(systemName: "chevron.left").frame(width: 36, height: 36)
                }
                .accessibilityLabel("Previous month")
                Spacer()
                Text(MonthGrid.title(for: shownMonth, calendar: calendar, locale: .current))
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(1.8)
                Spacer()
                Button { month = shownMonth.adding(months: 1, calendar: calendar) } label: {
                    Image(systemName: "chevron.right").frame(width: 36, height: 36)
                }
                .accessibilityLabel("Next month")
                .disabled(shownMonth.firstOfMonth >= model.today.firstOfMonth)
            }
            .foregroundStyle(Theme.paper)
            .buttonStyle(.plain)

            HStack {
                ForEach(Array(MonthGrid.weekdaySymbols(calendar: calendar).enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.caption)
                        .foregroundStyle(Theme.mist)
                        .frame(maxWidth: .infinity)
                }
            }

            VStack(spacing: 8) {
                ForEach(Array(MonthGrid.weeks(for: shownMonth, calendar: calendar).enumerated()), id: \.offset) { _, week in
                    HStack {
                        ForEach(0..<7, id: \.self) { index in
                            if let day = week[index] {
                                DayCell(
                                    day: day,
                                    summary: model.summary(for: day),
                                    isSelected: day == model.selectedDay,
                                    isToday: day == model.today,
                                    isFuture: day > model.today,
                                    isTracked: model.trackedDays.contains(day)
                                ) {
                                    model.select(day)
                                    dismiss()
                                }
                            } else {
                                Color.clear.frame(maxWidth: .infinity, minHeight: 44)
                            }
                        }
                    }
                }
            }

            Button("Go to today") {
                model.select(model.today)
                dismiss()
            }
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(Theme.accent)

            Spacer(minLength: 0)
        }
        .padding(24)
        .accessibilityIdentifier("calendarSheet")
        .presentationDetents([.medium, .large])
        .presentationBackground(Theme.ink)
    }
}

private struct DayCell: View {
    let day: DayKey
    let summary: DaySummary?
    let isSelected: Bool
    let isToday: Bool
    let isFuture: Bool
    let isTracked: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 4) {
                Text("\(day.day)")
                    .font(.system(size: 15, weight: isToday ? .bold : .regular, design: .serif))
                    .foregroundStyle(isFuture ? Theme.mist.opacity(0.35) : Theme.paper)
                    .frame(width: 32, height: 32)
                    .background(isSelected ? Theme.cardRaised : Color.clear, in: Circle())
                    .overlay(Circle().stroke(isToday ? Theme.accent : Color.clear, lineWidth: 1))
                Circle()
                    .fill(summary?.recoveryZone.map { Theme.recovery($0) } ?? Color.clear)
                    .frame(width: 5, height: 5)
                    .overlay(Circle().stroke(isTracked ? Theme.paper : Color.clear, lineWidth: 0.5))
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
    }
}

/// Profile: a full page you open from the top-left button.
/// Big logo on top, your streaks, then plain rows. Tap a value and a small wheel slides up.
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var appeared = false
    @State private var showBody = false

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            PageHeader(title: "PROFILE", symbol: "chevron.left", id: "closeProfile") { dismiss() }

            ScrollView {
                VStack(spacing: 40) {
                    VStack(spacing: 14) {
                        // The mark in the colours of the app icon you picked.
                        Image(uiImage: Theme.logoMark)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 118, height: 118)
                            .logoShine(image: Theme.logoMark, size: 118)
                            .scaleEffect(appeared ? 1 : 0.85)
                        // The name in Comfortaa, the same as on the startup screen.
                        UmbraName()
                    }
                    // Room for the Coach's animal to fly all the way round.
                    .padding(.vertical, FlyingAnimal.room)
                    .frame(maxWidth: .infinity)
                    .overlay { FlyingAnimal() }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Umbra")
                    // The flying room already separates the logo from what's below it.
                    .padding(.bottom, -28)

                    HStack(spacing: 0) {
                        StreakNumber(value: model.currentStreak, label: "CURRENT STREAK")
                        Rectangle().fill(Theme.hairline).frame(width: 1, height: 44)
                        StreakNumber(value: model.longestStreak, label: "LONGEST STREAK")
                    }

                    ProfileSection(title: "ABOUT YOU") {
                        ProfilePhotoRow()
                        RowDivider()
                        ProfileRow(title: "Name") {
                            TextField("Your name", text: $model.profile.name)
                                .multilineTextAlignment(.trailing)
                                .foregroundStyle(Theme.mist)
                                .font(.umbraWide(15, .medium))
                        }
                        RowDivider()
                        WheelRow(title: "Born in", selection: $model.profile.birthYear, options: Array(1940...2015)) { String($0) }
                        RowDivider()
                        WheelRow(title: "Sex", selection: $model.profile.sex, options: Sex.allCases) { $0 == .male ? "Male" : "Female" }
                        RowDivider()
                        Button { showBody = true } label: {
                            ProfileRow(title: "Body") {
                                HStack(spacing: 6) {
                                    Text("\(Int(model.profile.heightCm.rounded())) cm · \(String(format: "%.1f", model.profile.weightKg)) kg")
                                        .font(.umbraWide(15, .medium))
                                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).opacity(0.6)
                                }
                                .foregroundStyle(Theme.mist)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("profileBody")
                        RowDivider()
                        SettingsLink(title: "What Umbra learned", detail: nil, id: "learnedRow") {
                            LearnedView()
                        }
                    }

                    ProfileSection(title: "SETTINGS") {
                        SettingsLink(title: "Coach", detail: model.localModel.isInstalled ? model.localModel.variant.title : "Not set up", id: "settingsCoach") {
                            SettingsPage(title: "COACH") {
                                ProfileSection(title: "COACH") {
                                    SettingsLink(title: "What Umbra knows", detail: model.settings.memoryEnabled ? "\(model.memory.entries.count)" : "Off", id: "memoryRow") {
                                        MemoryView()
                                    }
                                    RowDivider()
                                    ToggleRow(title: "Look things up online", isOn: $model.settings.webLookupEnabled, id: "webLookupToggle")
                                    Text("The Coach can search Wikipedia. Only the search words are sent, never your data.")
                                        .settingNote()
                                }

                                ProfileSection(title: "COACH AI") {
                                    if LocalModel.canRunSmarter {
                                        MenuRow(title: "Model", value: model.localModel.variant.title, id: "modelPicker") {
                                            ForEach(LocalModel.Variant.allCases) { variant in
                                                Button("\(variant.title) · \(variant.downloadSize)") { model.switchModel(to: variant) }
                                            }
                                        }
                                        RowDivider()
                                    }
                                    ProfileRow(title: "Umbra AI") {
                                        ModelSettingControl()
                                    }
                                    Text("\(model.localModel.variant.displayName), a free open model that runs on your iPhone. \(model.localModel.isInstalled ? "Downloaded" : "Not downloaded") · \(model.localModel.variant.downloadSize).")
                                        .settingNote()
                                }
                            }
                        }
                        RowDivider()
                        SettingsLink(title: "Notifications", detail: model.settings.notices.isEmpty ? "Off" : "\(model.settings.notices.count) on", id: "settingsNotifications") {
                            NotificationSettings()
                        }
                        RowDivider()
                        SettingsLink(title: "Appearance", detail: model.settings.look.title, id: "settingsAppearance") {
                            SettingsPage(title: "APPEARANCE") {
                                ProfileSection(title: "THEME") {
                                    ThemePicker()
                                }

                                ProfileSection(title: "BOTTOM BAR") {
                                    HStack(spacing: 8) {
                                        ForEach(BarGlass.allCases, id: \.self) { look in
                                            Chip(title: look.title, isOn: model.settings.barGlass == look, id: "barGlass-\(look.rawValue)") {
                                                withAnimation(.snappy) { model.settings.barGlass = look }
                                            }
                                        }
                                    }
                                    .padding(.vertical, 12)
                                    Text("How see-through the bar is. Look at the bar below while you choose.")
                                        .settingNote()
                                    // Following a scroll needs iOS 18.
                                    if #available(iOS 18.0, *) {
                                        RowDivider()
                                        ToggleRow(title: "Hide while scrolling", isOn: $model.settings.barHidesOnScroll, id: "barHidesToggle")
                                        Text("Scroll down and the bar slides away. Scroll up a little and it's back.")
                                            .settingNote()
                                    }
                                }

                                ProfileSection(title: "COACH") {
                                    CoachAnimalPicker()
                                    RowDivider()
                                    CoachBackdropPicker()
                                    RowDivider()
                                    MenuRow(title: "Coach button", value: model.settings.coachButtonStyle.title, id: "coachButtonPicker") {
                                        ForEach(CoachButtonStyle.allCases, id: \.self) { style in
                                            Button(style.title) { model.settings.coachButtonStyle = style }
                                        }
                                    }
                                }

                                ProfileSection(title: "APP ICON") {
                                    AppIconPicker()
                                    Text("Pick a theme and the icon changes with it. You can still choose another one here.")
                                        .settingNote()
                                }

                                ProfileSection(title: "PAGES") {
                                    MenuRow(title: "Sleep planner", value: model.settings.sleepPlannerStyle.title, id: "plannerStylePicker") {
                                        ForEach(SleepPlannerStyle.allCases, id: \.self) { style in
                                            Button(style.title) { model.settings.sleepPlannerStyle = style }
                                        }
                                    }
                                    RowDivider()
                                    MenuRow(title: "Health animation", value: model.settings.vortexStyle.title, id: "vortexPicker") {
                                        ForEach(VortexStyle.allCases, id: \.self) { style in
                                            Button(style.title) { model.settings.vortexStyle = style }
                                        }
                                    }
                                    RowDivider()
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Text("Animation slope")
                                                .font(.umbraWide(15, .semibold))
                                                .foregroundStyle(Theme.paper)
                                            Spacer()
                                            Text("\(Int(model.settings.vortexTilt))°")
                                                .font(.umbraWide(15, .medium))
                                                .foregroundStyle(Theme.mist)
                                                .monospacedDigit()
                                        }
                                        Slider(value: $model.settings.vortexTilt, in: AppSettings.vortexTiltRange, step: 1)
                                            .tint(Theme.accent)
                                            .accessibilityIdentifier("vortexTiltSlider")
                                    }
                                    .padding(.vertical, 14)
                                }
                            }
                        }
                        RowDivider()
                        SettingsLink(title: "Training", detail: nil, id: "settingsTraining") {
                            SettingsPage(title: "TRAINING") {
                                ProfileSection(title: "INJURIES") {
                                    ToggleRow(title: "Injuries page", isOn: $model.settings.injuriesEnabled, id: "injuriesToggle")
                                    Text("Log where it hurts, and Umbra trains around it. Off hides the page and stops changing your training; your log stays.")
                                        .settingNote()
                                    if model.settings.injuriesEnabled {
                                        RowDivider()
                                        ToggleRow(title: "Find the cause", isOn: $model.settings.bodyChecksEnabled, id: "bodyChecksToggle")
                                        Text("Small tests that help you find out which muscle, tendon or joint is behind a sore spot. A direction, not a diagnosis.")
                                            .settingNote()
                                    }
                                }
                                ProfileSection(title: "SHOES") {
                                    ToggleRow(title: "Shoe advice", isOn: $model.settings.shoeGuideEnabled, id: "shoeGuideToggle")
                                    Text("What to look for in a shoe, for your feet and your sport. Shows in Training, at the bottom of Workouts.")
                                        .settingNote()
                                }
                            }
                        }
                        RowDivider()
                        SettingsLink(title: "Kitchen", detail: model.settings.kitchenEnabled ? "On" : "Off", id: "settingsKitchen") {
                            SettingsPage(title: "KITCHEN") {
                                ProfileSection(title: "KITCHEN") {
                                    ToggleRow(title: "Kitchen", isOn: $model.settings.kitchenEnabled, id: "kitchenToggle")
                                    Text("Save recipes from Instagram, TikTok and YouTube. Off hides it; your recipes stay.")
                                        .settingNote()
                                }
                                if model.settings.kitchenEnabled {
                                    ProfileSection(title: "SHOPPING") {
                                        ToggleRow(title: "Shopping list", isOn: $model.settings.shoppingEnabled, id: "shoppingToggle")
                                        Text("Your ingredients on one list, with the name on the shelf and where to find it: Colruyt, Albert Heijn or ALDI. Off hides it; your list stays.")
                                            .settingNote()
                                    }
                                    ProfileSection(title: "INGREDIENTS") {
                                        ToggleRow(title: "Dutch names button", isOn: $model.settings.dutchNamesEnabled, id: "dutchNamesToggle")
                                        Text("Shows an EN | NL button on recipes, so you can see what ingredients are called in Dutch shops. Off hides the button.")
                                            .settingNote()
                                    }
                                }
                            }
                        }
                        RowDivider()
                        SettingsLink(title: "Data and help", detail: nil, id: "settingsData") {
                            SettingsPage(title: "DATA AND HELP") {
                                ProfileSection(title: "BATTERY") {
                                    SettingsLink(title: "Battery and phone", detail: model.band.batteryLog.average.map { LoadView.days($0.days) }, id: "loadRow") {
                                        LoadView()
                                    }
                                }

                                ProfileSection(title: "YOUR NUMBERS AS A FILE") {
                                    DayExportRow()
                                }

                                ProfileSection(title: "RAW BAND DATA") {
                                    RawDataRows()
                                }

                                ProfileSection(title: "BACKUP") {
                                    BackupRows()
                                }

                                ProfileSection(title: "TROUBLESHOOTING") {
                                    LogRows()
                                    RowDivider()
                                    ProfileRow(title: "Version") {
                                        Text("Beta \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?")")
                                            .font(.umbraWide(15, .medium))
                                            .foregroundStyle(Theme.mist)
                                    }
                                    .accessibilityIdentifier("appVersion")
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
                // Room for the floating tab bar, so the last rows can scroll clear of it.
                .padding(.bottom, 140)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared ? 0 : 14)
            }
            .scrollIndicators(.hidden)
            .hidesBarOnScroll()
        }
        .fullScreenCover(isPresented: $showBody) { BodyTrendView() }
        .background(Theme.ink.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { appeared = true }
        }
    }
}

/// A settings row that opens its own page, so Profile stays short.
struct SettingsLink<Destination: View>: View {
    let title: String
    let detail: String?
    let id: String
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink {
            destination().toolbar(.hidden, for: .navigationBar)
        } label: {
            ProfileRow(title: title) {
                HStack(spacing: 6) {
                    if let detail {
                        Text(detail)
                            .font(.umbraWide(15, .medium))
                            .foregroundStyle(Theme.mist)
                    }
                    Chevron()
                }
            }
        }
        .accessibilityIdentifier(id)
    }
}

/// One settings page: a back arrow, a title and its sections.
struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(title: title, symbol: "chevron.left", id: "closeSettingsPage") { dismiss() }

            ScrollView {
                VStack(spacing: 40) {
                    content()
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
            .hidesBarOnScroll()
        }
        .background(Theme.ink.ignoresSafeArea())
    }
}

private struct StreakNumber: View {
    let value: Int
    let label: String

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(value > 0 ? Theme.accent : Theme.mist)
                Text("\(value)")
                    .font(.umbraNumber(32))
                    .foregroundStyle(Theme.paper)
            }
            Text(label)
                .font(.umbraWide(11))
                .tracking(1.4)
                .foregroundStyle(Theme.mist)
        }
        .frame(maxWidth: .infinity)
    }
}

/// Download, progress or remove for Umbra's own AI model.
private struct ModelSettingControl: View {
    @Environment(AppModel.self) private var model
    @State private var confirmRemove = false

    var body: some View {
        let local = model.localModel
        Group {
            switch local.state {
            case .downloading(let fraction):
                Text("\(Int(fraction * 100))%")
                    .font(.umbraNumber(15))
                    .foregroundStyle(Theme.mist)
            case .loading:
                ProgressView().tint(Theme.mist)
            case _ where local.isInstalled:
                Button("Remove") { confirmRemove = true }
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.mist)
            default:
                Button("Download") { local.install() }
                    .font(.umbraWide(14, .semibold))
                    .foregroundStyle(Theme.accent)
                    .accessibilityIdentifier("profileDownloadModel")
            }
        }
        .confirmationDialog("Remove Umbra AI?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove (frees \(local.variant.downloadSize))", role: .destructive) { withAnimation(.snappy) { model.removeLocalModel() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The Coach needs it to chat. You can download it again anytime.")
        }
    }
}

private struct NotificationSettings: View {
    var body: some View {
        SettingsPage(title: "NOTIFICATIONS") {
            ProfileSection(title: "ONLY WHAT MATTERS") {
                ForEach(Notice.allCases) { NoticeRow(notice: $0) }
            }
            Text("The morning message comes once, and an unusual night replaces it. The phone alarm that backs up your wake-up alarm is separate.")
                .font(.footnote)
                .foregroundStyle(Theme.mist)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// One notification: what it is, when it comes, and its switch.
private struct NoticeRow: View {
    @Environment(AppModel.self) private var model
    let notice: Notice

    var body: some View {
        let isOn = Binding(
            get: { model.settings.notices.contains(notice) },
            set: { on in
                if on { model.settings.notices.insert(notice) } else { model.settings.notices.remove(notice) }
            }
        )
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(notice.title).font(.umbraWide(15, .semibold)).foregroundStyle(Theme.paper)
                    Text(notice.detail).font(.footnote).foregroundStyle(Theme.mist).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Toggle("", isOn: isOn)
                    .labelsHidden()
                    .tint(Theme.accent)
                    .accessibilityLabel(notice.title)
                    .accessibilityIdentifier("notice-\(notice.rawValue)")
            }
            .padding(.vertical, 14)
            RowDivider()
        }
    }
}

/// One day in one small file: heart rate, HRV, movement and skin temperature per minute, plus Umbra's numbers.
private struct DayExportRow: View {
    @Environment(AppModel.self) private var model
    @State private var file: SharedFile?
    @State private var working: AppModel.ExportSpan?
    @State private var failed = false

    var body: some View {
        ForEach([AppModel.ExportSpan.last24Hours, .last7Days], id: \.self) { span in
            Button {
                working = span
                Task {
                    do {
                        file = SharedFile(url: try await model.export(span))
                        failed = false
                    } catch {
                        failed = true
                    }
                    working = nil
                }
            } label: {
                ProfileRow(title: span == .last24Hours ? "Share last 24 hours" : "Share last 7 days") {
                    if working == span {
                        ProgressView().tint(Theme.accent)
                    } else {
                        RowIcon(symbol: "square.and.arrow.up")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(working != nil)
            .accessibilityIdentifier(span == .last24Hours ? "shareDay" : "shareWeek")
            RowDivider()
        }
        Button {
            do {
                file = SharedFile(url: try model.exportStats())
                failed = false
            } catch {
                failed = true
            }
        } label: {
            ProfileRow(title: "Share app stats, 30 days") {
                RowIcon(symbol: "tablecells")
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("shareStats")
        RowDivider()
        Text(failed ? "Couldn't make the file. Try again." : "The first two have what the band measured per minute, plus what Umbra worked out how your band's battery did and what Umbra asked of your iPhone each day. App stats is a table with the numbers you see on your dashboard, one line per day. Yesterday and the tables are also saved by themselves in Files, in the folder Umbra → Day files. Your name isn't in them.")
            .font(.footnote)
            .foregroundStyle(failed ? Theme.amber : Theme.mist)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .shareSheet($file)
    }
}

/// Export or clear Umbra's error log (crashes, AI and band problems). See `AppLog`.
private struct LogRows: View {
    @Environment(AppModel.self) private var model
    @State private var file: SharedFile?
    @State private var confirmClear = false

    var body: some View {
        Button {
            let ai = "Coach AI: \(model.localModel.variant.displayName) · \(model.companionStatus)"
            file = SharedFile(url: AppLog.exportFile(extra: ai + "\n" + model.batteryReport))
        } label: {
            ProfileRow(title: "Export error log") {
                RowIcon(symbol: "square.and.arrow.up")
            }
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("exportLog")
        RowDivider()
        Button { confirmClear = true } label: {
            ProfileRow(title: "Clear error log") { EmptyView() }
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier("clearLog")
        Text("If something goes wrong, export the log. It says what Umbra was doing and why it closed, and how your band's battery did each day.")
            .settingNote()
            .shareSheet($file)
            .confirmationDialog("Clear the error log?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear", role: .destructive) { AppLog.clear() }
                Button("Cancel", role: .cancel) {}
            }
    }
}

/// Every byte from the band is kept, so later versions can re-read old days.
private struct RawDataRows: View {
    @Environment(AppModel.self) private var model
    @State private var size: Int64?
    @State private var working = false
    @State private var result: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ProfileRow(title: "Stored") {
                Text(size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "…")
                    .font(.umbraNumber(15))
                    .foregroundStyle(Theme.mist)
            }
            RowDivider()
            Button {
                working = true
                Task {
                    let found = await model.rebuildFromRaw()
                    result = "Re-read \(found.formatted()) readings."
                    working = false
                    size = await Self.storedBytes(model.raw)
                }
            } label: {
                HStack {
                    Text(working ? "Re-reading…" : "Re-read band data")
                        .font(.umbraWide(15, .semibold))
                        .foregroundStyle(Theme.accent)
                    Spacer()
                    if working { ProgressView().tint(Theme.accent) }
                }
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(working)
            .accessibilityIdentifier("rebuildFromRaw")
            Text(result ?? "Everything the band sends is kept, compressed, by day, in the Files app: On My iPhone → Umbra → Raw band data. After an update that reads more from the band, tap Re-read so your old days get the new numbers too.")
                .settingNote()
        }
        .task { size = await Self.storedBytes(model.raw) }
    }

    /// Measured off the main thread: the recorder may be compressing a file right now.
    private static func storedBytes(_ raw: RawRecorder) async -> Int64 {
        await Task.detached(priority: .utility) { raw.totalBytes() }.value
    }
}
