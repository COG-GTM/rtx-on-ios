import RTXOnCore
import SwiftUI
import UniformTypeIdentifiers

/// Graphical, spoiler-free share card: the same cells `ShareCard.text` encodes
/// as emoji, drawn with Theme colours. Player-placed optics are never drawn.
struct ShareCardView: View {
    let level: Level
    let placements: [GridPoint: Piece]
    let trace: TraceResult

    static let cellSize: CGFloat = 36
    static let padding: CGFloat = 24

    private var pieces: String {
        "\(placements.count) piece\(placements.count == 1 ? "" : "s")"
    }

    private var bounces: String {
        "\(trace.bounces) bounce\(trace.bounces == 1 ? "" : "s")"
    }

    var body: some View {
        let cell = Self.cellSize
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(text: "RTX ON")
                    Text(level.displayName)
                        .font(Theme.display(26))
                        .foregroundStyle(Theme.textPrimary)
                    if level.chapter != .daily {
                        Text(level.title)
                            .font(Theme.mono(13))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
                Spacer(minLength: 16)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(Theme.green)
            }

            Canvas { ctx, _ in
                drawGrid(ctx, cell: cell)
            }
            .frame(width: cell * CGFloat(level.width), height: cell * CGFloat(level.height))
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.stroke, lineWidth: 1))

            Text("\(pieces) (par \(level.par)) · \(bounces)")
                .font(Theme.mono(13))
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(Self.padding)
        .background(Theme.background)
    }

    // MARK: Drawing

    private func rect(_ p: GridPoint, cell: CGFloat, inset: CGFloat = 0) -> CGRect {
        CGRect(x: CGFloat(p.x) * cell, y: CGFloat(p.y) * cell, width: cell, height: cell).insetBy(dx: inset, dy: inset)
    }

    private func drawGrid(_ ctx: GraphicsContext, cell: CGFloat) {
        for y in 0..<level.height {
            for x in 0..<level.width {
                let p = GridPoint(x, y)
                let r = rect(p, cell: cell, inset: 2)
                let tile = Path(roundedRect: r, cornerRadius: 5)
                ctx.fill(tile, with: .color(Color(white: 0.095)))
                if let beam = ShareCard.beamColor(at: p, trace: trace) {
                    let color = Theme.color(for: beam)
                    ctx.fill(tile, with: .color(color.opacity(0.28)))
                    ctx.fill(Path(roundedRect: r.insetBy(dx: cell * 0.3, dy: cell * 0.3), cornerRadius: 3),
                             with: .color(color))
                }
                if let piece = level.fixed[p] {
                    draw(piece, at: p, ctx: ctx, cell: cell)
                }
            }
        }
    }

    private func draw(_ piece: Piece, at p: GridPoint, ctx: GraphicsContext, cell: CGFloat) {
        let r = rect(p, cell: cell, inset: 2)
        switch piece {
        case .wall:
            ctx.fill(Path(roundedRect: r, cornerRadius: 5), with: .color(Color(white: 0.22)))
            ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 5), with: .color(Color(white: 0.3)), lineWidth: 1)
        case .emitter(let d, let c):
            let inner = r.insetBy(dx: cell * 0.14, dy: cell * 0.14)
            ctx.fill(Path(roundedRect: inner, cornerRadius: 5), with: .color(Color(white: 0.18)))
            ctx.stroke(Path(roundedRect: inner, cornerRadius: 5), with: .color(Theme.color(for: c)), lineWidth: 1.5)
            var tri = Path()
            let s = cell * 0.18
            tri.move(to: CGPoint(x: -s * 0.8, y: -s))
            tri.addLine(to: CGPoint(x: s, y: 0))
            tri.addLine(to: CGPoint(x: -s * 0.8, y: s))
            tri.closeSubpath()
            let transform = CGAffineTransform(translationX: r.midX, y: r.midY).rotated(by: d.rotationDegrees * .pi / 180)
            ctx.fill(tri.applying(transform), with: .color(Theme.color(for: c)))
        case .target(let want):
            let lit = trace.litTargets.contains(p)
            let mislit = trace.mislitTargets.contains(p)
            let color = Theme.color(for: want)
            let ring = Path(ellipseIn: r.insetBy(dx: cell * 0.22, dy: cell * 0.22))
            if lit { ctx.fill(ring, with: .color(color.opacity(0.35))) }
            ctx.stroke(ring, with: .color(mislit ? Theme.danger : color), lineWidth: lit ? 3 : 2)
            let dot = Path(ellipseIn: r.insetBy(dx: cell * 0.40, dy: cell * 0.40))
            ctx.fill(dot, with: .color(lit ? .white : (mislit ? Theme.danger : color.opacity(0.7))))
        case .mirror, .splitter, .filter:
            // Fixed optics are part of the level, not the solution, but the text
            // card hides them too; keep the two cards in lockstep.
            break
        }
    }
}

/// Rendered share payload: a PNG for image-aware destinations, falling back to
/// the emoji/text card everywhere else (Messages text fields, notes, terminals).
struct SolveShareItem: Transferable {
    let png: Data
    let text: String
    let title: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
            .suggestedFileName { "\($0.title).png" }
        ProxyRepresentation(exporting: \.text)
    }
}

@MainActor
enum ShareCardRenderer {
    /// Rasterizes the card at retina scale. Returns nil only if SwiftUI cannot
    /// produce a bitmap, in which case callers should share the text alone.
    static func png(level: Level, placements: [GridPoint: Piece], trace: TraceResult) -> Data? {
        let renderer = ImageRenderer(content: ShareCardView(level: level, placements: placements, trace: trace))
        renderer.scale = max(2, UIScreen.main.scale)
        renderer.isOpaque = true
        return renderer.uiImage?.pngData()
    }
}
