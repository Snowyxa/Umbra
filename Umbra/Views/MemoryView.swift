import SwiftUI
import UmbraKit

/// Everything Umbra remembers about you, grouped. Add, edit or delete any line, or switch memory off.
struct MemoryView: View {
    @Environment(AppModel.self) private var model
    @State private var newText = ""
    @State private var newCategory: UserMemory.Category = .goals
    @State private var editing: UserMemory.Entry?
    @FocusState private var typing: Bool

    var body: some View {
        @Bindable var model = model
        DetailPage(title: "WHAT UMBRA KNOWS", closeID: "closeMemory") {
            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Memory")
                            .font(.umbraWide(16, .semibold))
                            .foregroundStyle(Theme.paper)
                        Text("The Companion learns from what you tell it. Stays on this phone.")
                            .font(.footnote)
                            .foregroundStyle(Theme.mist)
                    }
                    Spacer()
                    Toggle("", isOn: $model.settings.memoryEnabled)
                        .labelsHidden()
                        .tint(Theme.violet)
                        .accessibilityIdentifier("memoryToggle")
                }

                // Add a line yourself.
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Category", selection: $newCategory) {
                        ForEach(UserMemory.Category.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .tint(Theme.violet)
                    HStack(spacing: 10) {
                        TextField("", text: $newText, prompt: Text("e.g. I play tennis on weekends").foregroundStyle(Theme.mist))
                            .font(.umbraWide(15, .medium))
                            .foregroundStyle(Theme.paper)
                            .focused($typing)
                            .submitLabel(.done)
                            .onSubmit(add)
                            .accessibilityIdentifier("memoryInput")
                        Button(action: add) {
                            Image(systemName: "plus")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(Theme.paper)
                                .frame(width: 36, height: 36)
                                .background(newText.isEmpty ? Theme.cardRaised : Theme.violet, in: Circle())
                        }
                        .disabled(newText.isEmpty)
                        .accessibilityLabel("Add")
                        .accessibilityIdentifier("memoryAdd")
                    }
                    .padding(.leading, 16)
                    .padding(.trailing, 6)
                    .frame(height: 50)
                    .background(Theme.card, in: Capsule())
                }

                if model.memory.entries.isEmpty {
                    Text("Nothing yet. Tell the Companion about your goals, your training week or an injury, and it shows up here.")
                        .font(.umbraWide(14, .medium))
                        .foregroundStyle(Theme.mist)
                }

                ForEach(UserMemory.Category.allCases, id: \.self) { category in
                    let entries = model.memory.entries(in: category)
                    if !entries.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            Label(category.title.uppercased(), systemImage: category.symbol)
                                .font(.umbraLabel)
                                .tracking(1.6)
                                .foregroundStyle(Theme.mist)
                                .padding(.bottom, 6)
                            ForEach(entries) { entry in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(entry.text)
                                        .font(.umbraWide(15, .medium))
                                        .foregroundStyle(Theme.paper)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 12)
                                    Button {
                                        withAnimation(.snappy) { model.memory.remove(entry.id) }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .foregroundStyle(Theme.mist)
                                    }
                                    .accessibilityLabel("Delete \(entry.text)")
                                }
                                .padding(.vertical, 12)
                                .overlay(alignment: .bottom) { Rectangle().fill(Theme.hairline).frame(height: 0.5) }
                                .accessibilityIdentifier("memory-\(entry.text)")
                            }
                        }
                    }
                }
            }
        }
    }

    private func add() {
        guard !newText.isEmpty else { return }
        model.memory.add(newText, category: newCategory)
        newText = ""
        typing = false
    }
}
