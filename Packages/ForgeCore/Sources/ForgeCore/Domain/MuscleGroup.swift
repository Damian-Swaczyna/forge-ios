import Foundation

public enum BodySide: String, Codable, CaseIterable, Sendable, Identifiable {
    case front, back
    public var id: String { rawValue }
    public var title: String { self == .front ? "Przód" : "Tył" }
}

/// Muscle groups tracked by FORGE. Raw values are persisted: never rename them.
public enum MuscleGroup: String, Codable, CaseIterable, Sendable, Identifiable {
    case chest, frontDelts, sideDelts, rearDelts, biceps, triceps, forearms, abs, obliques
    case quads, adductors, tibialis, traps, lats, rhomboids, rotatorCuff, lowerBack
    case glutes, hamstrings, calves

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .chest: "Klatka piersiowa"
        case .frontDelts: "Przedni bark"
        case .sideDelts: "Boczny bark"
        case .rearDelts: "Tylny bark"
        case .biceps: "Biceps"
        case .triceps: "Triceps"
        case .forearms: "Przedramiona"
        case .abs: "Brzuch"
        case .obliques: "Skośne brzucha"
        case .quads: "Czworogłowe ud"
        case .adductors: "Przywodziciele"
        case .tibialis: "Piszczelowe"
        case .traps: "Czworoboczny"
        case .lats: "Najszersze grzbietu"
        case .rhomboids: "Równoległoboczne"
        case .rotatorCuff: "Stożek rotatorów"
        case .lowerBack: "Prostowniki grzbietu"
        case .glutes: "Pośladki"
        case .hamstrings: "Dwugłowe ud"
        case .calves: "Łydki"
        }
    }

    public var anatomicalName: String {
        switch self {
        case .chest: "Mięsień piersiowy większy"
        case .frontDelts: "Naramienny, część przednia"
        case .sideDelts: "Naramienny, część boczna"
        case .rearDelts: "Naramienny, część tylna"
        case .biceps: "Dwugłowy ramienia, ramienny"
        case .triceps: "Trójgłowy ramienia"
        case .forearms: "Zginacze i prostowniki nadgarstka, ramienno-promieniowy"
        case .abs: "Prosty brzucha"
        case .obliques: "Skośne brzucha, zębaty przedni"
        case .quads: "Czworogłowy uda"
        case .adductors: "Przywodziciele uda, smukły"
        case .tibialis: "Piszczelowy przedni"
        case .traps: "Czworoboczny grzbietu"
        case .lats: "Najszerszy grzbietu, obły większy"
        case .rhomboids: "Równoległoboczny większy i mniejszy"
        case .rotatorCuff: "Podgrzebieniowy, obły mniejszy, nadgrzebieniowy"
        case .lowerBack: "Prostownik grzbietu"
        case .glutes: "Pośladkowy wielki i średni"
        case .hamstrings: "Dwugłowy uda, półścięgnisty, półbłoniasty"
        case .calves: "Brzuchaty łydki, płaszczkowaty"
        }
    }

    /// Muscles most programmes train directly. Only these are reported as undertrained.
    public var isMajor: Bool {
        switch self {
        case .chest, .sideDelts, .rearDelts, .biceps, .triceps, .abs, .quads, .lats, .glutes, .hamstrings, .calves: true
        default: false
        }
    }
}

public enum MuscleRole: String, Codable, CaseIterable, Sendable, Identifiable {
    case primary, secondary
    public var id: String { rawValue }
    public var title: String { self == .primary ? "Główny" : "Pomocniczy" }
}

/// How one exercise loads one muscle. `contribution` (0...1) scales the role weight,
/// so a muscle that only assists a little can count for less than another secondary muscle.
public struct MuscleInvolvement: Codable, Hashable, Sendable {
    public var muscle: MuscleGroup
    public var role: MuscleRole
    public var contribution: Double

    public init(_ muscle: MuscleGroup, _ role: MuscleRole, contribution: Double = 1) {
        self.muscle = muscle
        self.role = role
        self.contribution = min(max(contribution, 0), 1)
    }

    /// The chosen roles as a list. A muscle whose role didn't change keeps how strongly it works.
    public static func list(_ roles: [MuscleGroup: MuscleRole], keeping known: [MuscleInvolvement]) -> [MuscleInvolvement] {
        MuscleGroup.allCases.compactMap { muscle in
            roles[muscle].map { role in
                MuscleInvolvement(muscle, role, contribution: known.first { $0.muscle == muscle && $0.role == role }?.contribution ?? 1)
            }
        }
    }

    /// A short text for the database, such as "chest:primary:1,triceps:secondary:0.5".
    public static func encode(_ list: [MuscleInvolvement]) -> String {
        list.map { "\($0.muscle.rawValue):\($0.role.rawValue):\($0.contribution)" }.joined(separator: ",")
    }
    /// Unknown muscles or roles are left out.
    public static func decode(_ text: String) -> [MuscleInvolvement] {
        text.split(separator: ",").compactMap { part in
            let fields = part.split(separator: ":").map(String.init)
            guard fields.count == 3, let muscle = MuscleGroup(rawValue: fields[0]), let role = MuscleRole(rawValue: fields[1]), let share = Double(fields[2]) else { return nil }
            return MuscleInvolvement(muscle, role, contribution: share)
        }
    }
}
