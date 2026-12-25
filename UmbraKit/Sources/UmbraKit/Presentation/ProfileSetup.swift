import Foundation

/// The questions a new person answers before anything is shown. Nothing is filled in beforehand: calories,
/// strain, fitness and Umbra Age all depend on these, and a quiet default would make them someone else's.
public struct ProfileSetup: Equatable, Sendable {
    public var name = ""
    public var birthYear: Int?
    public var sex: Sex?
    public var heightCm: Int?
    public var weightKg: Int?

    public init() {}

    /// Where each wheel opens.
    public static let suggestedBirthYear = 2000
    public static let suggestedSex = Sex.male
    public static let suggestedHeightCm = 170
    public static let suggestedWeightKg = 70

    public static let birthYears = 1940...2015
    public static let heightsCm = 140...220
    public static let weightsKg = 35...200

    public var isComplete: Bool { profile != nil }

    /// nil until everything but the name is answered.
    public var profile: UserProfile? {
        guard let birthYear, let sex, let heightCm, let weightKg else { return nil }
        return UserProfile(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                           birthYear: birthYear, sex: sex, heightCm: Double(heightCm), weightKg: Double(weightKg))
    }
}
