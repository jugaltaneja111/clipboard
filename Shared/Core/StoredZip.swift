import Foundation

enum StoredZip {
    struct Entry: Equatable {
        var name: String
        var data: Data
    }

    enum ZipError: Error {
        case corrupt
    }

    static func archive(_ entries: [Entry]) -> Data {
        var output = Data()
        var central = Data()
        var offset: UInt32 = 0
        for entry in entries {
            let name = Data(entry.name.utf8)
            let crc = CRC32.checksum(entry.data)
            let size = UInt32(entry.data.count)
            var local = Data()
            local.appendLE(UInt32(0x04034b50))
            local.appendLE(UInt16(20))
            local.appendLE(UInt16(0))
            local.appendLE(UInt16(0))
            local.appendLE(UInt16(0))
            local.appendLE(UInt16(0))
            local.appendLE(crc)
            local.appendLE(size)
            local.appendLE(size)
            local.appendLE(UInt16(name.count))
            local.appendLE(UInt16(0))
            local.append(name)
            local.append(entry.data)
            output.append(local)

            var directory = Data()
            directory.appendLE(UInt32(0x02014b50))
            directory.appendLE(UInt16(20))
            directory.appendLE(UInt16(20))
            directory.appendLE(UInt16(0))
            directory.appendLE(UInt16(0))
            directory.appendLE(UInt16(0))
            directory.appendLE(UInt16(0))
            directory.appendLE(crc)
            directory.appendLE(size)
            directory.appendLE(size)
            directory.appendLE(UInt16(name.count))
            directory.appendLE(UInt16(0))
            directory.appendLE(UInt16(0))
            directory.appendLE(UInt16(0))
            directory.appendLE(UInt16(0))
            directory.appendLE(UInt32(0))
            directory.appendLE(offset)
            directory.append(name)
            central.append(directory)
            offset += UInt32(local.count)
        }
        let centralStart = UInt32(output.count)
        output.append(central)
        var end = Data()
        end.appendLE(UInt32(0x06054b50))
        end.appendLE(UInt16(0))
        end.appendLE(UInt16(0))
        end.appendLE(UInt16(entries.count))
        end.appendLE(UInt16(entries.count))
        end.appendLE(UInt32(central.count))
        end.appendLE(centralStart)
        end.appendLE(UInt16(0))
        output.append(end)
        return output
    }

    static func extract(_ data: Data) throws -> [String: Data] {
        var offset = 0
        var files: [String: Data] = [:]
        while offset + 30 <= data.count {
            let signature = data.littleEndianUInt32(at: offset)
            if signature == 0x02014b50 || signature == 0x06054b50 { break }
            guard signature == 0x04034b50 else { throw ZipError.corrupt }
            let method = data.littleEndianUInt16(at: offset + 8)
            guard method == 0 else { throw ZipError.corrupt }
            let size = Int(data.littleEndianUInt32(at: offset + 18))
            let nameLength = Int(data.littleEndianUInt16(at: offset + 26))
            let extraLength = Int(data.littleEndianUInt16(at: offset + 28))
            let nameStart = offset + 30
            let dataStart = nameStart + nameLength + extraLength
            guard dataStart + size <= data.count else { throw ZipError.corrupt }
            let name = String(decoding: data.subdata(in: nameStart..<(nameStart + nameLength)), as: UTF8.self)
            files[name] = data.subdata(in: dataStart..<(dataStart + size))
            offset = dataStart + size
        }
        guard !files.isEmpty else { throw ZipError.corrupt }
        return files
    }
}

enum CRC32 {
    static func checksum(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                if crc & 1 == 1 {
                    crc = (crc >> 1) ^ 0xEDB8_8320
                } else {
                    crc >>= 1
                }
            }
        }
        return crc ^ 0xFFFF_FFFF
    }
}

private extension Data {
    mutating func appendLE(_ value: UInt16) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }

    mutating func appendLE(_ value: UInt32) {
        var little = value.littleEndian
        Swift.withUnsafeBytes(of: &little) { append(contentsOf: $0) }
    }

    func littleEndianUInt16(at offset: Int) -> UInt16 {
        let end = index(startIndex, offsetBy: offset + 2)
        let start = index(startIndex, offsetBy: offset)
        return subdata(in: start..<end).withUnsafeBytes { $0.load(as: UInt16.self).littleEndian }
    }

    func littleEndianUInt32(at offset: Int) -> UInt32 {
        let end = index(startIndex, offsetBy: offset + 4)
        let start = index(startIndex, offsetBy: offset)
        return subdata(in: start..<end).withUnsafeBytes { $0.load(as: UInt32.self).littleEndian }
    }
}
