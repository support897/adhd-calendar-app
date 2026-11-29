import SwiftUI

struct PaceTaskCategory: Identifiable, Hashable {
    let id: String
    let label: String
    let colorHex: String
    let words: [String]

    var color: Color {
        switch id {
        case "health": return PaceColor.categoryHealth
        case "family": return PaceColor.categoryFamily
        case "work": return PaceColor.categoryWork
        case "home": return PaceColor.categoryHome
        case "money": return PaceColor.categoryMoney
        case "errands": return PaceColor.categoryErrands
        case "rest": return PaceColor.categoryRest
        default: return PaceColor.categoryDefault
        }
    }
}

enum CategoryKit {
    static let categories: [PaceTaskCategory] = [
        PaceTaskCategory(id: "health", label: "Health", colorHex: "#E86F6F",
                         words: ["doctor", "dentist", "medicine", "tablet", "gym", "walk", "run", "yoga", "therapist", "physio", "vet", "appointment", "exercise", "swim", "stretch"]),
        PaceTaskCategory(id: "family", label: "Family", colorHex: "#F2A04B",
                         words: ["family", "mum", "mom", "dad", "kids", "kid", "birthday", "school", "pick up", "pickup", "son", "daughter", "grandma", "grandpa", "baby", "parent", "sister", "brother"]),
        PaceTaskCategory(id: "work", label: "Work", colorHex: "#5B6BD5",
                         words: ["work", "meeting", "email", "report", "client", "boss", "presentation", "spreadsheet", "office", "deadline", "project", "interview", "shift"]),
        PaceTaskCategory(id: "home", label: "Home", colorHex: "#35704E",
                         words: ["clean", "tidy", "wash", "laundry", "kitchen", "bedroom", "bins", "garden", "cook", "dishes", "vacuum", "mop", "repair"]),
        PaceTaskCategory(id: "money", label: "Money", colorHex: "#C9920E",
                         words: ["pay", "bill", "invoice", "bank", "tax", "rent", "budget", "quote", "price", "refund", "insurance", "savings", "loan", "salary", "mortgage"]),
        PaceTaskCategory(id: "errands", label: "Errands", colorHex: "#20A39E",
                         words: ["shop", "groceries", "buy", "post office", "pharmacy", "petrol", "fuel", "drop off", "collect", "return the"]),
        PaceTaskCategory(id: "rest", label: "Rest", colorHex: "#8E7CC3",
                         words: ["rest", "nap", "read", "bath", "breathe", "meditate", "break", "sit outside", "relax"]),
        PaceTaskCategory(id: "general", label: "General", colorHex: "#7A8699", words: [])
    ]

    static func normalizedID(_ id: String?) -> String {
        guard let value = id?.lowercased() else { return "general" }
        switch value {
        case "school", "people", "pets": return "family"
        case "travel", "creative", "other": return "general"
        default:
            return categories.contains(where: { $0.id == value }) ? value : "general"
        }
    }

    static func category(_ id: String?) -> PaceTaskCategory {
        let normalized = normalizedID(id)
        return categories.first(where: { $0.id == normalized }) ?? categories[categories.count - 1]
    }

    static func categoryFor(_ title: String) -> (id: String, color: String) {
        let text = " \(title.lowercased()) "
        for item in categories.dropLast() where item.words.contains(where: { text.contains($0) }) {
            return (item.id, item.colorHex)
        }
        let fallback = category(nil)
        return (fallback.id, fallback.colorHex)
    }

    static func color(for hex: String?, categoryID: String?) -> Color {
        if categoryID != nil { return category(categoryID).color }
        if let hex, hex.hasPrefix("#"), hex.count == 7,
           let value = UInt32(hex.dropFirst(), radix: 16) {
            return Color(hex: value)
        }
        return category(nil).color
    }
}
