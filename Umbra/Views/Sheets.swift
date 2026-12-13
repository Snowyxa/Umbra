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
            .foregroundStyle(Theme.violet)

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
                    .overlay(Circle().stroke(isToday ? Theme.violet : Color.clear, lineWidth: 1))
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

/// Profile: a full page you open from the top-left button and leave with the back arrow.
/// Plain rows, no boxes. Tap a value and a small wheel picker slides up, like Apple Health.
struct ProfileView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let height = Binding<Int>(
            get: { Int(model.profile.heightCm.rounded()) },
            set: { model.profile.heightCm = Double($0) }
        )
        let weight = Binding<Int>(
            get: { Int(model.profile.weightKg.rounded()) },
            set: { model.profile.weightKg = Double($0) }
        )

        ScrollView {
            VStack(spacing: 32) {
                VStack(spacing: 16) {
                    Image("LogoMark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 72, height: 72)
                    Image("Wordmark")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 150)
                }
                .padding(.top, 12)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Umbra")

                HStack(spacing: 0) {
                    StreakNumber(value: model.currentStreak, label: "CURRENT STREAK")
                    Rectangle().fill(Theme.hairline).frame(width: 0.5, height: 40)
                    StreakNumber(value: model.longestStreak, label: "LONGEST")
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text("YOU").umbraLabelStyle().padding(.bottom, 6)
                    ProfileRow(title: "Name") {
                        TextField("Your name", text: $model.profile.name)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(Theme.paper)
                    }
                    RowDivider()
                    WheelRow(title: "Born in", selection: $model.profile.birthYear, options: Array(1940...2015)) { String($0) }
                    RowDivider()
                    WheelRow(title: "Sex", selection: $model.profile.sex, options: Sex.allCases) { $0 == .male ? "Male" : "Female" }
                    RowDivider()
                    WheelRow(title: "Height", selection: height, options: Array(140...220)) { "\($0) cm" }
                    RowDivider()
                    WheelRow(title: "Weight", selection: weight, options: Array(40...150)) { "\($0) kg" }
                    RowDivider()
                    ProfileRow(title: "Max heart rate") {
                        Text("\(Int(model.profile.maxHeartRate(on: Date(), calendar: model.calendar))) bpm")
                            .foregroundStyle(Theme.mist)
                    }
                }

                VStack(alignment: .leading, spacing: 0) {
                    Text("DATA").umbraLabelStyle().padding(.bottom, 6)
                    ProfileRow(title: "Show demo data") {
                        Toggle("", isOn: $model.settings.showDemoData).labelsHidden()
                    }
                    Text("Demo days fill the screens until Umbra has recorded your own data.")
                        .font(.caption)
                        .foregroundStyle(Theme.mist)
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(Theme.ink.ignoresSafeArea())
        .navigationTitle("Profile")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Theme.ink, for: .navigationBar)
        .toolbar(.visible, for: .navigationBar)
        .accessibilityIdentifier("profilePage")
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
                    .foregroundStyle(value > 0 ? Theme.violet : Theme.mist)
                Text("\(value)")
                    .font(.umbraNumber(26))
                    .foregroundStyle(Theme.paper)
            }
            Text(label).umbraLabelStyle()
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ProfileRow<Trailing: View>: View {
    let title: String
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack {
            Text(title).foregroundStyle(Theme.paper)
            Spacer(minLength: 16)
            trailing()
        }
        .font(.system(size: 16))
        .padding(.vertical, 14)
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
                Text(title).foregroundStyle(Theme.paper)
                Spacer(minLength: 16)
                Text(label(selection)).foregroundStyle(Theme.mist)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Theme.mist.opacity(0.6))
            }
            .font(.system(size: 16))
            .padding(.vertical, 14)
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
                    .foregroundStyle(Theme.violet)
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

private struct RowDivider: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 0.5)
    }
}

