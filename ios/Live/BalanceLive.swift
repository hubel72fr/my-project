import ActivityKit
import WidgetKit
import SwiftUI

@main
struct BalanceLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BrewActivity.self) { context in
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Balance · " + context.attributes.recipe).font(.caption)
                    ActivityInstruction(context: context)
                }
                Spacer()
                Elapsed(state: context.state).font(.custom("GeistMono-Light", size: 28, relativeTo: .title)).frame(width: 110)
            }.padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text("Balance").font(.headline) }
                DynamicIslandExpandedRegion(.trailing) { Elapsed(state: context.state).font(.custom("GeistMono-Light", size: 16, relativeTo: .body)).frame(width: 90) }
                DynamicIslandExpandedRegion(.bottom) { ActivityInstruction(context: context) }
            } compactLeading: {
                Image(systemName: context.state.paused != nil ? "pause.fill" : (context.isStale ? "clock" : "drop.fill"))
                    .accessibilityLabel(context.state.paused != nil ? "En pause" : (context.isStale ? "Ouvre Balance" : "Préparation"))
            } compactTrailing: {
                Elapsed(state: context.state).font(.custom("GeistMono-Light", size: 16, relativeTo: .body)).frame(width: 58)
            } minimal: {
                Image(systemName: context.state.paused != nil ? "pause.fill" : (context.isStale ? "clock" : "drop.fill"))
                    .accessibilityLabel(context.state.paused != nil ? "En pause" : (context.isStale ? "Ouvre Balance" : "Préparation"))
            }
        }
    }
}

private struct ActivityInstruction: View {
    let context: ActivityViewContext<BrewActivity>
    var body: some View {
        if context.state.paused != nil { Text("En pause") }
        else if context.isStale { Text("Ouvre Balance pour la suite") }
        else {
            VStack(alignment: .leading) {
                Text(context.state.action).font(.headline)
                Text("Total visé · \(context.state.target) g")
            }
        }
    }
}

private struct Elapsed: View {
    let state: BrewActivity.ContentState
    var body: some View {
        Group {
            if let seconds = state.paused { Text(String(format: "%02d:%02d", seconds/60, seconds%60)) }
            else { Text(state.origin, style: .timer) }
        }.monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
    }
}
