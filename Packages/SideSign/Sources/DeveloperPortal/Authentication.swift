//
//  Authentication.swift
//  SideSign
//
//  Created by Magesh K on 30/08/26.
//  Copyright © 2026 SideSign. All rights reserved.
//

import Foundation
import GSACryptoKit

public extension DeveloperPortal {

    func authenticate(appleID unsanitizedAppleID: String,
                      password: String,
                      anisetteData: AnisetteData,
                      xcodeVersion: String,
                      machinePassword: String? = nil,
                      accountRepairHandler: DeveloperPortal.AccountRepairHandler = DeveloperPortal.defaultAccountRepairHandler,
                      verificationHandler: DeveloperPortal.VerificationHandler? = nil) async throws -> AuthSession
    {
        let sanitizedAppleID = unsanitizedAppleID.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        debugLog("[SideSign] Starting authenticate...")

        let clientDictionary: [String: any Sendable] = [
            "bootstrap": true,
            "icscrec": true,
            "pbe": false,
            "prkgen": true,
            "svct": customHeaders.grandSlam.service,
            "loc": anisetteData.locale,
            "X-Apple-Locale": anisetteData.locale,
            "X-Apple-I-MD": anisetteData.oneTimePassword,
            "X-Apple-I-MD-M": anisetteData.machineID,
            "X-Mme-Device-Id": anisetteData.deviceID,
            "X-Apple-I-MD-LU": anisetteData.localUserID,
            "X-Apple-I-MD-RINFO": anisetteData.routingInfo,
            "X-Apple-I-SRL-NO": anisetteData.serialNumber,
            "X-Apple-I-Client-Time": anisetteData.clientTime,
            "X-Apple-I-TimeZone": anisetteData.timeZone
        ]

        guard let srpClient = SRPClient(),
              let publicKey = srpClient.startAuthentication()
        else {
            debugLog("[SideSign] Failed to start SRPClient / generate public key A")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Failed to start SRPClient / generate public key A")
        }

        // 1. Send authentication 'init' request
        let initParameters: [String: any Sendable] = [
            "A2k": publicKey,
            "cpd": clientDictionary,
            "ps": ["s2k", "s2k_fo"],
            "o": "init",
            "u": sanitizedAppleID
        ]

        debugLog("[SideSign] Sending authentication 'init' request...")
        let initResponse = try await sendAuthenticationRequest(parameters: initParameters, anisetteData: anisetteData)

        guard let c = initResponse["c"] as? String,
              let salt = initResponse["s"] as? Data,
              let iterations = initResponse["i"] as? Int,
              let serverPublicKey = initResponse["B"] as? Data
        else {
            debugLog("[SideSign] Failed to parse authentication init response dictionary: missing c/s/i/B parameters")
            throw ServerError.badServerResponse(reason: "Auth init response missing c/s/i/B parameters", jsonPayload: "[redacted]")
        }

        let sp = initResponse["sp"] as? String
        let isHexadecimal = (sp == "s2k_fo")

        guard let passwordData = password.data(using: .utf8),
              let digest = CryptoUtilities.sha256(passwordData) else {
            debugLog("[SideSign] Failed to compute SHA256 of password")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Failed to compute SHA256 of password")
        }

        let inputDigest: Data = isHexadecimal ? Data(digest.hexEncodedString().utf8) : digest
        guard let derivedPasswordKey = CryptoUtilities.pbkdf2SHA256(
            password: inputDigest,
            salt: salt,
            rounds: iterations,
            outputLength: digest.count
        ) else {
            debugLog("[SideSign] Failed to derive PBKDF2 password key")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Failed to derive PBKDF2 password key")
        }

        guard let verificationMessage = srpClient.processChallenge(
            username: sanitizedAppleID,
            password: derivedPasswordKey,
            salt: salt,
            serverPublicKey: serverPublicKey
        ) else {
            debugLog("[SideSign] SRP challenge processing failed")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "SRP challenge processing failed")
        }

        debugLog("[SideSign] Initiating SRP authentication step 2 (complete)...")

        // 2. Send authentication 'complete' request
        let completeParameters: [String: any Sendable] = [
            "c": c,
            "cpd": clientDictionary,
            "M1": verificationMessage,
            "o": "complete",
            "u": sanitizedAppleID
        ]

        let completeResponseDictionary = try await sendAuthenticationRequest(parameters: completeParameters, anisetteData: anisetteData)
        debugLog("[SideSign] SRP complete step finished.")

