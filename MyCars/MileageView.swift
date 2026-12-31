import SwiftUI

struct MileageView: View {
    @EnvironmentObject private var store: Store
    let vehicleID: UUID

    @State private var editingEntry: MileageEntry? = nil
    @State private var showingAdd = false
    @State private var entryToDelete: MileageEntry? = nil

    var body: some View {
        List {
            if let current = store.currentMileage(for: vehicleID) {
                Section {
                    HStack {
                        Label("קילומטראז׳ נוכחי", systemImage: "gauge.with.dots.needle.bottom.50percent")
                        Spacer()
                        Text(Fmt.km(current))
                            .font(.headline)
                    }
                }
            }
            if entries.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("אין עדיין רישומי קילומטראז׳", systemImage: "gauge.with.dots.needle.bottom.50percent")
                            .font(.headline)
                        Text("הוסף את המספר שמופיע עכשיו בלוח השעונים. בפעם הבאה שתעדכן, האפליקציה תחשב כמה נסעת בין העדכונים.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            Section("היסטוריה") {
                ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                    row(entry: entry, delta: delta(at: index))
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                entryToDelete = entry
                            } label: {
                                Label("מחק", systemImage: "trash.fill")
                            }
                            Button {
                                editingEntry = entry
                            } label: {
                                Label("ערוך", systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                        .onTapGesture {
                            editingEntry = entry
                        }
                }
            }
        }
        .navigationTitle("קילומטראז׳")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingAdd = true
                } label: {
                    Label("הוסף רישום", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingAdd) {
            MileageEntryFormView(vehicleID: vehicleID, entry: nil)
        }
        .sheet(item: $editingEntry) { entry in
            MileageEntryFormView(vehicleID: vehicleID, entry: entry)
        }
        .confirmationDialog("למחוק את הרישום?",
                            isPresented: deletePresented,
                            titleVisibility: .visible) {
            Button("מחק רישום", role: .destructive) {
                if let entryToDelete {
                    store.deleteMileageEntry(id: entryToDelete.id)
                }
                entryToDelete = nil
            }
            Button("ביטול", role: .cancel) { entryToDelete = nil }
        }
    }

    private var entries: [MileageEntry] {
        store.mileageEntries(for: vehicleID)
    }

    private var deletePresented: Binding<Bool> {
        Binding(get: { entryToDelete != nil },
                set: { if !$0 { entryToDelete = nil } })
    }

    /// Entries are newest-first, so the delta is against the next row.
    private func delta(at index: Int) -> Int? {
        guard index + 1 < entries.count else { return nil }
        return entries[index].km - entries[index + 1].km
    }

    private func row(entry: MileageEntry, delta: Int?) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.km(entry.km))
                    .font(.headline)
                Text(Fmt.date(entry.date))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer()
            if let delta {
                Text(Fmt.signedKm(delta))
                    .font(.subheadline.bold())
                    .foregroundStyle(delta >= 0 ? .green : .red)
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

struct MileageEntryFormView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let vehicleID: UUID
    let entry: MileageEntry?

    @State private var kmText: String = ""
    @State private var date: Date = Date()
    @State private var note: String = ""
    @State private var validationMessage: String? = nil
    @FocusState private var kmFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("רישום קילומטראז׳") {
                    HStack {
                        TextField("קילומטרים", text: $kmText)
                            .keyboardType(.numberPad)
                            .focused($kmFocused)
                        Text("ק״מ")
                            .foregroundStyle(.secondary)
                    }
                    DatePicker("תאריך", selection: $date, in: ...Date(), displayedComponents: .date)
                    TextField("הערה (לא חובה)", text: $note)
                }
                if let validationMessage {
                    Section {
                        Text(validationMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(entry == nil ? "רישום חדש" : "עריכת רישום")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("ביטול") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("שמור") { save() }
                }
            }
            .onAppear {
                if let entry {
                    kmText = String(entry.km)
                    date = entry.date
                    note = entry.note
                } else if let current = store.currentMileage(for: vehicleID) {
                    kmText = String(current)
                }
                kmFocused = true
            }
        }
    }

    private func save() {
        let digits = kmText.filter { $0.isNumber }
        guard let km = Int(digits), !digits.isEmpty else {
            validationMessage = "כתוב את מספר הקילומטרים בספרות בלבד."
            return
        }
        var result = entry ?? MileageEntry(vehicleID: vehicleID, km: km)
        result.date = date
        result.km = km
        result.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        if let problem = store.validateMileage(result) {
            validationMessage = problem
            return
        }
        store.saveMileageEntry(result)
        dismiss()
    }
}
