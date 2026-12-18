import SwiftUI
import SwiftData

/// The world map, full screen: pinch to zoom, drag to move around. Zoomed in, countries split into their provinces;
/// tap one to tick it. Zoomed out, tapping a country zooms in on it.
struct PlaceZoomMap: View {
    let focus: PlaceCountry?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var visits: [PlaceVisit]
    @State private var tapped: PlaceProvince?
    @State private var listed: PlaceCountry?  // a country whose provinces aren't on the map

    var body: some View {
        let visited = Set(visits.map(\.province))
        ZStack(alignment: .topTrailing) {
            PlaceScroller(visited: visited, focus: focus.map(\.path.boundingRect), tap: tap)
                .ignoresSafeArea()

            Button("Close", systemImage: "xmark") { dismiss() }
                .labelStyle(.iconOnly)
                .font(.title3)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .padding()

            if let tapped {
                Label(tapped.name, systemImage: visited.contains(tapped.id) ? "checkmark.circle.fill" : "circle")
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.card, in: .capsule)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom)
            }
        }
        .background(.page)
        .sensoryFeedback(.selection, trigger: visits.count)
        .sheet(item: $listed) { country in
            NavigationStack { PlaceProvinces(country: country) }
                .presentationBackground(.page)
        }
    }

    /// Returns the area to zoom in on, if any.
    private func tap(_ point: CGPoint, zoom: CGFloat) -> CGRect? {
        let detailed = zoom > PlaceOutline.detail
        guard let outline = PlaceOutline.all.first(where: { $0.bounds.contains(point) && $0.path(detailed).contains(point, eoFill: true) })
        else { return nil }
        let country = outline.country
        if !detailed { return outline.bounds }
        if let province = outline.provinces.first(where: { $0.bounds.contains(point) && $0.path.contains(point, eoFill: true) }) {
            toggle(country.provinces.first { $0.id == province.id })
        } else if country.provinces.count == 1 {
            toggle(country.provinces.first)
        } else {
            listed = country
        }
        return nil
    }

    private func toggle(_ province: PlaceProvince?) {
        guard let province else { return }
        if let visit = visits.first(where: { $0.province == province.id }) {
            context.delete(visit)
        } else {
            context.insert(PlaceVisit(province: province.id))
        }
        tapped = province
    }
}

/// UIKit's scroll view does the pinching and dragging, with momentum, over a map drawn in tiles.
private struct PlaceScroller: UIViewRepresentable {
    let visited: Set<String>
    let focus: CGRect?
    let tap: (CGPoint, CGFloat) -> CGRect?

    func makeUIView(context: Context) -> PlaceScrollView { PlaceScrollView(focus: focus) }

    func updateUIView(_ view: PlaceScrollView, context: Context) {
        let colors = [Color.card, .accent.opacity(0.5), .accent, .page].map { $0.resolve(in: context.environment).cgColor }
        view.tiles.update(PlaceTiles.Look(visited: visited, none: colors[0], some: colors[1], all: colors[2], border: colors[3]))
        view.tap = tap
    }
}

private final class PlaceScrollView: UIScrollView, UIScrollViewDelegate {
    let tiles = PlaceTiles()
    private let map = UIView(frame: CGRect(origin: .zero, size: PlaceMap.size))
    private var focus: CGRect?
    var tap: (CGPoint, CGFloat) -> CGRect? = { _, _ in nil }

    init(focus: CGRect?) {
        self.focus = focus
        super.init(frame: .zero)
        tiles.frame = map.bounds
        map.layer.addSublayer(tiles)
        addSubview(map)
        delegate = self
        contentInsetAdjustmentBehavior = .never
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        maximumZoomScale = 15
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Starts with the whole world across the screen, or on the country opened.
    override func layoutSubviews() {
        super.layoutSubviews()
        let fit = bounds.width / map.bounds.width
        guard fit > 0, minimumZoomScale != fit else { return }
        tiles.contentsScale = traitCollection.displayScale
        minimumZoomScale = fit
        zoomScale = fit
        if let focus { show(focus, around: CGPoint(x: focus.midX, y: focus.midY), animated: false) }
        focus = nil
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { map }

    /// Keeps a short map in the middle of the screen.
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let top = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: top, left: 0, bottom: top, right: 0)
    }

    /// Zooms in until provinces show: on the whole area if it fits, otherwise around the point.
    private func show(_ area: CGRect, around point: CGPoint, animated: Bool) {
        let fits = min(bounds.width / area.width, bounds.height / area.height) * 0.9
        let scale = min(max(fits, 2), maximumZoomScale)
        let center = fits >= 2 ? CGPoint(x: area.midX, y: area.midY) : point
        let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
        zoom(to: CGRect(origin: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2), size: size), animated: animated)
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        let point = gesture.location(in: map)
        if let area = tap(point, zoomScale) { show(area, around: point, animated: true) }
    }
}

/// Draws the map in tiles, off the main thread, in more detail the further you zoom in.
/// Redrawing it every frame was too slow once provinces show.
nonisolated private final class PlaceTiles: CATiledLayer {
    struct Look {
        let visited: Set<String>
        let none, some, all, border: CGColor
    }

    private let lock = NSLock()
    private var look: Look?

    override class func fadeDuration() -> CFTimeInterval { 0 }

    override init() {
        super.init()
        tileSize = CGSize(width: 512, height: 512)
        levelsOfDetail = 8  // from 1/8 to 16 points per map unit
        levelsOfDetailBias = 4
    }

    override init(layer: Any) { super.init(layer: layer) }

    required init?(coder: NSCoder) { fatalError() }

    /// Redraws only the countries whose ticks changed.
    func update(_ new: Look) {
        let old = lock.withLock { look }
        lock.withLock { look = new }
        guard let old, old.border == new.border else { return setNeedsDisplay() }
        let changed = old.visited.symmetricDifference(new.visited)
        if changed.count > 20 { return setNeedsDisplay() }
        for outline in PlaceOutline.all where outline.country.provinces.contains(where: { changed.contains($0.id) }) {
            setNeedsDisplay(outline.bounds)
        }
    }

    override func draw(in context: CGContext) {
        guard let look = lock.withLock({ look }) else { return }
        let area = context.boundingBoxOfClipPath
        let zoom = context.ctm.a / contentsScale
        let detailed = zoom > PlaceOutline.detail
        context.setStrokeColor(look.border)
        for outline in PlaceOutline.all where outline.bounds.intersects(area) {
            if detailed && !outline.provinces.isEmpty {
                context.setLineWidth(0.6 / zoom)
                for province in outline.provinces where province.bounds.intersects(area) {
                    context.setFillColor(look.visited.contains(province.id) ? look.all : look.none)
                    context.addPath(province.path.cgPath)
                    context.drawPath(using: .eoFillStroke)
                }
            } else {
                let seen = outline.country.visited(look.visited)
                context.setFillColor(seen == 0 ? look.none : seen < outline.country.provinces.count ? look.some : look.all)
                context.addPath(outline.path(detailed).cgPath)
                context.fillPath(using: .evenOdd)
            }
            context.setLineWidth(1.5 / zoom)
            context.addPath(outline.path(detailed).cgPath)
            context.strokePath()
        }
    }
}