        guard let encryptedData = completeResponseDictionary["spd"] as? Data else {
            debugLog("[SideSign] Missing encrypted data 'spd' in auth complete response")
            throw ServerError.missingKey(key: "spd", jsonPayload: "[redacted]")
        }

        guard let serverVerificationMessage = completeResponseDictionary["M2"] as? Data else {
            debugLog("[SideSign] Missing server verification message 'M2' in auth complete response")
            throw ServerError.missingKey(key: "M2", jsonPayload: "[redacted]")
        }

        guard srpClient.verifyServerProof(serverVerificationMessage) else {
            debugLog("[SideSign] Server M2 verification message validation failed")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Server verification proof (M2) mismatch")
        }

        guard let sharedSecret = srpClient.sessionKey() else {
            debugLog("[SideSign] Failed to obtain session key from SRPClient")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Missing session key")
        }

        guard let spdKey = CryptoUtilities.hmacSHA256(key: sharedSecret, strings: ["extra data key:"]),
              let spdIV = CryptoUtilities.hmacSHA256(key: sharedSecret, strings: ["extra data iv:"]),
              let decryptedData = CryptoUtilities.aesCBCDecrypt(key: spdKey, iv: spdIV, ciphertext: encryptedData)
        else {
            debugLog("[SideSign] Decryption of SPD payload failed")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Failed to AES-CBC decrypt SPD payload")
        }

        guard let decryptedDictionary = Self.parsePlistOrJSON(decryptedData) else {
            debugLog("[SideSign] Decrypted payload format is invalid (neither Plist nor JSON)")
            throw ServerError.invalidResponseFormat(rawPayload: "[redacted]")
        }

        let adsid = decryptedDictionary["adsid"] as? String
        let dsidString = (decryptedDictionary["dsid"] as? CustomStringConvertible)?.description
        guard let dsid = adsid ?? dsidString else {
            debugLog("[SideSign] Decrypted dictionary missing adsid/dsid")
            throw ServerError.missingKey(key: "adsid", jsonPayload: "[redacted]")
        }

        let gsIdmsToken = decryptedDictionary["GsIdmsToken"] as? String
        let rawIdmsToken = decryptedDictionary["idmsToken"] as? String
        guard let idmsToken = gsIdmsToken ?? rawIdmsToken else {
            debugLog("[SideSign] Decrypted dictionary missing GsIdmsToken/idmsToken")
            throw ServerError.missingKey(key: "GsIdmsToken", jsonPayload: "[redacted]")
        }


        // 2FA auth type
        let statusDictionary = completeResponseDictionary["Status"] as? [String: any Sendable]
        let authType = (statusDictionary?["au"] as? String)
           ?? (completeResponseDictionary["au"] as? String)

        let twoFactorAuthContext = TwoFactorAuthContext(
            dsid: dsid,
            idmsToken: idmsToken,
            anisetteData: anisetteData,
            xcodeVersion: xcodeVersion
        )

