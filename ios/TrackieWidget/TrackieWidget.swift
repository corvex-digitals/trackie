import SwiftUI
import WidgetKit

/// "Today" widget for iOS, mirroring the Android one. Reads what
/// lib/core/platform/home_widget_sync.dart writes to the shared App Group.
/// See README.md in this folder for adding the target in Xcode.

private let appGroup = "group.com.trackie.trackie"

struct TodayRow: Identifiable {
    let id: String
    let time: String
    let title: String
}

struct TodayEntry: TimelineEntry {
    let date: Date
    let header: String
    let progress: String
    let rows: [TodayRow]
    let empty: String

    static func load() -> TodayEntry {
        let d = UserDefaults(suiteName: appGroup)
        func s(_ key: String) -> String { d?.string(forKey: key) ?? "" }
        let rows = (0..<3).compactMap { i -> TodayRow? in
            let id = s("row\(i)_id")
            return id.isEmpty ? nil : TodayRow(id: id, time: s("row\(i)_time"), title: s("row\(i)_title"))
        }
        let header = s("header")
        return TodayEntry(date: Date(), header: header.isEmpty ? "Today" : header,
                          progress: s("progress"), rows: rows, empty: s("empty"))
    }
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> TodayEntry {
        TodayEntry(date: Date(), header: "Today", progress: "2/5",
                   rows: [TodayRow(id: "1", time: "09:00", title: "Gym")], empty: "")
    }

    func getSnapshot(in context: Context, completion: @escaping (TodayEntry) -> Void) {
        completion(TodayEntry.load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TodayEntry>) -> Void) {
        // The app reloads the widget after every change; refresh hourly too
        // so finished tasks drop off.
        let next = Calendar.current.date(byAdding: .hour, value: 1, to: Date())!
        completion(Timeline(entries: [TodayEntry.load()], policy: .after(next)))
    }
}

struct TrackieTodayWidgetView: View {
    let entry: TodayEntry

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(entry.header).font(.headline)
                Spacer()
                Text(entry.progress).font(.headline).foregroundColor(.orange)
            }
            ForEach(entry.rows) { row in
                Link(destination: URL(string: "trackie://occurrence/\(row.id)?homeWidget")!) {
                    HStack(spacing: 8) {
                        Text(row.time).font(.caption.bold()).foregroundColor(.orange)
                            .frame(minWidth: 44, alignment: .leading)
                        Text(row.title).font(.subheadline).lineLimit(1)
                    }
                }
            }
            if !entry.empty.isEmpty {
                Text(entry.empty).font(.subheadline).foregroundColor(.secondary)
            }
            Spacer(minLength: 0)
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

@main
struct TrackieTodayWidget: Widget {
    let kind = "TrackieTodayWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            TrackieTodayWidgetView(entry: entry)
        }
        .configurationDisplayName("Today")
        .description("Today's progress and your next tasks")
        .supportedFamilies([.systemMedium])
    }
}
