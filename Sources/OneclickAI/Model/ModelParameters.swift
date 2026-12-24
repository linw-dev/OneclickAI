import Foundation

enum AIModelParameterValueType: String, Codable, CaseIterable, Identifiable, Sendable {
    case double
    case integer
    case string
    case boolean

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .double:
            return tr("小数")
        case .integer:
            return tr("整数")
        case .string:
            return tr("文本")
        case .boolean:
            return tr("布尔")
        }
    }
}

struct AIModelParameterDefinition: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    @RequestString var key: String
    var displayName: String
    var valueType: AIModelParameterValueType
    var defaultEnabled: Bool
    var doubleValue: Double
    var integerValue: Int
    @RequestString var stringValue: String
    var boolValue: Bool

    init(
        id: UUID = UUID(),
        key: String,
        displayName: String = "",
        valueType: AIModelParameterValueType,
        defaultEnabled: Bool = true,
        doubleValue: Double = 0,
        integerValue: Int = 0,
        stringValue: String = "",
        boolValue: Bool = false
    ) {
        self.id = id
        self.key = Self.sanitizedKey(key)
        self.displayName = Self.sanitizedDisplayName(displayName)
        self.valueType = valueType
        self.defaultEnabled = defaultEnabled
        self.doubleValue = doubleValue
        self.integerValue = integerValue
        self.stringValue = stringValue
        self.boolValue = boolValue
    }

    var effectiveDisplayName: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? sanitizedKey : trimmed
    }

    var sanitizedKey: String {
        Self.sanitizedKey(key)
    }

    var payloadValue: Any {
        switch valueType {
        case .double:
            return doubleValue
        case .integer:
            return integerValue
        case .string:
            return stringValue
        case .boolean:
            return boolValue
        }
    }

    var valueSummary: String {
        switch valueType {
        case .double:
            return doubleValue.formatted(.number.precision(.fractionLength(1)))
        case .integer:
            return "\(integerValue)"
        case .string:
            let trimmed = stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? tr("空") : trimmed
        case .boolean:
            return boolValue ? "true" : "false"
        }
    }

    static func sanitizedKey(_ key: String) -> String {
        key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sanitizedDisplayName(_ displayName: String) -> String {
        displayName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let reservedRequestKeys: Set<String> = [
        "model",
        "messages",
        "stream",
        "response_format",
    ]

    enum RequestPath {
        case fields([String])
        case empty, reserved, tooDeep

        var warning: String? {
            switch self {
            case .fields: nil
            case .empty: tr("请填写模型参数名。空白路径不会写入请求体。")
            case .reserved: tr("该参数 key 会覆盖系统保留字段，当前不会写入请求体。建议改成 temperature、max_tokens、top_p 等实际模型参数名。")
            case .tooDeep: tr("模型参数路径最多支持 12 层。此参数不会写入请求体。")
            }
        }
    }

    /// Use the same path in the editor, preflight and request. Preserve the
    /// user's spelling and count only nonempty fields toward the depth limit.
    var requestPath: RequestPath {
        var fields = [String]()
        for part in key.lazy.split(separator: ".") {
            let field = Self.sanitizedKey(String(part))
            guard !field.isEmpty else { continue }
            if fields.isEmpty, Self.reservedRequestKeys.contains(field.lowercased()) { return .reserved }
            guard fields.count < 12 else { return .tooDeep }
            fields.append(field)
        }
        return fields.isEmpty ? .empty : .fields(fields)
    }

    static func defaultTemplates() -> [AIModelParameterDefinition] {
        [
            .init(
                key: "temperature",
                displayName: tr("温度"),
                valueType: .double,
                defaultEnabled: true,
                doubleValue: 0.2
            ),
            .init(
                key: "max_tokens",
                displayName: tr("最大 Token"),
                valueType: .integer,
                defaultEnabled: true,
                integerValue: 1200
            ),
        ]
    }
}
