//  LiveContainerHandoffTests.swift
//  VexSign

import Foundation
import XCTest
@testable import VexSign

final class LiveContainerHandoffTests: XCTestCase {
    func testBothTargetsPreserveTheExactNestedURL() throws {
        let urls = [URL(fileURLWithPath: "/tmp/বাংলা + example%25.ipa"),
                    try XCTUnwrap(URL(string: "http://127.0.0.1:49201/token/a%20b.ipa?x=a+b%26c"))]
        for target in LiveContainerTarget.allCases {
            for package in urls {
                let link = try target.installURL(for: package)
                let components = try XCTUnwrap(URLComponents(url: link, resolvingAgainstBaseURL: false))
                XCTAssertEqual(components.scheme, target.rawValue)
                XCTAssertEqual(components.host, "install")
                XCTAssertEqual(components.queryItems, [URLQueryItem(name: "url", value: package.absoluteString)])
            }
        }
    }

    func testPreferenceCannotIntroduceAnUnavailableTargetAndLANURLsAreRefused() throws {
        XCTAssertEqual(LiveContainerPreferences.ordered([.primary], defaultTarget: LiveContainerTarget.secondary.rawValue), [.primary])
        XCTAssertEqual(LiveContainerPreferences.ordered([.primary, .secondary], defaultTarget: LiveContainerTarget.secondary.rawValue), [.secondary, .primary])
        for name in ["http://192.168.1.5/sample.ipa", "file://example.test/sample.ipa", "http://name@127.0.0.1/sample.ipa"] {
            XCTAssertThrowsError(try LiveContainerTarget.primary.installURL(for: XCTUnwrap(URL(string: name))))
        }
    }
}
