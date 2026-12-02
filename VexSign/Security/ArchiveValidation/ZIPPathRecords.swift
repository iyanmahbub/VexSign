//  ZIPPathRecords.swift
//  VexSign

import Foundation
import ZIPFoundation

/// ZIPFoundation decodes the primary name but doesn't expose Info-ZIP Unicode
/// Path extras. Read just the bounded metadata and pair each record with the
/// decoder's Entry. CRC-checked data extraction still belongs to ZIPFoundation.
struct ZIPPathRecords {
    private static let maxName = 4096
    private let file: FileHandle
    let count: Int
    private let start: UInt64
    private let end: UInt64
    private var cursor: UInt64
    private var localRecords: [Range<UInt64>] = []

    init(_ url: URL, maxEntries: Int) throws {
        file = try FileHandle(forReadingFrom: url)
        let length = try file.seekToEnd()
        let tailLength = Int(min(length, 65_557))
        guard tailLength >= 22 else { throw ArchiveSafetyValidator.ValidationError.unreadable }
        let base = length - UInt64(tailLength)
        let tail = try Self.read(file, at: base, count: tailLength, before: length)
        var ending: Int?
        for index in stride(from: tailLength - 22, through: 0, by: -1) {
            if tail.u32(index) == 0x06054b50, index + 22 + tail.u16(index + 20) == tailLength {
                guard ending == nil else { throw ArchiveSafetyValidator.ValidationError.unreadable }
                ending = index
            }
        }
        guard let ending, tail.u16(ending + 4) == 0, tail.u16(ending + 6) == 0 else {
            throw ArchiveSafetyValidator.ValidationError.unreadable
        }
        let end32 = base + UInt64(ending)
        var centralEnd = end32
        var entries = UInt64(tail.u16(ending + 10))
        guard entries == UInt64(tail.u16(ending + 8)) else { throw ArchiveSafetyValidator.ValidationError.unreadable }
        var size = tail.u32(ending + 12)
        var offset = tail.u32(ending + 16)
        if end32 >= 20 {
            let locator = try Self.read(file, at: end32 - 20, count: 20, before: end32)
            if locator.u32(0) == 0x07064b50 {
                let end64 = locator.u64(8)
                let record = try Self.read(file, at: end64, count: 56, before: end32 - 20)
                let recordSize = record.u64(4)
                guard locator.u32(4) == 0, locator.u32(16) == 1, record.u32(0) == 0x06064b50,
                      recordSize >= 44, recordSize == end32 - 20 - end64 - 12,
                      record.u32(16) == 0, record.u32(20) == 0, record.u64(24) == record.u64(32),
                      entries == 0xffff || entries == record.u64(32),
                      size == 0xffffffff || size == record.u64(40),
                      offset == 0xffffffff || offset == record.u64(48) else {
                    throw ArchiveSafetyValidator.ValidationError.unreadable
                }
                entries = record.u64(32)
                size = record.u64(40)
                offset = record.u64(48)
                centralEnd = end64
            }
        }
        guard maxEntries >= 0, entries <= UInt64(maxEntries) else { throw ArchiveSafetyValidator.ValidationError.tooManyEntries }
        guard offset <= centralEnd, size == centralEnd - offset, entries <= size / 46 else {
            throw ArchiveSafetyValidator.ValidationError.unreadable
        }
        count = Int(entries)
        start = offset
        end = centralEnd
        cursor = offset
    }

