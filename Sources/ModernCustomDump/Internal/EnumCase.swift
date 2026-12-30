/// The name of an enum case without associated values, or `nil` when the runtime doesn't know it.
/// Unlike the description, no type can change it.
func enumCaseName(_ value: Any) -> String? {
    // NB: The runtime has no case names for an enum from C, and can return an unrelated text.
    guard Mirror(reflecting: value).displayStyle == .enum, !isFromC(value) else {
        return nil
    }
    // NB: The cast is needed because the value can be an `Any` in an `Any`.
    func name<Value>(as _: Value.Type) -> String? {
        (value as? Value).flatMap(runtimeEnumCaseName).map { String(cString: $0) }
    }
    return _openExistential(type(of: value), do: name)
}

/// The raw value of an enum from C.
///
/// The conformance to `RawRepresentable` is missing at run time when no code uses it, so the value is
/// read from memory. Nothing there says whether it has a sign, so a value that would be negative with
/// one is returned as a bit pattern, such as `0xfffffffe`.
func importedEnumRawValue(_ value: Any) -> String? {
    guard Mirror(reflecting: value).displayStyle == .enum, isFromC(value) else {
        return nil
    }
    func rawValue<Value>(as _: Value.Type) -> String? {
        guard let value = value as? Value else {
            return nil
        }
        return withUnsafeBytes(of: value) { bytes in
            func text<Bits: FixedWidthInteger>(_: Bits.Type) -> String {
                let bits = bytes.load(as: Bits.self)
                return bits.leadingZeroBitCount > 0 ? "\(bits)" : "0x\(String(bits, radix: 16))"
            }
            return switch bytes.count {
                case 1: text(UInt8.self)
                case 2: text(UInt16.self)
                case 4: text(UInt32.self)
                case 8: text(UInt64.self)
                default: nil
            }
        }
    }
    return _openExistential(type(of: value), do: rawValue)
}

private func isFromC(_ value: Any) -> Bool {
    _typeName(type(of: value), qualified: true).hasPrefix("__C.")
}

/// The function that the standard library's `dump` uses. There is no public one.
@_silgen_name("swift_EnumCaseName")
private func runtimeEnumCaseName(_ value: some Any) -> UnsafePointer<CChar>?
