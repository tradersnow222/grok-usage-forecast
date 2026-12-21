import XCTest
import GrokUsageForecast

final class PopoverSettingsChromeTests: XCTestCase {
    func testHeaderCollapseHidesSettings() {
        XCTAssertFalse(PopoverSettingsChrome.visibilityAfterHeaderCollapse())
    }

    func testCollapseHeaderCopyAndChevron() {
        XCTAssertEqual(PopoverSettingsChrome.title, "Settings")
        XCTAssertEqual(PopoverSettingsChrome.collapseChevronSymbol, "chevron.down")
        XCTAssertEqual(PopoverSettingsChrome.collapseAccessibilityLabel, "Settings")
        XCTAssertEqual(
            PopoverSettingsChrome.collapseAccessibilityHint,
            "Collapses the Settings section"
        )
        let copy = [
            PopoverSettingsChrome.title,
            PopoverSettingsChrome.collapseChevronSymbol,
            PopoverSettingsChrome.collapseAccessibilityLabel,
            PopoverSettingsChrome.collapseAccessibilityHint
        ].joined(separator: "\n")
        XCTAssertFalse(copy.contains("\u{2014}"))
        XCTAssertFalse(copy.contains("\u{2013}"))
    }
}
