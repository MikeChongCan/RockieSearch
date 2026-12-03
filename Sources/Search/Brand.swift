import Foundation

// RockieSearch's identity, read from the app's own Info.plist (build.sh writes
// the keys when brand.env was sourced, ROCKIE=1), with upstream's value as the
// fallback. Fork-only: an unbranded build reads no keys and gets exactly the
// strings upstream hard-coded, so nothing here changes Search's behaviour.
//
// Kept deliberately tiny and free of anything but Info.plist reads: it is
// consulted from the main thread and from the updater's detached work alike.
enum Brand {
    static func info(_ key: String) -> String? {
        (Bundle.main.object(forInfoDictionaryKey: key) as? String).flatMap { $0.isEmpty ? nil : $0 }
    }

    /// The Developer ID team that signs a branded release, and with it its feed.
    static let team = info("SearchTeamIdentifier") ?? "7BYKA895MC"
    /// The line under the name: "by RockieStar", never "by Office Commun".
    static let maker = info("SearchMaker") ?? "Office Commun"
    /// The old JSON feed (AI engine + devtools only), when the build names one.
    static let feed = info("SearchFeedURL").flatMap(URL.init(string:))
    /// True when this copy is branded: build.sh (ROCKIE=1) wrote the team key.
    /// Not from the display name, which a dev build localises ("Search Dev").
    static let isBranded = info("SearchTeamIdentifier") != nil
    /// What people call this build, in menus and in the About window. Read
    /// unlocalised, and only for a branded build: an unbranded one (dev builds
    /// included) is "Search", as upstream hard-codes it.
    static let name = isBranded ? ((Bundle.main.infoDictionary?["CFBundleDisplayName"] as? String) ?? "Search") : "Search"
    static let upstreamBundleID = "com.officecommun.search"
    static let bundleID = Bundle.main.bundleIdentifier ?? upstreamBundleID

    /// True when this copy is branded: the name it shows is not upstream's.
    /// Used to give RockieSearch a data folder of its own (Store.folder) so it
    /// never shares history or sessions with an installed upstream Search.
    static var branded: Bool { isBranded }
}