        switch authType {
            case "trustedDeviceSecondaryAuth", "trustedDevice", "secondaryAuth", "sms", "voice", "phone":
                let isTrustedDevice = (authType == "trustedDeviceSecondaryAuth" || authType == "trustedDevice")
                try await handle2FARequest(
                    isTrustedDevice: isTrustedDevice,
                    completeResponseDictionary: completeResponseDictionary,
                    statusDictionary: statusDictionary,
                    context: twoFactorAuthContext,
                    verificationHandler: verificationHandler
                )
                // recur coz we just solved 2FA above and this invocation shouldn't come to this case
                return try await authenticate(
                    appleID: unsanitizedAppleID,
                    password: password,
                    anisetteData: anisetteData,
                    xcodeVersion: xcodeVersion,
                    machinePassword: machinePassword,
                    accountRepairHandler: accountRepairHandler,
                    verificationHandler: verificationHandler
                )

            case "repair":
                let directRepairURL = completeResponseDictionary["repairUrl"] as? String
                let directURL = completeResponseDictionary["url"] as? String
                let statusURL = (statusDictionary?["url"] as? String)
                let repairURLString = directRepairURL ?? directURL ?? statusURL
                let repairURL = repairURLString.flatMap { URL(string: $0) } ?? Constants.URLs.developerAccount

                let rawMessage = (statusDictionary?["em"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

                let message: String
                if let rawMessage, !rawMessage.isEmpty {
                    message = rawMessage
                } else {
                    message = Constants.defaultAccountRepairMessage
                }

                debugLog("[SideSign] Account repair required.")
                let decision = try await accountRepairHandler(repairURL, message)

                if decision == .cancel {
                    debugLog("[SideSign] Account repair cancelled by caller.")
                    throw DeveloperPortalError.accountRepairRequired(url: repairURL, message: message)
                }

                debugLog("[SideSign] Account repair acknowledged by caller. Continuing to fetch app tokens...")

            default:
                break
        }

        guard let sessionKey = decryptedDictionary["sk"] as? Data else {
            debugLog("[SideSign] Decrypted dictionary missing 'sk' key for apptokens")
            throw ServerError.missingKey(key: "sk", jsonPayload: "[redacted]")
        }

        guard let c = decryptedDictionary["c"] as? Data else {
            debugLog("[SideSign] Decrypted dictionary missing 'c' key for apptokens")
            throw ServerError.missingKey(key: "c", jsonPayload: "[redacted]")
        }

        let app = customHeaders.grandSlam.authApp
        guard let checksum = CryptoUtilities.hmacSHA256(key: sessionKey, strings: ["apptokens", dsid, app]) else {
            debugLog("[SideSign] Failed to compute apptokens checksum")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Failed to compute apptokens checksum")
        }

        let appTokensParameters: [String: any Sendable] = [
            "app": [app],
            "c": c,
            "checksum": checksum,
            "cpd": clientDictionary,
            "o": "apptokens",
            "t": idmsToken,
            "u": dsid
        ]

        let fetchedToken = try await fetchAuthToken(app: app, parameters: appTokensParameters, sessionKey: sessionKey, anisetteData: anisetteData)
        let session = Session(
            dsid: dsid,
            authToken: fetchedToken.token,
            anisetteData: anisetteData,
            xcodeVersion: xcodeVersion,
            machinePassword: machinePassword,
            creationDate: fetchedToken.creationDate,
            expirationDate: fetchedToken.expirationDate,
            timeToLive: fetchedToken.timeToLive
        )
        let account = try await fetchAccount(session: session)
        return AuthSession(account: account, session: session)
    }

    func sendAuthenticationRequest(parameters requestParameters: [String: any Sendable], anisetteData: AnisetteData) async throws -> [String: any Sendable] {
        let requestURL = Constants.URLs.grandSlamAuth
        let h = customHeaders

        let parameters: [String: any Sendable] = [
            "Header": ["Version": h.grandSlam.headerVersion],
            "Request": requestParameters
        ]

        let plistData = try PropertyListSerialization.data(fromPropertyList: parameters, format: .xml, options: 0)

        var request = URLRequest(url: requestURL)
        request.httpMethod = "POST"
        request.httpBody = plistData

        let headers: [String: String] = [
            "Content-Type": "text/x-xml-plist",
            "X-MMe-Client-Info": anisetteData.clientInfo,
            "Accept": "*/*",
            "User-Agent": h.grandSlam.userAgent,
            "Connection": "close"
        ]
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }

        let (data, response) = try await session.data(for: request)

        let httpResponse = response as? HTTPURLResponse
        let statusCode = httpResponse?.statusCode ?? 0

        if statusCode == HTTPStatusCodes.tooManyRequests { throw Self.verificationRateLimit }
        guard !data.isEmpty, data.count <= 1_048_576 else {
            throw ServerError.badServerResponse(reason: "Invalid authentication response size", jsonPayload: "[redacted]")
        }

        guard let responseDictionary = Self.parsePlistOrJSON(data) else {
            debugLog("[SideSign] Auth endpoint returned invalid response format")
            throw ServerError.invalidResponseFormat(rawPayload: "[redacted]")
        }

        let dictionary = (responseDictionary["Response"] as? [String: any Sendable]) ?? responseDictionary
        guard let status = dictionary["Status"] as? [String: any Sendable] else {
            debugLog("[SideSign] Auth endpoint response missing 'Status'")
            throw ServerError.missingKey(key: "Status", jsonPayload: "[redacted]")
        }

        let errorCode = status["ec"] as? Int ?? 0
        if Self.rateLimited(code: errorCode, status: statusCode) { throw Self.verificationRateLimit }
        if errorCode != 0 {
            debugLog("[SideSign] Auth endpoint returned error code \(errorCode)")
            switch errorCode {
            case GrandSlamAuthErrorCodes.incorrectCredentials:
                throw DeveloperPortalError.incorrectCredentials()
            case GrandSlamAuthErrorCodes.appSpecificPasswordRequired,
                 GrandSlamAuthErrorCodes.appSpecificPasswordRequiredFallback:
                throw DeveloperPortalError.appSpecificPasswordRequired()
            case GrandSlamAuthErrorCodes.incorrectVerificationCode:
                throw DeveloperPortalError.incorrectVerificationCode()
            default:
                throw ServerError.underlyingError(code: errorCode, message: "Authentication failed")
            }
        }

        return dictionary
    }

