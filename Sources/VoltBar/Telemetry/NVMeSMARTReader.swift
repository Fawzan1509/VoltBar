import CoreFoundation
import Foundation
import IOKit

/// Read-only NVMe SMART health reader using Apple's public `IONVMeSMARTInterface` ABI
/// (`IOKit/storage/nvme/NVMeSMARTLibExternal.h`). Zero root privileges required on Apple Silicon.
/// Queries strictly on demand (when the Power tab opens or refreshes) — zero background polling.
final class NVMeSMARTReader: ObservableObject {
    @Published private(set) var info: NVMeSMARTInfo? = nil
    @Published private(set) var isAvailable: Bool = false
    private var hasQueriedThisSession = false

    func refreshIfNeeded(force: Bool = false) {
        if hasQueriedThisSession && !force { return }
        hasQueriedThisSession = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let result = Self.readSMARTData()
            DispatchQueue.main.async {
                guard let self else { return }
                self.info = result
                self.isAvailable = (result != nil)
            }
        }
    }

    // Exact packed 512-byte NVMeSMARTData layout per NVMeSMARTLibExternal.h (offsets verified against macOS SDK).
    private static let kSMARTDataSize = 512
    private static let kOffsetTemperature = 1       // uint16_t LE (Kelvin)
    private static let kOffsetPercentageUsed = 5    // uint8_t (0..255)
    private static let kOffsetDataUnitsWritten = 48 // uint64_t[2] LE (each unit = 512,000 bytes)
    private static let kOffsetPowerOnHours = 128    // uint64_t[2] LE

    private static let userClientTypeID: CFUUID = CFUUIDGetConstantUUIDWithBytes(
        nil,
        0xAA, 0x0F, 0xA6, 0xF9, 0xC2, 0xD6, 0x45, 0x7F,
        0xB1, 0x0B, 0x59, 0xA1, 0x32, 0x53, 0x29, 0x2F
    )

    private static let plugInInterfaceID: CFUUID = CFUUIDGetConstantUUIDWithBytes(
        nil,
        0xC2, 0x44, 0xE8, 0x58, 0x10, 0x9C, 0x11, 0xD4,
        0x91, 0xD4, 0x00, 0x50, 0xE4, 0xC6, 0x42, 0x6F
    )

    private static let interfaceID: CFUUID = CFUUIDGetConstantUUIDWithBytes(
        nil,
        0xCC, 0xD1, 0xDB, 0x19, 0xFD, 0x9A, 0x4D, 0xAF,
        0xBF, 0x95, 0x12, 0x45, 0x4B, 0x23, 0x0A, 0xB6
    )

    private static let iUnknownID: CFUUID = CFUUIDGetConstantUUIDWithBytes(
        nil,
        0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
        0xC0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x46
    )

    private typealias QueryInterfaceFn = @convention(c) (
        UnsafeMutableRawPointer?,
        REFIID,
        UnsafeMutablePointer<UnsafeMutableRawPointer?>?
    ) -> HRESULT

    private typealias ReleaseFn = @convention(c) (UnsafeMutableRawPointer?) -> ULONG

    private typealias SMARTReadDataFn = @convention(c) (
        UnsafeMutableRawPointer?,
        UnsafeMutableRawPointer?
    ) -> IOReturn

    private static func readSMARTData() -> NVMeSMARTInfo? {
        for className in ["IONVMeController", "IOBlockStorageDevice"] {
            var iterator: io_iterator_t = 0
            guard let matching = IOServiceMatching(className),
                  IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
                continue
            }
            defer { IOObjectRelease(iterator) }

            var service = IOIteratorNext(iterator)
            while service != 0 {
                defer {
                    IOObjectRelease(service)
                    service = IOIteratorNext(iterator)
                }

                if let parsed = queryService(service) {
                    return parsed
                }
            }
        }
        return nil
    }

    private static func queryService(_ service: io_service_t) -> NVMeSMARTInfo? {
        var plugInPtr: UnsafeMutablePointer<UnsafeMutablePointer<IOCFPlugInInterface>?>? = nil
        var score: Int32 = 0
        let kr = IOCreatePlugInInterfaceForService(
            service,
            userClientTypeID,
            plugInInterfaceID,
            &plugInPtr,
            &score
        )
        guard kr == kIOReturnSuccess, let plugIn = plugInPtr else {
            return nil
        }
        defer { _ = IODestroyPlugInInterface(plugIn) }

        guard let plugInVTable = plugIn.pointee?.pointee else { return nil }
        var rawInterface: LPVOID? = nil
        let qRes = plugInVTable.QueryInterface(
            plugIn,
            CFUUIDGetUUIDBytes(interfaceID),
            &rawInterface
        )
        guard qRes == S_OK, let ifacePtr = rawInterface else {
            return nil
        }

        // IONVMeSMARTInterface begins with IUNKNOWN_C_GUTS (4 ptrs: _reserved, QueryInterface, AddRef, Release),
        // followed by UInt16 version + UInt16 revision (padded to 8 bytes on arm64), then SMARTReadData fn pointer.
        let vtablePP = ifacePtr.assumingMemoryBound(to: UnsafePointer<UnsafeMutableRawPointer?>.self)
        let vtable = vtablePP.pointee

        defer {
            if let relRaw = vtable.advanced(by: 3).pointee {
                let releaseFn = unsafeBitCast(relRaw, to: ReleaseFn.self)
                _ = releaseFn(ifacePtr)
            }
        }

        // Slot index 5 = offset 40 bytes (0:_reserved, 1:QueryInterface, 2:AddRef, 3:Release, 4:version/revision, 5:SMARTReadData)
        guard let smartFnRaw = vtable.advanced(by: 5).pointee else {
            return nil
        }
        let readFn = unsafeBitCast(smartFnRaw, to: SMARTReadDataFn.self)

        var buffer = [UInt8](repeating: 0, count: kSMARTDataSize)
        let readStatus = buffer.withUnsafeMutableBytes { rawBuf -> IOReturn in
            readFn(ifacePtr, rawBuf.baseAddress)
        }
        guard readStatus == kIOReturnSuccess else {
            return nil
        }

        let tempK = UInt16(buffer[kOffsetTemperature]) | (UInt16(buffer[kOffsetTemperature + 1]) << 8)
        let tempC: Double? = (tempK >= 200 && tempK <= 400) ? (Double(tempK) - 273.15) : nil
        let pctUsed = Int(buffer[kOffsetPercentageUsed])
        let remaining = max(0, min(100, 100 - pctUsed))

        let unitsWrittenLo = readUInt64LE(buffer, offset: kOffsetDataUnitsWritten)
        let powerOnHours = readUInt64LE(buffer, offset: kOffsetPowerOnHours)
        let tbWritten = (Double(unitsWrittenLo) * 512_000.0) / 1_000_000_000_000.0

        guard tbWritten >= 0 && tbWritten < 100_000, pctUsed <= 255 else {
            return nil
        }

        return NVMeSMARTInfo(
            percentageUsed: pctUsed,
            remainingHealthPercent: remaining,
            totalWrittenTB: tbWritten,
            powerOnHours: powerOnHours,
            temperatureC: tempC
        )
    }

    private static func readUInt64LE(_ bytes: [UInt8], offset: Int) -> UInt64 {
        guard offset + 8 <= bytes.count else { return 0 }
        var val: UInt64 = 0
        for i in 0..<8 {
            val |= UInt64(bytes[offset + i]) << (UInt64(i) * 8)
        }
        return val
    }
}
