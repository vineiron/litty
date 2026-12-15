import Foundation
import Testing
@testable import LittyCore

@Suite("SMC Key Schema & Codecs")
struct SMCKeySchemaTests {
    @Test func `FourCC round-trips ASCII cleanly`() {
        let key = FourCC("CHTE")
        #expect(key.stringValue == "CHTE")
        #expect(key.rawValue == 0x4348_5445)
        #expect(FourCC.fanActual(index: 0).stringValue == "F0Ac")
        #expect(FourCC.fanMax(index: 1).stringValue == "F1Mx")
    }

    @Test func `Decodes Apple Silicon flt fan RPM bytes`() throws {
        // Real bytes observed on MacBookPro18,1 (F0Mn = 1499.00 RPM: 00 60 bb 44)
        let rpm = try #require(SMCCodec.decodeFloat32LE([0x00, 0x60, 0xbb, 0x44]))
        #expect(abs(rpm - 1499.0) < 0.01)

        // Real bytes observed on MacBookPro18,1 (F1Mx = 4744.00 RPM: 00 40 94 45)
        let maxRpm = try #require(SMCCodec.decodeFloat32LE([0x00, 0x40, 0x94, 0x45]))
        #expect(abs(maxRpm - 4744.0) < 0.01)
    }

    @Test func `Decodes Intel fpe2 fixed-point RPM bytes`() throws {
        // 2000.0 RPM * 4 = 8000 = 0x1F40
        let rpm = try #require(SMCCodec.decodeFPE2([0x1F, 0x40]))
        #expect(abs(rpm - 2000.0) < 0.01)
    }

    @Test func `Decodes sp78 signed temperature bytes`() throws {
        // 45.5 C -> 45 * 256 + 128 = 0x2D80
        let temp = try #require(SMCCodec.decodeSP78([0x2D, 0x80]))
        #expect(abs(temp - 45.5) < 0.01)
    }

    @Test func `Resolves dynamic battery SMC backend priority`() {
        let m1Tahoe = SMCBatteryKeyProbe(
            hasWritableCHTE: true,
            hasWritableCH0B: false,
            hasWritableCH0C: false,
            hasWritableACLC: true
        )
        #expect(m1Tahoe.resolvedBackend == .chte)

        let legacySilicon = SMCBatteryKeyProbe(
            hasWritableCHTE: false,
            hasWritableCH0B: true,
            hasWritableCH0C: true,
            hasWritableACLC: false
        )
        #expect(legacySilicon.resolvedBackend == .ch0bCh0c)

        let gated = SMCBatteryKeyProbe(
            hasWritableCHTE: false,
            hasWritableCH0B: false,
            hasWritableCH0C: false,
            hasWritableACLC: false
        )
        #expect(gated.resolvedBackend == .readOnlyNativeFallback)
    }
}
