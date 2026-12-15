import Foundation

/// Four-character AppleSMC key identifier (big-endian ASCII).
public struct FourCC: Hashable, Sendable, CustomStringConvertible {
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }

    public init(_ string: String) {
        let utf8 = Array(string.utf8)
        precondition(utf8.count == 4, "SMC FourCC must be exactly 4 ASCII bytes, got: \(string)")
        self.rawValue =
            (UInt32(utf8[0]) << 24) |
            (UInt32(utf8[1]) << 16) |
            (UInt32(utf8[2]) << 8) |
            UInt32(utf8[3])
    }

    public var stringValue: String {
        let bytes: [UInt8] = [
            UInt8((rawValue >> 24) & 0xFF),
            UInt8((rawValue >> 16) & 0xFF),
            UInt8((rawValue >> 8) & 0xFF),
            UInt8(rawValue & 0xFF),
        ]
        return String(decoding: bytes, as: UTF8.self)
    }

    public var description: String { stringValue }

    // MARK: - Well-Known Keys
    public static let keyCount = FourCC("#KEY")
    public static let fanCount = FourCC("FNum")
    public static let chte = FourCC("CHTE")
    public static let ch0b = FourCC("CH0B")
    public static let ch0c = FourCC("CH0C")
    public static let aclc = FourCC("ACLC")

    // MARK: - Well-Known Data Types
    public static let typeFloat = FourCC("flt ")
    public static let typeFPE2 = FourCC("fpe2")
    public static let typeSP78 = FourCC("sp78")
    public static let typeUInt8 = FourCC("ui8 ")
    public static let typeUInt16 = FourCC("ui16")
    public static let typeUInt32 = FourCC("ui32")

    public static func fanActual(index: Int) -> FourCC { FourCC("F\(index)Ac") }
    public static func fanMin(index: Int) -> FourCC { FourCC("F\(index)Mn") }
    public static func fanMax(index: Int) -> FourCC { FourCC("F\(index)Mx") }
    public static func fanTarget(index: Int) -> FourCC { FourCC("F\(index)Tg") }
    public static func fanMode(index: Int) -> FourCC { FourCC("F\(index)Md") }
}

/// SMC key attribute flags observed on Apple Silicon & Intel.
public struct SMCKeyAttributes: OptionSet, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let readable = SMCKeyAttributes(rawValue: 0x80)
    public static let writable = SMCKeyAttributes(rawValue: 0x40)
}

/// Which SMC backend is available for battery charge limiting on the current Mac/macOS.
public enum BatterySMCBackend: String, Sendable, Equatable {
    case chte
    case ch0bCh0c
    case readOnlyNativeFallback

    public var displayName: String {
        switch self {
        case .chte: "AppleSMC (CHTE)"
        case .ch0bCh0c: "AppleSMC (CH0B/CH0C)"
        case .readOnlyNativeFallback: "Native macOS / Read-Only"
        }
    }
}

/// Probed writability of candidate battery SMC keys.
public struct SMCBatteryKeyProbe: Sendable, Equatable {
    public let hasWritableCHTE: Bool
    public let hasWritableCH0B: Bool
    public let hasWritableCH0C: Bool
    public let hasWritableACLC: Bool

    public init(
        hasWritableCHTE: Bool,
        hasWritableCH0B: Bool,
        hasWritableCH0C: Bool,
        hasWritableACLC: Bool
    ) {
        self.hasWritableCHTE = hasWritableCHTE
        self.hasWritableCH0B = hasWritableCH0B
        self.hasWritableCH0C = hasWritableCH0C
        self.hasWritableACLC = hasWritableACLC
    }

    public var resolvedBackend: BatterySMCBackend {
        if hasWritableCHTE {
            .chte
        } else if hasWritableCH0B && hasWritableCH0C {
            .ch0bCh0c
        } else {
            .readOnlyNativeFallback
        }
    }
}

/// Pure decoding helpers for AppleSMC binary wire formats.
public enum SMCCodec {
    /// IEEE-754 little-endian Float32 (`flt `) used on Apple Silicon.
    public static func decodeFloat32LE(_ bytes: [UInt8]) -> Float? {
        guard bytes.count >= 4 else { return nil }
        let bits =
            UInt32(bytes[0]) |
            (UInt32(bytes[1]) << 8) |
            (UInt32(bytes[2]) << 16) |
            (UInt32(bytes[3]) << 24)
        return Float(bitPattern: bits)
    }

    /// Big-endian unsigned 14.2 fixed-point (`fpe2`) used for Intel fan RPMs.
    public static func decodeFPE2(_ bytes: [UInt8]) -> Float? {
        guard bytes.count >= 2 else { return nil }
        let raw = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
        return Float(raw) / 4.0
    }

    /// Big-endian signed 8.8 fixed-point (`sp78`) used for temperatures.
    public static func decodeSP78(_ bytes: [UInt8]) -> Float? {
        guard bytes.count >= 2 else { return nil }
        let raw = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
        return Float(raw) / 256.0
    }

    public static func decodeUInt8(_ bytes: [UInt8]) -> UInt8? {
        bytes.first
    }

    public static func decodeUInt32BE(_ bytes: [UInt8]) -> UInt32? {
        guard bytes.count >= 4 else { return nil }
        return
            (UInt32(bytes[0]) << 24) |
            (UInt32(bytes[1]) << 16) |
            (UInt32(bytes[2]) << 8) |
            UInt32(bytes[3])
    }

    /// Decode a fan RPM or temperature value based on its SMC 4CC data type.
    public static func decodeNumeric(type: FourCC, bytes: [UInt8]) -> Double? {
        switch type {
        case .typeFloat:
            decodeFloat32LE(bytes).map(Double.init)
        case .typeFPE2:
            decodeFPE2(bytes).map(Double.init)
        case .typeSP78:
            decodeSP78(bytes).map(Double.init)
        case .typeUInt8:
            decodeUInt8(bytes).map(Double.init)
        default:
            nil
        }
    }

    /// Classifies Apple Silicon / Intel SMC temperature sensor keys.
    public enum ThermalKeyCategory: Sendable, Equatable {
        case cpu
        case gpu
    }

    public static func thermalCategory(for key: FourCC) -> ThermalKeyCategory? {
        let name = key.stringValue
        if name.hasPrefix("Tp") || name.hasPrefix("Te") || name.hasPrefix("TC") {
            return .cpu
        }
        if name.hasPrefix("Tg") || name.hasPrefix("TG") {
            return .gpu
        }
        return nil
    }
}
