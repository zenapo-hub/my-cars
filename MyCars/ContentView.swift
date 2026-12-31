import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: Store
    @State private var showingAddVehicle = false
    @State private var showingBackup = false

    var body: some View {
        NavigationStack {
            Group {
                if store.data.vehicles.isEmpty {
                    emptyState
                } else {
                    vehicleList
                }
            }
            .navigationTitle("הרכבים שלי")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showingBackup = true
                    } label: {
                        Label("גיבוי", systemImage: "externaldrive.fill")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingAddVehicle = true
                    } label: {
                        Label("הוסף רכב", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddVehicle) {
                VehicleFormView(vehicle: nil)
            }
            .sheet(isPresented: $showingBackup) {
                BackupView()
            }
            .alert("שגיאה", isPresented: errorPresented) {
                Button("אישור", role: .cancel) { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
        }
    }

    private var errorPresented: Binding<Bool> {
        Binding(get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } })
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "car.2.fill")
                .font(.system(size: 56))
                .foregroundStyle(.secondary)
            Text("עדיין אין רכבים")
                .font(.title2.bold())
            Text("הוסף את הרכב הראשון כדי לשמור מסמכים, קילומטראז׳ ומיקום חניה. הכול נשמר על האייפון עצמו.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            Button {
                showingAddVehicle = true
            } label: {
                Label("הוסף רכב", systemImage: "plus.circle.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Button("הוסף רכב לדוגמה כדי לראות איך זה נראה") {
                store.addSampleVehicle()
            }
            .font(.subheadline)
            Spacer()
            Text(AppInfo.versionLabel)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }

    private var vehicleList: some View {
        List {
            Section {
                ForEach(store.data.vehicles) { vehicle in
                    NavigationLink {
                        VehicleDetailView(vehicleID: vehicle.id)
                    } label: {
                        VehicleRow(vehicle: vehicle)
                    }
                }
            } footer: {
                Text(AppInfo.versionLabel)
            }
        }
    }
}

struct VehicleRow: View {
    @EnvironmentObject private var store: Store
    let vehicle: Vehicle

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "car.fill")
                .font(.title2)
                .foregroundStyle(.blue)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(vehicle.name.isEmpty ? "רכב ללא שם" : vehicle.name)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let km = store.currentMileage(for: vehicle.id) {
                    Text(Fmt.km(km))
                        .font(.subheadline.bold())
                }
                if store.parkingSpot(for: vehicle.id) != nil {
                    Label("חניה שמורה", systemImage: "parkingsign.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String {
        var parts: [String] = []
        if !vehicle.model.isEmpty { parts.append(vehicle.model) }
        if let year = vehicle.year { parts.append(String(year)) }
        if !vehicle.plate.isEmpty { parts.append(vehicle.plate) }
        return parts.joined(separator: " · ")
    }
}
