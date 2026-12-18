import SwiftUI

/// The world, each country filled by how much of it you've seen. Tapping opens the zoomable map, on the country tapped.
struct PlaceMap: View {
    let visited: Set<String>
    let open: (PlaceCountry?) -> Void

    static let size = CGSize(width: 2000, height: 986)  // Places.json's map: Miller projection, 84°N to about 56°S

    var body: some View {
        GeometryReader { geometry in
            let scale = geometry.size.width / Self.size.width
            Canvas { context, _ in
                context.scaleBy(x: scale, y: scale)
                for country in PlaceCountry.all {
                    context.fill(country.path, with: .color(country.fill(visited)), style: FillStyle(eoFill: true))
                    context.stroke(country.path, with: .color(.page), lineWidth: 1.5)
                }
            }
            .onTapGesture { point in
                let point = CGPoint(x: point.x / scale, y: point.y / scale)
                open(PlaceCountry.all.first { $0.path.contains(point, eoFill: true) })
            }
        }
        .aspectRatio(Self.size, contentMode: .fit)
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "arrow.up.left.and.arrow.down.right")
                .font(.caption.bold())
                .foregroundStyle(.inkSoft)
                .padding(8)
        }
        .accessibilityHidden(true)  // the list below has the same
    }
}
