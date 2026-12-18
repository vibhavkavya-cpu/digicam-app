import UIKit
import Photos
import AVFoundation
import ImageIO

/// Keeps every photo and video the app makes (in the app folder) and copies
/// each one to the Photos library.
final class PhotoStore {
    static let shared = PhotoStore()

    struct Item {
        let url: URL
        let isVideo: Bool
        let date: Date
    }

    private let fm = FileManager.default
    private let capturesDir: URL
    private let videosDir: URL
    private let queue = DispatchQueue(label: "com.digicam.store", qos: .userInitiated)

    private init() {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
        capturesDir = docs.appendingPathComponent("Captures", isDirectory: true)
        videosDir = docs.appendingPathComponent("Videos", isDirectory: true)
        try? fm.createDirectory(at: capturesDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: videosDir, withIntermediateDirectories: true)
    }

    // MARK: - Reading

    func items() -> [Item] {
        var result: [Item] = []
        for dir in [capturesDir, videosDir] {
            let urls = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles])) ?? []
            for url in urls {
                let ext = url.pathExtension.lowercased()
                let isVideo = (ext == "mp4" || ext == "mov")
                let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date.distantPast
                result.append(Item(url: url, isVideo: isVideo, date: date))
            }
        }
        return result.sorted { $0.date > $1.date }
    }

    func latestItem() -> Item? {
        items().first
    }

    func thumbnail(for item: Item, maxPixel: CGFloat) -> UIImage? {
        if item.isVideo {
            let asset = AVURLAsset(url: item.url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxPixel, height: maxPixel)
            if let cg = try? generator.copyCGImage(at: .zero, actualTime: nil) {
                return UIImage(cgImage: cg)
            }
            return nil
        }
        guard let source = CGImageSourceCreateWithURL(item.url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    // MARK: - Saving

    /// Saves a captured photo to the app folder and to the Photos library.
    func savePhoto(_ image: UIImage, completion: @escaping (Item?, String?) -> Void) {
        queue.async {
            let name = "IMG-\(Int(Date().timeIntervalSince1970))-\(Int.random(in: 100...999)).jpg"
            let url = self.capturesDir.appendingPathComponent(name)
            guard let data = image.jpegData(compressionQuality: 0.92) else {
                DispatchQueue.main.async { completion(nil, "The photo could not be saved.") }
                return
            }
            do {
                try data.write(to: url, options: .atomic)
            } catch {
                DispatchQueue.main.async { completion(nil, "The photo could not be saved.") }
                return
            }
            let item = Item(url: url, isVideo: false, date: Date())
            self.addPhotoToLibrary(image) { ok in
                DispatchQueue.main.async {
                    completion(item, ok ? nil : "Photos access is off, so the photo was kept in the app.")
                }
            }
        }
    }

    /// Moves a finished video into the app folder and adds it to the Photos library.
    func saveVideo(at sourceURL: URL, completion: @escaping (Item?, String?) -> Void) {
        queue.async {
            let name = "VID-\(Int(Date().timeIntervalSince1970))-\(Int.random(in: 100...999)).mp4"
            let url = self.videosDir.appendingPathComponent(name)
            do {
                try self.fm.moveItem(at: sourceURL, to: url)
            } catch {
                do {
                    try self.fm.copyItem(at: sourceURL, to: url)
                } catch {
                    DispatchQueue.main.async { completion(nil, "The video could not be saved.") }
                    return
                }
            }
            let item = Item(url: url, isVideo: true, date: Date())
            self.addVideoToLibrary(url) { ok in
                DispatchQueue.main.async {
                    completion(item, ok ? nil : "Photos access is off, so the video was kept in the app.")
                }
            }
        }
    }

    func delete(_ item: Item, completion: @escaping () -> Void) {
        queue.async {
            try? self.fm.removeItem(at: item.url)
            DispatchQueue.main.async { completion() }
        }
    }

    // MARK: - Photos library

    private func requestAddAccess(_ completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            completion(status == .authorized || status == .limited)
        }
    }

    private func addPhotoToLibrary(_ image: UIImage, completion: @escaping (Bool) -> Void) {
        requestAddAccess { allowed in
            guard allowed else {
                completion(false)
                return
            }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }) { ok, _ in
                completion(ok)
            }
        }
    }

    private func addVideoToLibrary(_ url: URL, completion: @escaping (Bool) -> Void) {
        requestAddAccess { allowed in
            guard allowed else {
                completion(false)
                return
            }
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
            }) { ok, _ in
                completion(ok)
            }
        }
    }
}
