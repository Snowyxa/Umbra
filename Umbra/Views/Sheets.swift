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
                Spacer()
                Text(MonthGrid.title(for: shownMonth, calendar: calendar, locale: .current))
                    .font(.system(size: 14, weight: .semibold))
                    .tracking(1.8)
                Spacer()
                Button { month = shownMonth.adding(months: 1, calendar: calendar) } label: {
                    Image(systemName: "chevron.right").frame(width: 36, height: 36)
                }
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
    /// One flight shared by the shadow (behind the logo) and its speech bubble (above it).
    @State private var shadowSeed = UInt64.random(in: 0...UInt64.max)
    @State private var shadowStart = Date()
    /// Set by the app icon picker, so the logo here follows the icon.
    @AppStorage(AppIconPicker.storageKey) private var appIconID = AppIconPicker.currentID

    var body: some View {
        @Bindable var model = model
        let height = Binding<Int>(
            get: { Int(model.profile.heightCm.rounded()) },
            set: { model.profile.heightCm = Double($0) }
        )
        let weight = Binding<Double>(
            get: { (model.profile.weightKg * 10).rounded() / 10 },
            set: { model.profile.weightKg = $0 }
        )
        let part: (WritableKeyPath<BodyComposition, Double?>) -> Binding<Double?> = { key in
            Binding(
                get: { (model.profile.bodyComposition?[keyPath: key] ?? nil).map { ($0 * 10).rounded() / 10 } },
                set: { value in
                    var body = model.profile.bodyComposition ?? BodyComposition()
                    body[keyPath: key] = value
                    model.profile.bodyComposition = body.isEmpty ? nil : body
                }
            )
        }
        let tenths: (ClosedRange<Double>) -> [Double?] = { range in
            [nil] + Array(stride(from: Int(range.lowerBound * 10), through: Int(range.upperBound * 10), by: 1)).map { Double($0) / 10 }
        }
        let percent: (Double?) -> String = { value in value.map { String(format: "%.1f %%", $0) } ?? "Not set" }

        VStack(spacing: 0) {
            ZStack {
                Text("PROFILE")
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                    .accessibilityIdentifier("closeProfile")
                    Spacer()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            ScrollView {
                VStack(spacing: 40) {
                    VStack(spacing: 14) {
                        // The mark in the colours of the app icon you picked.
                        Image(uiImage: Theme.logoMark(appIconID: appIconID))
                            .resizable()
                            .scaledToFit()
                            .frame(width: 118, height: 118)
                            .logoShine(image: Theme.logoMark(appIconID: appIconID), size: 118)
                            .scaleEffect(appeared ? 1 : 0.85)
                        // The name in Comfortaa, the same as on the startup screen.
                        UmbraName()
                    }
                    // Room above the U, so the shadow can dive in from the top without leaving the page.
                    .padding(.top, 48)
                    .frame(maxWidth: .infinity)
                    // The shadow floats behind the logo, so it seems to pass through the U;
                    // its speech bubble floats above, so the U never covers the words.
                    .background {
                        GeometryReader { geometry in
                            FloatingShadow(logoCenter: CGPoint(x: geometry.size.width / 2, y: 48 + 59), logoSize: 118,
                                           lines: model.shadowLines, layer: .shadow, seed: shadowSeed, started: shadowStart)
                        }
                    }
                    .overlay {
                        GeometryReader { geometry in
                            FloatingShadow(logoCenter: CGPoint(x: geometry.size.width / 2, y: 48 + 59), logoSize: 118,
                                           lines: model.shadowLines, layer: .bubble, seed: shadowSeed, started: shadowStart)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Umbra")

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
                    }

                    ProfileSection(title: "YOUR BODY") {
                        WheelRow(title: "Height", selection: height, options: Array(140...220)) { "\($0) cm" }
                        RowDivider()
                        WheelRow(title: "Weight", selection: weight,
                                 options: Array(stride(from: 400, through: 1500, by: 1)).map { Double($0) / 10 }) { String(format: "%.1f kg", $0) }
                        RowDivider()
                        WheelRow(title: "Body fat", selection: part(\.fatPercent), options: tenths(BodyComposition.fatRange), label: percent)
                        RowDivider()
                        WheelRow(title: "Muscle", selection: part(\.musclePercent), options: tenths(BodyComposition.muscleRange), label: percent)
                        RowDivider()
                        WheelRow(title: "Bone", selection: part(\.bonePercent), options: tenths(BodyComposition.boneRange), label: percent)
                        if let body = model.profile.bodyComposition, !body.isEmpty {
                            CompositionBar(weightKg: model.profile.weightKg, composition: body)
                                .padding(.vertical, 12)
                        }
                        RowDivider()
                        ProfileRow(title: "Resting burn") {
                            Text("\(Int(model.restingBurn.kcal)) kcal a day")
                                .font(.umbraWide(15, .medium))
                                .foregroundStyle(Theme.mist)
                                .accessibilityIdentifier("restingBurn")
                        }
                        RowDivider()
                        ProfileRow(title: "Max heart rate") {
                            Text("\(Int(model.profile.maxHeartRate(on: Date(), calendar: model.calendar))) bpm")
                                .font(.umbraWide(15, .medium))
                                .foregroundStyle(Theme.mist)
                        }
                        Text(model.profile.bodyComposition?.fatPercent == nil
                             ? "Add your body fat % from the gym scale for more precise calories: muscle burns more than fat, so two people with the same weight can burn very differently."
                             : (model.profile.bodyComposition?.isValid == false
                                ? "Those numbers add up to more than 100%. Check them: calories use your weight for now."
                                : "Calories use your fat-free mass (Cunningham), so your muscle counts. Scales aren't perfect, but the same scale shows your trend well."))
                            .font(.footnote)
                            .foregroundStyle(Theme.mist)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.bottom, 6)
                    }

                    ProfileSection(title: "SETTINGS") {
                        SettingsLink(title: "Coach", detail: model.localModel.isInstalled ? model.localModel.variant.title : "Not set up", id: "settingsCoach") {
                            SettingsPage(title: "COACH") {
                                ProfileSection(title: "COACH") {
                                    AvatarSettingRow()
                                    RowDivider()
                                    if !model.avatar.isCustom {
                                        ProfileRow(title: "Coach button") {
                                            Menu {
                                                ForEach(CoachButtonStyle.allCases, id: \.self) { style in
                                                    Button(style.title) { model.settings.coachButtonStyle = style }
                                                }
                                            } label: {
                                                HStack(spacing: 4) {
                                                    Text(model.settings.coachButtonStyle.title)
                                                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 11))
                                                }
                                                .font(.umbraWide(15, .medium))
                                                .foregroundStyle(Theme.accent)
                                            }
                                            .accessibilityIdentifier("coachButtonPicker")
                                        }
                                        RowDivider()
                                    }
                                    NavigationLink {
                                        MemoryView().toolbar(.hidden, for: .navigationBar)
                                    } label: {
                                        ProfileRow(title: "What Umbra knows") {
                                            HStack(spacing: 6) {
                                                Text(model.settings.memoryEnabled ? "\(model.memory.entries.count)" : "Off")
                                                    .font(.umbraWide(15, .medium))
                                                    .foregroundStyle(Theme.mist)
                                                Image(systemName: "chevron.right")
                                                    .font(.system(size: 12, weight: .semibold))
                                                    .foregroundStyle(Theme.mist)
                                            }
                                        }
                                    }
                                    .accessibilityIdentifier("memoryRow")
                                    RowDivider()
                                    ProfileRow(title: "Look things up online") {
                                        Toggle("", isOn: $model.settings.webLookupEnabled)
                                            .labelsHidden()
                                            .tint(Theme.accent)
                                            .accessibilityIdentifier("webLookupToggle")
                                    }
                                    Text("The Coach can search Wikipedia. Only the search words are sent, never your data.")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.mist)
                                        .padding(.bottom, 6)
                                }

                                ProfileSection(title: "COACH AI") {
                                    if LocalModel.canRunSmarter {
                                        ProfileRow(title: "Model") {
                                            Menu {
                                                ForEach(LocalModel.Variant.allCases) { variant in
                                                    Button("\(variant.title) · \(variant.downloadSize)") { model.switchModel(to: variant) }
                                                }
                                            } label: {
                                                HStack(spacing: 4) {
                                                    Text(model.localModel.variant.title)
                                                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 11))
                                                }
                                                .font(.umbraWide(15, .medium))
                                                .foregroundStyle(Theme.accent)
                                            }
                                            .accessibilityIdentifier("modelPicker")
                                        }
                                        RowDivider()
                                    }
                                    ProfileRow(title: "Umbra AI") {
                                        ModelSettingControl()
                                    }
                                    Text("\(model.localModel.variant.displayName), a free open model that runs on your iPhone. \(model.localModel.isInstalled ? "Downloaded" : "Not downloaded") · \(model.localModel.variant.downloadSize).")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.mist)
                                        .padding(.bottom, 6)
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

                                ProfileSection(title: "HEALTH ANIMATION") {
                                    ProfileRow(title: "Shape") {
                                        Menu {
                                            ForEach(VortexStyle.allCases, id: \.self) { style in
                                                Button(style.title) { model.settings.vortexStyle = style }
                                            }
                                        } label: {
                                            HStack(spacing: 4) {
                                                Text(model.settings.vortexStyle.title)
                                                Image(systemName: "chevron.up.chevron.down").font(.system(size: 11))
                                            }
                                            .font(.umbraWide(15, .medium))
                                            .foregroundStyle(Theme.accent)
                                        }
                                        .accessibilityIdentifier("vortexPicker")
                                    }
                                    RowDivider()
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack {
                                            Text("Slope")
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
                                    Text("Left: tipped up towards you, like a hill in front of you. Right: flatter, more from the side. Vortex is a spiral galaxy. Stellarator is the twisted ring of a fusion reactor, with the dots flowing along its field lines.")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.mist)
                                        .padding(.bottom, 6)
                                }

                                ProfileSection(title: "APP ICON") {
                                    AppIconPicker()
                                }
                            }
                        }
                        RowDivider()
                        SettingsLink(title: "Training", detail: nil, id: "settingsTraining") {
                            SettingsPage(title: "TRAINING") {
                                ProfileSection(title: "INJURIES") {
                                    ProfileRow(title: "Injuries page") {
                                        Toggle("", isOn: $model.settings.injuriesEnabled)
                                            .labelsHidden()
                                            .tint(Theme.accent)
                                            .accessibilityIdentifier("injuriesToggle")
                                    }
                                    Text("Log where it hurts, and Umbra trains around it. Off hides the page and stops changing your training; your log stays.")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.mist)
                                        .padding(.bottom, 6)
                                    if model.settings.injuriesEnabled {
                                        RowDivider()
                                        ProfileRow(title: "Find the cause") {
                                            Toggle("", isOn: $model.settings.bodyChecksEnabled)
                                                .labelsHidden()
                                                .tint(Theme.accent)
                                                .accessibilityIdentifier("bodyChecksToggle")
                                        }
                                        Text("Small tests that help you find out which muscle, tendon or joint is behind a sore spot. A direction, not a diagnosis.")
                                            .font(.footnote)
                                            .foregroundStyle(Theme.mist)
                                            .padding(.bottom, 6)
                                    }
                                }
                                ProfileSection(title: "SHOES") {
                                    ProfileRow(title: "Shoe advice") {
                                        Toggle("", isOn: $model.settings.shoeGuideEnabled)
                                            .labelsHidden()
                                            .tint(Theme.accent)
                                            .accessibilityIdentifier("shoeGuideToggle")
                                    }
                                    Text("What to look for in a shoe, for your feet and your sport. Shows in Training, under Gym and plan.")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.mist)
                                        .padding(.bottom, 6)
                                }
                            }
                        }
                        RowDivider()
                        SettingsLink(title: "Kitchen", detail: model.settings.kitchenEnabled ? "On" : "Off", id: "settingsKitchen") {
                            SettingsPage(title: "KITCHEN") {
                                ProfileSection(title: "KITCHEN") {
                                    ProfileRow(title: "Kitchen") {
                                        Toggle("", isOn: $model.settings.kitchenEnabled)
                                            .labelsHidden()
                                            .tint(Theme.accent)
                                            .accessibilityIdentifier("kitchenToggle")
                                    }
                                    Text("Save recipes from Instagram, TikTok and YouTube, and log what you ate. Off hides it; your recipes stay.")
                                        .font(.footnote)
                                        .foregroundStyle(Theme.mist)
                                        .padding(.bottom, 6)
                                }
                                if model.settings.kitchenEnabled {
                                    ProfileSection(title: "SHOPPING") {
                                        ProfileRow(title: "Shopping list") {
                                            Toggle("", isOn: $model.settings.shoppingEnabled)
                                                .labelsHidden()
                                                .tint(Theme.accent)
                                                .accessibilityIdentifier("shoppingToggle")
                                        }
                                        Text("Put ingredients on one list and look them up in your shops. Off hides it; your list stays.")
                                            .font(.footnote)
                                            .foregroundStyle(Theme.mist)
                                            .padding(.bottom, 6)
                                    }
                                    ProfileSection(title: "INGREDIENTS") {
                                        ProfileRow(title: "Dutch names button") {
                                            Toggle("", isOn: $model.settings.dutchNamesEnabled)
                                                .labelsHidden()
                                                .tint(Theme.accent)
                                                .accessibilityIdentifier("dutchNamesToggle")
                                        }
                                        Text("Shows an EN | NL button on recipes, so you can see what ingredients are called in Dutch shops. Off hides the button.")
                                            .font(.footnote)
                                            .foregroundStyle(Theme.mist)
                                            .padding(.bottom, 6)
                                    }
                                }
                            }
                        }
                        RowDivider()
                        SettingsLink(title: "Data and help", detail: nil, id: "settingsData") {
                            SettingsPage(title: "DATA AND HELP") {
                                ProfileSection(title: "DAY FILE FOR CLAUDE") {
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
        }
        .background(Theme.ink.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            withAnimation(.spring(response: 0.55, dampingFraction: 0.85)) { appeared = true }
        }
    }
}

