import ActivityKit
import SwiftUI
import WidgetKit

/// Dynamic Island + Lock Screen presentation of a check, drawn in the style chosen in Advanced Settings.
struct CheckLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: CheckActivityAttributes.self) { context in
            IslandLockScreenView(state: context.state, style: context.attributes.style, startedAt: context.attributes.startedAt)
                .activityBackgroundTint(Palette.canvas)
                .activitySystemActionForegroundColor(Palette.text)
        } dynamicIsland: { context in
            let state = context.state
            let style = context.attributes.style
            let start = context.attributes.startedAt
            let display = IslandDisplay(state: state, style: style)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    IslandRegionView(region: .leading, state: state, style: style, startedAt: start)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    IslandRegionView(region: .trailing, state: state, style: style, startedAt: start)
                }
                DynamicIslandExpandedRegion(.center) {
                    IslandRegionView(region: .center, state: state, style: style, startedAt: start)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    IslandRegionView(region: .bottom, state: state, style: style, startedAt: start)
                }
            } compactLeading: {
                IslandRegionView(region: .compactLeading, state: state, style: style, startedAt: start)
            } compactTrailing: {
                IslandRegionView(region: .compactTrailing, state: state, style: style, startedAt: start)
            } minimal: {
                IslandRegionView(region: .minimal, state: state, style: style, startedAt: start)
            }
            .keylineTint(display.isChecking ? Palette.text : display.color)
        }
    }
}
