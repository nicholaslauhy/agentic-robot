import MapKit
import SwiftUI

enum NP299ResidentialLayout: String, Decodable {
    case unit, house, residential
}

struct NP299ResidentialAddress: Equatable {
    let block: String
    let street: String
    let postalCode: String
    let layout: NP299ResidentialLayout

    func formatted(floor: String? = nil, unit: String? = nil) -> String {
        let flat = floor.flatMap { floor in unit.map { "#\(floor)-\($0)" } }
        let prefix = layout == .unit || flat != nil ? "Blk " : ""
        let suffix = flat.map { ", \($0)" } ?? ""
        return "\(prefix)\(block) \(street)\(suffix) S\(postalCode)"
    }
}

struct NP299AddressEntry {
    var address: NP299ResidentialAddress?
    var floor = ""
    var unit = ""
    var includeOptionalUnit = false

    var showsUnit: Bool {
        address?.layout == .unit || includeOptionalUnit
    }

    var formatted: String? {
        guard let address else { return nil }
        guard showsUnit else { return address.formatted() }
        guard let floor = Self.floorValue(floor), let unit = Self.unitValue(unit) else { return nil }
        return address.formatted(floor: floor, unit: unit)
    }

    mutating func select(_ address: NP299ResidentialAddress, query: String) {
        self.address = address
        floor = ""
        unit = ""
        includeOptionalUnit = false
        guard address.layout != .house,
              let match = query.range(of: #"(?i)#[ ]*B?[0-9]{1,3}[ ]*-[ ]*[0-9]{1,5}[A-Z]?"#, options: .regularExpression) else { return }
        let components = query[match].dropFirst().split(separator: "-", maxSplits: 1)
        guard components.count == 2 else { return }
        floor = components[0].trimmingCharacters(in: .whitespaces).uppercased()
        unit = components[1].trimmingCharacters(in: .whitespaces).uppercased()
        includeOptionalUnit = address.layout == .residential
    }

    private static func floorValue(_ value: String) -> String? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard text.range(of: #"^(?:[0-9]{1,3}|B[0-9]{1,2})$"#, options: .regularExpression) != nil else { return nil }
        return text.count == 1 ? "0" + text : text
    }

    private static func unitValue(_ value: String) -> String? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard text.range(of: #"^[0-9]{1,5}[A-Z]?$"#, options: .regularExpression) != nil else { return nil }
        return text.count == 1 ? "0" + text : text
    }
}

private enum NP299Street {
    static let expanded = [
        "RD": "ROAD", "ST": "STREET", "AVE": "AVENUE", "CRES": "CRESCENT",
        "CL": "CLOSE", "DR": "DRIVE", "TER": "TERRACE", "PL": "PLACE",
        "CTRL": "CENTRAL", "NTH": "NORTH", "STH": "SOUTH", "UPP": "UPPER",
        "LOR": "LORONG", "BT": "BUKIT", "JLN": "JALAN", "KG": "KAMPONG"
    ]

    static func key(_ route: String) -> String {
        let words = route.uppercased()
            .replacingOccurrences(of: #"['’.]"#, with: "", options: .regularExpression)
            .split(whereSeparator: \.isWhitespace)
        return words.map { expanded[String($0)] ?? String($0) }.joined(separator: " ")
    }

    static func label(_ route: String) -> String {
        route.replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: \.isWhitespace)
            .enumerated()
            .map { index, word in
                let abbreviation = word.trimmingCharacters(in: CharacterSet(charactersIn: ".")).uppercased()
                if abbreviation == "ST", index == 0 { return String(word) }
                if let value = expanded[abbreviation] { return value.capitalized }
                return String(word)
            }
            .joined(separator: " ")
    }
}

private struct NP299Building: Decodable {
    let kind: NP299ResidentialLayout
    let points: [[Double]]
    let house: String
    let street: String
    let postal: String
    let zone: Bool?

    private enum CodingKeys: String, CodingKey { case kind, points, house, street, postal, zone }

    func fallsIn(_ coordinate: CLLocationCoordinate2D) -> Bool {
        let longitudes = points.map { $0[0] }
        let latitudes = points.map { $0[1] }
        guard let minX = longitudes.min(), let maxX = longitudes.max(),
              let minY = latitudes.min(), let maxY = latitudes.max() else { return false }
        return (minX...maxX).contains(coordinate.longitude) && (minY...maxY).contains(coordinate.latitude)
    }