/// A settings row that opens its own page, so Profile stays short.
private struct SettingsLink<Destination: View>: View {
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
                    Image(systemName: "chevron.right")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.mist)
                }
            }
        }
        .accessibilityIdentifier(id)
    }
}

/// One settings page: a back arrow, a title and its sections.
private struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Text(title)
                    .font(.umbraWide(14))
                    .tracking(1.6)
                    .foregroundStyle(Theme.paper)
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Theme.accent)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Back")
                    .accessibilityIdentifier("closeSettingsPage")
                    Spacer()
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 4)

            ScrollView {
                VStack(spacing: 40) {
                    content()
                }
                .padding(.horizontal, 24)
                .padding(.top, 16)
                .padding(.bottom, 140)
            }
            .scrollIndicators(.hidden)
        }
        .background(Theme.ink.ignoresSafeArea())
    }
}

/// A small heading with its rows underneath. No boxes.
private struct ProfileSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.umbraWide(12))
                .tracking(1.6)
                .foregroundStyle(Theme.mist)
                .padding(.bottom, 4)
            content()
        }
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

struct ProfileRow<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack {
            Text(title)
                .font(.umbraWide(15, .semibold))
                .foregroundStyle(Theme.paper)
            Spacer(minLength: 16)
            trailing()
        }
        .padding(.vertical, 16)
    }
}

