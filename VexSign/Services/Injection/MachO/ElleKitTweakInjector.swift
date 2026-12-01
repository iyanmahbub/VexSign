//  ElleKitTweakInjector.swift
//  VexSign

import Foundation

actor ElleKitTweakInjector: TweakInjectingPort {
    private let storage = APFSWorkspaceStorage()

    func inject(tweaks: [URL], into package: AppPackage) async throws -> AppPackage {
        try Task.checkCancellation()
        guard !tweaks.isEmpty else { return package }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { storage.discard(root) }
        let staged = try storage.stage(package, in: root)
        try await apply(tweaks, to: staged.app)
        return try storage.publish(
            staged, source: package, identifier: package.bundleIdentifier, displayName: package.displayName,
            minimumOSVersion: package.minimumOSVersion, expiration: nil
        )
    }

    func apply(_ tweaks: [URL], to app: URL) async throws {
        guard !tweaks.isEmpty else { return }
        guard tweaks.count <= 32 else { throw VexSignError.archiveSizeLimitExceeded }
        for url in tweaks { try validate(url) }
        guard let executable = SigningInputValidation.executable(in: app) else { throw VexSignError.invalidMachOHeader }
        try HookRuntimeRewriter.rewrite(executable, thin: true)
        try rejectNestedLegacyLoads(in: app)
        var options = Options.defaultOptions
        options.injectionFiles = tweaks
        options.injectPath = .executable_path
        options.injectFolder = .frameworks
        options.experiment_replaceSubstrateWithEllekit = true
        try await TweakHandler(app: app, options: options, bundledRuntimeOnly: true).getInputFiles()
        try Task.checkCancellation()
        try normalizeRuntime(in: app)
    }

    private func validate(_ url: URL) throws {
        guard url.isFileURL else { throw VexSignError.invalidInput("Select a local tweak file.") }
        let props = try url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey])
        guard props.isSymbolicLink == false else { throw VexSignError.zipSlipTraversalDetected }
        switch url.pathExtension.lowercased() {
        case "dylib", "deb":
            guard props.isRegularFile == true, let size = props.fileSize, size > 0, size <= 128 * 1024 * 1024 else {
                throw VexSignError.archiveSizeLimitExceeded
            }
        case "framework", "bundle":
            _ = try SigningResolutionSession.sourceFingerprint(in: url, maximumEntries: 4_096, maximumBytes: 128 * 1024 * 1024)
        default:
            throw VexSignError.invalidInput("Select a dynamic library, Debian package, framework, or resource bundle.")
        }
    }

    private func rejectNestedLegacyLoads(in app: URL) throws {
        let plan = SigningPlan.make(appBundle: app)
        guard plan.discoveryIssues.isEmpty else { throw VexSignError.invalidMachOHeader }
        let nestedRoots = plan.profileBoundComponents.map { $0.path + "/" }
        for component in plan.components where component.kind.requiresProfile || nestedRoots.contains(where: {
            component.path.hasPrefix($0)
        }) {
            let location = app.appendingPathComponent(component.path)
            let binary = component.kind == .dylib ? location : SigningInputValidation.executable(in: location)
            guard let binary else { continue }
            let inspection = MachOInspector.inspect(fileAt: binary)
            guard !inspection.deviceNativeSlices.contains(where: { slice in
                (slice.linkedLibraries + slice.reexportedInstallNames).contains(where: HookRuntimeRewriter.isLegacyPath)
            }) else {
                throw VexSignError.tweak("A nested executable requires its own hook runtime and cannot use the main app copy.")
            }
        }
    }

    private func normalizeRuntime(in app: URL) throws {
        let files = FileManager.default
        let frameworks = app.appendingPathComponent("Frameworks", isDirectory: true)
        let legacy = frameworks.appendingPathComponent("CydiaSubstrate.framework", isDirectory: true)
        let runtime = frameworks.appendingPathComponent("ElleKit.framework", isDirectory: true)
        guard files.fileExists(atPath: legacy.path), !files.fileExists(atPath: runtime.path) else {
            throw VexSignError.tweak("The bundled hook runtime is missing or conflicts with an existing framework.")
        }
        try files.moveItem(at: legacy, to: runtime)
        try files.moveItem(at: runtime.appendingPathComponent("CydiaSubstrate"), to: runtime.appendingPathComponent("ElleKit"))
        var info = try SigningBundlePolicy.readInfo(in: runtime)
        info["CFBundleExecutable"] = "ElleKit"
        info["CFBundleName"] = "ElleKit"
        try SigningBundlePolicy.writeInfo(info, in: runtime)

        guard let appExecutable = SigningInputValidation.executable(in: app),
              let walker = files.enumerator(at: frameworks, includingPropertiesForKeys: [.isSymbolicLinkKey]) else {
            throw VexSignError.invalidMachOHeader
        }
        try HookRuntimeRewriter.rewrite(appExecutable, thin: false)
        var count = 0
        for case let url as URL in walker {
            try Task.checkCancellation()
            count += 1
            guard count <= 50_000 else { throw VexSignError.archiveSizeLimitExceeded }
            guard try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == false else {
                throw VexSignError.zipSlipTraversalDetected
            }
            if url.pathExtension == "dylib" {
                try HookRuntimeRewriter.rewrite(url, thin: true)
            } else if url.pathExtension == "framework", let executable = SigningInputValidation.executable(in: url) {
                try HookRuntimeRewriter.rewrite(executable, thin: true)
            }
        }
    }
}
