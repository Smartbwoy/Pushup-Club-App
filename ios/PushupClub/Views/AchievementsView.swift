import SwiftUI
import PushupCore

struct AchievementsView: View {
    @EnvironmentObject private var store: AppStore
    @State private var share: ProgressShare?
    var body: some View {
        let badges = Achievement.evaluate(snapshot: store.snapshot)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Text("\(badges.filter(\.earned).count) of \(badges.count) earned").font(.title2.bold())
                Text("Build consistency one workout at a time.").foregroundStyle(.secondary)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 16)], spacing: 16) {
                    ForEach(badges) { badge in
                        Panel {
                            Image(systemName: badge.symbol).font(.system(size: 34)).foregroundStyle(badge.earned ? ClubTheme.green : Color.gray)
                            Text(badge.tier.uppercased()).font(.caption2.bold()).foregroundStyle(.secondary)
                            Text(badge.title).font(.headline)
                            Text(badge.detail).font(.caption).foregroundStyle(.secondary).frame(minHeight: 32, alignment: .topLeading)
                            if badge.earned { Label("Earned", systemImage: "checkmark.seal.fill").font(.caption).foregroundStyle(ClubTheme.green) }
                            else { ProgressView(value: badge.fraction); Text("\(badge.current) / \(badge.target)").font(.caption).monospacedDigit() }
                        }.accessibilityElement(children: .combine)
                    }
                }
                MainButton(title: "Share progress", symbol: "square.and.arrow.up") { share = makeProgressShare(snapshot: store.snapshot) }
            }.padding(20).frame(maxWidth: 800).frame(maxWidth: .infinity)
        }.background(ClubTheme.background).navigationTitle("Your trophies").sheet(item: $share) { ActivitySheet(items: [$0.image]) }
    }
}
