import PhotosUI
import SwiftUI
import UIKit

/// Your profile picture, kept on the phone as a small square JPEG.
@Observable
@MainActor
final class ProfilePhotoStore {
    private(set) var image: UIImage?

    private static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("profile-photo.jpg")
    }

    init() {
        if let data = try? Data(contentsOf: Self.file) { image = UIImage(data: data) }
    }

    /// Crops the middle square, shrinks it to 360 px and saves it. Returns false when it isn't a picture.
    @discardableResult
    func set(_ data: Data) -> Bool {
        guard let picked = UIImage(data: data), let square = Self.squared(picked, side: 360),
              let jpeg = square.jpegData(compressionQuality: 0.85) else { return false }
        try? FileManager.default.createDirectory(at: Self.file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? jpeg.write(to: Self.file, options: .atomic)
        image = square
        return true
    }

    func reset() {
        try? FileManager.default.removeItem(at: Self.file)
        image = nil
    }

    private static func squared(_ image: UIImage, side: CGFloat) -> UIImage? {
        let size = image.size
        guard size.width > 0, size.height > 0 else { return nil }
        let scale = side / min(size.width, size.height)
        let drawn = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2, width: drawn.width, height: drawn.height))
        }
    }
}

/// The round profile picture. Default: your first initial on a quiet dark disc whose rim catches
/// a little light from the top, like the blade in the logo. No bright ring.
struct ProfileAvatar: View {
    @Environment(AppModel.self) private var model
    let initials: String
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            if let image = model.profilePhoto.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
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
