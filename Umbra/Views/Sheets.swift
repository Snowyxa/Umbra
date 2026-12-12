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

/// Profile: who you are (used for calories, max heart rate and zones) and your streak.
struct ProfileSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model

        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 6) {
                        ZStack {
                            VioletGlow()
                                .frame(width: 150, height: 150)
                                .offset(y: -18)
                            Image("LogoMark")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 64, height: 64)
                        }
                        .frame(height: 96)
                        .accessibilityHidden(true)
                        Image("Wordmark")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 220)
                            .accessibilityLabel("Umbra")
                        Text("know your shadow")
                            .font(.system(size: 13, design: .serif).italic())
                            .foregroundStyle(Theme.mist)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowBackground(Theme.card)
                }

                Section("Streak") {
                    LabeledContent("Current", value: "\(model.currentStreak) days")
                    LabeledContent("Longest", value: "\(model.longestStreak) days")
                }
                .listRowBackground(Theme.card)

                Section("You") {
                    TextField("Name", text: $model.profile.name)
                    Stepper("Born in \(String(model.profile.birthYear))", value: $model.profile.birthYear, in: 1930...2015)
                    Picker("Sex", selection: $model.profile.sex) {
                        Text("Male").tag(Sex.male)
                        Text("Female").tag(Sex.female)
                    }
                    Stepper("Height \(Int(model.profile.heightCm)) cm", value: $model.profile.heightCm, in: 120...230, step: 1)
                    Stepper("Weight \(Int(model.profile.weightKg)) kg", value: $model.profile.weightKg, in: 35...200, step: 1)
                    LabeledContent("Max heart rate", value: "\(Int(model.profile.maxHeartRate(on: Date(), calendar: model.calendar))) bpm")
                }
                .listRowBackground(Theme.card)

                Section {
                    Toggle("Show demo data", isOn: $model.settings.showDemoData)
                } footer: {
                    Text("Demo days fill the screens until Umbra has recorded your own data.")
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.ink)
            .navigationTitle("Profile")
            .accessibilityIdentifier("profileSheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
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
