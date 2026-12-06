import Foundation
import Testing

struct PrivacyManifestTests {
    @Test func appBundleDeclaresReasonsForFileTimestampAccess() throws {
        let url = try #require(Bundle.main.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let contents = try Data(contentsOf: url)
        let plist = try PropertyListSerialization.propertyList(from: contents, format: nil)
        let manifest = try #require(plist as? [String: Any])
        let accessedAPIs = try #require(manifest["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let timestampEntries = accessedAPIs.filter {
            $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryFileTimestamp"
        }

        #expect(timestampEntries.count == 1)
        let reasons = try #require(timestampEntries.first?["NSPrivacyAccessedAPITypeReasons"] as? [String])
        #expect(reasons.contains("3B52.1")) // A file selected for import.
        #expect(reasons.contains("C617.1")) // Temporary exports in the app container.
    }
}
