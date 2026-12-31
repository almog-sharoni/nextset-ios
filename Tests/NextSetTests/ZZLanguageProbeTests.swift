import Foundation
import ObjectiveC
import Testing
@testable import NextSet

/// Temporary: which lookups can be redirected at runtime. Removed after one run.
private final class ProbeBundle: Bundle, @unchecked Sendable {
    nonisolated(unsafe) static var hits: [String] = []
    nonisolated(unsafe) static var target: Bundle?
    override func localizedString(forKey key: String, value: String?, table tableName: String?) -> String {
        Self.hits.append(key)
        return Self.target?.localizedString(forKey: key, value: value, table: tableName)
            ?? super.localizedString(forKey: key, value: value, table: tableName)
    }
}

@MainActor
@Suite struct ZZLanguageProbeTests {
    @Test func probe() throws {
        var out: [String] = []
        let path = try #require(Bundle.main.path(forResource: "he", ofType: "lproj"))
        let he = try #require(Bundle(path: path))
        let heLocale = Locale(identifier: "he_IL")
        out.append("base=\(String(localized: "Done")) pref=\(Bundle.main.preferredLocalizations) cur=\(Locale.current.identifier)")
        out.append("explicitBundle=\(String(localized: "Done", bundle: he))")
        out.append("localeArg=\(String(localized: "Done", locale: heLocale))")
        var res = LocalizedStringResource("Done")
        res.locale = heLocale
        out.append("resourceLocale=\(String(localized: res))")

        UserDefaults.standard.set(["he"], forKey: "AppleLanguages")
        out.append("afterDefaults=\(String(localized: "Done")) ns=\(NSLocalizedString("Done", comment: "")) pref=\(Bundle.main.preferredLocalizations) cur=\(Locale.current.identifier) auto=\(Locale.autoupdatingCurrent.identifier) langs=\(Locale.preferredLanguages)")
        UserDefaults.standard.removeObject(forKey: "AppleLanguages")

        let original: AnyClass = object_getClass(Bundle.main)!
        ProbeBundle.target = he
        object_setClass(Bundle.main, ProbeBundle.self)
        ProbeBundle.hits = []
        out.append("swizzled loc=\(String(localized: "Done")) hits=\(ProbeBundle.hits.count)")
        ProbeBundle.hits = []
        out.append("swizzled res=\(String(localized: LocalizedStringResource("Done"))) hits=\(ProbeBundle.hits.count)")
        ProbeBundle.hits = []
        out.append("swizzled attr=\(String(AttributedString(localized: "Done").characters)) hits=\(ProbeBundle.hits.count)")
        ProbeBundle.hits = []
        out.append("swizzled ns=\(NSLocalizedString("Done", comment: "")) hits=\(ProbeBundle.hits.count)")
        object_setClass(Bundle.main, original)

        var count: UInt32 = 0
        var names: [String] = []
        if let methods = class_copyMethodList(Bundle.self, &count) {
            for index in 0..<Int(count) {
                let name = NSStringFromSelector(method_getName(methods[index]))
                if name.lowercased().contains("localiz") { names.append(name) }
            }
            free(methods)
        }
        out.append("methods=\(names.sorted())")
        Issue.record("PROBE\n\(out.joined(separator: "\n"))")
    }
}
