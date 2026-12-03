import Foundation
import Sparkle

// Sparkle, for a branded build (brand.env's BRAND_SPARKLE_KEY and the
// SUFeedURL build.sh writes). Fork-only: upstream's own updater is left as it
// is, and this class does nothing at all for an unbranded app — Info.plist has
// no SUFeedURL, so `active` is false and no updater is ever made.
//
// Where it is wired in (each a guarded insert in an upstream file):
//   - Browser.swift, at launch beside Updater.checkIfDue: touch `shared` so
//     the updater starts.
//   - Updater.check(then:), after fetch(): with Sparkle active, the custom
//     updater only ever takes the AI engine and devtools offers; it says
//     nothing newer and never installs an app.
//   - Updater.checkByHand(): Sparkle's own "Check for Updates…".
//   - Prefs.installsUpdates: "Install updates on its own" also drives
//     Sparkle's automaticallyDownloadsUpdates.
@MainActor
final class SparkleUpdates {
    static let shared = SparkleUpdates()

    /// Whether this build hands updates to Sparkle: it names a feed and this
    /// is not a test run. Read at launch, once; the controller is only ever
    /// made when it is true.
    let active: Bool = Brand.info("SUFeedURL") != nil && !Store.testing

    private var controller: SPUStandardUpdaterController?

    private init() {}

    /// Made at the first touch — at launch — not here: `shared` is read in
    /// places (the Prefs switch, the menu) where starting an updater would be
    /// wrong, and SPUStandardUpdaterController(startingUpdater:) has to be on
    /// the main thread once the app is up.
    private var updater: SPUUpdater? {
        guard active else { return nil }
        if controller == nil {
            controller = SPUStandardUpdaterController(
                startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil
            )
        }
        return controller?.updater
    }

    /// Take the value the switch was left at, and start the updater.
    func start() {
        _ = updater
        automaticallyDownloads = Store.settings.object(forKey: Updater.installKey) as? Bool ?? true
    }

    func checkForUpdates() {
        updater?.checkForUpdates()
    }

    /// Settings › About › "Install updates on its own", kept in step with
    /// Sparkle's own switch: on, Sparkle downloads and installs on its own;
    /// off, it offers and waits to be asked.
    var automaticallyDownloads: Bool {
        get { updater?.automaticallyDownloadsUpdates ?? false }
        set { updater?.automaticallyDownloadsUpdates = newValue }
    }
}
