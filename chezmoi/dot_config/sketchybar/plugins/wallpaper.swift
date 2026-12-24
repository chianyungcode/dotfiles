import AppKit
import ImageIO

// Read the wallpaper itself. No screen recording or window contents are needed.
struct Wallpaper {
    let url: URL
    let screen: CGSize
    var scaling: NSImageScaling = .scaleProportionallyUpOrDown
    var clip = true

    static func current() -> Wallpaper? {
        let workspace = NSWorkspace.shared
        // SketchyBar shares a palette across displays. Keep it tied to the
        // primary display even when a window on another display takes focus.
        guard let display = NSScreen.screens.first,
              let url = workspace.desktopImageURL(for: display), url.isFileURL else { return nil }
        let options = workspace.desktopImageOptions(for: display)
        var result = Wallpaper(url: url, screen: display.frame.size)
        if let mode = options?[.imageScaling] as? NSNumber,
           let scaling = NSImageScaling(rawValue: mode.uintValue) {
            result.scaling = scaling
        }
        result.clip = (options?[.allowClipping] as? Bool) ?? true
        return result
    }

    func sample() -> String? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 768
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }

        // Match a centered Fill, Fit or Stretch desktop before sampling the bar.
        var size = screen
        if scaling != .scaleAxesIndependently {
            let w = CGFloat(image.width), h = CGFloat(image.height)
            let x = screen.width / w, y = screen.height / h
            let scale = clip ? max(x, y) : min(x, y)
            size = CGSize(width: w * scale, height: h * scale)
            if size.height < screen.height - 12 || scaling == .scaleNone { return nil }
        }
        let left = (screen.width - size.width) / 2
        let top = (screen.height - size.height) / 2
        func palette(x: CGFloat, width: CGFloat) -> String {
            // The 30 pt pills span y=10...40 from the top of the display.
            var pixels = [UInt8](repeating: 0, count: 48 * 4 * 4)
            return pixels.withUnsafeMutableBytes { data in
                guard let context = CGContext(data: data.baseAddress, width: 48, height: 4,
                    bitsPerComponent: 8, bytesPerRow: 48 * 4, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return "fallback" }
                context.scaleBy(x: 48 / width, y: 4 / 30)
                context.draw(image, in: CGRect(x: left - x, y: 40 - top - size.height,
                                               width: size.width, height: size.height))
                var sum = 0
                for i in stride(from: 0, to: data.count, by: 4) {
                    sum += 2126 * Int(data[i]) + 7152 * Int(data[i+1]) + 722 * Int(data[i+2])
                }
                return sum >= 136 * 10000 * 48 * 4 ? "light" : "dark"
            }
        }
        let lhs = min(380, screen.width * 0.4)
        let rhs = min(570, screen.width * 0.45)
        return palette(x: 10, width: lhs) + " " + palette(x: screen.width - 10 - rhs, width: rhs)
    }

    func palettes(cache: URL) -> String? {
        // Never persist the wallpaper path or pixels. Skip decoding unchanged images.
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let inode = attrs[.systemFileNumber], let device = attrs[.systemNumber],
              let date = attrs[.modificationDate] as? Date else { return nil }
        let key = "\(device)-\(inode)-\(date.timeIntervalSince1970)-\(screen.width)-\(screen.height)-\(scaling.rawValue)-\(clip)"
        if let saved = try? String(contentsOf: cache, encoding: .utf8),
           saved.hasPrefix(key + "\n") { return String(saved.dropFirst(key.count + 1)) }
        guard let result = sample() else { return nil }
        try? (key + "\n" + result).write(to: cache, atomically: true, encoding: .utf8)
        return result
    }
}

// macOS replaces Index.plist atomically. Watch its directory so the next
// replacement still reaches us, and coalesce bursts during a transition.
func watchStore(_ path: String, owner: pid_t, script: String) -> Never {
    let fd = open(path, O_EVTONLY | O_CLOEXEC)
    guard fd >= 0, owner > 1 else { exit(1) }
    let parent = DispatchSource.makeProcessSource(identifier: owner, eventMask: .exit, queue: .main)
    parent.setEventHandler { exit(0) }
    parent.resume()
    let store = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd,
        eventMask: [.write, .delete, .rename], queue: .main)
    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.setEventHandler {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: script)
        task.arguments = ["--changed"]
        try? task.run()
    }
    timer.resume()
    store.setEventHandler {
        if !store.data.isDisjoint(with: [.delete, .rename]) { exit(0) }
        timer.schedule(deadline: .now() + .milliseconds(300))
    }
    store.resume()
    withExtendedLifetime((parent, store, timer)) { dispatchMain() }
}

let args = CommandLine.arguments
if args.count == 5, args[1] == "--watch", let owner = pid_t(args[3]) {
    watchStore(args[2], owner: owner, script: args[4])
} else if args.count == 5, let width = Double(args[3]), let height = Double(args[4]), width > 40, height > 40 {
    // Allow a local image and display size for offline tests.
    let image = Wallpaper(url: URL(fileURLWithPath: args[2]), screen: CGSize(width: width, height: height))
    print(image.palettes(cache: URL(fileURLWithPath: args[1])) ?? "fallback fallback")
} else if args.count == 2 {
    print(Wallpaper.current()?.palettes(cache: URL(fileURLWithPath: args[1])) ?? "fallback fallback")
}