    private struct FetchedAuthToken {
        let token: String
        let creationDate: Date
        let expirationDate: Date?
        let timeToLive: TimeInterval?
    }

    private func fetchAuthToken(app: String, parameters: [String: any Sendable], sessionKey: Data, anisetteData: AnisetteData) async throws -> FetchedAuthToken {
        let responseDictionary = try await sendAuthenticationRequest(parameters: parameters, anisetteData: anisetteData)

        guard let encryptedToken = responseDictionary["et"] as? Data else {
            debugLog("[SideSign] fetchAuthToken missing 'et' key in response")
            throw ServerError.missingKey(key: "et", jsonPayload: "[redacted]")
        }

        guard encryptedToken.count > 35 else {
            debugLog("[SideSign] Encrypted token payload is too short (length: \(encryptedToken.count))")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Encrypted token payload is too short (\(encryptedToken.count) bytes)")
        }

        let aad = Data(encryptedToken[..<3])
        let nonce = Data(encryptedToken[3..<19])
        let ciphertext = Data(encryptedToken[19..<(encryptedToken.count - 16)])
        let tag = Data(encryptedToken[(encryptedToken.count - 16)...])

        guard let token = CryptoUtilities.aesGCMDecrypt(key: sessionKey, nonce: nonce, aad: aad, ciphertext: ciphertext, tag: tag) else {
            debugLog("[SideSign] Failed to AES-GCM decrypt auth token")
            throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Failed to AES-GCM decrypt auth token")
        }

        guard let tokensDictionary = Self.parsePlistOrJSON(token) else {
            debugLog("[SideSign] Failed to parse decrypted token dictionary")
            throw ServerError.invalidResponseFormat(rawPayload: "[redacted]")
        }

        guard let appTokens = tokensDictionary["t"] as? [String: any Sendable],
              let tokens = appTokens[app] as? [String: any Sendable],
              let authToken = tokens["token"] as? String
        else {
            debugLog("[SideSign] Decrypted tokens missing t/\(app)/token")
            throw ServerError.missingKey(key: "t/\(app)/token", jsonPayload: "[redacted]")
        }

        let now = Date()
        var expirationDate: Date? = nil
        var timeToLive: TimeInterval? = nil

        if let expiry = tokens["expiry"] as? Date {
            expirationDate = expiry
            timeToLive = expiry.timeIntervalSince(now)
        } else if let expiryStr = tokens["expiry"] as? String, let parsed = ISO8601DateFormatter().date(from: expiryStr) {
            expirationDate = parsed
            timeToLive = parsed.timeIntervalSince(now)
        } else if let ttl = tokens["ttl"] as? Double ?? (tokens["ttl"] as? Int).map(Double.init) {
            timeToLive = ttl
            expirationDate = now.addingTimeInterval(ttl)
        } else if let exp = tokens["expiry-date"] as? Date {
            expirationDate = exp
            timeToLive = exp.timeIntervalSince(now)
        } else if let expStr = tokens["expiry-date"] as? String, let parsed = ISO8601DateFormatter().date(from: expStr) {
            expirationDate = parsed
            timeToLive = parsed.timeIntervalSince(now)
        }

        let ttlDesc: String
        if let ttl = timeToLive {
            let days = Int(ttl / 86400)
            let hours = Int((ttl.truncatingRemainder(dividingBy: 86400)) / 3600)
            ttlDesc = "\(days)d \(hours)h (\(Int(ttl))s)"
        } else {
            ttlDesc = "unspecified"
        }

        let expiryDesc = expirationDate.map { ISO8601DateFormatter().string(from: $0) } ?? "unspecified"
        debugLog("[SideSign] Successfully obtained auth token for app: \(app) (TTL: \(ttlDesc), Expiry: \(expiryDesc))")
        return FetchedAuthToken(token: authToken, creationDate: now, expirationDate: expirationDate, timeToLive: timeToLive)
    }

