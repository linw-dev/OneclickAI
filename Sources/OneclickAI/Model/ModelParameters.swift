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

    static let reservedRequestKeys: Set<String> = [
        "model",
        "messages",
        "stream",
        "response_format",
    ]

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
