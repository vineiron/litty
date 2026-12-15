import AppKit
import CoreGraphics
import OSLog
import Vision

/// On-device Apple Neural Engine OCR via `Vision` (`VNRecognizeTextRequest`).
/// 100% offline, zero third-party dependencies, zero extra permissions beyond Screen Recording.
final class TextOCRService {
    private let logger = Logger(subsystem: "dev.litty.app", category: "ocr")
    private var toastPanel: NSPanel?
    private var toastHideWorkItem: DispatchWorkItem?

    func recognizeAndCopy(image: CGImage, on screen: NSScreen?) async {
        let extracted = await Task.detached(priority: .userInitiated) { () -> String in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true

            let handler = VNImageRequestHandler(cgImage: image, options: [:])
            do {
                try handler.perform([request])
            } catch {
                return ""
            }

            let observations = request.results ?? []
            return observations
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }.value

        if extracted.isEmpty {
            logger.info("OCR found no text in selection")
            showToast("No text found", on: screen)
            return
        }

        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(extracted, forType: .string)

        let lineCount = extracted.components(separatedBy: .newlines).count
        let summary = lineCount > 1 ? "Copied text · \(lineCount) lines" : "Copied text"
        logger.info("OCR copied \(extracted.count) chars (\(lineCount) lines)")
        showToast(summary, on: screen)
    }

    func dismissToast() {
        toastHideWorkItem?.cancel()
        toastHideWorkItem = nil
        toastPanel?.orderOut(nil)
        toastPanel = nil
    }

    private func showToast(_ text: String, on screen: NSScreen?) {
        dismissToast()

        let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = targetScreen?.visibleFrame else { return }

        let label = NSTextField(labelWithString: text)
        label.font = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        label.textColor = NSColor.white.withAlphaComponent(0.95)
        label.sizeToFit()

        let iconCfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .semibold)
            .applying(NSImage.SymbolConfiguration(paletteColors: [LittyAccent.nominal.color(dark: true)]))
        let iconView = NSImageView()
        let symbolName = (text == "No text found") ? "text.viewfinder" : "checkmark.circle.fill"
        iconView.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(iconCfg)
        iconView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            iconView.widthAnchor.constraint(equalToConstant: 15),
            iconView.heightAnchor.constraint(equalToConstant: 15),
        ])

        let row = NSStackView(views: [iconView, label])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 7
        row.translatesAutoresizingMaskIntoConstraints = false

        let pillW = ceil(label.frame.width) + 46
        let pillH: CGFloat = 34
        let pillFrame = NSRect(
            x: round(visible.midX - pillW / 2),
            y: round(visible.maxY - pillH - 28),
            width: pillW,
            height: pillH
        )

        let panel = NSPanel(
            contentRect: pillFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.level = .statusBar
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.appearance = NSAppearance(named: .darkAqua)

        let bg = NSVisualEffectView(frame: NSRect(origin: .zero, size: pillFrame.size))
        bg.material = .hudWindow
        bg.blendingMode = .behindWindow
        bg.state = .active
        bg.wantsLayer = true
        bg.layer?.cornerRadius = pillH / 2
        bg.layer?.cornerCurve = .continuous
        bg.layer?.borderWidth = 0.75
        bg.layer?.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        bg.addSubview(row)

        NSLayoutConstraint.activate([
            row.centerXAnchor.constraint(equalTo: bg.centerXAnchor),
            row.centerYAnchor.constraint(equalTo: bg.centerYAnchor),
        ])

        panel.contentView = bg
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        self.toastPanel = panel

        if LittyTheme.shouldReduceMotion {
            panel.alphaValue = 1
        } else {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.16
                ctx.timingFunction = LittyTheme.easeOutCurve
                panel.animator().alphaValue = 1
            }
        }

        let hideWork = DispatchWorkItem { [weak self, weak panel] in
            guard let self, let panel, self.toastPanel === panel else { return }
            if LittyTheme.shouldReduceMotion {
                panel.orderOut(nil)
                self.toastPanel = nil
            } else {
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.18
                    ctx.timingFunction = LittyTheme.easeOutCurve
                    panel.animator().alphaValue = 0
                }, completionHandler: { [weak self, weak panel] in
                    MainActor.assumeIsolated {
                        panel?.orderOut(nil)
                        if self?.toastPanel === panel {
                            self?.toastPanel = nil
                        }
                    }
                })
            }
        }
        toastHideWorkItem = hideWork
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: hideWork)
    }
}
