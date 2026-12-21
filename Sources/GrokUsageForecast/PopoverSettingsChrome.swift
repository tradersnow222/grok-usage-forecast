import Foundation

// User rule: Settings collapse copy and view state stay out of the view so swift test can cover them.
public enum PopoverSettingsChrome {
    public static let title = "Settings"
    public static let collapseChevronSymbol = "chevron.down"
    public static let collapseAccessibilityLabel = "Settings"
    public static let collapseAccessibilityHint = "Collapses the Settings section"

    /// Header caret always hides the Settings section.
    public static func visibilityAfterHeaderCollapse() -> Bool {
        false
    }
}
