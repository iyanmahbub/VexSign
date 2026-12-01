//  HookRuntimeRewriter.swift
//  VexSign

import Foundation

enum HookRuntimeRewriter {
    static let runtimePath = "@executable_path/Frameworks/ElleKit.framework/ElleKit"
    private static let dylibCommands: Set<UInt32> = [0x0c, 0x20, 0x8000_0018, 0x8000_001f, 0x8000_0023]

    static func isLegacyPath(_ path: String) -> Bool {
        path.hasSuffix("/CydiaSubstrate.framework/CydiaSubstrate") || TweakCompatibility.classify(loadPath: path) == .hookRuntime
    }

    static func rewrite(_ file: URL, thin: Bool) throws {
        let bytes = try Data(contentsOf: file, options: .alwaysMapped)
        let inspection = MachOInspector.inspect(bytes)
        guard inspection.issues.isEmpty, !inspection.deviceNativeSlices.isEmpty else { throw VexSignError.invalidMachOHeader }
        guard !inspection.isEncrypted else { throw VexSignError.encryptedBinaryUnsupported }
        let slices = try deviceSlices(bytes, universal: inspection.isUniversal)
        let selected = thin ? [slices.first(where: { $0.architecture == .arm64 }) ?? slices[0]] : slices
        var edits: [Edit] = []
        var budget = 24 * 1024 * 1024
        for slice in selected {
            try Task.checkCancellation()
            if let edit = try plan(bytes, slice: slice.range) {
                guard edit.bytes.count <= budget else { throw VexSignError.archiveSizeLimitExceeded }
                budget -= edit.bytes.count
                edits.append(edit)
            }
        }
        if thin, inspection.isUniversal {
            try writeThin(bytes, range: selected[0].range, edits: edits, over: file)
        } else if !edits.isEmpty {
            let output = try FileHandle(forWritingTo: file)
            defer { try? output.close() } // try? ok: synchronization reports write errors independently
            try apply(edits, to: output, base: 0)
            try output.synchronize()
        }
    }

    private struct Slice {
        let architecture: MachOInspector.Architecture
        let range: Range<Int>
    }

    private struct Edit {
        let offset: Int
        let bytes: Data
    }

    private static func deviceSlices(_ bytes: Data, universal: Bool) throws -> [Slice] {
        if !universal {
            let slice = MachOInspector.inspect(bytes).deviceNativeSlices[0]
            return [Slice(architecture: slice.architecture, range: 0..<bytes.count)]
        }
        let wide = MachOReader.u32(bytes, at: 0, bigEndian: true) == 0xcafebabf
        guard let declared = MachOReader.u32(bytes, at: 4, bigEndian: true) else { throw VexSignError.invalidMachOHeader }
        let stride = wide ? 32 : 20
        var result: [Slice] = []
        for index in 0..<Int(declared) {
            let entry = 8 + stride * index
            let width = wide ? 8 : 4
            guard let cpu = MachOReader.u32(bytes, at: entry, bigEndian: true),
                  let subtype = MachOReader.u32(bytes, at: entry + 4, bigEndian: true),
                  let start = integer(bytes, at: entry + 8, width: width, bigEndian: true),
                  let size = integer(bytes, at: entry + 8 + width, width: width, bigEndian: true),
                  start <= UInt64(bytes.count), size <= UInt64(bytes.count) - start else {
                throw VexSignError.invalidMachOHeader
            }
            let architecture = MachOInspector.Architecture.cpuType(cpu, subtype: subtype)
            if architecture.isDeviceNative { result.append(Slice(architecture: architecture, range: Int(start)..<Int(start + size))) }
        }
        guard !result.isEmpty else { throw VexSignError.invalidMachOHeader }
        return result
    }