/// A row that slides up a small wheel picker when tapped.
private struct WheelRow<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    @State private var isPicking = false

    var body: some View {
        Button { isPicking = true } label: {
            HStack {
                Text(title)
                    .font(.umbraWide(15, .semibold))
                    .foregroundStyle(Theme.paper)
                Spacer(minLength: 16)
                Text(label(selection))
                    .font(.umbraWide(15, .medium))
                    .foregroundStyle(Theme.mist)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.mist.opacity(0.6))
            }
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("row-\(title)")
        .sheet(isPresented: $isPicking) {
            WheelPickerSheet(title: title, selection: $selection, options: options, label: label)
                .presentationDetents([.height(300)])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.card)
                .presentationCornerRadius(24)
        }
    }
}

/// The small sheet with the scrolling number wheel.
struct WheelPickerSheet<Value: Hashable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let label: (Value) -> String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.paper)
                Spacer()
                Button("Done") { dismiss() }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 24)
            .padding(.top, 24)

            Picker(title, selection: $selection) {
                ForEach(options, id: \.self) { option in
                    Text(label(option))
                        .font(.system(size: 22, weight: .medium, design: .serif))
                        .foregroundStyle(Theme.paper)
                        .tag(option)
                }
            }
            .pickerStyle(.wheel)
            .labelsHidden()
            .padding(.horizontal, 24)
        }
        .accessibilityIdentifier("wheelSheet")
    }
}

struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 0.5)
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
    @State private var file: ExportedDay?
    @State private var working: AppModel.ExportSpan?
    @State private var failed = false

    struct ExportedDay: Identifiable {
        let url: URL
        var id: String { url.path }
    }

    var body: some View {
        ForEach([AppModel.ExportSpan.last24Hours, .last7Days], id: \.self) { span in
            Button {
                working = span
                Task {
                    do {
                        file = ExportedDay(url: try await model.export(span))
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
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(Theme.accent)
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
                file = ExportedDay(url: try model.exportStats())
                failed = false
            } catch {
                failed = true
            }
        } label: {
            ProfileRow(title: "Share app stats, 30 days") {
                Image(systemName: "tablecells")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.accent)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("shareStats")
        RowDivider()
        Text(failed ? "Couldn't make the file. Try again." : "The first two have what the band measured per minute, plus what Umbra worked out. App stats is a table with the numbers you see on your dashboard, one line per day. Yesterday and the table are also saved by themselves in Files, in the folder Umbra → Day files. Your name isn't in them.")
            .font(.footnote)
            .foregroundStyle(failed ? Theme.amber : Theme.mist)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .sheet(item: $file) { file in
                ShareSheet(items: [file.url])
                    .presentationDetents([.medium, .large])
            }
    }
}


/// Export or clear Umbra's error log (crashes, AI and band problems). See `AppLog`.
private struct LogRows: View {
    @Environment(AppModel.self) private var model
    @State private var file: ExportedFile?
    @State private var confirmClear = false

    struct ExportedFile: Identifiable {
        let url: URL
        var id: String { url.path }
    }

    var body: some View {
        Button {
            let ai = "Coach AI: \(model.localModel.variant.displayName) · \(model.companionStatus)"
            file = ExportedFile(url: AppLog.exportFile(extra: ai))
        } label: {
            ProfileRow(title: "Export error log") {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.accent)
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
        Text("If something goes wrong, export the log and send it to Claude. It says what Umbra was doing and why it closed.")
            .font(.footnote)
            .foregroundStyle(Theme.mist)
            .padding(.bottom, 6)
            .sheet(item: $file) { file in
                ShareSheet(items: [file.url])
                    .presentationDetents([.medium, .large])
            }
            .confirmationDialog("Clear the error log?", isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear", role: .destructive) { AppLog.clear() }
                Button("Cancel", role: .cancel) {}
            }
    }
}

/// iOS's share sheet (AirDrop, Files, Mail, Messages…).
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}


/// What the body is made of, as one bar: fat, muscle, bone and the rest (organs, water).
private struct CompositionBar: View {
    let weightKg: Double
    let composition: BodyComposition

    var body: some View {
        let parts: [(String, Double?, Color)] = [
            ("Muscle", composition.musclePercent, Theme.accent),
            ("Fat", composition.fatPercent, Theme.paper.opacity(0.75)),
            ("Bone", composition.bonePercent, Theme.mist)
        ]
        let known = parts.compactMap { part in part.1.map { (part.0, $0, part.2) } }
        let rest = max(0, 100 - known.reduce(0) { $0 + $1.1 })
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geometry in
                HStack(spacing: 2) {
                    ForEach(known, id: \.0) { part in
                        Capsule().fill(part.2).frame(width: max(2, geometry.size.width * part.1 / 100 - 2))
                    }
                    Capsule().fill(Theme.hairline)
                }
            }
            .frame(height: 8)
            HStack(spacing: 14) {
                ForEach(known, id: \.0) { part in
                    legend(part.0, part.1, part.2)
                }
                legend("Other", rest, Theme.hairline)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func legend(_ name: String, _ percent: Double, _ color: Color) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text("\(name) \(String(format: "%.1f", weightKg * percent / 100)) kg")
                .font(.umbraWide(11, .semibold))
                .foregroundStyle(Theme.mist)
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
                .font(.footnote)
                .foregroundStyle(Theme.mist)
                .padding(.bottom, 6)
        }
        .task { size = await Self.storedBytes(model.raw) }
    }

    /// Measured off the main thread: the recorder may be compressing a file right now.
    private static func storedBytes(_ raw: RawRecorder) async -> Int64 {
        await Task.detached(priority: .utility) { raw.totalBytes() }.value
    }
}
