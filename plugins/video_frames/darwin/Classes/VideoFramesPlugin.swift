#if os(iOS)
import Flutter
import UIKit
#else
import Cocoa
import FlutterMacOS
#endif
import AVFoundation
import CoreVideo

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
        case "encStart":
          return self.encStart(args)
        case "encFrame":
          return self.encFrame((args["rgba"] as? FlutterStandardTypedData)?.data ?? Data())
        case "encFinish":
          return self.encFinish()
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

  // MARK: ukladani MP4 (H.264, barvy BT.709)

  private var writer: AVAssetWriter?
  private var input: AVAssetWriterInput?
  private var adaptor: AVAssetWriterInputPixelBufferAdaptor?
  private var encW = 0, encH = 0, encFps = 30, encIndex = 0

  private func encError(_ text: String) -> FlutterError {
    let e = writer?.error
    writer?.cancelWriting()
    writer = nil
    input = nil
    adaptor = nil
    return fail(e == nil ? text : "\(text) (\(e!.localizedDescription))")
  }

  private func encStart(_ a: [String: Any]) -> Any? {
    guard let p = a["path"] as? String, let w = a["w"] as? Int, let h = a["h"] as? Int,
          let fps = a["fps"] as? Int, let bitrate = a["bitrate"] as? Int else { return fail("MP4 se nepodařilo vytvořit") }
    let url = URL(fileURLWithPath: p)
    try? FileManager.default.removeItem(at: url)
    guard let wr = try? AVAssetWriter(outputURL: url, fileType: .mp4) else { return fail("MP4 se nepodařilo vytvořit") }
    let settings: [String: Any] = [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: w,
      AVVideoHeightKey: h,
      AVVideoColorPropertiesKey: [
        AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2,
        AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2,
        AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2,
      ],
      AVVideoCompressionPropertiesKey: [
        AVVideoAverageBitRateKey: bitrate,
        AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel,
        AVVideoExpectedSourceFrameRateKey: fps,
      ],
    ]
    let inp = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
    inp.expectsMediaDataInRealTime = false
    let ad = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: inp, sourcePixelBufferAttributes: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
      kCVPixelBufferWidthKey as String: w,
      kCVPixelBufferHeightKey as String: h,
    ])
    guard wr.canAdd(inp) else { return fail("MP4 se nepodařilo vytvořit") }
    wr.add(inp)
    writer = wr
    input = inp
    adaptor = ad
    encW = w
    encH = h
    encFps = max(1, fps)
    encIndex = 0
    guard wr.startWriting() else { return encError("MP4 se nepodařilo vytvořit") }
    wr.startSession(atSourceTime: .zero)
    return nil
  }

  private func encFrame(_ data: Data) -> Any? {
    guard let wr = writer, let inp = input, let ad = adaptor, data.count >= encW * encH * 4 else {
      return encError("Snímek se nepodařilo uložit do MP4")
    }
    var waited = 0
    while !inp.isReadyForMoreMediaData && wr.status == .writing && waited < 5000 {
      usleep(2000)
      waited += 2
    }
    var made: CVPixelBuffer?
    if let pool = ad.pixelBufferPool { CVPixelBufferPoolCreatePixelBuffer(nil, pool, &made) }
    guard wr.status == .writing, inp.isReadyForMoreMediaData, let pb = made else {
      return encError("Snímek se nepodařilo uložit do MP4")
    }
    CVBufferSetAttachment(pb, kCVImageBufferColorPrimariesKey, kCVImageBufferColorPrimaries_ITU_R_709_2, .shouldPropagate)
    CVBufferSetAttachment(pb, kCVImageBufferTransferFunctionKey, kCVImageBufferTransferFunction_ITU_R_709_2, .shouldPropagate)
    CVBufferSetAttachment(pb, kCVImageBufferYCbCrMatrixKey, kCVImageBufferYCbCrMatrix_ITU_R_709_2, .shouldPropagate)
    CVPixelBufferLockBaseAddress(pb, [])
    if let base = CVPixelBufferGetBaseAddress(pb) {
      let stride = CVPixelBufferGetBytesPerRow(pb), w = encW, h = encH
      let dst = base.assumingMemoryBound(to: UInt8.self)
      data.withUnsafeBytes { raw in
        let src = raw.bindMemory(to: UInt8.self).baseAddress!
        for y in 0..<h {
          var s = src + y * w * 4
          var d = dst + y * stride
          for _ in 0..<w {
            d[0] = s[2]
            d[1] = s[1]
            d[2] = s[0]
            d[3] = 255
            s += 4
            d += 4
          }
        }
      }
    }
    CVPixelBufferUnlockBaseAddress(pb, [])
    let t = CMTime(value: CMTimeValue(encIndex), timescale: CMTimeScale(encFps))
    encIndex += 1
    return ad.append(pb, withPresentationTime: t) ? nil : encError("Snímek se nepodařilo uložit do MP4")
  }

  private func encFinish() -> Any? {
    guard let wr = writer, let inp = input else { return fail("MP4 se nepodařilo uložit") }
    inp.markAsFinished()
    wr.endSession(atSourceTime: CMTime(value: CMTimeValue(encIndex), timescale: CMTimeScale(encFps)))
    let done = DispatchSemaphore(value: 0)
    wr.finishWriting { done.signal() }
    _ = done.wait(timeout: .now() + 60)
    if wr.status != .completed { return encError("MP4 se nepodařilo uložit") }
    writer = nil
    input = nil
    adaptor = nil
    return nil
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
    fps = Double(track.nominalFrameRate)
    generator = g
    path = p
    return info()
  }

  private var fps = 0.0

  private func info() -> [String: Any] {
    ["w": Int(size.width), "h": Int(size.height), "ms": durationMs, "fps": fps]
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
