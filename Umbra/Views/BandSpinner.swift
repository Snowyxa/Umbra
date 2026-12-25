import SwiftUI
import simd

/// The band as small dots (white, or the theme's text colour), turning slowly.
/// The dots are fixed points on a 3D model of the band (BandCloud.bin),
/// so they move together as it turns. Which dots are hidden behind the band was
/// worked out ahead of time for every 2 degrees.
struct BandSpinner: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    /// Another page lies over it: it stands still, because drawing thousands of dots for nobody costs battery.
    var isCovered = false
    /// Seconds for one full turn.
    var secondsPerTurn: Double = 36

    var body: some View {
        let color = Theme.dots
        if let cloud = BandCloud.shared {
            if reduceMotion || AppModel.isUITesting {
                Canvas { context, size in cloud.draw(in: &context, size: size, degrees: 0, color: color) }
            } else {
                TimelineView(.animation(minimumInterval: PowerSaver.interval(perSecond: 30), paused: isCovered || phase != .active)) { timeline in
                    Canvas { context, size in
                        let t = timeline.date.timeIntervalSinceReferenceDate
                        let degrees = (t / secondsPerTurn).truncatingRemainder(dividingBy: 1) * 360
                        cloud.draw(in: &context, size: size, degrees: degrees, color: color)
                    }
                }
            }
        } else {
            BandArtImage()
        }
    }
}

/// The still picture of the band: white dots, so they turn dark on a light page.
struct BandArtImage: View {
    var body: some View {
        if Theme.isLight {
            Image("BandArt").resizable().scaledToFit().colorInvert()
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

        let total = count
        let start = offset
        var p = [SIMD3<Float>](); var n = [SIMD3<Float>]()
        p.reserveCapacity(total); n.reserveCapacity(total)
        data.withUnsafeBytes { raw in
            let floats = raw.baseAddress!.advanced(by: start)
            for i in 0..<total {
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

    func draw(in context: inout GraphicsContext, size: CGSize, degrees: Double, color: Color) {
        let side = Float(min(size.width, size.height))
        let ox: Float = Float(size.width) / 2
        let oy: Float = Float(size.height) / 2
        // Blend the two nearest precomputed angles so dots fade in and out instead of popping.
        let position = degrees / 360 * Double(frames)
        let frameA = Int(position.rounded(.down)) % frames
        let frameB = (frameA + 1) % frames
        let blend = Float(position - position.rounded(.down))

        // Camera turning around the band.
        let az: Float = (azimuth + Float(degrees)) * Float.pi / 180
        let el: Float = elevation * Float.pi / 180
        let rl: Float = roll * Float.pi / 180
        let ce: Float = cos(el), se: Float = sin(el), ca: Float = cos(az), sa: Float = sin(az)
        let offset = SIMD3<Float>(ce * sa, se, ce * ca) * distance
        let eye: SIMD3<Float> = target + offset
        let f: SIMD3<Float> = simd_normalize(target - eye)
        let r0: SIMD3<Float> = simd_normalize(simd_cross(f, SIMD3<Float>(0, 1, 0)))
        let u0: SIMD3<Float> = simd_cross(r0, f)
        let cr: Float = cos(rl), sr: Float = sin(rl)
        let r: SIMD3<Float> = r0 * cr + u0 * sr
        let u: SIMD3<Float> = u0 * cr - r0 * sr
        // The band turns around its own middle (0, 0, 0), always in the middle of the view. The camera looks a bit
        // beside it, which made the band swing from side to side and off the screen.
        let middleX: Float = simd_dot(-eye, r) / simd_dot(-eye, f) / fov
        // Light stays fixed relative to the viewer: from above, slightly right.
        let lightRaw: SIMD3<Float> = r * 0.35 + u * 0.85 - f * 0.5
        let light = simd_normalize(lightRaw)

        let levels = 6
        var paths = Array(repeating: Path(), count: levels)
        let radius = CGFloat(max(0.45, side / 600 * 1.05))
        let rowA = frameA * rowBytes
        let rowB = frameB * rowBytes

        for i in 0..<count {
            let bit = UInt8(1) << UInt8(i & 7)
            let inA = visibility[rowA + (i >> 3)] & bit != 0
            let inB = visibility[rowB + (i >> 3)] & bit != 0
            if !inA && !inB { continue }
            let presence: Float = inA && inB ? 1 : (inA ? 1 - blend : blend)
            let v: SIMD3<Float> = positions[i] - eye
            let dz: Float = simd_dot(v, f)
            let sx: Float = simd_dot(v, r) / dz / fov
            let sy: Float = simd_dot(v, u) / dz / fov
            let x: Float = (sx - middleX) / span * side + ox
            let y: Float = (center.y - sy) / span * side + oy

            let nrm: SIMD3<Float> = normals[i]
            let toEye: SIMD3<Float> = -simd_normalize(v)
            let lambert: Float = max(0, simd_dot(nrm, light))
            let halfway: SIMD3<Float> = simd_normalize(light + toEye)
            let spec: Float = pow(max(0, simd_dot(nrm, halfway)), 30)
            let facing: Float = abs(simd_dot(nrm, toEye))
            let rim: Float = pow(1 - facing, 4)
            var a: Float
            if isMetal[i] {
                a = 0.5 + 0.4 * lambert + 0.8 * spec
            } else {
                a = 0.22 + 0.72 * pow(lambert, 1.3)
            }
            a += 0.5 * rim
            if isEdge[i] { a = max(a, 0.8) }
            a *= presence
            if a < 0.04 { continue }
            let level = min(levels - 1, max(0, Int(a * Float(levels))))
            paths[level].addEllipse(in: CGRect(x: CGFloat(x) - radius, y: CGFloat(y) - radius, width: radius * 2, height: radius * 2))
        }
        for level in 0..<levels {
            let alpha = (Double(level) + 0.5) / Double(levels)
            context.fill(paths[level], with: .color(color.opacity(0.15 + 0.85 * alpha)))
        }
    }
}
