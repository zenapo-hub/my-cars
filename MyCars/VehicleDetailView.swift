import SwiftUI

struct VehicleDetailView: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let vehicleID: UUID

    @State private var showingEdit = false
    @State private var showingDeleteConfirm = false

    var body: some View {
        Group {
            if let vehicle = store.vehicle(id: vehicleID) {
                detail(vehicle)
            } else {
                ContentUnavailableView("הרכב לא נמצא",
                                       systemImage: "car.fill",
                                       description: Text("אולי הוא נמחק."))
            }
        }
    }

    private func detail(_ vehicle: Vehicle) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(vehicle.name)
                        .font(.title2.bold())
                    if !subtitle(vehicle).isEmpty {
                        Text(subtitle(vehicle))
                            .foregroundStyle(.secondary)
                    }
                    HStack(spacing: 16) {
                        if let km = store.currentMileage(for: vehicle.id) {
                            Label(Fmt.km(km), systemImage: "gauge.with.dots.needle.bottom.50percent")
                        } else {
                            Label("אין קילומטראז׳", systemImage: "gauge.with.dots.needle.bottom.50percent")
                                .foregroundStyle(.secondary)
                        }
                        Label("\(store.documents(for: vehicle.id).count) מסמכים",
                              systemImage: "folder.fill")
                    }
                    .font(.subheadline)
                    if !vehicle.notes.isEmpty {
                        Text(vehicle.notes)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section {
                NavigationLink {
                    ParkingView(vehicleID: vehicle.id)
                } label: {
                    Label("מיקום חניה", systemImage: "parkingsign.circle.fill")
                }
                NavigationLink {
                    DocumentsView(vehicleID: vehicle.id)
                } label: {
                    Label("מסמכים", systemImage: "doc.on.doc.fill")
                }
                NavigationLink {
                    MileageView(vehicleID: vehicle.id)
                } label: {
                    Label("קילומטראז׳", systemImage: "gauge.with.dots.needle.bottom.50percent")
                }
            }

            Section {
                Button(role: .destructive) {
                    showingDeleteConfirm = true
                } label: {
                    Label("מחק רכב", systemImage: "trash.fill")
                }
            }
        }
        .navigationTitle(vehicle.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("ערוך") { showingEdit = true }
            }
        }
        .sheet(isPresented: $showingEdit) {
            VehicleFormView(vehicle: vehicle)
        }
        .confirmationDialog("למחוק את \(vehicle.name)?",
                            isPresented: $showingDeleteConfirm,
                            titleVisibility: .visible) {
            Button("מחק רכב וכל הנתונים שלו", role: .destructive) {
                store.deleteVehicle(id: vehicle.id)
                dismiss()
            }
            Button("ביטול", role: .cancel) {}
        } message: {
            Text("יימחקו גם המסמכים, רישומי הקילומטראז׳ ומיקום החניה של הרכב הזה. אי אפשר לשחזר בלי גיבוי.")
        }
    }

    private func subtitle(_ vehicle: Vehicle) -> String {
        var parts: [String] = []
        if !vehicle.model.isEmpty { parts.append(vehicle.model) }
        if let year = vehicle.year { parts.append(String(year)) }
        if !vehicle.color.isEmpty { parts.append(vehicle.color) }
        if !vehicle.plate.isEmpty { parts.append("רישוי \(vehicle.plate)") }
        return parts.joined(separator: " · ")
    }
}
