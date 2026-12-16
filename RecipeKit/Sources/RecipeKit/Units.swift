import Foundation

/// The kinds of measurement the parser knows.
public enum IngredientUnit: String, Codable, CaseIterable, Hashable, Sendable {
    // Weight
    case gram, kilogram, ounce, pound
    // Volume
    case milliliter, liter, teaspoon, tablespoon, cup, fluidOunce
    // Counts and loose amounts
    case pinch, clove, can, slice, handful, piece, bunch, dash

    /// What kind of quantity this is.
    public enum Dimension: Sendable { case weight, volume, count }

    public var dimension: Dimension {
        switch self {
        case .gram, .kilogram, .ounce, .pound: return .weight
        case .milliliter, .liter, .teaspoon, .tablespoon, .cup, .fluidOunce: return .volume
        default: return .count
        }
    }

    /// Short label for amounts, e.g. "g", "tbsp", "cup".
    public func label(plural: Bool) -> String {
        switch self {
        case .gram: return "g"
        case .kilogram: return "kg"
        case .ounce: return "oz"
        case .pound: return "lb"
        case .milliliter: return "ml"
        case .liter: return "l"
        case .teaspoon: return "tsp"
        case .tablespoon: return "tbsp"
        case .cup: return plural ? "cups" : "cup"
        case .fluidOunce: return "fl oz"
        case .pinch: return plural ? "pinches" : "pinch"
        case .clove: return plural ? "cloves" : "clove"
        case .can: return plural ? "cans" : "can"
        case .slice: return plural ? "slices" : "slice"
        case .handful: return plural ? "handfuls" : "handful"
        case .piece: return plural ? "pieces" : "piece"
        case .bunch: return plural ? "bunches" : "bunch"
        case .dash: return plural ? "dashes" : "dash"
        }
    }

    /// Short units are glued to the number ("200g"); word units get a space ("2 cups").
    var isCompact: Bool {
        switch self {
        case .gram, .kilogram, .milliliter, .liter: return true
        default: return false
        }
    }

    /// Words that mean this unit, in English and Dutch. All lowercase.
    static let words: [String: IngredientUnit] = {
        var map: [String: IngredientUnit] = [:]
        func add(_ unit: IngredientUnit, _ list: [String]) { for w in list { map[w] = unit } }
        add(.gram, ["g", "gr", "gram", "grams", "gramme", "grammes"])
        add(.kilogram, ["kg", "kilo", "kilos", "kilogram", "kilograms"])
        add(.ounce, ["oz", "ounce", "ounces"])
        add(.pound, ["lb", "lbs", "pound", "pounds"])
        add(.milliliter, ["ml", "milliliter", "milliliters", "millilitre", "millilitres", "mL"])
        add(.liter, ["l", "liter", "liters", "litre", "litres"])
        add(.teaspoon, ["tsp", "tsps", "teaspoon", "teaspoons", "tl", "theelepel", "theelepels", "theel"])
        add(.tablespoon, ["tbsp", "tbsps", "tbs", "tablespoon", "tablespoons", "el", "eetlepel", "eetlepels", "eetl"])
        add(.cup, ["cup", "cups", "c", "kop", "kopje", "kopjes"])
        add(.fluidOunce, ["floz", "fl.oz", "fl oz"])
        add(.pinch, ["pinch", "pinches", "snufje", "snuf"])
        add(.clove, ["clove", "cloves", "teen", "teentje", "teentjes", "tenen"])
        add(.can, ["can", "cans", "tin", "tins", "blik", "blikje", "blikken"])
        add(.slice, ["slice", "slices", "plak", "plakje", "plakjes", "plakken"])
        add(.handful, ["handful", "handfuls", "handje", "handvol"])
        add(.piece, ["piece", "pieces", "stuk", "stuks"])
        add(.bunch, ["bunch", "bunches", "bos", "bosje"])
        add(.dash, ["dash", "dashes", "scheutje", "scheut"])
        return map
    }()
}

/// Which units to show amounts in.
public enum UnitSystem: String, Codable, CaseIterable, Hashable, Sendable {
    /// As the recipe was written.
    case original
    /// Grams and milliliters.
    case metric
    /// Cups, ounces and pounds.
    case us

    public var title: String {
        switch self {
        case .original: return "Original"
        case .metric: return "Metric"
        case .us: return "US"
        }
    }
}

/// Converts amounts between metric and US units.
public enum UnitConverter {
    static let mlPerCup = 240.0
    static let mlPerTablespoon = 15.0
    static let mlPerTeaspoon = 5.0
    static let mlPerFluidOunce = 29.5735
    static let gramsPerOunce = 28.3495
    static let gramsPerPound = 453.592

