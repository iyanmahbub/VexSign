//  AuthenticatedRequestBuilder.swift
//  VexSign

import Foundation

enum AuthenticatedRequestBuilder {
    /// A request for `url` with caller headers first, then the premium-source
    /// credentials `VexSignAPI` decides apply. A caller-supplied header is never
    /// overwritten by the credential pass.
    static func request(
        url: URL,
        method: String = "GET",
        timeout: TimeInterval = HTTPTimeoutPolicy.metadataFetch,
        headers: [String: String] = [:]
    ) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        VexSignAPI.applyAuthHeaders(to: &request)
        return request
    }
}
