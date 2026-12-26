import UIKit
import UmbraKit

/// Draws the health report on one A4 page: a table and three lines. Dark on white, so it prints well.
enum ReportPDF {
    private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin: CGFloat = 44

    static func make(_ report: HealthReport, days: [DaySummary], range: TrendRange, calendar: Calendar) -> Data {
        UIGraphicsPDFRenderer(bounds: page).pdfData { context in
            context.beginPage()
            var y = margin
            text("Umbra health report", at: CGPoint(x: margin, y: y), size: 22, weight: .bold)
            y += 32
            text(report.period, at: CGPoint(x: margin, y: y), size: 11, color: .darkGray)
            y += 30

            let columns: [CGFloat] = [margin, 230, 320, 440, 510]
            for (x, title) in zip(columns, ["", "Average", "Lowest – highest", "Change", "Days"]) {
                text(title, at: CGPoint(x: x, y: y), size: 9, color: .gray)
            }
            y += 18
            for line in report.lines {
                rule(y)
                let cells = [line.title, line.average, line.range, line.change ?? "–", "\(line.days)"]
                for (index, cell) in cells.enumerated() {
                    text(cell, at: CGPoint(x: columns[index], y: y + 6), size: 11, weight: index < 2 ? .semibold : .regular)
                }
                y += 26
            }
            rule(y)
            y += 12
            text(report.lines.isEmpty ? "No recorded days in this period yet." : "Training: \(report.training)", at: CGPoint(x: margin, y: y), size: 11)
            y += 34

            let charts: [(String, (DaySummary) -> Double?)] = [
                ("Resting heart rate (bpm)", { $0.restingHeartRate }), ("Heart rate variability (ms)", { $0.hrv }), ("Hours of sleep", { $0.sleepHours })
            ]
            for (title, value) in charts {
                let points = range.points(days, calendar: calendar, value: value)
                guard points.count > 1 else { continue }
                text(title + (range == .halfYear ? ", average per week" : ""), at: CGPoint(x: margin, y: y), size: 10, weight: .semibold)
                chart(points, in: CGRect(x: margin + 34, y: y + 20, width: page.width - 2 * margin - 34, height: 74))
                y += 112
            }

            text("Change = against the same number of days before. Measured by a wrist band and worked out by Umbra: estimates, not a diagnosis.",
                 at: CGPoint(x: margin, y: page.height - margin), size: 8, color: .gray)
        }
    }

    private static func text(_ string: String, at point: CGPoint, size: CGFloat, weight: UIFont.Weight = .regular, color: UIColor = .black) {
        (string as NSString).draw(at: point, withAttributes: [.font: UIFont.systemFont(ofSize: size, weight: weight), .foregroundColor: color])
    }

    private static func rule(_ y: CGFloat) {
        UIColor(white: 0.85, alpha: 1).setFill()
        UIRectFill(CGRect(x: margin, y: y, width: page.width - 2 * margin, height: 0.5))
    }

    private static func chart(_ points: [TrendRange.Point], in box: CGRect) {
        let values = points.map(\.value)
        guard let low = values.min(), let high = values.max(), let first = points.first?.date, let last = points.last?.date else { return }
        let span = max(high - low, 0.001), time = max(last.timeIntervalSince(first), 1)
        let path = UIBezierPath()
        for (index, point) in points.enumerated() {
            let spot = CGPoint(x: box.minX + box.width * point.date.timeIntervalSince(first) / time,
                               y: box.maxY - box.height * (point.value - low) / span)
            index == 0 ? path.move(to: spot) : path.addLine(to: spot)
        }
        UIColor(red: 0.1, green: 0.42, blue: 0.6, alpha: 1).setStroke()
        path.lineWidth = 1.5
        path.lineJoinStyle = .round
        path.stroke()
        text(String(format: "%.1f", high), at: CGPoint(x: margin, y: box.minY - 5), size: 8, color: .gray)
        text(String(format: "%.1f", low), at: CGPoint(x: margin, y: box.maxY - 6), size: 8, color: .gray)
    }
}
