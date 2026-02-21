import Foundation
import SwiftData

enum RelationshipRole: String, Codable, CaseIterable {
    case parent, child, spouse, partner, other

    var displayName: String {
        switch self {
        case .parent: return "Parent"
        case .child: return "Child"
        case .spouse: return "Spouse"
        case .partner: return "Partner"
        case .other: return "Other"
        }
    }
}

enum RelationshipContext: String, Codable, CaseIterable {
    case parentChild = "Parent-Child"
    case spousePartner = "Spouse / Partner"

    var displayName: String { rawValue }
}

@Model
final class Person {
    var id: UUID
    var name: String
    var role: RelationshipRole
    var relationshipContext: RelationshipContext
    var createdAt: Date
    var enrollmentDate: Date?

    /// Serialized [Float] — mean MFCC vector (13 coefficients) across all enrollment samples.
    var voiceFingerprintData: Data?
    var enrollmentSampleCount: Int

    @Relationship(deleteRule: .nullify, inverse: \ConversationSegment.speaker)
    var segments: [ConversationSegment] = []

    init(name: String, role: RelationshipRole, context: RelationshipContext) {
        self.id = UUID()
        self.name = name
        self.role = role
        self.relationshipContext = context
        self.createdAt = Date()
        self.enrollmentSampleCount = 0
    }

    var isEnrolled: Bool { voiceFingerprintData != nil && enrollmentSampleCount > 0 }

    /// Deserializes stored fingerprint to a [Float] vector.
    var voiceFingerprint: [Float]? {
        guard let data = voiceFingerprintData else { return nil }
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    /// Color index for UI display (0-based, wraps for large lists).
    var colorIndex: Int {
        abs(id.hashValue) % 8
    }
}
