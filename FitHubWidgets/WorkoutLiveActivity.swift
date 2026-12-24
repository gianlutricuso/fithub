import ActivityKit
import SwiftUI
import WidgetKit

struct WorkoutLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: WorkoutActivityAttributes.self) { c in
            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Ic(c.attributes.icon, 20, bold: true).foregroundStyle(Theme.green)
                    Text(c.attributes.title).font(.system(size: 15, weight: .bold))
                    Spacer()
                    if c.state.paused { Text("En pausa").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.orange) }
                }
                HStack(alignment: .firstTextBaseline) {
                    clock(c.state).font(.system(size: 34, weight: .heavy).monospacedDigit())
                    Spacer()
                    metric(c.state.km, "km")
                    metric(c.state.pace, "min/km")
                    metric("\(Int(c.state.kcal))", "kcal")
                }
            }
            .foregroundStyle(.white)
            .padding(16)
            .activityBackgroundTint(.black.opacity(0.75))
            .widgetURL(URL(string: "fithub://train"))
        } dynamicIsland: { c in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Ic(c.attributes.icon, 26, bold: true).foregroundStyle(Theme.green) }
                DynamicIslandExpandedRegion(.trailing) { metric(c.state.km, "km") }
                DynamicIslandExpandedRegion(.center) { clock(c.state).font(.system(size: 26, weight: .heavy).monospacedDigit()) }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(verbatim: "\(c.state.pace) min/km · \(Int(c.state.kcal)) kcal").font(.system(size: 14))
                }
            } compactLeading: {
                Ic(c.attributes.icon, 18, bold: true).foregroundStyle(Theme.green)
            } compactTrailing: {
                Text(verbatim: "\(c.state.km) km").font(.system(size: 13, weight: .bold).monospacedDigit())
            } minimal: {
                Ic(c.attributes.icon, 16, bold: true).foregroundStyle(Theme.green)
            }
            .widgetURL(URL(string: "fithub://train"))
        }
    }

    /// En marcha el reloj corre solo; en pausa queda fijo.
    @ViewBuilder private func clock(_ s: WorkoutActivityAttributes.ContentState) -> some View {
        if s.paused {
            Text(s.time)
        } else {
            Text(timerInterval: s.clockStart...s.clockStart.addingTimeInterval(24 * 3600), countsDown: false)
                .multilineTextAlignment(.leading)
        }
    }

    private func metric(_ value: String, _ unit: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: 18, weight: .bold).monospacedDigit())
            Text(unit).font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
        }
        .frame(minWidth: 48)
    }
}
