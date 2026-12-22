#if os(iOS)
import Flutter
import UIKit
#else
import Cocoa
import FlutterMacOS
#endif
import AVFoundation

/// Snimky z videa pres AVAssetImageGenerator: presny cas, spravne otoceni, HDR prevedene na SDR.
public class VideoFramesPlugin: NSObject, FlutterPlugin {
  private let queue = DispatchQueue(label: "cz.m.video_frames", qos: .userInitiated)
  private var path = ""
  private var generator: AVAssetImageGenerator?
  private var size = CGSize.zero
  private var durationMs = 0

  public static func register(with registrar: FlutterPluginRegistrar) {
    #if os(iOS)
    let messenger = registrar.messenger()
    #else
    let messenger = registrar.messenger
    #endif
    let channel = FlutterMethodChannel(name: "cz.m.video_frames", binaryMessenger: messenger)
    registrar.addMethodCallDelegate(VideoFramesPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    queue.async {
      let out: Any? = autoreleasepool {
        switch call.method {
        case "open":
          return self.open(args["path"] as? String ?? "")
        case "frame":
          return self.frame(args["path"] as? String ?? "", ms: args["ms"] as? Int ?? 0, maxW: args["maxW"] as? Int ?? 640)
        case "close":
          self.path = ""
          self.generator = nil
          return nil
        default:
          return FlutterMethodNotImplemented
        }
      }
      DispatchQueue.main.async { result(out) }
    }
  }

  private func fail(_ text: String) -> FlutterError {
    FlutterError(code: "video", message: text, details: nil)
  }

  private func open(_ p: String) -> Any? {
    if p == path && generator != nil { return info() }
    let asset = AVURLAsset(url: URL(fileURLWithPath: p), options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    guard let track = asset.tracks(withMediaType: .video).first else {
      return fail("Video nemá obrazovou stopu nebo ho systém neumí přehrát")
    }
    let r = CGRect(origin: .zero, size: track.naturalSize).applying(track.preferredTransform)
    size = CGSize(width: abs(r.width).rounded(), height: abs(r.height).rounded())
    durationMs = Int((CMTimeGetSeconds(asset.duration) * 1000).rounded())
    let g = AVAssetImageGenerator(asset: asset)
    g.appliesPreferredTrackTransform = true
    g.requestedTimeToleranceBefore = .zero
    g.requestedTimeToleranceAfter = .zero
    generator = g
    path = p
    return info()
  }

  private func info() -> [String: Any] {
    ["w": Int(size.width), "h": Int(size.height), "ms": durationMs]
  }

  private func frame(_ p: String, ms: Int, maxW: Int) -> Any? {
    if p != path || generator == nil {
      if let e = open(p) as? FlutterError { return e }
    }
    guard let g = generator, size.width > 0, size.height > 0 else { return fail("Video není otevřené") }
    let k = min(1.0, CGFloat(maxW) / size.width)
    let w = max(2, Int((size.width * k).rounded())), h = max(2, Int((size.height * k).rounded()))
    g.maximumSize = CGSize(width: w, height: h)
    let t = CMTime(value: CMTimeValue(max(0, ms)), timescale: 1000)
    var image = try? g.copyCGImage(at: t, actualTime: nil)
    if image == nil {
      // uplny konec videa nebo poskozeny usek: nejblizsi snimek
      g.requestedTimeToleranceBefore = .positiveInfinity
      g.requestedTimeToleranceAfter = CMTime(value: 1, timescale: 2)
      image = try? g.copyCGImage(at: t, actualTime: nil)
      g.requestedTimeToleranceBefore = .zero
      g.requestedTimeToleranceAfter = .zero
    }
    guard let img = image else { return fail("Snímek z videa se nepodařilo načíst") }
    var data = Data(count: w * h * 4)
    let ok: Bool = data.withUnsafeMutableBytes { buf in
      guard let space = CGColorSpace(name: CGColorSpace.sRGB),
            let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
      ctx.interpolationQuality = .high
      ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
      let p8 = buf.bindMemory(to: UInt8.self)
      var i = 3
      while i < p8.count {
        p8[i] = 255
        i += 4
      }
      return true
    }
    if !ok { return fail("Snímek z videa se nepodařilo načíst") }
    return ["w": w, "h": h, "rgba": FlutterStandardTypedData(bytes: data)]
  }
}
