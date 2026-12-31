import SwiftUI
import MapKit
import CoreLocation
import UIKit

struct ParkingView: View {
    @EnvironmentObject private var store: Store
    let vehicleID: UUID

    var body: some View {
        ParkingContent(location: store.location, vehicleID: vehicleID)
            .environmentObject(store)
    }
}

private struct ParkingContent: View {
    @EnvironmentObject private var store: Store
    @Environment(\.openURL) private var openURL
    @ObservedObject var location: LocationManager
    let vehicleID: UUID

    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var showingClearConfirm = false

    var body: some View {
        List {
            if let spot = store.parkingSpot(for: vehicleID) {
                Section {
                    Map(position: $cameraPosition) {
                        Marker(vehicleName, coordinate: coordinate(of: spot))
                            .tint(.blue)
                        UserAnnotation()
                    }
                    .frame(height: 260)
                    .listRowInsets(EdgeInsets())
                    VStack(alignment: .leading, spacing: 4) {
                        if let address = spot.address {
                            Label(address, systemImage: "mappin.and.ellipse")
                                .font(.headline)
                        }
                        Text("נשמר \(Fmt.relative(spot.savedAt)) · \(Fmt.dateTime(spot.savedAt))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(spot.isAutomatic ? "נשמר אוטומטית" : "נשמר ידנית")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Section("ניווט חזרה לרכב") {
                    Button {
                        openInAppleMaps(spot)
                    } label: {
                        Label("מפות Apple", systemImage: "map.fill")
                    }
                    Button {
                        openExternal("https://waze.com/ul?ll=\(spot.latitude),\(spot.longitude)&navigate=yes")
                    } label: {
                        Label("Waze", systemImage: "location.north.fill")
                    }
                    Button {
                        openExternal("https://www.google.com/maps/dir/?api=1&destination=\(spot.latitude),\(spot.longitude)")
                    } label: {
                        Label("Google Maps", systemImage: "globe")
                    }
                }
            } else {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("אין מיקום חניה שמור לרכב הזה", systemImage: "parkingsign.circle")
                            .font(.headline)
                        Text("כשאתה חונה, לחץ על הכפתור הגדול למטה והמיקום יישמר כאן עם מפה וניווט חזרה.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }

            Section {
                Button {
                    location.onManualLocation = { [weak capturedStore = store] found in
                        capturedStore?.saveParkingSpot(vehicleID: vehicleID, location: found, isAutomatic: false)
                    }
                    location.requestManualLocation()
                } label: {
                    HStack {
                        Spacer()
                        if location.isLocating {
                            ProgressView()
                                .padding(.leading, 8)
                            Text("מחפש מיקום…")
                                .font(.title3.bold())
                        } else {
                            Label("חניתי כאן", systemImage: "parkingsign.circle.fill")
                                .font(.title3.bold())
                        }
                        Spacer()
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(location.isLocating)
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

                if let error = location.lastErrorMessage {
                    Text(error)
                        .font(.subheadline)
                        .foregroundStyle(.red)
                    if location.isDeniedOrRestricted {
                        Button("פתח הגדרות") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                openURL(url)
                            }
                        }
                    }
                }
            } footer: {
                Text("השמירה הידנית היא הדרך הבטוחה. המיקום נשמר רק על האייפון.")
            }

            Section {
                Toggle("שמירה אוטומטית לרכב הזה", isOn: autoToggleBinding)
                Text(autoExplanation)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if store.data.autoParkingEnabled && store.data.activeVehicleID != vehicleID {
                    Text("השמירה האוטומטית מופעלת כרגע לרכב אחר. הפעלה כאן תעביר אותה לרכב הזה.")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
                if autoEnabledForThisVehicle && !location.isAuthorizedAlways {
                    Text("כדי שזה יעבוד גם כשהאפליקציה סגורה, צריך לאשר מיקום ״תמיד״. אם לא הופיעה בקשה, אפשר לשנות בהגדרות ← פרטיות ואבטחה ← שירותי מיקום ← הרכבים שלי ← תמיד.")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                    Button("פתח הגדרות") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    }
                }
            } header: {
                Text("שמירה אוטומטית")
            }

            if store.parkingSpot(for: vehicleID) != nil {
                Section {
                    Button(role: .destructive) {
                        showingClearConfirm = true
                    } label: {
                        Label("מחק מיקום חניה שמור", systemImage: "trash.fill")
                    }
                }
            }
        }
        .navigationTitle("מיקום חניה")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            centerMapOnSpot()
        }
        .onChange(of: store.parkingSpot(for: vehicleID)?.savedAt) { _, _ in
            centerMapOnSpot()
        }
        .confirmationDialog("למחוק את מיקום החניה השמור?",
                            isPresented: $showingClearConfirm,
                            titleVisibility: .visible) {
            Button("מחק", role: .destructive) {
                store.clearParkingSpot(vehicleID: vehicleID)
            }
            Button("ביטול", role: .cancel) {}
        }
    }

    private var vehicleName: String {
        store.vehicle(id: vehicleID)?.name ?? "הרכב"
    }

    private var autoEnabledForThisVehicle: Bool {
        store.data.autoParkingEnabled && store.data.activeVehicleID == vehicleID
    }

    private var autoToggleBinding: Binding<Bool> {
        Binding(
            get: { autoEnabledForThisVehicle },
            set: { newValue in
                if newValue {
                    store.setAutoParking(enabled: true, activeVehicleID: vehicleID)
                } else {
                    store.setAutoParking(enabled: false, activeVehicleID: nil)
                }
            }
        )
    }

    private var autoExplanation: String {
        "כשהאפשרות דולקת, האייפון מנסה לזהות שהגעת למקום ועצרת, ושומר את המיקום לרכב הזה. זה ניסיון בלבד: הזיהוי עלול להתעכב או להיות לא מדויק, ואי אפשר לזהות בוודאות את ניתוק ה־Bluetooth של הרכב. לכן הכפתור הידני נשאר הדרך הבטוחה. שים לב: בלי איתורן ברכב, האפליקציה לא יודעת איפה הרכב כשמישהו אחר נוסע בו בלעדיך — היא שומרת את החניה האחרונה שלך."
    }

    private func coordinate(of spot: ParkingSpot) -> CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: spot.latitude, longitude: spot.longitude)
    }

    private func centerMapOnSpot() {
        guard let spot = store.parkingSpot(for: vehicleID) else { return }
        cameraPosition = .region(MKCoordinateRegion(
            center: coordinate(of: spot),
            span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)
        ))
    }

    private func openInAppleMaps(_ spot: ParkingSpot) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate(of: spot)))
        item.name = vehicleName
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
    }

    private func openExternal(_ string: String) {
        if let url = URL(string: string) {
            openURL(url)
        }
    }
}
