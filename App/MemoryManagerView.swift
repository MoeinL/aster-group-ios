import SwiftUI

struct MemoryManagerView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var library: MemoryLibrary
    @State private var globalDraft = ""
    @State private var dailyDraft = ""
    @State private var selectedDate = Date.now
    @State private var showingSaved = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $globalDraft).frame(minHeight: 150)
                        .overlay(alignment: .topLeading) {
                            if globalDraft.isEmpty { Text("Stable facts, preferences, and long-term context…").foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5).allowsHitTesting(false) }
                        }
                } header: { Text("GLOBAL MEMORY") } footer: { Text("Available to all personas. Keep durable facts here; do not store passwords or API keys.") }

                Section {
                    DatePicker("Memory date", selection: $selectedDate, displayedComponents: .date)
                    TextEditor(text: $dailyDraft).frame(minHeight: 150)
                        .overlay(alignment: .topLeading) {
                            if dailyDraft.isEmpty { Text("Notes and context for this day…").foregroundStyle(.tertiary).padding(.top, 8).padding(.leading, 5).allowsHitTesting(false) }
                        }
                    if !library.datesDescending.isEmpty {
                        Menu("Browse saved dates") {
                            ForEach(library.datesDescending, id: \.self) { key in
                                Button(key) {
                                    saveCurrentDrafts()
                                    if let date = Self.parseDate(key) {
                                        selectedDate = date
                                        dailyDraft = library.text(forKey: key)
                                    }
                                }
                            }
                        }
                    }
                } header: { Text("DAILY MEMORY") } footer: { Text("Daily notes are automatically added to prompts for their matching calendar day.") }
            }
            .navigationTitle("Memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { saveCurrentDrafts(); dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveCurrentDrafts(); showingSaved = true }
                }
            }
            .onAppear {
                globalDraft = library.globalText
                dailyDraft = library.text(for: selectedDate)
            }
            .onChange(of: selectedDate) { oldDate, newDate in
                library.saveDaily(dailyDraft, for: oldDate)
                dailyDraft = library.text(for: newDate)
            }
            .alert("Memory saved", isPresented: $showingSaved) { Button("OK", role: .cancel) {} }
        }
    }

    private func saveCurrentDrafts() {
        library.saveGlobal(globalDraft)
        library.saveDaily(dailyDraft, for: selectedDate)
    }

    private static func parseDate(_ value: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: value)
    }
}