    private static func parseTrustedPhoneNumbers(from dict: [String: any Sendable]?) -> [TrustedPhoneNumber] {
        let list = (dict?["trustedPhoneNumbers"] as? [[String: any Sendable]])
                ?? (dict?["phoneNumbers"] as? [[String: any Sendable]])
                ?? (dict?["phoneNumber"] as? [String: any Sendable]).map { [$0] }
                ?? []
        guard list.count <= 20 else { return [] }
        var used = Set<String>()
        return list.compactMap { item in
            guard let id = Self.trustedPhoneID(item["id"]), used.insert(id).inserted else { return nil }
            let number = (item["lastTwoDigits"] as? String) ?? (item["obfuscatedNumber"] as? String)
                ?? (item["numberWithDialCode"] as? String) ?? ""
            let suffix = Array(number.utf8.reversed().lazy.filter { (48...57).contains($0) }.prefix(2).reversed())
            return TrustedPhoneNumber(id: id, number: suffix.isEmpty ? "" : "••" + String(decoding: suffix, as: UTF8.self))
        }
    }

    private static func trustedPhoneID(_ value: Any?) -> String? {
        guard let raw = (value as? CustomStringConvertible)?.description,
              raw.utf8.count <= 10, raw.utf8.allSatisfy({ (48...57).contains($0) }),
              let id = UInt32(raw), id > 0 else { return nil }
        return String(id)
    }

    private static func parseXMLUIAlertMessage(from data: Data) -> (title: String?, message: String?) {
        guard let str = String(data: data, encoding: .utf8) else { return (nil, nil) }
        if str.contains("<pinView") {
            return (nil, nil)
        }
        guard let alertTagRange = str.range(of: #"<alert(?![^>]*\bid=)[^>]*>"#, options: .regularExpression) else {
            return (nil, nil)
        }
        let alertTag = String(str[alertTagRange])
        var title: String?
        var message: String?
        if let titleRange = alertTag.range(of: #"(?<=title=")[^"]+"#, options: .regularExpression) {
            title = String(alertTag[titleRange])
        }
        if let msgRange = alertTag.range(of: #"(?<=message=")[^"]+"#, options: .regularExpression) {
            message = String(alertTag[msgRange])
        }
        return (title, message)
    }

    private static func throwIfXMLUIErrorAlert(in data: Data) throws {
        let (title, message) = parseXMLUIAlertMessage(from: data)
        if title != nil || message != nil {
            throw DeveloperPortalError.invalid2FAResponse(cause: "Apple refused the verification request.")
        }
    }

    private struct TwoFactorAuthContext {
        let dsid: String
        let idmsToken: String
        let anisetteData: AnisetteData
        let xcodeVersion: String
    }

    private enum TwoFactorAuthChannel {
        case trustedDevice
        case sms(phoneID: String)
        case voice(phoneID: String)
    }

    internal enum TwoFactorAuthValidationResult: Equatable {
        case success
        case retry(message: String)
    }

