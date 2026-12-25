import ImageIO
import PhotosUI
import SwiftUI
import UIKit

/// Your profile picture, kept on the phone. Still pictures are saved as PNG so a see-through
/// background stays see-through; animated GIFs are kept as the original file and play.
@Observable
@MainActor
final class ProfilePhotoStore {
    private(set) var image: UIImage?
    /// True when the picture has see-through parts: then it's shown without a disc or rim.
    private(set) var isTransparent = false

    private static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    }
    private static var stillFile: URL { folder.appendingPathComponent("profile-photo.png") }
    private static var animatedFile: URL { folder.appendingPathComponent("profile-photo.gif") }
    private static var oldFile: URL { folder.appendingPathComponent("profile-photo.jpg") }

    static let side: CGFloat = 360
    static let animatedSide: CGFloat = 240
    static let maximumFrames = 150

    init() {
        for file in [Self.animatedFile, Self.stillFile, Self.oldFile] {
            if let data = try? Data(contentsOf: file), let decoded = Self.decode(data) {
                image = decoded.image
                isTransparent = decoded.isTransparent
                break
            }
        }
    }

    /// Crops the middle square and saves it. Returns false when it isn't a picture.
    @discardableResult
    func set(_ data: Data) -> Bool {
        guard let decoded = Self.decode(data) else { return false }
        try? FileManager.default.createDirectory(at: Self.folder, withIntermediateDirectories: true)
        removeFiles()
        if decoded.image.images != nil {
            try? data.write(to: Self.animatedFile, options: .atomic)
        } else if let png = decoded.image.pngData() {
            try? png.write(to: Self.stillFile, options: .atomic)
        }
        image = decoded.image
        isTransparent = decoded.isTransparent
        return true
    }

    func reset() {
        removeFiles()
        image = nil
        isTransparent = false
    }

    private func removeFiles() {
        for file in [Self.animatedFile, Self.stillFile, Self.oldFile] { try? FileManager.default.removeItem(at: file) }
    }

    /// Any picture file, still or animated, as a square image.
    static func decode(_ data: Data) -> (image: UIImage, isTransparent: Bool)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 0, let first = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        let transparent = hasAlpha(first)
        guard count > 1 else {
            guard let square = squared(UIImage(cgImage: first), side: side) else { return nil }
            return (square, transparent)
        }
        var frames: [UIImage] = []
        var duration = 0.0
        let step = max(1, count / maximumFrames)
        for index in stride(from: 0, to: count, by: step) {
            guard let frame = CGImageSourceCreateImageAtIndex(source, index, nil),
                  let square = squared(UIImage(cgImage: frame), side: animatedSide) else { continue }
            frames.append(square)
            duration += frameDelay(source, index) * Double(step)
        }
        guard !frames.isEmpty, let animated = UIImage.animatedImage(with: frames, duration: max(0.1, duration)) else { return nil }
        return (animated, transparent)
    }

    private static func hasAlpha(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return false
        default: return true
        }
    }

    /// GIF frame delay; browsers treat very small delays as 0.1 s, so do we.
    private static func frameDelay(_ source: CGImageSource, _ index: Int) -> Double {
        let properties = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
        let gif = properties?[kCGImagePropertyGIFDictionary] as? [CFString: Any]
        let delay = (gif?[kCGImagePropertyGIFUnclampedDelayTime] as? Double) ?? (gif?[kCGImagePropertyGIFDelayTime] as? Double) ?? 0.1
        return delay < 0.011 ? 0.1 : delay
    }

    private static func squared(_ image: UIImage, side: CGFloat) -> UIImage? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = side / min(size.width, size.height)
        let drawn = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false   // keep see-through parts see-through
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2, width: drawn.width, height: drawn.height))
        }
    }
}

/// Plays an animated picture (SwiftUI's Image shows only the first frame).
private struct AnimatedPicture: UIViewRepresentable {
    let image: UIImage
    var fill: Bool

    func makeUIView(context: Context) -> UIImageView {
        let view = UIImageView()
        view.backgroundColor = .clear
        view.clipsToBounds = true
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        return view
    }

    func updateUIView(_ view: UIImageView, context: Context) {
        view.contentMode = fill ? .scaleAspectFill : .scaleAspectFit
        if view.image !== image { view.image = image }
    }
}

/// The round profile picture. Default: your first initial on a quiet dark disc whose rim catches
/// a little light from the top, like the blade in the logo. No bright ring.
struct ProfileAvatar: View {
    @Environment(AppModel.self) private var model
    let initials: String
    var size: CGFloat = 34

    var body: some View {
        if let image = model.profilePhoto.image, model.profilePhoto.isTransparent {
            // See-through picture: no disc, no rim, nothing cut off. It just sits on the page.
            picture(image, fill: false)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            ZStack {
                if let image = model.profilePhoto.image {
                    picture(image, fill: true)
                } else {
                    LinearGradient(colors: [Theme.cardRaised, Theme.ink], startPoint: .top, endPoint: .bottom)
                    Text(String(initials.prefix(1)))
                        .font(.umbraWide(size * 0.4, .semibold))
                        .foregroundStyle(Theme.paper.opacity(0.9))
                }
            }
            .frame(width: size, height: size)
            .clipShape(Circle())
            .overlay(
                Circle().strokeBorder(
                    LinearGradient(colors: [Theme.paper.opacity(0.35), Theme.paper.opacity(0.04)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.75)
            )
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func picture(_ image: UIImage, fill: Bool) -> some View {
        if image.images != nil {
            AnimatedPicture(image: image, fill: fill)
        } else if fill {
            Image(uiImage: image).resizable().scaledToFill()
        } else {
            Image(uiImage: image).resizable().scaledToFit()
        }
    }
}

/// Profile row: tap the picture or "Choose" to upload one; "Remove" goes back to the default.
struct ProfilePhotoRow: View {
    @Environment(AppModel.self) private var model
    @State private var item: PhotosPickerItem?
    @State private var failed = false

    var body: some View {
        HStack(spacing: 14) {
            PhotosPicker(selection: $item, matching: .images) {
                ProfileAvatar(initials: model.profile.initials, size: 48)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Choose a profile picture")
            VStack(alignment: .leading, spacing: 2) {
                Text("Profile picture")
                    .font(.umbraWide(15, .medium))
                    .foregroundStyle(Theme.paper)
                Text(failed ? "That file isn't a picture." : (model.profilePhoto.image == nil ? "Your initial" : "Your picture"))
                    .font(.footnote)
                    .foregroundStyle(Theme.mist)
            }
            Spacer()
            if model.profilePhoto.image != nil {
                Button("Remove") { withAnimation(.snappy) { model.profilePhoto.reset() } }
                    .font(.umbraWide(13, .semibold))
                    .foregroundStyle(Theme.mist)
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profilePhotoRemove")
            }
            PhotosPicker(selection: $item, matching: .images) {
                Text("Choose")
                    .font(.umbraWide(13, .semibold))
                    .foregroundStyle(Theme.accent)
            }
            .accessibilityIdentifier("profilePhotoChoose")
        }
        .padding(.vertical, 10)
        .onChange(of: item) { _, picked in
            guard let picked else { return }
            Task {
                let data = try? await picked.loadTransferable(type: Data.self)
                failed = !(data.map { model.profilePhoto.set($0) } ?? false)
                item = nil
            }
        }
    }
}
