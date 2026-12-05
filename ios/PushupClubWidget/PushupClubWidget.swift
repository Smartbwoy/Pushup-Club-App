import WidgetKit
import SwiftUI

private struct Summary: Codable {
    var today: Int
    var target: Int
    var updatedAt: Double
    var total: Int
    static let empty = Summary(today: 0, target: 25, updatedAt: 0, total: 0)
}
private struct Entry: TimelineEntry { let date: Date; let summary: Summary }
private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: Date(), summary: Summary(today: 15, target: 25, updatedAt: Date().timeIntervalSince1970, total: 120)) }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry(date: Date(), summary: read())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date(), midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        completion(Timeline(entries: [Entry(date: now, summary: read())], policy: .after(midnight)))
    }
    private func read() -> Summary {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String,
              let folder = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group),
              let data = try? Data(contentsOf: folder.appendingPathComponent("widget-summary.json")),
              let summary = try? JSONDecoder().decode(Summary.self, from: data) else { return .empty }
        return summary
    }
}
private struct WidgetView: View {
    let entry: Entry
    @Environment(\.widgetFamily) private var family
    private var today: Int { Calendar.current.isDate(entry.date, inSameDayAs: Date(timeIntervalSince1970: entry.summary.updatedAt)) ? entry.summary.today : 0 }
    var body: some View {
        HStack(spacing: 24) {
            VStack(alignment: .leading, spacing: 8) {
                Label("PUSHUP CLUB", systemImage: "figure.strengthtraining.traditional").font(.caption2.bold()).foregroundStyle(.green)
                Text("\(today)").font(.system(size: 38, weight: .heavy, design: .rounded)).monospacedDigit()
                Text("of \(entry.summary.target) reps today").font(.caption).foregroundStyle(.secondary)
                ProgressView(value: Double(min(today, entry.summary.target)), total: Double(max(1, entry.summary.target))).tint(.green)
            }
            if family == .systemMedium {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(entry.summary.total)").font(.title2.bold())
                    Text("lifetime reps").font(.caption).foregroundStyle(.secondary)
                    Label("Start a set", systemImage: "play.fill").font(.caption.bold()).foregroundStyle(.green)
                }
            }
        }.privacySensitive().containerBackground(for: .widget) { Color(red: 0.035, green: 0.05, blue: 0.06) }
            .widgetURL(URL(string: "pushupclub://workout"))
    }
}
@main
struct PushupClubWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "PushupClubSummary", provider: Provider()) { WidgetView(entry: $0) }
            .configurationDisplayName("Your next set").description("Today's goal, lifetime reps, and a shortcut to your workout.")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}
