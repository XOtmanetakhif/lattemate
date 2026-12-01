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
        notify_register_check("local.lattemate.state", &token)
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
            Text("🧋")
                .font(.system(size: 34))
                .saturation(entry.on ? 1 : 0)
                .opacity(entry.on ? 1 : 0.5)
            Spacer()
            Text("LatteMate").font(.headline)
            Text(entry.on ? "On · tap to stop" : "Off · tap to start")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .containerBackground(.fill.tertiary, for: .widget)
        .widgetURL(URL(string: "lattemate://toggle"))
    }
}

@main
struct AwakeWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LatteMate", provider: Provider()) { AwakeView(entry: $0) }
            .configurationDisplayName("LatteMate")
            .description("Keep the Mac running for Claude with the screen off, sound muted and Wi-Fi on. By the GridMate team.")
            .supportedFamilies([.systemSmall])
    }
}
