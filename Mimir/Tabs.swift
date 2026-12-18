import SwiftUI

/// Every switched-on section is a page: swipe between them, or tap the floating bar at the bottom.
struct Tabs: View {
    @AppStorage(Theme.key) private var theme = Theme.darkGreen
    @State private var selected = Feature.home.id
    @State private var tabs = Tabs.shown
    @State private var typing = false

    /// The switched-on features, with Mímir in the middle.
    private static var shown: [Feature] {
        var tabs = features.filter { $0.isOn.wrappedValue }
        tabs.insert(.home, at: (tabs.count + 1) / 2)
        return tabs
    }

    var body: some View {
        TabView(selection: $selected) {
            ForEach(tabs) { feature in
                NavigationStack { feature.view }
                    .contentMargins(.bottom, 72, for: .scrollContent)  // room to scroll past the bar (safe area insets don't reach NavigationStack screens)
                    .tag(feature.id)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
            if !typing { bar }  // hidden while the keyboard is up, which would push it over text boxes
        }
        .onReceive(NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)) { _ in tabs = Self.shown }  // a feature was switched on or off
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in typing = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
        .preferredColorScheme(theme.scheme)  // here, not in MimirApp: there it stops switching back
    }

    private var bar: some View {
        HStack(spacing: 4) {
            ForEach(tabs) { TabButton(feature: $0, selected: $selected) }
        }
        .padding(5)
        .background(.card, in: .capsule)
        .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
        .environment(\.colorScheme, .dark)  // the bar is dark green in both themes
    }
}

private struct TabButton: View {
    let feature: Feature
    @Binding var selected: String

    var body: some View {
        let isSelected = selected == feature.id
        Button { withAnimation { selected = feature.id } } label: {
            Group {
                if feature.id == Feature.home.id {
                    Image(.mimir).resizable().frame(width: 34, height: 34)
                } else {
                    Image(systemName: feature.icon).font(.title2)
                }
            }
            .foregroundStyle(isSelected ? Color.page : Color.inkSoft)
            .frame(width: 64, height: 50)
            .background(isSelected ? Color.accent : .clear, in: .capsule)
        }
        .accessibilityLabel(feature.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    Tabs()
}
