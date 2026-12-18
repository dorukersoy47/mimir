import SwiftUI
import SwiftData

/// A province the user has been to.
@Model final class PlaceVisit {
    var province = ""  // PlaceProvince id, e.g. "TR.34"
    var added = Date.now

    init(province: String) { self.province = province }
}

/// A country and its provinces, from Places.json. A country is complete once every province is visited.
nonisolated struct PlaceCountry: Decodable, Identifiable, Hashable {
    let id: String  // ISO code, e.g. "TR"
    let provinces: [PlaceProvince]
    let shape: [[Int]]  // outlines, each a flat list of x, y on the map (see PlaceMap)

    static let all = try! JSONDecoder()
        .decode([PlaceCountry].self, from: Data(contentsOf: Bundle.main.url(forResource: "Places", withExtension: "json")!))
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }

    static let continents = Dictionary(grouping: all, by: \.continent).sorted { $0.key < $1.key }

    var name: String { Locale.current.localizedString(forRegionCode: id) ?? id }

    var continent: String {
        Locale.Region(id).continent.flatMap { Locale.current.localizedString(forRegionCode: $0.identifier) } ?? "Other"
    }

    var flag: String {
        String(String.UnicodeScalarView(id.unicodeScalars.compactMap { UnicodeScalar(127397 + $0.value) }))
    }

    var path: Path { Path(rings: shape) }

    func visited(_ visits: Set<String>) -> Int { provinces.count { visits.contains($0.id) } }

    /// The map colour: none yet, some, or complete.
    @MainActor func fill(_ visits: Set<String>) -> Color {
        let seen = visited(visits)
        return seen == 0 ? .card : seen < provinces.count ? .accent.opacity(0.5) : .accent
    }

    func matches(_ search: String) -> Bool {
        search.isEmpty || name.localizedStandardContains(search) || provinces.contains { $0.name.localizedStandardContains(search) }
    }
}

/// A country on the zoomable map: its simple shape, plus a detailed outline and its provinces' outlines
/// from PlaceShapes.json where they match the provinces (×10 the map grid).
nonisolated struct PlaceOutline {
    let country: PlaceCountry
    let simple: Path
    let detailed: Path?
    let provinces: [(id: String, path: Path, bounds: CGRect)]
    let bounds: CGRect

    static let detail: CGFloat = 1  // past this zoom (points per map unit) the map shows provinces

    func path(_ detailed: Bool) -> Path { detailed ? self.detailed ?? simple : simple }

    static let all: [PlaceOutline] = {
        let shapes = try! JSONDecoder()
            .decode([String: Shape].self, from: Data(contentsOf: Bundle.main.url(forResource: "PlaceShapes", withExtension: "json")!))
        return PlaceCountry.all.map { country in
            let shape = shapes[country.id]
            let simple = country.path, detailed = shape.map { Path(rings: $0.outline, scale: 0.1) }
            let provinces = (shape?.provinces ?? [:]).map { id, rings in
                let path = Path(rings: rings, scale: 0.1)
                return (id: id, path: path, bounds: path.boundingRect)
            }
            return PlaceOutline(country: country, simple: simple, detailed: detailed, provinces: provinces,
                                bounds: simple.boundingRect.union(detailed?.boundingRect ?? .null))
        }
    }()

    private struct Shape: Decodable {
        let outline: [[Int]]
        let provinces: [String: [[Int]]]?
    }
}

nonisolated extension Path {
    /// Outlines stored as flat x, y lists.
    init(rings: [[Int]], scale: CGFloat = 1) {
        self.init()
        for ring in rings {
            addLines(stride(from: 0, to: ring.count, by: 2).map { CGPoint(x: CGFloat(ring[$0]) * scale, y: CGFloat(ring[$0 + 1]) * scale) })
            closeSubpath()
        }
    }
}

nonisolated struct PlaceProvince: Decodable, Identifiable, Hashable {
    let id: String  // GeoNames code; a country without provinces is its own one
    let name: String
}

extension PlaceVisit {
    /// Each started country's visited and missing provinces, for Mímir.
    static func summary(_ context: ModelContext) -> String {
        let visited = Set(((try? context.fetch(FetchDescriptor<PlaceVisit>())) ?? []).map(\.province))
        let lines = PlaceCountry.all.compactMap { country -> String? in
            let seen = country.provinces.filter { visited.contains($0.id) }.map(\.name)
            let missing = country.provinces.filter { !visited.contains($0.id) }.map(\.name)
            if seen.isEmpty { return nil }
            if missing.isEmpty { return "\(country.name): complete, all \(seen.count) provinces" }
            return "\(country.name): \(seen.count) of \(country.provinces.count) provinces. "
                + "Visited: \(seen.joined(separator: ", ")). Not yet: \(missing.joined(separator: ", "))"
        }
        if lines.isEmpty { return "No places visited yet." }
        return "Countries the user has been to (any other country: not visited):\n" + lines.joined(separator: "\n")
    }
}