    private func handle2FARequest(isTrustedDevice: Bool,
                            completeResponseDictionary: [String: any Sendable],
                            statusDictionary: [String: any Sendable]?,
                            context: TwoFactorAuthContext,
                            verificationHandler: VerificationHandler?) async throws
    {
        guard let verificationHandler else {
            debugLog("[SideSign] 2FA required but no verificationHandler provided")
            throw DeveloperPortalError.requiresTwoFactorAuthentication
        }

        var phoneNumbers = Self.parseTrustedPhoneNumbers(from: completeResponseDictionary)
        if phoneNumbers.isEmpty, let statusDictionary {
            phoneNumbers = Self.parseTrustedPhoneNumbers(from: statusDictionary)
        }

        var automaticSMS: String?
        if phoneNumbers.isEmpty, !isTrustedDevice, let url = URL(string: "https://gsa.apple.com/auth") {
            var request = makeTwoFactorAuthRequest(url: url, context: context)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue(nil, forHTTPHeaderField: "Content-Type")
            request.setValue(context.anisetteData.locale, forHTTPHeaderField: "Loc")
            let (data, response) = try await session.data(for: request)
            let status = (response as? HTTPURLResponse)?.safeStatusCode ?? 0
            (phoneNumbers, automaticSMS) = try Self.phoneChallenge(from: data, statusCode: status)
        }

        let preferredMode: TwoFactorDeliveryMode = isTrustedDevice ? .trustedDevice : .sms

        var currentRequest: TwoFactorRequest = .selectDeliveryMethod(
            preferredMode: preferredMode,
            phoneNumbers: phoneNumbers
        )
        var activeChannel: TwoFactorAuthChannel?
        if let id = automaticSMS {
            activeChannel = .sms(phoneID: id)
            currentRequest = .sms(phoneNumbers: phoneNumbers, activeID: id, error: nil)
        }

        while true {
            try Task.checkCancellation()
            let response = try await verificationHandler(currentRequest)
            try Task.checkCancellation()

            switch response {
                case .requestTrustedDevice:
                    guard isTrustedDevice else { throw DeveloperPortalError.invalid2FAResponse() }
                    try await sendTrustedDevice2FACodeRequest(context: context)
                    activeChannel = .trustedDevice
                    currentRequest = .trustedDevice(error: nil)

                case .requestSMS(let targetPhoneID):
                    guard phoneNumbers.contains(where: { $0.id == targetPhoneID }) else { throw DeveloperPortalError.invalid2FAResponse() }
                    try await sendPhone2FACodeRequest(mode: "sms", phoneID: targetPhoneID, context: context)
                    activeChannel = .sms(phoneID: targetPhoneID)
                    currentRequest = .sms(phoneNumbers: phoneNumbers, activeID: targetPhoneID, error: nil)

                case .requestVoice(let targetPhoneID):
                    guard phoneNumbers.contains(where: { $0.id == targetPhoneID }) else { throw DeveloperPortalError.invalid2FAResponse() }
                    try await sendPhone2FACodeRequest(mode: "voice", phoneID: targetPhoneID, context: context)
                    activeChannel = .voice(phoneID: targetPhoneID)
                    currentRequest = .voice(phoneNumbers: phoneNumbers, activeID: targetPhoneID, error: nil)

                case .verificationCode(let code):
                    guard let channel = activeChannel else {
                        debugLog("[SideSign] Unexpected verification code returned before delivery method was selected.")
                        throw DeveloperPortalError.authenticationHandshakeFailed(cause: "Unexpected verification code returned before a delivery method was selected.")
                    }

                    let result: TwoFactorAuthValidationResult
                    switch channel {
                        case .trustedDevice:
                            result = try await validateTrustedDevice2FACode(code: code, context: context)
                        case .sms(let phoneID):
                            result = try await validatePhone2FACode(code: code, phoneID: phoneID, mode: "sms", context: context)
                        case .voice(let phoneID):
                            result = try await validatePhone2FACode(code: code, phoneID: phoneID, mode: "voice", context: context)
                    }

                    switch result {
                        case .success:
                            debugLog("[SideSign] 2FA code verified successfully!")
                            return
                        case .retry(let message):
                            debugLog("[SideSign] 2FA verification failed, retrying: \(message)")
                            switch channel {
                                case .trustedDevice:
                                    currentRequest = .trustedDevice(error: message)
                                case .sms(let phoneID):
                                    currentRequest = .sms(phoneNumbers: phoneNumbers, activeID: phoneID, error: message)
                                case .voice(let phoneID):
                                    currentRequest = .voice(phoneNumbers: phoneNumbers, activeID: phoneID, error: message)
                            }
                    }

                case .cancel:
                    debugLog("[SideSign] User cancelled 2FA.")
                    throw DeveloperPortalError.userCancelled
            }
        }
    }

    private func sendTrustedDevice2FACodeRequest(context: TwoFactorAuthContext) async throws {
        debugLog("[SideSign] Requesting trusted device 2FA code...")

        var request = makeTwoFactorAuthRequest(url: Constants.URLs.trustedDevice, context: context)
        request.httpMethod = "GET"

        let (data, response) = try await session.data(for: request)
        let httpResponse = response as? HTTPURLResponse
        let statusCode = httpResponse?.safeStatusCode ?? 0
        let dictionary = try Self.verificationDictionary(data, statusCode: statusCode)
        guard statusCode == HTTPStatusCodes.ok, Self.verificationErrorCode(dictionary) == 0 else {
            throw DeveloperPortalError.invalid2FAResponse(cause: "Apple did not accept the trusted device request.")
        }
    }

    private func sendPhone2FACodeRequest(mode: String, phoneID: String, context: TwoFactorAuthContext) async throws {
        let url = try Self.phoneVerificationURL(submittingCode: false)
        let request = try Self.phoneVerificationRequest(makeTwoFactorAuthRequest(url: url, context: context),
            mode: mode, phoneID: phoneID, code: nil)
        let (data, response) = try await session.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.safeStatusCode ?? 0
        try Self.validatePhoneDelivery(data, statusCode: statusCode, phoneID: phoneID)
    }