    /// The amount and unit in the chosen system. Count units (cloves, cans) never change.
    public static func convert(_ quantity: Double, _ unit: IngredientUnit, to system: UnitSystem) -> (Double, IngredientUnit) {
        switch system {
        case .original:
            return (quantity, unit)
        case .metric:
            switch unit {
            case .ounce: return grams(quantity * gramsPerOunce)
            case .pound: return grams(quantity * gramsPerPound)
            case .cup: return milliliters(quantity * mlPerCup)
            case .fluidOunce: return milliliters(quantity * mlPerFluidOunce)
            // Spoons are used everywhere; keep them.
            default: return (quantity, unit)
            }
        case .us:
            switch unit {
            case .gram, .kilogram:
                let grams = unit == .kilogram ? quantity * 1000 : quantity
                if grams >= gramsPerPound { return (roundTo(grams / gramsPerPound, step: 0.25), .pound) }
                return (roundTo(grams / gramsPerOunce, step: grams < 60 ? 0.25 : 0.5), .ounce)
            case .milliliter, .liter:
                let ml = unit == .liter ? quantity * 1000 : quantity
                if ml < 15 { return (roundTo(ml / mlPerTeaspoon, step: 0.25), .teaspoon) }
                if ml < 60 { return (roundTo(ml / mlPerTablespoon, step: 0.5), .tablespoon) }
                return (roundTo(ml / mlPerCup, step: 0.25), .cup)
            default:
                return (quantity, unit)
            }
        }
    }

    /// Grams, switching to kilograms from 1000 g.
    static func grams(_ value: Double) -> (Double, IngredientUnit) {
        if value >= 1000 { return (roundTo(value / 1000, step: 0.05), .kilogram) }
        return (roundTo(value, step: value < 20 ? 1 : 5), .gram)
    }

    /// Milliliters, switching to liters from 1000 ml.
    static func milliliters(_ value: Double) -> (Double, IngredientUnit) {
        if value >= 1000 { return (roundTo(value / 1000, step: 0.05), .liter) }
        return (roundTo(value, step: value < 20 ? 1 : 5), .milliliter)
    }

    static func roundTo(_ value: Double, step: Double) -> Double {
        let rounded = (value / step).rounded() * step
        return rounded == 0 ? step : rounded
    }

    /// Rewrites oven temperatures in a step, e.g. "180°C" to "355°F" for the US system and the other way for metric.
    public static func convertTemperatures(in text: String, to system: UnitSystem) -> String {
        guard system != .original else { return text }
        let pattern = system == .us ? #"(\d{2,3})\s*°\s*C\b"# : #"(\d{2,3})\s*°\s*F\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return text }
        let ns = text as NSString
        var result = text
        for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
            guard let value = Double(ns.substring(with: match.range(at: 1))) else { continue }
            let converted = system == .us ? value * 9 / 5 + 32 : (value - 32) * 5 / 9
            let rounded = Int((converted / 5).rounded() * 5)
            let replacement = "\(rounded)°" + (system == .us ? "F" : "C")
            if let range = Range(match.range, in: result) { result.replaceSubrange(range, with: replacement) }
        }
        return result
    }
}

/// Turns numbers into kitchen-friendly text: 1.5 → "1½", 0.333 → "⅓", 250 → "250".
public enum AmountFormatter {
    static let fractions: [(Double, String)] = [
        (0.125, "⅛"), (0.25, "¼"), (1.0 / 3.0, "⅓"), (0.5, "½"), (2.0 / 3.0, "⅔"), (0.75, "¾")
    ]

    public static func string(_ value: Double) -> String {
        guard value.isFinite, value > 0 else { return "0" }
        // Big amounts: whole numbers, or one decimal for small kilos and liters.
        if value >= 10 { return String(Int(value.rounded())) }
        let whole = floor(value)
        let rest = value - whole
        if rest < 0.06 { return String(Int(whole)) }
        if rest > 0.94 { return String(Int(whole) + 1) }
        if let match = fractions.first(where: { abs($0.0 - rest) < 0.045 }) {
            return whole == 0 ? match.1 : "\(Int(whole))\(match.1)"
        }
        // Anything else: one decimal, without a trailing zero.
        let text = String(format: "%.1f", value)
        return text.hasSuffix(".0") ? String(text.dropLast(2)) : text
    }
}

extension Ingredient {
    /// The amount part, e.g. "1½ cups", "200g", "2–3 cloves". Empty when there's no amount.
    public func amountText(multiplier: Double = 1, system: UnitSystem = .original) -> String {
        guard var low = quantity.map({ $0 * multiplier }) else { return "" }
        var high = quantityHigh.map { $0 * multiplier }
        var shownUnit = unit
        if let u = unit {
            let converted = UnitConverter.convert(low, u, to: system)
            if let h = high { high = UnitConverter.convert(h, u, to: system).0 }
            low = converted.0
            shownUnit = converted.1
        }
        var number = AmountFormatter.string(low)
        if let h = high, h > low { number += "–" + AmountFormatter.string(h) }
        guard let u = shownUnit else { return number }
        let plural = (high ?? low) > 1
        return u.isCompact ? number + u.label(plural: plural) : number + " " + u.label(plural: plural)
    }

    /// The two parts for showing: amount ("1½ cups", may be "") and name with its note ("flour, sifted").
    public func display(multiplier: Double = 1, system: UnitSystem = .original) -> (amount: String, name: String) {
        var text = name
        if let note, !note.isEmpty { text += ", " + note }
        return (amountText(multiplier: multiplier, system: system), text)
    }

    /// The whole line, e.g. "1½ cups flour, sifted".
    public func line(multiplier: Double = 1, system: UnitSystem = .original) -> String {
        let parts = display(multiplier: multiplier, system: system)
        return parts.amount.isEmpty ? parts.name : parts.amount + " " + parts.name
    }
}
