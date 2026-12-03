import XCTest
import Foundation
import CoreFoundation
@testable import BridgeeSDK

final class PrivacyManifestSchemaTests: XCTestCase {
    // Apple NSPrivacyCollectedDataType values, verified against the vendor
    // documentation. Group headings such as UsageData are not valid values.
    // https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacycollecteddatatypes/nsprivacycollecteddatatype
    private let allowedDataTypes: Set<String> = [
        "NSPrivacyCollectedDataTypeName",
        "NSPrivacyCollectedDataTypeEmailAddress",
        "NSPrivacyCollectedDataTypePhoneNumber",
        "NSPrivacyCollectedDataTypePhysicalAddress",
        "NSPrivacyCollectedDataTypeOtherUserContactInfo",
        "NSPrivacyCollectedDataTypeHealth",
        "NSPrivacyCollectedDataTypeFitness",
        "NSPrivacyCollectedDataTypePaymentInfo",
        "NSPrivacyCollectedDataTypeCreditInfo",
        "NSPrivacyCollectedDataTypeOtherFinancialInfo",
        "NSPrivacyCollectedDataTypePreciseLocation",
        "NSPrivacyCollectedDataTypeCoarseLocation",
        "NSPrivacyCollectedDataTypeSensitiveInfo",
        "NSPrivacyCollectedDataTypeContacts",
        "NSPrivacyCollectedDataTypeEmailsOrTextMessages",
        "NSPrivacyCollectedDataTypePhotosorVideos",
        "NSPrivacyCollectedDataTypeAudioData",
        "NSPrivacyCollectedDataTypeGameplayContent",
        "NSPrivacyCollectedDataTypeCustomerSupport",
        "NSPrivacyCollectedDataTypeOtherUserContent",
        "NSPrivacyCollectedDataTypeBrowsingHistory",
        "NSPrivacyCollectedDataTypeSearchHistory",
        "NSPrivacyCollectedDataTypeUserID",
        "NSPrivacyCollectedDataTypeDeviceID",
        "NSPrivacyCollectedDataTypePurchaseHistory",
        "NSPrivacyCollectedDataTypeProductInteraction",
        "NSPrivacyCollectedDataTypeAdvertisingData",
        "NSPrivacyCollectedDataTypeOtherUsageData",
        "NSPrivacyCollectedDataTypeCrashData",
        "NSPrivacyCollectedDataTypePerformanceData",
        "NSPrivacyCollectedDataTypeOtherDiagnosticData",
        "NSPrivacyCollectedDataTypeEnvironmentScanning",
        "NSPrivacyCollectedDataTypeHands",
        "NSPrivacyCollectedDataTypeHead",
        "NSPrivacyCollectedDataTypeOtherDataTypes",
    ]
    private let purposes: Set<String> = [
        "NSPrivacyCollectedDataTypePurposeThirdPartyAdvertising",
        "NSPrivacyCollectedDataTypePurposeDeveloperAdvertising",
        "NSPrivacyCollectedDataTypePurposeAnalytics",
        "NSPrivacyCollectedDataTypePurposeProductPersonalization",
        "NSPrivacyCollectedDataTypePurposeAppFunctionality",
        "NSPrivacyCollectedDataTypePurposeOther",
    ]

    func testPackagedManifestUsesAppleDataTypeIdentifiersAndBooleanFlags() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let value = try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        let manifest = try XCTUnwrap(value as? [String: Any])
        let entries = try XCTUnwrap(manifest["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        XCTAssertFalse(entries.isEmpty)
        var seen = Set<String>()
        for entry in entries {
            let kind = try XCTUnwrap(entry["NSPrivacyCollectedDataType"] as? String)
            XCTAssertTrue(allowedDataTypes.contains(kind), "Unrecognized Apple collected data type: \(kind)")
            XCTAssertTrue(seen.insert(kind).inserted, "Duplicate collected data type")
            for key in ["NSPrivacyCollectedDataTypeLinked", "NSPrivacyCollectedDataTypeTracking"] {
                let boolean = try XCTUnwrap(entry[key] as? NSNumber)
                XCTAssertEqual(CFGetTypeID(boolean), CFBooleanGetTypeID(), "Privacy flags must be booleans")
            }
            let declared = try XCTUnwrap(entry["NSPrivacyCollectedDataTypePurposes"] as? [String])
            XCTAssertFalse(declared.isEmpty)
            XCTAssertTrue(Set(declared).isSubset(of: purposes), "Unrecognized Apple collection purpose")
        }
    }
}
