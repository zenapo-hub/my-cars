import SwiftUI

/// Add (vehicle == nil) or edit a vehicle.
struct VehicleFormView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    let vehicle: Vehicle?

    @State private var name: String = ""
    @State private var plate: String = ""
    @State private var model: String = ""
    @State private var yearText: String = ""
    @State private var color: String = ""
    @State private var notes: String = ""
    @State private var validationMessage: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section("פרטי הרכב") {
                    TextField("שם (למשל: הרכב של אבא)", text: $name)
                    TextField("מספר רישוי", text: $plate)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("דגם (למשל: טויוטה קורולה)", text: $model)
                    TextField("שנת ייצור", text: $yearText)
                        .keyboardType(.numberPad)
                    TextField("צבע", text: $color)
                }
                Section("הערות") {
                    TextField("הערות חופשיות", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                }
                if let validationMessage {
                    Section {
                        Text(validationMessage)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(vehicle == nil ? "רכב חדש" : "עריכת רכב")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("ביטול") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("שמור") { save() }
                }
            }
            .onAppear(perform: fillFromVehicle)
        }
    }

    private func fillFromVehicle() {
        guard let vehicle else { return }
        name = vehicle.name
        plate = vehicle.plate
        model = vehicle.model
        yearText = vehicle.year.map(String.init) ?? ""
        color = vehicle.color
        notes = vehicle.notes
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty {
            validationMessage = "צריך לתת לרכב שם, כדי להבדיל בינו לבין שאר הרכבים."
            return
        }
        var year: Int? = nil
        let trimmedYear = yearText.trimmingCharacters(in: .whitespaces)
        if !trimmedYear.isEmpty {
            guard let parsed = Int(trimmedYear), parsed >= 1950, parsed <= 2100 else {
                validationMessage = "שנת הייצור לא נראית תקינה. כתוב שנה כמו 2021, או השאר ריק."
                return
            }
            year = parsed
        }
        var result = vehicle ?? Vehicle()
        result.name = trimmedName
        result.plate = plate.trimmingCharacters(in: .whitespacesAndNewlines)
        result.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        result.year = year
        result.color = color.trimmingCharacters(in: .whitespacesAndNewlines)
        result.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        if vehicle == nil {
            store.addVehicle(result)
        } else {
            store.updateVehicle(result)
        }
        dismiss()
    }
}
