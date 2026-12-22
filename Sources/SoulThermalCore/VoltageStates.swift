import SoulThermalSys
import Foundation

public struct VoltageTable: Equatable {
    public var name: String
    public var pairs: Int
    public var minFirst: UInt32
    public var maxFirst: UInt32
}

/// 只给 doctor 的静态 DVFS 表记录；不据此推算当前频率或限频。
public enum VoltageStates {
    public static let maxTables = 16
    public static let nameSlot = 128

    public static func read() -> (tables: [VoltageTable], error: String?) {
        var names = [CChar](repeating: 0, count: maxTables * nameSlot)
        var pairs = [Int32](repeating: 0, count: maxTables)
        var minFirst = [UInt32](repeating: 0, count: maxTables)
        var maxFirst = [UInt32](repeating: 0, count: maxTables)
        var count: Int32 = 0
        var errorBuffer = [CChar](repeating: 0, count: 192)
        let status = names.withUnsafeMutableBufferPointer { namePtr in
            pairs.withUnsafeMutableBufferPointer { pairPtr in
                minFirst.withUnsafeMutableBufferPointer { minPtr in
                    maxFirst.withUnsafeMutableBufferPointer { maxPtr in
                        errorBuffer.withUnsafeMutableBufferPointer { errorPtr in
                            st_voltage_tables(namePtr.baseAddress, pairPtr.baseAddress,
                                              minPtr.baseAddress, maxPtr.baseAddress,
                                              Int32(maxTables), &count,
                                              errorPtr.baseAddress, 192)
                        }
                    }
                }
            }
        }
        if status != 0 {
            let message = errorBuffer.withUnsafeBufferPointer { pointer in
                pointer.baseAddress.map { String(cString: $0) } ?? "voltage-states unavailable"
            }
            return ([], message)
        }
        var tables: [VoltageTable] = []
        for index in 0..<Int(count) {
            let name = names.withUnsafeBufferPointer { pointer -> String in
                guard let base = pointer.baseAddress else { return "-" }
                return String(cString: base + index * nameSlot)
            }
            tables.append(VoltageTable(name: name, pairs: Int(pairs[index]),
                                       minFirst: minFirst[index], maxFirst: maxFirst[index]))
        }
        return (tables, nil)
    }
}