    internal static func phoneChallenge(from data: Data, statusCode: Int) throws -> ([TrustedPhoneNumber], String?) {
        let dictionary = try verificationDictionary(data, statusCode: statusCode)
        guard (200..<300).contains(statusCode), verificationErrorCode(dictionary) == 0 else { return ([], nil) }
        let numbers = parseTrustedPhoneNumbers(from: dictionary)
        // HTTP 201 can indicate a code was sent. Missing or malformed destinations
        // do not let us attribute it to the one phone that parsed successfully.
        let listed = (dictionary?["trustedPhoneNumbers"] as? [any Sendable]) ?? (dictionary?["phoneNumbers"] as? [any Sendable])
        guard statusCode == 201, numbers.count == 1, (listed?.count ?? 1) == 1,
              let id = numbers.first?.id,
              (dictionary?["phoneNumber"] as? [String: any Sendable]).map({ trustedPhoneID($0["id"]) == id }) ?? true else {
            return (numbers, nil)
        }
        return (numbers, id)
    }

    internal static func validatePhoneDelivery(_ data: Data, statusCode: Int, phoneID: String) throws {
        let dictionary = try verificationDictionary(data, statusCode: statusCode)
        guard (200..<300).contains(statusCode), verificationErrorCode(dictionary) == 0,
              data.isEmpty || dictionary != nil else {
            throw DeveloperPortalError.invalid2FAResponse(cause: "Apple did not accept the phone verification request.")
        }
        try requirePhoneMatch(dictionary, phoneID: phoneID)
    }

    private static func requirePhoneMatch(_ dictionary: [String: any Sendable]?, phoneID: String) throws {
        if let phone = dictionary?["phoneNumber"] as? [String: any Sendable],
           let returned = phone["id"], trustedPhoneID(returned) != phoneID {
            throw DeveloperPortalError.invalid2FAResponse(cause: "The reply did not match the selected trusted phone.")
        }
    }

    private func validateTrustedDevice2FACode(code: String, context: TwoFactorAuthContext) async throws -> TwoFactorAuthValidationResult {
        var verifyRequest = makeTwoFactorAuthRequest(url: Constants.URLs.grandSlamValidate, context: context)
        verifyRequest.setValue(code, forHTTPHeaderField: "security-code")

        debugLog("[SideSign] Verifying trusted device security code...")
        let (verifyData, verifyResponse) = try await session.data(for: verifyRequest)
        let verifyHttpResponse = verifyResponse as? HTTPURLResponse
        let verifyStatusCode = verifyHttpResponse?.safeStatusCode ?? 0

        return try Self.parseTwoFactorAuthVerifyResponse(data: verifyData, statusCode: verifyStatusCode)
    }

    private func validatePhone2FACode(code: String,
                                      phoneID: String,
                                      mode: String,
                                      context: TwoFactorAuthContext) async throws -> TwoFactorAuthValidationResult
    {
        let url = try Self.phoneVerificationURL(submittingCode: true)
        let verifyRequest = try Self.phoneVerificationRequest(makeTwoFactorAuthRequest(url: url, context: context),
            mode: mode, phoneID: phoneID, code: code)

        debugLog("[SideSign] Verifying secondary security code...")
        let (verifyData, verifyResponse) = try await session.data(for: verifyRequest)
        let verifyHttpResponse = verifyResponse as? HTTPURLResponse
        let verifyStatusCode = verifyHttpResponse?.safeStatusCode ?? 0

        return try Self.parseTwoFactorAuthVerifyResponse(data: verifyData, statusCode: verifyStatusCode, phoneID: phoneID)
    }

    private static var verificationRateLimit: DeveloperPortalError {
        .tooManyAttempts(cause: "Apple limited verification attempts. Wait before requesting or submitting another code.")
    }

    private static func verificationDictionary(_ data: Data, statusCode: Int) throws -> [String: any Sendable]? {
        if statusCode == HTTPStatusCodes.tooManyRequests { throw verificationRateLimit }
        guard data.count <= 1_048_576 else { throw DeveloperPortalError.invalid2FAResponse() }
        let dictionary = parsePlistOrJSON(data)
        if rateLimited(code: verificationErrorCode(dictionary), status: statusCode) { throw verificationRateLimit }
        if dictionary == nil { try throwIfXMLUIErrorAlert(in: data) }
        return dictionary
    }

    private static func verificationErrorCode(_ dictionary: [String: any Sendable]?) -> Int {
        let status = dictionary?["Status"] as? [String: any Sendable]
        return (dictionary?["ec"] as? Int) ?? (status?["ec"] as? Int) ?? 0
    }

