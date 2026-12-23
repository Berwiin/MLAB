#if os(iOS)
import Flutter
import UIKit
#else
import Cocoa
import FlutterMacOS
#endif
import AVFoundation
import CoreVideo
import Accelerate

/// Snimky z videa pres AVAssetImageGenerator: presny cas, spravne otoceni, HDR prevedene na SDR.
public class VideoFramesPlugin: NSObject, FlutterPlugin {
  private let queue = DispatchQueue(label: "cz.m.video_frames", qos: .userInitiated)
  private let encQueue = DispatchQueue(label: "cz.m.video_frames.enc", qos: .userInitiated)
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
    (call.method.hasPrefix("enc") ? encQueue : queue).async {
      let out: Any? = autoreleasepool {
        switch call.method {
        case "open":
          return self.open(args["path"] as? String ?? "")
        case "frame":
          return self.frame(args["path"] as? String ?? "", ms: args["ms"] as? Int ?? 0, maxW: args["maxW"] as? Int ?? 640,
                            seq: args["seq"] as? Bool ?? false)
        case "encStart":
          return self.encStart(args)
        case "encFrame":
          return self.encFrame((args["rgba"] as? FlutterStandardTypedData)?.data ?? Data())
        case "encFinish":
          return self.encFinish()
        case "close":
          self.path = ""
          self.generator = nil
          self.stopReader()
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
      data.withUnsafeBytes { raw in
        var src = vImage_Buffer(data: UnsafeMutableRawPointer(mutating: raw.baseAddress!), height: vImagePixelCount(encH),
                                width: vImagePixelCount(encW), rowBytes: encW * 4)
        var dst = vImage_Buffer(data: base, height: vImagePixelCount(encH), width: vImagePixelCount(encW),
                                rowBytes: CVPixelBufferGetBytesPerRow(pb))
        let order: [UInt8] = [2, 1, 0, 3]
        vImagePermuteChannels_ARGB8888(&src, &dst, order, vImage_Flags(kvImageNoFlags))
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
    stopReader()
    readerBroken = false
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

  // MARK: plynule dekodovani pro prehravani a export

  private var reader: AVAssetReader?
  private var output: AVAssetReaderVideoCompositionOutput?
  private var readerSize = CGSize.zero
  private var cur: CMSampleBuffer?
  private var ahead: CMSampleBuffer?
  private var lastAsked = -1
  private var readerBroken = false

  private func stopReader() {
    reader?.cancelReading()
    reader = nil
    output = nil
    cur = nil
    ahead = nil
  }

  private func seconds(_ b: CMSampleBuffer) -> Double { CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(b)) }

  /// Cteni od casu t: system snimky rovnou otoci, zmensi a prevede HDR na SDR.
  private func startReader(_ t: Double, _ w: Int, _ h: Int) -> Bool {
    stopReader()
    guard let asset = generator?.asset, let track = asset.tracks(withMediaType: .video).first,
          let r = try? AVAssetReader(asset: asset) else { return false }
    let box = CGRect(origin: .zero, size: track.naturalSize).applying(track.preferredTransform)
    guard box.width > 0, box.height > 0 else { return false }
    let layer = AVMutableVideoCompositionLayerInstruction(assetTrack: track)
    layer.setTransform(track.preferredTransform
      .concatenating(CGAffineTransform(translationX: -box.minX, y: -box.minY))
      .concatenating(CGAffineTransform(scaleX: CGFloat(w) / box.width, y: CGFloat(h) / box.height)), at: .zero)
    let part = AVMutableVideoCompositionInstruction()
    part.timeRange = CMTimeRange(start: .zero, duration: CMTimeAdd(asset.duration, CMTime(value: 1, timescale: 1)))
    part.layerInstructions = [layer]
    let comp = AVMutableVideoComposition()
    comp.instructions = [part]
    comp.renderSize = CGSize(width: w, height: h)
    comp.frameDuration = CMTime(value: 1000, timescale: CMTimeScale((min(120, max(5, fps > 0 ? fps : 30)) * 1000).rounded()))
    comp.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
    comp.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
    comp.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
    let out = AVAssetReaderVideoCompositionOutput(videoTracks: [track], videoSettings: [
      kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
    ])
    out.alwaysCopiesSampleData = false
    out.videoComposition = comp
    guard r.canAdd(out) else { return false }
    r.add(out)
    r.timeRange = CMTimeRange(start: CMTime(seconds: max(0, t), preferredTimescale: 60000), duration: .positiveInfinity)
    guard r.startReading() else { return false }
    reader = r
    output = out
    readerSize = CGSize(width: w, height: h)
    cur = out.copyNextSampleBuffer()
    if cur == nil {
      stopReader()
      return false
    }
    ahead = out.copyNextSampleBuffer()
    return true
  }

  /// Dalsi snimek v poradi. Null = pouzije se presne hledani pres AVAssetImageGenerator.
  private func sequential(_ ms: Int, _ w: Int, _ h: Int) -> Data? {
    let back = ms < lastAsked
    lastAsked = ms
    if readerBroken || back { return nil }
    let t = Double(ms) / 1000 + 0.0005
    if reader == nil || cur == nil || readerSize != CGSize(width: w, height: h) || t < seconds(cur!) - 0.05 || t > seconds(cur!) + 1.5 {
      if !startReader(Double(ms) / 1000, w, h) {
        readerBroken = true
        return nil
      }
    }
    while let n = ahead, seconds(n) <= t {
      cur = n
      ahead = output?.copyNextSampleBuffer()
    }
    if reader?.status == .failed {
      stopReader()
      readerBroken = true
      return nil
    }
    guard let b = cur, let pb = CMSampleBufferGetImageBuffer(b),
          CVPixelBufferGetWidth(pb) == w, CVPixelBufferGetHeight(pb) == h else { return nil }
    CVPixelBufferLockBaseAddress(pb, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
    guard let base = CVPixelBufferGetBaseAddress(pb) else { return nil }
    var data = Data(count: w * h * 4)
    let ok = data.withUnsafeMutableBytes { raw -> Bool in
      var src = vImage_Buffer(data: base, height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: CVPixelBufferGetBytesPerRow(pb))
      var dst = vImage_Buffer(data: raw.baseAddress, height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: w * 4)
      let order: [UInt8] = [2, 1, 0, 3]
      return vImagePermuteChannels_ARGB8888(&src, &dst, order, vImage_Flags(kvImageNoFlags)) == kvImageNoError
    }
    return ok ? data : nil
  }

  private func frame(_ p: String, ms: Int, maxW: Int, seq: Bool = false) -> Any? {
    if p != path || generator == nil {
      if let e = open(p) as? FlutterError { return e }
    }
    guard let g = generator, size.width > 0, size.height > 0 else { return fail("Video není otevřené") }
    let k = min(1.0, CGFloat(maxW) / size.width)
    let w = max(2, Int((size.width * k).rounded())), h = max(2, Int((size.height * k).rounded()))
    if seq, let d = sequential(ms, w, h) {
      return ["w": w, "h": h, "rgba": FlutterStandardTypedData(bytes: d)]
    }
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
