import SwiftUI
import WidgetKit
import notify

struct Entry: TimelineEntry {
    let date: Date
    let on: Bool
}

struct Provider: TimelineProvider {
    // The app publishes its state on a Darwin notification name; readable from the sandbox.
    func entry() -> Entry {
        var token: Int32 = 0
        var state: UInt64 = 0
        notify_register_check("local.latte.state", &token)
        notify_get_state(token, &state)
        notify_cancel(token)
        return Entry(date: .now, on: state == 1)
    }

    func placeholder(in context: Context) -> Entry { Entry(date: .now, on: false) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(entry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [entry()], policy: .after(.now + 900)))
    }
}

struct AwakeView: View {
    let entry: Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: entry.on ? "cup.and.saucer.fill" : "cup.and.saucer")
                .font(.system(size: 30))
                .foregroundStyle(entry.on ? Color.orange : Color.secondary)
            Spacer()
            Text("Latte").font(.headline)
            Text(entry.on ? "On · tap to stop" : "Off · tap to start")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "latte://toggle"))
    }
}

@main
struct AwakeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Latte", provider: Provider()) { AwakeView(entry: $0) }
            .configurationDisplayName("Latte")
            .description("Keep the Mac running for Claude with the screen off, sound muted and Wi-Fi on.")
            .supportedFamilies([.systemSmall])
    }
}
