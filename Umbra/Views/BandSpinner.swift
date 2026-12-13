import SwiftUI
import simd

/// The band as white dots, turning slowly.
/// The dots are fixed points on a 3D model of the band (design/band, BandCloud.bin),
/// so they move together as it turns. Which dots are hidden behind the band was
/// worked out ahead of time for every 3 degrees.
struct BandSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Seconds for one full turn.
    var secondsPerTurn: Double = 36

    var body: some View {
        if let cloud = BandCloud.shared {
            if reduceMotion || AppModel.isUITesting {
                Canvas { context, size in cloud.draw(in: &context, size: size, degrees: 0) }
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30)) { timeline in
                    Canvas { context, size in
                        let t = timeline.date.timeIntervalSinceReferenceDate
                        let degrees = (t / secondsPerTurn).truncatingRemainder(dividingBy: 1) * 360
                        cloud.draw(in: &context, size: size, degrees: degrees)
                    }
                }
            }
        } else {
            Image("BandArt").resizable().scaledToFit()
        }
    }
}

/// Point cloud of the band plus per-angle visibility, loaded from BandCloud.bin.
final class BandCloud: @unchecked Sendable {
    static let shared: BandCloud? = {
        guard let url = Bundle.main.url(forResource: "BandCloud", withExtension: "bin"),
              let data = try? Data(contentsOf: url) else { return nil }
        return BandCloud(data: data)
    }()

    let count: Int
    let frames: Int
    let positions: [SIMD3<Float>]
    let normals: [SIMD3<Float>]
    let isMetal: [Bool]
    let isEdge: [Bool]
    let visibility: [UInt8]
    let rowBytes: Int
    let azimuth, elevation, roll, fov, distance: Float
    let target: SIMD3<Float>
    let center: SIMD2<Float>
    let span: Float

    init?(data: Data) {
        var offset = 0
        func u32() -> UInt32 {
            defer { offset += 4 }
            return data.subdata(in: offset..<offset + 4).withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
        }
        func f32() -> Float {
            defer { offset += 4 }
            return data.subdata(in: offset..<offset + 4).withUnsafeBytes { $0.loadUnaligned(as: Float.self) }
        }
        guard data.count > 56, data.prefix(4) == Data("UBND".utf8) else { return nil }
        offset = 4
        count = Int(u32()); frames = Int(u32())
        azimuth = f32(); elevation = f32(); roll = f32(); fov = f32(); distance = f32()
        target = SIMD3(f32(), f32(), f32())
        center = SIMD2(f32(), f32()); span = f32()
        rowBytes = (count + 7) / 8
        let needed = offset + count * 24 + count + frames * rowBytes
        guard data.count >= needed else { return nil }

        var p = [SIMD3<Float>](); var n = [SIMD3<Float>]()
        p.reserveCapacity(count); n.reserveCapacity(count)
        data.withUnsafeBytes { raw in
            let floats = raw.baseAddress!.advanced(by: offset)
            for i in 0..<count {
                let base = floats.advanced(by: i * 24)
                let v = (0..<6).map { base.loadUnaligned(fromByteOffset: $0 * 4, as: Float.self) }
                p.append(SIMD3(v[0], v[1], v[2])); n.append(SIMD3(v[3], v[4], v[5]))
            }
        }
        offset += count * 24
        let flags = [UInt8](data.subdata(in: offset..<offset + count))
        offset += count
        positions = p; normals = n
        isMetal = flags.map { $0 & 3 == 1 }
        isEdge = flags.map { $0 & 4 != 0 }
        visibility = [UInt8](data.subdata(in: offset..<offset + frames * rowBytes))
    }

    func draw(in context: inout GraphicsContext, size: CGSize, degrees: Double) {
        let side = Float(min(size.width, size.height))
        let ox = Float(size.width) / 2, oy = Float(size.height) / 2
        let frame = Int((degrees / 360 * Double(frames)).rounded()) % frames

        // Camera turning around the band (same maths as design/band/vis.py).
        let az = (azimuth + Float(degrees)) * .pi / 180
        let el = elevation * .pi / 180, rl = roll * .pi / 180
        let eye = target + distance * SIMD3(cos(el) * sin(az), sin(el), cos(el) * cos(az))
        let f = simd_normalize(target - eye)
        var r = simd_normalize(simd_cross(f, SIMD3(0, 1, 0)))
        var u = simd_cross(r, f)
        (r, u) = (r * cos(rl) + u * sin(rl), u * cos(rl) - r * sin(rl))
        // Light stays fixed relative to the viewer: from above, slightly right.
        let light = simd_normalize(0.35 * r + 0.85 * u - 0.5 * f)

        let levels = 6
        var paths = Array(repeating: Path(), count: levels)
        let radius = CGFloat(max(0.45, side / 600 * 1.05))
        let row = frame * rowBytes

        for i in 0..<count where visibility[row + i >> 3] & (1 << UInt8(i & 7)) != 0 {
            let v = positions[i] - eye
            let dz = simd_dot(v, f)
            let sx = simd_dot(v, r) / dz / fov
            let sy = simd_dot(v, u) / dz / fov
            let x = (sx - center.x) / span * side + ox
            let y = -(sy - center.y) / span * side + oy

            let nrm = normals[i]
            let toEye = -simd_normalize(v)
            let lambert = max(0, simd_dot(nrm, light))
            let halfway = simd_normalize(light + toEye)
            let spec = pow(max(0, simd_dot(nrm, halfway)), 30)
            let rim = pow(1 - abs(simd_dot(nrm, toEye)), 4)
            var a = isMetal[i] ? 0.5 + 0.4 * lambert + 0.8 * spec : 0.22 + 0.72 * pow(lambert, 1.3)
            a += 0.5 * rim
            if isEdge[i] { a = max(a, 0.8) }
            let level = min(levels - 1, max(0, Int(a * Float(levels))))
            paths[level].addEllipse(in: CGRect(x: CGFloat(x) - radius, y: CGFloat(y) - radius, width: radius * 2, height: radius * 2))
        }
        for level in 0..<levels {
            let alpha = (Double(level) + 0.5) / Double(levels)
            context.fill(paths[level], with: .color(.white.opacity(0.15 + 0.85 * alpha)))
        }
    }
}
