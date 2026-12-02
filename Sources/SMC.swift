import Foundation
import IOKit

/// Nur-Lese-Zugriff auf den System Management Controller (SMC) des Macs.
/// Der SMC misst Leistung und Temperaturen direkt und aktualisiert sie viel schneller
/// als der Akku-Controller. Es wird nichts geschrieben oder verändert.
final class SMC {
    struct KeyInfo { let size: UInt32; let type: String }

    private var connection: io_connect_t = 0
    private var infoCache: [String: KeyInfo?] = [:]

    // Aufbau der SMC-Parameterstruktur (80 Byte) mit den Offsets aus dem C-Original
    private static let structSize = 80
    private static let offKey = 0, offDataSize = 28, offDataType = 32, offResult = 40,
                       offData8 = 42, offData32 = 44, offBytes = 48
    private static let cmdReadKey: UInt8 = 5, cmdKeyAtIndex: UInt8 = 8, cmdKeyInfo: UInt8 = 9

    init?() {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else { return nil }
    }

    deinit { IOServiceClose(connection) }

    /// Zahlenwert eines Schlüssels, z. B. "TB0T" (Akku-Temperatur) oder "PDTR" (Eingangsleistung).
    func value(_ key: String) -> Double? {
        guard let info = info(key), let bytes = bytes(key, info) else { return nil }
        return Self.decode(bytes, type: info.type)
    }

    /// Ganzzahl in Little-Endian-Reihenfolge – so liefern Apple-Silicon-Macs z. B. die Akku-Schlüssel
    /// B0AV (Spannung in mV) und B0AC (Strom in mA, negativ = Entladen).
    func integerLE(_ key: String, signed: Bool) -> Int? {
        guard let info = info(key), let b = bytes(key, info), !b.isEmpty, b.count <= 8 else { return nil }
        let raw = b.enumerated().reduce(UInt64(0)) { $0 | UInt64($1.element) << (8 * UInt64($1.offset)) }
        guard signed else { return Int(raw) }
        let shift = 64 - 8 * b.count
        return Int(Int64(bitPattern: raw << UInt64(shift)) >> Int64(shift))
    }

    func info(_ key: String) -> KeyInfo? {
        if let cached = infoCache[key] { return cached }
        var input = Self.emptyStruct()
        Self.put(Self.fourCC(key), into: &input, at: Self.offKey)
        input[Self.offData8] = Self.cmdKeyInfo
        let result = call(input).flatMap { out -> KeyInfo? in
            let size = Self.get(out, at: Self.offDataSize)
            return size > 0 ? KeyInfo(size: size, type: Self.string(Self.get(out, at: Self.offDataType))) : nil
        }
        infoCache[key] = result
        return result
    }

    func bytes(_ key: String, _ info: KeyInfo) -> [UInt8]? {
        var input = Self.emptyStruct()
        Self.put(Self.fourCC(key), into: &input, at: Self.offKey)
        Self.put(info.size, into: &input, at: Self.offDataSize)
        input[Self.offData8] = Self.cmdReadKey
        guard let out = call(input) else { return nil }
        return Array(out[Self.offBytes..<Self.offBytes + Int(min(info.size, 32))])
    }

    /// Name des Schlüssels an Position `index` (zum Auflisten aller Sensoren).
    func key(at index: UInt32) -> String? {
        var input = Self.emptyStruct()
        input[Self.offData8] = Self.cmdKeyAtIndex
        Self.put(index, into: &input, at: Self.offData32)
        return call(input).map { Self.string(Self.get($0, at: Self.offKey)) }
    }

    private func call(_ input: [UInt8]) -> [UInt8]? {
        var input = input
        var output = Self.emptyStruct()
        var outputSize = Self.structSize
        let status = input.withUnsafeMutableBytes { inPtr in
            output.withUnsafeMutableBytes { outPtr in
                IOConnectCallStructMethod(connection, 2, inPtr.baseAddress, Self.structSize,
                                          outPtr.baseAddress, &outputSize)
            }
        }
        guard status == KERN_SUCCESS, output[Self.offResult] == 0 else { return nil }
        return output
    }

    static func decode(_ b: [UInt8], type: String) -> Double? {
        func be(_ n: Int) -> UInt64 { b.prefix(n).reduce(0) { $0 << 8 | UInt64($1) } }
        switch type {
        case "flt ":
            guard b.count >= 4 else { return nil }
            let bits = UInt32(b[0]) | UInt32(b[1]) << 8 | UInt32(b[2]) << 16 | UInt32(b[3]) << 24
            return Double(Float(bitPattern: bits))
        case "sp78": return b.count >= 2 ? Double(Int16(bitPattern: UInt16(be(2)))) / 256 : nil
        case "fpe2": return b.count >= 2 ? Double(be(2)) / 4 : nil
        case "ui8 ", "flag": return b.first.map { Double($0) }
        case "ui16": return b.count >= 2 ? Double(be(2)) : nil
        case "ui32": return b.count >= 4 ? Double(be(4)) : nil
        case "si8 ": return b.first.map { Double(Int8(bitPattern: $0)) }
        case "si16": return b.count >= 2 ? Double(Int16(bitPattern: UInt16(be(2)))) : nil
        default: return nil
        }
    }

    private static func emptyStruct() -> [UInt8] { [UInt8](repeating: 0, count: structSize) }

    private static func put(_ value: UInt32, into buffer: inout [UInt8], at offset: Int) {
        for i in 0..<4 { buffer[offset + i] = UInt8(truncatingIfNeeded: value >> (8 * UInt32(i))) }
    }

    private static func get(_ buffer: [UInt8], at offset: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(buffer[offset + $1]) << (8 * UInt32($1)) }
    }

    static func fourCC(_ s: String) -> UInt32 { s.utf8.prefix(4).reduce(0) { $0 << 8 | UInt32($1) } }

    static func string(_ code: UInt32) -> String {
        String(decoding: [24, 16, 8, 0].map { UInt8(truncatingIfNeeded: code >> $0) }, as: UTF8.self)
    }
}
