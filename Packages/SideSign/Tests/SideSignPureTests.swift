import Foundation
import XCTest
@testable import SideSign

/// Covers SideSign's own pure, dependency-free helpers: the deterministic API the app links
/// directly but the synthesized native-signing-smoke harness (which tests VexSign's codec
/// wrappers) never exercises on its own terms. Every case here is pure — no device, network
/// account, signing identity or external ASN.1 decoder — so the target builds and runs anywhere
/// `swift test` can resolve the pinned dependencies.
final class SideSignPureTests: XCTestCase {
    func testExtractDERPassesNonPEMBytesThroughUnchanged() {
        // Without a "-----BEGIN " marker the input is treated as already-DER and returned
        // byte-for-byte. Non-UTF-8 bytes short-circuit the same way, since the PEM check
        // needs a String first. (The PEM-decode branch defers to a dependency's decoder and
        // is intentionally not asserted here.)
        let der = Data([0x30, 0x82, 0x00, 0x01, 0x00])
        XCTAssertEqual(CertificateParser.extractDER(der), der)

        let text = Data("not a PEM block".utf8)
        XCTAssertEqual(CertificateParser.extractDER(text), text)
    }

    func testSanitizeBundleIDKeepsOnlyLegalCharactersAndTrimsEdges() {
        XCTAssertEqual(InfoPlistParser.sanitizeBundleID("com.example.app"), "com.example.app")
        XCTAssertEqual(InfoPlistParser.sanitizeBundleID("com..example"), "com.example", "runs of dots collapse to one")
        XCTAssertEqual(InfoPlistParser.sanitizeBundleID(".leading.and.trailing-"), "leading.and.trailing", "edge dots and dashes trim")
        XCTAssertEqual(InfoPlistParser.sanitizeBundleID("a/b c@d"), "abcd", "characters outside [A-Za-z0-9.-] are dropped")
        XCTAssertEqual(InfoPlistParser.sanitizeBundleID("---"), "", "a name of only separators sanitizes to empty")
    }

