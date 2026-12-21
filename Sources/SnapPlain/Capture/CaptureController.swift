import AppKit
import SnapPlainCore

enum CaptureMode {
    case screenshot
    case ocr
}

@MainActor
final class CaptureController {
    private var overlay: SelectionOverlay?
    private var isBusy = false
    private var pendingMode: CaptureMode = .screenshot

    // MARK: - 截图 / 文字识别

    func startCapture(mode: CaptureMode = .screenshot) {
        guard !isBusy else { return }
        guard Permissions.ensureScreenRecording() else { return }

        pendingMode = mode
        isBusy = true
        Task { @MainActor in
            do {
                let shots = try await ScreenCapturer.captureAllScreens()
                self.presentOverlay(with: shots)
            } catch {
                self.isBusy = false
                Alerts.show(title: mode == .ocr ? L10n.t("文字识别失败", "OCR Failed") : L10n.t("截图失败", "Capture Failed"), message: error.localizedDescription)
            }
        }
    }

    private func presentOverlay(with shots: [ScreenShot]) {
        NSApp.activate(ignoringOtherApps: true)
        let mode = pendingMode
        let overlay = SelectionOverlay(
            shots: shots,
            allowsAnnotation: mode == .screenshot,
            onSelect: { [weak self] shot, rect, strokes in
                self?.overlay = nil
                self?.isBusy = false
                if mode == .ocr {
                    self?.finishOCR(shot: shot, rect: rect)
                } else {
                    self?.finish(shot: shot, rect: rect, strokes: strokes)
                }
            },
            onCancel: { [weak self] in
                self?.overlay = nil
                self?.isBusy = false
            }
        )
        self.overlay = overlay
    }

    private func finish(shot: ScreenShot, rect: CGRect, strokes: [AnnotationStroke]) {
        guard let cropped = Self.crop(shot: shot, rect: rect) else {
            Toast.show(L10n.t("选区太小，已取消", "Selection too small — cancelled"))
            return
        }

        // 有画笔笔迹就合成到裁剪图上；没有笔迹直接用原图
        let finalImage = AnnotationRenderer.flatten(
            cropped: cropped,
            cropOrigin: rect.origin,
            pixelScale: shot.pixelScale,
            strokes: strokes
        ) ?? cropped

        ClipboardWriter.copyImage(finalImage)

        var saved = false
        if Preferences.shared.autoSaveScreenshots {
            do {
                _ = try ImageFileSaver.save(finalImage)
                saved = true
            } catch {
                Toast.show(L10n.t("已复制，但存盘失败", "Copied, but saving failed"))
                return
            }
        }

        let globalRect = globalRect(for: shot, rect: rect)
        let sizeText = "\(finalImage.width) × \(finalImage.height)"
        Toast.show(saved ? L10n.t("已复制并保存 \(sizeText)", "Copied & saved \(sizeText)") : L10n.t("已复制 \(sizeText)", "Copied \(sizeText)"), near: globalRect)
    }

    private func finishOCR(shot: ScreenShot, rect: CGRect) {
        guard let cropped = Self.crop(shot: shot, rect: rect) else {
            Toast.show(L10n.t("选区太小，已取消", "Selection too small — cancelled"))
            return
        }
        let globalRect = globalRect(for: shot, rect: rect)
        Toast.show(L10n.t("正在识别文字…", "Recognizing text…"), near: globalRect)

        Task { @MainActor in
            do {
                let text = try await Task.detached(priority: .userInitiated) {
                    try TextRecognizer.recognize(cropped)
                }.value
                let cleaned = TextSanitizer.sanitize(text)
                guard !cleaned.isEmpty else {
                    Toast.show(L10n.t("没有识别到文字", "No text found"), near: globalRect)
                    return
                }
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setString(cleaned, forType: .string)
                Toast.show(L10n.t("已识别并复制 \(cleaned.count) 字", "Recognized & copied \(cleaned.count) chars"), near: globalRect)
            } catch {
                Toast.show(L10n.t("识别失败", "Recognition failed"), near: globalRect)
            }
        }
    }

    private func globalRect(for shot: ScreenShot, rect: CGRect) -> CGRect {
        let screenFrame = shot.screen.frame
        return CGRect(
            x: screenFrame.minX + rect.minX,
            y: screenFrame.maxY - rect.maxY,
            width: rect.width,
            height: rect.height
        )
    }

    /// 选区是视图坐标（左上原点、点），换成 CGImage 像素坐标裁剪。
    static func crop(shot: ScreenShot, rect: CGRect) -> CGImage? {
        let scale = shot.pixelScale
        let bounds = CGRect(x: 0, y: 0, width: shot.image.width, height: shot.image.height)
        var pixelRect = CGRect(
            x: rect.minX * scale,
            y: rect.minY * scale,
            width: rect.width * scale,
            height: rect.height * scale
        ).integral
        pixelRect = pixelRect.intersection(bounds)
        guard !pixelRect.isNull, pixelRect.width >= 1, pixelRect.height >= 1 else { return nil }
        return shot.image.cropping(to: pixelRect)
    }
}

// MARK: - 剪贴板图片写入

enum ClipboardWriter {
    static func copyText(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    static func copyImage(_ image: CGImage) {
        let rep = NSBitmapImageRep(cgImage: image)
        let pb = NSPasteboard.general
        pb.clearContents()
        if let png = rep.representation(using: .png, properties: [:]) {
            pb.setData(png, forType: .png)
        }
        if let tiff = rep.representation(using: .tiff, properties: [:]) {
            pb.setData(tiff, forType: .tiff)
        }
    }
}

// MARK: - 存盘

enum ImageFileSaver {
    private static let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return f
    }()

    @discardableResult
    static func save(_ image: CGImage, to directory: URL = Preferences.shared.saveDirectoryURL) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let base = "Snap-\(formatter.string(from: Date()))"
        var url = directory.appendingPathComponent(base + ".png")
        var index = 1
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appendingPathComponent("\(base)-\(index).png")
            index += 1
        }

        let rep = NSBitmapImageRep(cgImage: image)
        guard let data = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "SnapPlain", code: 1, userInfo: [NSLocalizedDescriptionKey: "PNG 编码失败"])
        }
        try data.write(to: url)
        return url
    }
}