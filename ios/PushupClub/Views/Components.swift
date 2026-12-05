import SwiftUI
import PushupCore

enum ClubTheme {
    static let green = Color(red: 0.55, green: 0.96, blue: 0.35)
    static let background = Color(red: 0.035, green: 0.05, blue: 0.06)
    static let panel = Color(red: 0.075, green: 0.095, blue: 0.105)
}

struct Panel<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
            .background(ClubTheme.panel, in: RoundedRectangle(cornerRadius: 22))
    }
}
struct MainButton: View {
    let title: String
    var symbol = "play.fill"
    let action: () -> Void
    var body: some View {
        Button(action: action) { Label(title, systemImage: symbol).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 10) }
            .buttonStyle(.borderedProminent).tint(ClubTheme.green).foregroundStyle(.black).controlSize(.large)
    }
}
struct StatTile: View {
    let title: String
    let value: String
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: symbol).foregroundStyle(ClubTheme.green)
            Text(value).font(.title2.bold()).monospacedDigit().minimumScaleFactor(0.6).lineLimit(1)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(15).background(ClubTheme.panel, in: RoundedRectangle(cornerRadius: 18))
            .accessibilityElement(children: .combine)
    }
}
struct ActivitySheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
        controller.modalPresentationStyle = .pageSheet
        return controller
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
struct ProgressShare: Identifiable { let id = UUID(); let image: UIImage }

@MainActor
func makeProgressShare(snapshot: AppSnapshot) -> ProgressShare? {
    let view = VStack(alignment: .leading, spacing: 30) {
        Label("PUSHUP CLUB", systemImage: "figure.strengthtraining.traditional").font(.title2.bold()).foregroundStyle(ClubTheme.green)
        Text("Small sets.\nStrong habits.").font(.system(size: 58, weight: .heavy, design: .rounded))
        Text("\(Metrics.weekly(snapshot.sessions))").font(.system(size: 120, weight: .bold, design: .rounded)).foregroundStyle(ClubTheme.green)
        Text("PUSH-UPS IN THE LAST 7 DAYS").font(.headline)
        HStack(spacing: 40) {
            VStack(alignment: .leading) { Text("\(Metrics.streak(snapshot.sessions, plans: snapshot.dailyPlans))").font(.largeTitle.bold()); Text("day streak") }
            VStack(alignment: .leading) { Text("\(snapshot.sessions.reduce(0) { $0 + $1.totalPushUps })").font(.largeTitle.bold()); Text("lifetime reps") }
        }
        Spacer()
        Text("One workout at a time.").font(.title3).foregroundStyle(.secondary)
    }.padding(48).frame(width: 600, height: 750).background(ClubTheme.background).foregroundStyle(.white).environment(\.colorScheme, .dark)
    let renderer = ImageRenderer(content: view); renderer.scale = 2
    return renderer.uiImage.map { ProgressShare(image: $0) }
}