    func contains(_ coordinate: CLLocationCoordinate2D) -> Bool {
        let x = coordinate.longitude
        let y = coordinate.latitude
        var inside = false
        guard points.count > 3 else { return false }
        for index in 1..<points.count {
            let a = points[index - 1]
            let b = points[index]
            if (a[1] > y) != (b[1] > y),
               x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0] {
                inside.toggle()
            }
        }
        return inside
    }
}

enum NP299ResidentialDirectory {
    private static let blocks: Set<String> = {
        let values = load("NP299HDBBlocks", as: [String].self) ?? []
        return Set(values.compactMap { line in
            let parts = line.split(separator: "|", maxSplits: 1)
            guard parts.count == 2 else { return nil }
            return "\(parts[0])|\(NP299Street.key(String(parts[1])))"
        })
    }()

    private static let buildings: [NP299Building] = {
        guard let url = Bundle.main.url(forResource: "NP299ResidentialBuildings", withExtension: "zlib"),
              let archive = try? Data(contentsOf: url),
              let json = try? (archive as NSData).decompressed(using: .zlib) else { return [] }
        return (try? JSONDecoder().decode([NP299Building].self, from: json as Data)) ?? []
    }()
    private static let byPostal = Dictionary(grouping: buildings.filter { !$0.postal.isEmpty }, by: \.postal)
    private static let footprintGrid = Dictionary(grouping: buildings.filter { $0.zone != true }) { building in
        let point = building.points[0]
        return cell(latitude: point[1], longitude: point[0])
    }
    private static let residentialZones = buildings.filter { $0.zone == true }

    private static func cell(latitude: Double, longitude: Double) -> Int {
        Int(latitude * 250) * 100_000 + Int(longitude * 250)
    }

    static func layout(block: String, street: String, postalCode: String, coordinate: CLLocationCoordinate2D) -> NP299ResidentialLayout? {
        let route = NP299Street.key(street)
        let number = block.uppercased()
        if blocks.contains("\(number)|\(route)") { return .unit }

        let postalKinds = Set((byPostal[postalCode] ?? []).map(\.kind))
        if postalKinds.count == 1 { return postalKinds.first }
        let cell = cell(latitude: coordinate.latitude, longitude: coordinate.longitude)
        var exact: Set<NP299ResidentialLayout> = []
        var within: Set<NP299ResidentialLayout> = []
        for latitudeOffset in -1...1 {
            for longitudeOffset in -1...1 {
                for building in footprintGrid[cell + latitudeOffset * 100_000 + longitudeOffset] ?? [] {
                    if building.house.uppercased() == number && NP299Street.key(building.street) == route {
                        exact.insert(building.kind)
                    } else if building.contains(coordinate) {
                        within.insert(building.kind)
                    }
                }
            }
        }
        if exact.count == 1, exact.first != .residential { return exact.first }
        let knownLayouts = within.subtracting([.residential])
        if knownLayouts.count == 1 { return knownLayouts.first }
        if knownLayouts.count > 1 { return .residential }
        let zones = Set(residentialZones.filter { $0.fallsIn(coordinate) && $0.contains(coordinate) }.map(\.kind))
        if zones.count == 1 { return zones.first }
        return within.contains(.residential) || exact.contains(.residential) ? .residential : nil
    }

    private static func load<T: Decodable>(_ name: String, as type: T.Type) -> T? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

private struct NP299PlaceSuggestion: Identifiable {
    let title: String
    let subtitle: String?
    let incidentValue: String
    let residence: NP299ResidentialAddress?

