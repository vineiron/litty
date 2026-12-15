import AppKit
import ImageIO
import OSLog
import UniformTypeIdentifiers

/// Encodes full-resolution Retina CGImages directly via ImageIO into crisp PNG Data
/// (with native DPI metadata = 72 * scale) for NSPasteboard and disk export.
enum ClipboardExporter {
    private static let logger = Logger(subsystem: "dev.litty.app", category: "exporter")

    static func encodePNG(_ cgImage: CGImage, scaleFactor: CGFloat) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            data,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }

        let dpi = 72.0 * max(1.0, scaleFactor)
        let props: [CFString: Any] = [
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi,
        ]
        CGImageDestinationAddImage(dest, cgImage, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            return nil
        }
        return data as Data
    }

    @discardableResult
    static func copyPNGToPasteboard(_ cgImage: CGImage, scaleFactor: CGFloat) -> Bool {
        guard let pngData = encodePNG(cgImage, scaleFactor: scaleFactor) else {
            logger.error("Failed to encode PNG for clipboard")
            return false
        }

        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        let ok = pasteboard.setData(pngData, forType: .png)
        if ok {
            logger.info("Copied Retina PNG to clipboard (\(cgImage.width)x\(cgImage.height), @\(Int(scaleFactor))x)")
        }
        return ok
    }

    static func savePNGWithPanel(
        _ cgImage: CGImage,
        scaleFactor: CGFloat,
        relativeTo window: NSWindow?,
        completion: ((URL?) -> Void)? = nil
    ) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = defaultFilename()

        let handleResponse: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else {
                completion?(nil)
                return
            }
            guard let pngData = encodePNG(cgImage, scaleFactor: scaleFactor) else {
                completion?(nil)
                return
            }
            do {
                try pngData.write(to: url, options: .atomic)
                logger.info("Saved screenshot to \(url.lastPathComponent, privacy: .public)")
                completion?(url)
            } catch {
                logger.error("Failed to save screenshot: \(error.localizedDescription)")
                completion?(nil)
            }
        }

        if let window {
            panel.beginSheetModal(for: window, completionHandler: handleResponse)
        } else {
            handleResponse(panel.runModal())
        }
    }

    private static func defaultFilename() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd-HHmmss"
        return "Litty-\(formatter.string(from: Date())).png"
    }
}
