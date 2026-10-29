import UIKit
import PDFKit

@MainActor enum ReportRenderer {
    static let page = CGRect(x: 0, y: 0, width: 612, height: 792)
    private static let ink = UIColor(red: 0.031, green: 0.173, blue: 0.251, alpha: 1)
    private static let muted = UIColor(white: 0.39, alpha: 1)
    private static let forest = UIColor(red: 0.027, green: 0.294, blue: 0.424, alpha: 1)
    private static let blue = UIColor(red: 0.30, green: 0.53, blue: 0.66, alpha: 1)
    private static let orange = UIColor(red: 0.027, green: 0.294, blue: 0.424, alpha: 1)
    static func number(_ value: Double) -> String {
        if value > 0 && value < 0.1 { return "<0.1" }
        let f = NumberFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.numberStyle = .decimal; f.maximumFractionDigits = 1
        return f.string(from: NSNumber(value: value)) ?? "-"
    }
    static func axisNumber(_ value: Double) -> String {
        if value >= 1_000_000 { return number(value / 1_000_000) + "M" }
        if value >= 1000 { return number(value / 1000) + "k" }
        return number(value)
    }
    static func date(_ date: Date, timezone: String, time: Bool = false, short: Bool = false) -> String {
        let formatter = DateFormatter(); formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.timeZone = TimeZone(identifier: timezone)
        formatter.dateFormat = time ? "MMM d, yyyy h:mm a" : short ? "M/d" : "MMM d, yyyy"
        return formatter.string(from: date)
    }
    static func render(_ report: ReportSnapshot, images: [UUID: UIImage] = [:]) throws -> Data {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: "Care summary", kCGPDFContextCreator as String: "StomaSphere", kCGPDFContextAuthor as String: ""]
        let data = UIGraphicsPDFRenderer(bounds: page, format: format).pdfData { renderer in
            renderer.beginPage(); let c = renderer.cgContext
            UIColor.white.setFill(); c.fill(page)
            @MainActor func text(_ value: String, _ rect: CGRect, size: CGFloat = 9.5, bold: Bool = false, color: UIColor? = nil, wrap: Bool = false) {
                let paragraph = NSMutableParagraphStyle(); paragraph.lineBreakMode = wrap ? .byWordWrapping : .byTruncatingTail
                let foreground: UIColor
                if let color { foreground = color } else { foreground = ink }
                let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: size, weight: bold ? .semibold : .regular), .foregroundColor: foreground, .paragraphStyle: paragraph]
                c.saveGState(); c.clip(to: rect)
                (ReportContent.clean(value, limit: 1000) as NSString).draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: attributes, context: nil)
                c.restoreGState()
            }
            func line(_ y: CGFloat) { c.setStrokeColor(UIColor(white: 0.87, alpha: 1).cgColor); c.setLineWidth(0.5); c.move(to: CGPoint(x: 32, y: y)); c.addLine(to: CGPoint(x: 580, y: y)); c.strokePath() }
            text("StomaSphere | Care summary", CGRect(x: 32, y: 26, width: 548, height: 28), size: 21, bold: true, color: forest)
            text("\(date(report.start, timezone: report.timezone)) - \(date(report.ending, timezone: report.timezone)) | \(report.days.count) calendar days", CGRect(x: 32, y: 58, width: 548, height: 18), size: 11.5, bold: true)
            text(report.nickname.map { "Nickname: " + $0 } ?? "Nickname not included", CGRect(x: 32, y: 80, width: 288, height: 14))
            text("\(report.ostomy) | \(report.system)", CGRect(x: 322, y: 80, width: 258, height: 14), size: 9.5)
            text("Generated \(date(report.generated, timezone: report.timezone, time: true)) | \(report.timezone)", CGRect(x: 32, y: 98, width: 548, height: 12), size: 8.5, color: muted)
            text(report.sampleRecords > 0 ? "INCLUDES FICTIONAL SAMPLE DATA" : "No fictional samples included", CGRect(x: 32, y: 115, width: 548, height: 13), size: 9, bold: report.sampleRecords > 0, color: report.sampleRecords > 0 ? orange : muted)
            let metrics = [("FLUID INTAKE", report.days.allSatisfy { $0.fluidEntries == 0 } ? "No entries" : number(report.fluids) + " mL"), ("OSTOMY OUTPUT", report.days.allSatisfy { $0.outputEntries == 0 } ? "No entries" : number(report.output) + " mL"), ("FOOD LOGGING", "\(report.foods) entries")]
            for (index, metric) in metrics.enumerated() {
                let x = 32 + CGFloat(index) * 186
                UIColor(white: 0.95, alpha: 1).setFill(); UIBezierPath(roundedRect: CGRect(x: x, y: 137, width: 176, height: 47), cornerRadius: 7).fill()
                text(metric.0, CGRect(x: x + 10, y: 144, width: 156, height: 12), size: 8, bold: true, color: muted)
                text(metric.1, CGRect(x: x + 10, y: 160, width: 156, height: 20), size: 15, bold: true)
            }
            text("Emptyings: \(report.days.reduce(0) { $0 + $1.emptyings }) logged | \(report.days.reduce(0) { $0 + $1.unknownFrequency }) entries have unknown frequency", CGRect(x: 32, y: 187, width: 548, height: 10), size: 7.5, color: muted)
            text("Daily logged intake and output", CGRect(x: 32, y: 199, width: 320, height: 16), size: 11, bold: true)
            blue.setFill(); c.fill(CGRect(x: 32, y: 221, width: 7, height: 7)); text("Fluid intake", CGRect(x: 43, y: 218, width: 90, height: 12), size: 8.5)
            orange.setFill(); c.fill(CGRect(x: 133, y: 221, width: 7, height: 7)); text("Output", CGRect(x: 144, y: 218, width: 80, height: 12), size: 8.5)
            text("mL logged | same scale", CGRect(x: 405, y: 218, width: 175, height: 12), size: 8.5, color: muted)
            let chart = CGRect(x: 64, y: 236, width: 516, height: 83)
            let maximum = max(1, report.days.flatMap { [$0.fluids, $0.output] }.max() ?? 0)
            for fraction in [0.0, 0.5, 1.0] {
                let y = chart.maxY - chart.height * fraction
                c.setStrokeColor(UIColor(white: 0.88, alpha: 1).cgColor); c.setLineWidth(0.4); c.move(to: CGPoint(x: chart.minX, y: y)); c.addLine(to: CGPoint(x: chart.maxX, y: y)); c.strokePath()
                text(axisNumber(maximum * fraction), CGRect(x: 32, y: y - 5, width: 29, height: 11), size: 7.5, color: muted)
            }
            let step = chart.width / CGFloat(report.days.count), width = min(12, step * 0.28)
            for (index, day) in report.days.enumerated() {
                let center = chart.minX + step * (CGFloat(index) + 0.5)
                for (amount, count, offset, color): (Double, Int, CGFloat, UIColor) in [(day.fluids, day.fluidEntries, -width - 1, blue), (day.output, day.outputEntries, 1, orange)] where count > 0 {
                    let height = max(amount > 0 ? 1 : 0, CGFloat(amount / maximum) * chart.height)
                    color.setFill(); c.fill(CGRect(x: center + offset, y: chart.maxY - height, width: width, height: height))
                    if amount == 0 { text("0", CGRect(x: center + offset, y: chart.maxY - 11, width: width + 2, height: 11), size: 7.5, color: color) }
                }
                text(date(day.date, timezone: report.timezone, short: true), CGRect(x: center - step / 2, y: 325, width: step, height: 11), size: 7.5)
                text("F\(day.foods)", CGRect(x: center - step / 2, y: 338, width: step, height: 11), size: 7.5, color: muted)
            }
            text("Gaps = no entries; 0 = a recorded zero. F = food-entry count. Logs may be incomplete; these are not goals or a fluid balance.", CGRect(x: 32, y: 353, width: 548, height: 22), size: 8.5, color: muted, wrap: true)
            text("Frequent food names (entry counts): " + report.foodSummary, CGRect(x: 32, y: 379, width: 548, height: 26), size: 9, wrap: true)
            line(411)
            text("Logged concern flags", CGRect(x: 32, y: 420, width: 548, height: 15), size: 11, bold: true)
            text(report.flaggedEntries == 0 ? "No rule flags in included logs. This does not establish health." : "Output entries flagged: \(report.flaggedEntries) | with urgent flags: \(report.urgentEntries). One entry may have several flags.", CGRect(x: 32, y: 440, width: 548, height: 14), size: 9, color: muted)
            for (index, flag) in report.flags.enumerated() {
                let x = 32 + CGFloat(index % 3) * 186, y = 461 + CGFloat(index / 3) * 15
                text("\(flag.urgent ? "URGENT: " : "")\(flag.title): \(flag.count)", CGRect(x: x, y: y, width: 179, height: 14), size: 8.5, bold: flag.urgent, color: flag.urgent ? orange : ink)
            }
            line(510)
            text("Appliance changes in period", CGRect(x: 32, y: 520, width: 262, height: 16), size: 11, bold: true)
            text("Current supplies", CGRect(x: 318, y: 520, width: 262, height: 16), size: 11, bold: true)
            if report.changes.isEmpty { text("No changes logged in this period.", CGRect(x: 32, y: 542, width: 262, height: 14)) }
            for (index, change) in report.changes.enumerated() { text("\(change.label): \(change.count) | last \(date(change.latest, timezone: report.timezone, short: true))", CGRect(x: 32, y: 542 + CGFloat(index) * 15, width: 269, height: 14), size: 8.5) }
            for (index, stock) in report.stocks.enumerated() {
                let status: String
                if let count = stock.count { status = count < 0 ? "Check count" : "\(count) remaining" + (stock.threshold.map { count <= $0 ? " - LOW" : "" } ?? "") } else { status = "Not counted" }
                text("\(stock.label): \(status)", CGRect(x: 318, y: 542 + CGFloat(index) * 17, width: 262, height: 15), size: 9, bold: true)
            }
            text("Stock uses included counts/changes as of generation, not the period end.", CGRect(x: 318, y: 583, width: 262, height: 27), size: 8.5, color: muted, wrap: true)
            line(617)
            text("Photo timeline | full images fitted, not analyzed", CGRect(x: 32, y: 627, width: 548, height: 16), size: 11, bold: true)
            if !report.includesPhotos { text("Photos excluded by choice. Turn on photo thumbnails before previewing if you want to share them.", CGRect(x: 32, y: 657, width: 548, height: 30), color: muted, wrap: true) }
            else {
                for (groupIndex, group) in report.photos.enumerated() {
                    let x = 32 + CGFloat(groupIndex) * 286
                    text("\(group.kind.shortTitle): \(group.selected.count) of \(group.total) (first / latest)", CGRect(x: x, y: 649, width: 262, height: 12), size: 8.5, bold: true)
                    if group.selected.isEmpty { text("No photos logged in this period.", CGRect(x: x, y: 678, width: 262, height: 22), size: 9, color: muted) }
                    for (index, photo) in group.selected.enumerated() {
                        let box = CGRect(x: x + CGFloat(index) * 130, y: 667, width: 120, height: 53)
                        UIColor(white: 0.94, alpha: 1).setFill(); c.fill(box)
                        if let image = images[photo.id], image.size.width > 0, image.size.height > 0 {
                            let scale = min(box.width / image.size.width, box.height / image.size.height)
                            let rect = CGRect(x: box.midX - image.size.width * scale / 2, y: box.midY - image.size.height * scale / 2, width: image.size.width * scale, height: image.size.height * scale)
                            image.draw(in: rect)
                        } else { text("Photo unavailable", CGRect(x: box.minX + 5, y: box.midY - 6, width: 110, height: 13), size: 8.5, color: muted) }
                        text(date(photo.at, timezone: report.timezone) + (photo.sample ? " DEMO" : ""), CGRect(x: box.minX, y: 724, width: 120, height: 11), size: 8)
                    }
                }
            }
            line(738)
            text(ReportContent.disclaimer, CGRect(x: 32, y: 744, width: 548, height: 23), size: 8.5, color: muted, wrap: true)
            text("Flags: existing app rules, needs clinician review. No AI results included.", CGRect(x: 32, y: 769, width: 515, height: 10), size: 7.5, color: muted)
            text("1 / 1", CGRect(x: 550, y: 769, width: 30, height: 10), size: 7.5, color: muted)
        }
        guard data.count <= ReportContent.maxPDFBytes, let pdf = PDFDocument(data: data), pdf.pageCount == 1 else { throw ReportError.invalidPDF }
        return data
    }
}