    var id: String { residence?.formatted() ?? incidentValue }
}

private enum NP299PlaceLookup {
    static func find(_ query: String, residentialOnly: Bool) async throws -> [NP299PlaceSuggestion] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        request.resultTypes = residentialOnly ? [.address] : [.address, .pointOfInterest]
        request.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 1.35, longitude: 103.82),
            span: MKCoordinateSpan(latitudeDelta: 0.52, longitudeDelta: 0.67)
        )
        let result: MKLocalSearch.Response
        do {
            result = try await MKLocalSearch(request: request).start()
        } catch let error as MKError where error.code == .placemarkNotFound {
            return []
        }
        try Task.checkCancellation()
        var seen: Set<String> = []
        return result.mapItems.compactMap { item in
            let full = item.address?.fullAddress.components(separatedBy: .newlines).joined(separator: ", ")
            guard item.addressRepresentations?.regionName == "Singapore" ||
                    full?.range(of: #"(?i)\bSingapore\b"#, options: .regularExpression) != nil else { return nil }
            let suggestion: NP299PlaceSuggestion?
            if residentialOnly {
                guard let full, let components = postalParts(full),
                      let layout = NP299ResidentialDirectory.layout(
                        block: components.block, street: components.street,
                        postalCode: components.postal, coordinate: item.location.coordinate
                      ) else { return nil }
                let address = NP299ResidentialAddress(
                    block: components.block, street: NP299Street.label(components.street),
                    postalCode: components.postal, layout: layout
                )
                suggestion = NP299PlaceSuggestion(title: address.formatted(), subtitle: nil, incidentValue: "", residence: address)
            } else {
                guard let title = item.name ?? full, !title.isEmpty else { return nil }
                let subtitle = full == title ? nil : full
                let description = subtitle.map { $0.localizedCaseInsensitiveContains(title) ? $0 : "\(title), \($0)" } ?? title
                suggestion = NP299PlaceSuggestion(title: title, subtitle: subtitle, incidentValue: description, residence: nil)
            }
            guard let suggestion, seen.insert(suggestion.id).inserted else { return nil }
            return suggestion
        }
    }

    private static func postalParts(_ address: String) -> (block: String, street: String, postal: String)? {
        guard let postalRange = address.range(of: #"(?i)\b(?:Singapore[\s,]*|S\s*)[0-9]{6}\b"#, options: .regularExpression),
              let first = address.split(separator: ",").first else { return nil }
        let line = String(first).trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"(?i)^(?:Blk|Block)\s+"#, with: "", options: .regularExpression)
        guard let numberRange = line.range(of: #"(?i)^[0-9]+[A-Z]?(?:-[0-9]+[A-Z]?)?(?=\s)"#, options: .regularExpression) else { return nil }
        let street = line[numberRange.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !street.isEmpty else { return nil }
        return (line[numberRange].uppercased(), street, String(address[postalRange].suffix(6)))
    }
}

struct NP299LocationField: View {
    @Binding var address: NP299AddressEntry
    @Binding var incident: String
    let residentialOnly: Bool

    @State private var showingPicker = false

    private var title: String { residentialOnly ? "Address" : "Location of Incident" }
    private var selected: String? { residentialOnly ? address.formatted : (incident.isEmpty ? nil : incident) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HTXFieldLabel(text: title, required: true, color: HTXTheme.primaryPurple, font: .caption.weight(.semibold))
            Button {
                showingPicker = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(HTXTheme.primaryPurple)
                    Text(selected ?? (residentialOnly ? "Select residential address" : "Select incident location"))
                        .foregroundStyle(selected == nil ? Color.secondary : Color.primary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(HTXTheme.primaryPurple)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(HTXTheme.softPurpleControl, in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(selected ?? "Not selected")
            .accessibilityIdentifier(residentialOnly ? "np299-open-address-picker" : "np299-open-incident-picker")
        }
        .sheet(isPresented: $showingPicker) {
            NP299LocationPicker(address: $address, incident: $incident, residentialOnly: residentialOnly, title: title)
                .presentationDetents([.large])
        }
    }
}

private struct NP299LocationPicker: View {
    @Binding var address: NP299AddressEntry
    @Binding var incident: String
    let residentialOnly: Bool
    let title: String

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var suggestions: [NP299PlaceSuggestion] = []
    @State private var lookupState: LookupState = .idle
    @State private var retryCount = 0
    @State private var draft = NP299AddressEntry()
    @State private var showingAddressDetails = false

    private enum LookupState {
        case idle, searching, complete, unavailable
    }

    private var queryForSearch: String {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard residentialOnly else { return text }

        return text.replacingOccurrences(of: #"(?i)#[ ]*B?[0-9]{1,3}[ ]*-[ ]*[0-9]{1,5}[A-Z]?"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)^(?:blk|block)\s+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)\bS([0-9]{6})\b"#, with: "$1", options: .regularExpression)
            .replacingOccurrences(of: #",\s*,?"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    currentLocation
                }

                if lookupState == .searching {
                    ProgressView("Looking up locations…")
                }
                ForEach(suggestions.prefix(6)) { suggestion in
                    Button {
                        select(suggestion)
                    } label: {
                        locationLabel(suggestion.title, subtitle: suggestion.subtitle)
                    }
                    .buttonStyle(.plain)
                }
                if lookupState == .complete && suggestions.isEmpty {
                    Text(residentialOnly
                         ? "No verified residential match. Try the six-digit postal code."
                         : "No matching locations found.")
                        .foregroundStyle(.secondary)
                }
                if lookupState == .unavailable {
                    Text("Location lookup is unavailable.")
                        .foregroundStyle(.secondary)
                    Button("Try again") { retryCount += 1 }
                }

                if !residentialOnly && queryForSearch.count >= 3 {
                    Button {
                        chooseIncident(queryForSearch)
                    } label: {
                        locationLabel("Use typed location", subtitle: queryForSearch)
                    }
                    .accessibilityIdentifier("np299-use-typed-incident")
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if residentialOnly { addressCredits }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: residentialOnly ? "Search address or postal code" : "Search road, building or landmark")
            .autocorrectionDisabled()
            .task(id: "\(queryForSearch)|\(retryCount)") { await search(queryForSearch) }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .navigationDestination(isPresented: $showingAddressDetails) {
                NP299AddressDetails(draft: $draft) {
                    address = draft
                    dismiss()
                }
            }
        }
        .tint(HTXTheme.primaryPurple)
    }

    private var addressCredits: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("""
                [HDB Property Information via data.gov.sg](https://data.gov.sg/datasets/d_17f5382f26140b1fdae0ba2ef6239d2f/view) · \
                [Singapore Open Data Licence](https://data.gov.sg/open-data-licence)
                """)
            Link("© OpenStreetMap contributors", destination: URL(string: "https://www.openstreetmap.org/copyright")!)
        }
        .font(.caption)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
    }

    @ViewBuilder
    private var currentLocation: some View {
        if residentialOnly {
            if let formatted = address.formatted {
                Button {
                    draft = address
                    showingAddressDetails = true
                } label: {
                    locationLabel("Edit current address", subtitle: formatted)
                }
                .accessibilityIdentifier("np299-edit-current-address")
            }
        } else if !incident.isEmpty {
            Section("Current location") {
                Text(incident)
            }
        }
    }

    private func locationLabel(_ title: String, subtitle: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
            if let subtitle {
                Text(subtitle).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private func select(_ suggestion: NP299PlaceSuggestion) {
        if let residence = suggestion.residence {
            draft.select(residence, query: query)
            showingAddressDetails = true
        } else {
            chooseIncident(suggestion.incidentValue)
        }
    }

    private func chooseIncident(_ value: String) {
        incident = value
        dismiss()
    }

    private func search(_ term: String) async {
        suggestions = []
        lookupState = .idle
        guard term.count >= 3 else { return }

        do {
            try await Task.sleep(for: .milliseconds(400))
            lookupState = .searching
            let found = try await NP299PlaceLookup.find(term, residentialOnly: residentialOnly)
            try Task.checkCancellation()
            suggestions = found
            lookupState = .complete
        } catch {
            guard !Task.isCancelled else { return }
            lookupState = .unavailable
        }
    }
}

private struct NP299AddressDetails: View {
    @Binding var draft: NP299AddressEntry
    let onConfirm: () -> Void

    var body: some View {
        Form {
            if let address = draft.address {
                Section("Selected address") {
                    Text(draft.formatted ?? address.formatted())
                }

                if address.layout == .residential {
                    Section {
                        Toggle("Add floor and unit", isOn: $draft.includeOptionalUnit)
                    }
                }
                if draft.showsUnit {
                    Section {
                        TextField("Floor (e.g. 18)", text: $draft.floor)
                            .accessibilityIdentifier("np299-address-floor")
                        TextField("Unit (e.g. 191)", text: $draft.unit)
                            .accessibilityIdentifier("np299-address-unit")
                    } header: {
                        Text("Floor and unit")
                    } footer: {
                        Text("Enter both to confirm this address.")
                    }
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                }
            }

            Section {
                Button("Use address", action: onConfirm)
                    .disabled(draft.formatted == nil)
                    .accessibilityIdentifier("np299-use-address")
            }
        }
        .navigationTitle("Confirm Address")
        .navigationBarTitleDisplayMode(.inline)
    }
}
