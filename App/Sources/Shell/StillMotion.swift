import SwiftUI

extension Animation {
    /// This animation, or none while Reduce Motion is on. For anything that slides, grows or
    /// pops; fades and hover colors can stay.
    @MainActor var unlessReduced: Animation? {
        PanelController.reduceMotion ? nil : self
    }
}