/// Band: connection, battery, live heart rate and the raw packet log.
struct DeviceSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var connectionText: String {
        switch model.band.status.connection {
        case .bluetoothOff: return "Bluetooth is off"
        case .searching: return "Searching…"
        case .connecting: return "Connecting…"
        case .connected: return "Connected"
        case .disconnected: return "Not connected"
        }
    }

    var body: some View {
        let status = model.band.status
        let battery = BatteryIndicator(percent: status.batteryPercent, isCharging: status.isCharging)

        NavigationStack {
            List {
                Section {
                    HStack(spacing: 16) {
                        Group {
                            if status.connection == .searching || status.connection == .connecting {
                                UmbraLoader(size: 40)
                            } else {
                                BandBatteryIcon(indicator: battery, isConnected: status.connection == .connected)
                                    .scaleEffect(1.6)
                            }
                        }
                        .frame(width: 70)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(model.band.deviceName ?? "WHOOP 5.0")
                                .font(.headline)
                                .foregroundStyle(Theme.paper)
                            Text(connectionText)
                                .font(.subheadline)
                                .foregroundStyle(status.connection == .connected ? Theme.jade : Theme.mist)
                        }
                    }
                    .padding(.vertical, 6)
                }
                .listRowBackground(Theme.card)

                Section("Now") {
                    LabeledContent("Battery", value: battery.label + (status.isCharging ? " · charging" : ""))
                    LabeledContent("Heart rate", value: status.liveHeartRate.map { "\($0) bpm" } ?? Format.missing)
                    LabeledContent("Beat gaps", value: model.band.lastBeatGapsMs.isEmpty
                        ? Format.missing
                        : model.band.lastBeatGapsMs.map { "\(Int($0.rounded())) ms" }.joined(separator: ", "))
                    LabeledContent("Last data", value: status.lastSync?.formatted(date: .omitted, time: .standard) ?? Format.missing)
                }
                .listRowBackground(Theme.card)

                Section {
                    Button("Reconnect") { model.band.reconnect() }
                    ShareLink(item: model.packetLog.exportURL) {
                        Text("Export packet log")
                    }
                } footer: {
                    Text("The packet log holds every raw message from the band. It is how new features get decoded.")
                }
                .listRowBackground(Theme.card)

                Section("Latest packets") {
                    if model.packetLog.recentLines.isEmpty {
                        Text("Nothing yet").foregroundStyle(Theme.mist)
                    }
                    ForEach(Array(model.packetLog.recentLines.suffix(30).reversed().enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Theme.mist)
                            .lineLimit(3)
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.ink)
            .navigationTitle("Band")
            .accessibilityIdentifier("deviceSheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// Alarm settings. The alarm is stored on the band, so it vibrates even if the phone is off.
struct AlarmSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    /// Reads and writes the saved alarm hour and minute directly, so the picker always shows the saved time.
    private var wakeTime: Binding<Date> {
        Binding(
            get: {
                model.calendar.date(bySettingHour: model.settings.alarmHour, minute: model.settings.alarmMinute, second: 0, of: Date()) ?? Date()
            },
            set: { newValue in
                let parts = model.calendar.dateComponents([.hour, .minute], from: newValue)
                model.settings.alarmHour = parts.hour ?? 7
                model.settings.alarmMinute = parts.minute ?? 0
            }
        )
    }

    var body: some View {
        @Bindable var model = model

        NavigationStack {
            Form {
                Section {
                    Toggle("Alarm", isOn: $model.settings.alarmIsOn)
                    DatePicker("Wake at", selection: wakeTime, displayedComponents: .hourAndMinute)
                        .disabled(!model.settings.alarmIsOn)
                } footer: {
                    Text("Exact-time alarm. Smart wake windows come in a later iteration.")
                }
                .listRowBackground(Theme.card)

                Section {
                    Picker("Sleep goal", selection: $model.settings.sleepGoal) {
                        ForEach(SleepGoal.allCases, id: \.self) { goal in
                            Text(goal.title).tag(goal)
                        }
                    }
                    .pickerStyle(.segmented)
                } header: {
                    Text("Sleep goal")
                } footer: {
                    Text("Peak = 100% of your sleep need, Perform = 85%, Get by = 70%.")
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.ink)
            .navigationTitle("Alarm")
            .accessibilityIdentifier("alarmSheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        model.applyAlarmToBand()
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