    func testPhoneChallengeUsesGrandSlamJSONEndpoints() throws {
        for code in [nil, "012345"] as [String?] {
            let url = try DeveloperPortal.phoneVerificationURL(submittingCode: code != nil)
            let suffix = code == nil ? "" : "securitycode"
            XCTAssertEqual(url.absoluteString, "https://gsa.apple.com/auth/verify/phone/" + suffix)
            var base = URLRequest(url: url)
            base.setValue("fixture", forHTTPHeaderField: "X-Apple-Identity-Token")
            for mode in ["sms", "voice"] {
                let request = try DeveloperPortal.phoneVerificationRequest(base, mode: mode, phoneID: "7", code: code)
                XCTAssertEqual(request.httpMethod, code == nil ? "PUT" : "POST")
                XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "application/json")
                XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
                XCTAssertEqual(request.value(forHTTPHeaderField: "X-Apple-Identity-Token"), "fixture")
                let body = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? [String: Any])
                XCTAssertEqual(body["mode"] as? String, mode)
                XCTAssertEqual((body["phoneNumber"] as? [String: Int])?["id"], 7)
                XCTAssertEqual((body["securityCode"] as? [String: String])?["code"], code)
            }
        }
    }

    func testPhoneChallengeMasksMetadataAndBindsAnAlreadySentCodeOnlyToOneKnownPhone() throws {
        let one = Data(#"{"trustedPhoneNumbers":[{"id":7,"numberWithDialCode":"+1 555 000 0123"}]}"#.utf8)
        let (phones, automatic) = try DeveloperPortal.phoneChallenge(from: one, statusCode: 201)
        XCTAssertEqual(phones, [.init(id: "7", number: "••23")])
        XCTAssertEqual(automatic, "7")
        XCTAssertNil(try DeveloperPortal.phoneChallenge(from: one, statusCode: 200).1)
        XCTAssertTrue(try DeveloperPortal.phoneChallenge(from: one, statusCode: 403).0.isEmpty)
        let ambiguous = Data(#"{"trustedPhoneNumbers":[{"id":7},{"id":8},{"id":"unknown"}]}"#.utf8)
        XCTAssertEqual(try DeveloperPortal.phoneChallenge(from: ambiguous, statusCode: 201).0.map(\.id), ["7", "8"])
        XCTAssertNil(try DeveloperPortal.phoneChallenge(from: ambiguous, statusCode: 201).1)
    }

    func testPhoneRepliesRejectSubstitutionAndNeverSurfaceServerText() throws {
        let wrongPhone = Data(#"{"phoneNumber":{"id":8}}"#.utf8)
        XCTAssertThrowsError(try DeveloperPortal.validatePhoneDelivery(wrongPhone, statusCode: 200, phoneID: "7"))
        XCTAssertThrowsError(try DeveloperPortal.parseTwoFactorAuthVerifyResponse(data: wrongPhone, statusCode: 200, phoneID: "7"))
        let retry = Data(#"{"Status":{"ec":-21669,"em":"SERVER-PAYLOAD"}}"#.utf8)
        XCTAssertEqual(try DeveloperPortal.parseTwoFactorAuthVerifyResponse(data: retry, statusCode: 400, phoneID: "7"),
                       .retry(message: "Apple did not accept the verification code."))
        XCTAssertThrowsError(try DeveloperPortal.parseTwoFactorAuthVerifyResponse(data: retry, statusCode: 429, phoneID: "7")) {
            XCTAssertFalse($0.localizedDescription.contains("SERVER-PAYLOAD"))
        }
        let alert = Data(#"<xmlui><alert title="SERVER-PAYLOAD" /></xmlui>"#.utf8)
        XCTAssertThrowsError(try DeveloperPortal.validatePhoneDelivery(alert, statusCode: 200, phoneID: "7")) {
            XCTAssertFalse($0.localizedDescription.contains("SERVER-PAYLOAD"))
        }
        XCTAssertThrowsError(try DeveloperPortal.parseTwoFactorAuthVerifyResponse(data: alert, statusCode: 429, phoneID: "7")) {
            guard let error = $0 as? DeveloperPortalError, case .tooManyAttempts = error else {
                return XCTFail("HTTP 429 must take precedence over the response body")
            }
        }
        let accepted = Data(#"{"phoneNumber":{"id":7},"Status":{"ec":0}}"#.utf8)
        XCTAssertEqual(try DeveloperPortal.parseTwoFactorAuthVerifyResponse(data: accepted, statusCode: 200, phoneID: "7"), .success)
        XCTAssertEqual(try DeveloperPortal.parseTwoFactorAuthVerifyResponse(data: Data(), statusCode: 204, phoneID: "7"), .success)
        XCTAssertThrowsError(try DeveloperPortal.parseTwoFactorAuthVerifyResponse(data: Data("unexpected".utf8), statusCode: 200, phoneID: "7"))
    }

    func testSanitizeHeadersRedactsSecretsButKeepsTheLastFour() {
        let headers = [
            "Authorization": "Bearer supersecrettoken",
            "X-Apple-Session-Token": "abcd1234",
            "Cookie": "session=xyz",
            "Accept": "application/json",
        ]
        let sanitized = sanitizeHeadersForLogging(headers)
        // A non-sensitive header is passed through untouched.
        XCTAssertEqual(sanitized["Accept"], "application/json")
        // Sensitive headers are masked to eight bullets plus the last four characters, matching
        // by lowercased key so mixed case still redacts. The point is that the secret itself
        // never reaches a log.
        XCTAssertEqual(sanitized["Authorization"], "••••••••oken")
        XCTAssertEqual(sanitized["X-Apple-Session-Token"], "••••••••1234")
        XCTAssertEqual(sanitized["Cookie"], "••••••••=xyz")
    }
}