    private static func rateLimited(code: Int, status: Int) -> Bool {
        status == HTTPStatusCodes.tooManyRequests || [GrandSlamAuthErrorCodes.tooManyAttempts,
            GrandSlamAuthErrorCodes.tooManyCodesRequested, GrandSlamAuthErrorCodes.rateLimited].contains(code)
    }

    internal static func parseTwoFactorAuthVerifyResponse(data: Data, statusCode: Int,
                                                          phoneID: String? = nil) throws -> TwoFactorAuthValidationResult {
        let dictionary = try verificationDictionary(data, statusCode: statusCode)
        if let phoneID { try requirePhoneMatch(dictionary, phoneID: phoneID) }
        let code = verificationErrorCode(dictionary)
        if code == GrandSlamAuthErrorCodes.incorrectVerificationCode || (code == 0 && [400, 401, 403].contains(statusCode)) {
            return .retry(message: "Apple did not accept the verification code.")
        }
        guard code == 0, statusCode == HTTPStatusCodes.ok || statusCode == 204,
              phoneID == nil || data.isEmpty || dictionary != nil else {
            throw DeveloperPortalError.invalid2FAResponse(cause: "Apple could not verify the code.")
        }
        // A successful response only permits the next SRP exchange. It does not
        // establish a session before Apple accepts that exchange.
        return .success
    }

    internal static func phoneVerificationURL(submittingCode: Bool) throws -> URL {
        let path = submittingCode ? "/securitycode" : "/"
        guard let url = URL(string: Constants.URLs.phoneBase + path) else {
            throw DeveloperPortalError.invalid2FAResponse(cause: "Invalid phone verification URL.")
        }
        return url
    }

    internal static func phoneVerificationRequest(_ base: URLRequest, mode: String,
                                                   phoneID: String, code: String?) throws -> URLRequest {
        guard ["sms", "voice"].contains(mode), Self.trustedPhoneID(phoneID) == phoneID, let id = UInt32(phoneID) else {
            throw DeveloperPortalError.invalid2FAResponse(cause: "Invalid trusted phone selection.")
        }
        if let code, code.utf8.count != 6 || !code.utf8.allSatisfy({ (48...57).contains($0) }) {
            throw DeveloperPortalError.invalid2FAResponse(cause: "Enter a six-digit verification code.")
        }
        var request = base
        request.httpMethod = code == nil ? "PUT" : "POST"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(base.value(forHTTPHeaderField: "X-Apple-Locale"), forHTTPHeaderField: "Loc")
        var fields: [String: Any] = ["mode": mode, "phoneNumber": ["id": id]]
        if let code { fields["securityCode"] = ["code": code] }
        request.httpBody = try JSONSerialization.data(withJSONObject: fields)
        return request
    }

    private func makeTwoFactorAuthRequest(url: URL, context: TwoFactorAuthContext) -> URLRequest {
        let identityToken = "\(context.dsid):\(context.idmsToken)"
        let encodedIdentityToken = Data(identityToken.utf8).base64EncodedString()

        var request = URLRequest(url: url)
        let a = context.anisetteData
        let h = customHeaders
        let headers: [String: String] = [
            "Accept": "application/x-buddyml",
            "Accept-Language": "en-us",
            "Content-Type": "application/x-plist",
            "User-Agent": h.grandSlam.userAgent,
            "X-Apple-App-Info": h.grandSlam.authApp,
            "X-Xcode-Version": context.xcodeVersion,
            "X-Apple-Identity-Token": encodedIdentityToken,
            "X-Apple-I-MD": a.oneTimePassword,
            "X-Apple-I-MD-M": a.machineID,
            "X-Mme-Device-Id": a.deviceID,
            "X-MMe-Client-Info": a.clientInfo,
            "X-Apple-I-MD-LU": a.localUserID,
            "X-Apple-I-MD-RINFO": a.routingInfo,
            "X-Apple-I-SRL-NO": a.serialNumber,
            "X-Apple-I-Client-Time": a.clientTime,
            "X-Apple-Locale": a.locale,
            "X-Apple-I-TimeZone": a.timeZone,
            "Connection": "close"
        ]
        headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
        return request
    }

    private static func parsePlistOrJSON(_ data: Data) -> [String: any Sendable]? {
           (try? PropertyListSerialization.propertyList(from: data, format: nil)) as? [String: any Sendable]
        ?? (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: any Sendable]
    }
}