    var isFinished: Bool {
        guard cursor == end else { return false }
        var endOfPrevious: UInt64 = 0
        for record in localRecords.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            guard record.lowerBound >= endOfPrevious else { return false }
            endOfPrevious = record.upperBound
        }
        return true
    }

    mutating func next(_ entry: Entry) throws -> String {
        let header = try Self.read(file, at: cursor, count: 46, before: end)
        let nameLength = header.u16(28), extraLength = header.u16(30), commentLength = header.u16(32)
        let flags = header.u16(8), method = header.u16(10)
        let compressed = header.u32(20), expanded = header.u32(24), crc = header.u32(16)
        let localOffset = header.u32(42), disk = header.u16(34)
        let unreadable = ArchiveSafetyValidator.ValidationError.unreadable
        guard header.u32(0) == 0x02014b50, (1...Self.maxName).contains(nameLength),
              flags & ~0x080e == 0, method == 0 || method == 8, (method != 0) == entry.isCompressed,
              disk == 0 || disk == 0xffff else { throw unreadable }
        let central = try Self.read(file, at: cursor + 46, count: nameLength + extraLength, before: end)
        cursor += UInt64(46 + central.count)
        guard UInt64(commentLength) <= end - cursor else { throw unreadable }
        cursor += UInt64(commentLength)
        let primary = Array(central.prefix(nameLength))
        // A byte-preserving decoding pairs this metadata record with the
        // ZIPFoundation entry, including legacy code pages and UTF-8 aliases.
        guard let rawSpelling = String(bytes: primary, encoding: .isoLatin1),
              rawSpelling.utf8.elementsEqual(entry.path(using: .isoLatin1).utf8),
              entry.type != .directory || (expanded == 0 || expanded == 0xffffffff) else { throw unreadable }
        let extra = try Extras(Array(central.dropFirst(nameLength)), primary: primary)
        let sizes = try extra.zip64(expanded: expanded, compressed: compressed, localOffset: localOffset, disk: disk)
        guard sizes.compressed == entry.compressedSize, sizes.expanded == entry.uncompressedSize,
              method != 0 || sizes.compressed == sizes.expanded else { throw unreadable }
        let local = try Self.read(file, at: sizes.offset, count: 30, before: start)
        guard local.u32(0) == 0x04034b50, local.u16(6) == flags, local.u16(8) == method,
              local.u16(26) == nameLength else { throw unreadable }
        let localExtraLength = local.u16(28)
        let localName = try Self.read(file, at: sizes.offset + 30, count: nameLength + localExtraLength, before: start)
        guard localName.prefix(nameLength).elementsEqual(primary) else { throw unreadable }
        let dataStart = sizes.offset + UInt64(30 + localName.count)
        guard sizes.compressed <= start - dataStart else { throw unreadable }
        let localExtra = try Extras(Array(localName.dropFirst(nameLength)), primary: primary)
        var recordEnd = dataStart + sizes.compressed
        if flags & 8 == 0 {
            let localSizes = try localExtra.zip64(expanded: local.u32(22), compressed: local.u32(18), localOffset: 0, disk: 0)
            guard localSizes.compressed == sizes.compressed, localSizes.expanded == sizes.expanded,
                  local.u32(14) == crc, UInt64(entry.checksum) == crc else { throw unreadable }
        } else {
            // Central CRC zero is legal when the checksum only exists in the
            // descriptor. Only a matching size pair may supply that checksum.
            let available = Int(min(24, start - recordEnd))
            let descriptor = try Self.read(file, at: recordEnd, count: available, before: start)
            var lengths: [Int] = []
            let checksum = UInt64(entry.checksum)
            guard (crc == 0 || crc == checksum), (local.u32(14) == 0 || local.u32(14) == checksum) else { throw unreadable }
            for prefix in [0, 4] where available >= prefix + 12 {
                if prefix == 4, descriptor.u32(0) != 0x08074b50 { continue }
                guard descriptor.u32(prefix) == checksum else { continue }
                if compressed != 0xffffffff, expanded != 0xffffffff,
                   descriptor.u32(prefix + 4) == sizes.compressed, descriptor.u32(prefix + 8) == sizes.expanded {
                    lengths.append(prefix + 12)
                }
                if available >= prefix + 20, (localExtra.zip64Bytes != nil || compressed == 0xffffffff || expanded == 0xffffffff),
                   descriptor.u64(prefix + 4) == sizes.compressed, descriptor.u64(prefix + 12) == sizes.expanded {
                    lengths.append(prefix + 20)
                }
            }
            guard lengths.count == 1, let length = lengths.first else { throw unreadable }
            recordEnd += UInt64(length)
        }
        localRecords.append(sizes.offset..<recordEnd)

        let primaryPath: String
        if flags & 0x0800 != 0 {
            guard let utf8 = String(bytes: primary, encoding: .utf8), utf8.utf8.elementsEqual(entry.path.utf8) else { throw unreadable }
            primaryPath = utf8
        } else {
            primaryPath = entry.path // ZIPFoundation's CP437 decoding
            guard !primaryPath.isEmpty else { throw unreadable }
        }
        let localUnicode = localExtra.unicode
        if let centralUnicode = extra.unicode, let localUnicode,
           !centralUnicode.utf8.elementsEqual(localUnicode.utf8) { throw unreadable }
        guard let unicode = extra.unicode ?? localUnicode else { return primaryPath }
        guard (unicode.utf8.last == 47) == (primary.last == 47),
              flags & 0x0800 == 0 || unicode.utf8.elementsEqual(primaryPath.utf8) else { throw unreadable }
        return unicode
    }

    private struct Extras {
        var unicode: String?
        var zip64Bytes: [UInt8]?

        init(_ bytes: [UInt8], primary: [UInt8]) throws {
            var cursor = 0
            while cursor < bytes.count {
                guard bytes.count - cursor >= 4 else { throw ArchiveSafetyValidator.ValidationError.unreadable }
                let type = bytes.u16(cursor), size = bytes.u16(cursor + 2)
                cursor += 4
                guard size <= bytes.count - cursor else { throw ArchiveSafetyValidator.ValidationError.unreadable }
                switch type {
                case 1:
                    guard zip64Bytes == nil else { throw ArchiveSafetyValidator.ValidationError.unreadable }
                    zip64Bytes = Array(bytes[cursor..<(cursor + size)])
                case 0x7075:
                    let expected = Data(primary).crc32(checksum: 0)
                    guard unicode == nil, (6...(ZIPPathRecords.maxName + 5)).contains(size), bytes[cursor] == 1,
                          bytes.u32(cursor + 1) == UInt64(expected),
                          let name = String(bytes: bytes[(cursor + 5)..<(cursor + size)], encoding: .utf8) else {
                        throw ArchiveSafetyValidator.ValidationError.unreadable
                    }
                    unicode = name
                default: break
                }
                cursor += size
            }
        }

        func zip64(expanded: UInt64, compressed: UInt64, localOffset: UInt64, disk: Int) throws
            -> (expanded: UInt64, compressed: UInt64, offset: UInt64) {
            let bytes = zip64Bytes ?? []
            var index = 0
            func size(_ field: UInt64) throws -> UInt64 {
                if field != 0xffffffff { return field }
                guard bytes.count - index >= 8 else { throw ArchiveSafetyValidator.ValidationError.unreadable }
                defer { index += 8 }
                return bytes.u64(index)
            }
            let expanded = try size(expanded), compressed = try size(compressed), offset = try size(localOffset)
            if disk == 0xffff {
                guard bytes.count - index >= 4, bytes.u32(index) == 0 else { throw ArchiveSafetyValidator.ValidationError.unreadable }
            }
            return (expanded, compressed, offset)
        }
    }

    private static func read(_ file: FileHandle, at offset: UInt64, count: Int, before end: UInt64) throws -> [UInt8] {
        guard offset <= end, UInt64(count) <= end - offset else { throw ArchiveSafetyValidator.ValidationError.unreadable }
        if count == 0 { return [] }
        try file.seek(toOffset: offset)
        guard let data = try file.read(upToCount: count), data.count == count else {
            throw ArchiveSafetyValidator.ValidationError.unreadable
        }
        return Array(data)
    }
}

private extension Array where Element == UInt8 {
    func u16(_ offset: Int) -> Int { Int(self[offset]) | Int(self[offset + 1]) << 8 }
    func u32(_ offset: Int) -> UInt64 { UInt64(u16(offset)) | UInt64(u16(offset + 2)) << 16 }
    func u64(_ offset: Int) -> UInt64 { u32(offset) | u32(offset + 4) << 32 }
}
