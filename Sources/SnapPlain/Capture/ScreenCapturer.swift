import AppKit
import ScreenCaptureKit

struct ScreenShot {
    let image: CGImage
    let screen: NSScreen

    /// 图片像素宽 / 屏幕点宽（Retina 为 2，普通屏为 1）
    var pixelScale: CGFloat {
        CGFloat(image.width) / max(screen.frame.width, 1)
    }
}

enum ScreenCaptureError: LocalizedError {
    case noDisplays
    case captureFailed(String)

    var errorDescription: String? {
        switch self {
        case .noDisplays:
            return L10n.t("没有找到可截图的显示器。", "No display available to capture.")
        case .captureFailed(let reason):
            return L10n.t("截屏失败：\(reason)", "Capture failed: \(reason)")
        }
    }
}

enum ScreenCapturer {
    /// 抓取所有屏幕的静态画面（在遮罩出现之前调用）。
    @MainActor
    static func captureAllScreens() async throws -> [ScreenShot] {
        let content: SCShareableContent
        do {
            content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        } catch {
            throw ScreenCaptureError.captureFailed(error.localizedDescription)
        }

        var shots: [ScreenShot] = []

        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                continue
            }
            let displayID = CGDirectDisplayID(number.uint32Value)
            guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
                continue
            }

            let filter = SCContentFilter(display: display, excludingWindows: [])
            let config = SCStreamConfiguration()
            // SCDisplay.width/height 是「点」，不是物理像素；Retina 屏要乘缩放倍率，
            // 否则抓出来的图只有一半分辨率，裁剪出来的截图会发糊。
            let scale = screen.backingScaleFactor
            config.width = Int((CGFloat(display.width) * scale).rounded())
            config.height = Int((CGFloat(display.height) * scale).rounded())
            config.showsCursor = false
            config.captureResolution = .best

            do {
                let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
                shots.append(ScreenShot(image: image, screen: screen))
            } catch {
                throw ScreenCaptureError.captureFailed(error.localizedDescription)
            }
        }

        guard !shots.isEmpty else { throw ScreenCaptureError.noDisplays }
        return shots
    }
}