    private static func plan(_ bytes: Data, slice: Range<Int>) throws -> Edit? {
        let start = slice.lowerBound
        func word(_ at: Int) -> Int? { MachOReader.u32(bytes, at: at, bigEndian: false).map(Int.init) }
        guard slice.count >= 32, word(start) == 0xfeedfacf,
              let count = word(start + 16), let size = word(start + 20), size <= slice.count - 32 else {
            throw VexSignError.invalidMachOHeader
        }
        let end = start + 32 + size
        var cursor = start + 32
        var firstFileData: Int?
        var commands = Data()
        var changed = false
        for _ in 0..<count {
            try Task.checkCancellation()
            guard cursor <= end - 8, let type = word(cursor), let length = word(cursor + 4),
                  length >= 8, length.isMultiple(of: 8), length <= end - cursor else {
                throw VexSignError.invalidMachOHeader
            }
            var command = bytes.subdata(in: cursor..<(cursor + length))
            if type == 0x19 {
                guard length >= 72, let sections = word(cursor + 64), sections <= (length - 72) / 80 else {
                    throw VexSignError.invalidMachOHeader
                }
                for section in 0..<sections {
                    if let offset = word(cursor + 72 + section * 80 + 48), offset > 0, offset < slice.count {
                        firstFileData = min(firstFileData ?? offset, offset)
                    }
                }
                if let offset = integer(bytes, at: cursor + 40, width: 8, bigEndian: false),
                   offset > 0, offset < UInt64(slice.count) {
                    firstFileData = min(firstFileData ?? Int(offset), Int(offset))
                }
            } else if dylibCommands.contains(UInt32(type)) {
                guard length >= 24, let name = word(cursor + 8), (24..<length).contains(name),
                      let terminator = command[name...].firstIndex(of: 0),
                      let path = String(data: command[name..<terminator], encoding: .utf8) else {
                    throw VexSignError.invalidMachOHeader
                }
                if isLegacyPath(path) {
                    let pathBytes = Array(runtimePath.utf8) + [0]
                    let newSize = max(length, (name + pathBytes.count + 7) & ~7)
                    command = Data(command.prefix(name))
                    command.append(contentsOf: pathBytes)
                    command.append(contentsOf: repeatElement(0, count: newSize - command.count))
                    command.replaceSubrange(4..<8, with: littleEndian(UInt32(newSize)))
                    changed = true
                }
            }
            commands.append(command)
            cursor += length
        }
        guard cursor == end else { throw VexSignError.invalidMachOHeader }
        guard changed else { return nil }
        guard commands.count <= 16 * 1024 * 1024 else { throw VexSignError.archiveSizeLimitExceeded }
        if commands.count > size {
            // Mach-O offsets are slice-relative. Expansion can use only proven, empty header padding.
            guard let firstFileData, 32 + commands.count <= firstFileData,
                  bytes[end..<(start + 32 + commands.count)].allSatisfy({ $0 == 0 }) else {
                throw MachOLoadCommandError.insufficientLoadCommandSpace
            }
        }
        var replacement = bytes.subdata(in: (start + 20)..<(start + 32))
        replacement.replaceSubrange(0..<4, with: littleEndian(UInt32(commands.count)))
        replacement.append(commands)
        return Edit(offset: start + 20, bytes: replacement)
    }

    private static func writeThin(_ bytes: Data, range: Range<Int>, edits: [Edit], over file: URL) throws {
        let temporary = file.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        let files = FileManager.default
        defer { try? files.removeItem(at: temporary) } // try? ok: the enclosing workspace also owns this temporary file
        let attributes = try files.attributesOfItem(atPath: file.path)
        guard files.createFile(atPath: temporary.path, contents: nil, attributes: [
            .posixPermissions: attributes[.posixPermissions] ?? 0o755
        ]) else { throw CocoaError(.fileWriteUnknown) }
        let output = try FileHandle(forWritingTo: temporary)
        defer { try? output.close() } // try? ok: synchronization reports write errors independently
        var cursor = range.lowerBound
        while cursor < range.upperBound {
            try Task.checkCancellation()
            let next = min(cursor + 256 * 1024, range.upperBound)
            try output.write(contentsOf: bytes[cursor..<next])
            cursor = next
        }
        try apply(edits, to: output, base: range.lowerBound)
        try output.synchronize()
        _ = try files.replaceItemAt(file, withItemAt: temporary)
    }

    private static func apply(_ edits: [Edit], to file: FileHandle, base: Int) throws {
        for edit in edits {
            try Task.checkCancellation()
            try file.seek(toOffset: UInt64(edit.offset - base))
            try file.write(contentsOf: edit.bytes)
        }
    }

    private static func integer(_ data: Data, at offset: Int, width: Int, bigEndian: Bool) -> UInt64? {
        guard offset >= 0, offset <= data.count - width else { return nil }
        return (0..<width).reduce(UInt64(0)) { value, index in
            let position = bigEndian ? index : width - 1 - index
            return (value << 8) | UInt64(data[offset + position])
        }
    }

    private static func littleEndian(_ value: UInt32) -> [UInt8] {
        (0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) }
    }
}
