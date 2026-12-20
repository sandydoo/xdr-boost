import SwiftUI
import WidgetKit

@main
struct XDRBoostWidgetBundle: WidgetBundle {
    var body: some Widget {
        XDRBoostToggleControl()
        XDRBoostCycleControl()
        XDRBoostSliderWidget()
    }
}
