import CoreImage
import Flutter
import UIKit
import Vision

/// Maska hlavniho objektu pres Apple Vision.
/// iOS 17+: VNGenerateForegroundInstanceMaskRequest (libovolny objekt, jako zvednuti objektu ve Fotkach).
/// iOS 15 a 16: VNGeneratePersonSegmentationRequest (jen lide).
/// Na simulatoru Vision tuto masku nespocita, funguje jen na skutecnem zarizeni.
public class SubjectMaskPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "subject_mask", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(SubjectMaskPlugin(), channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "detect",
          let args = call.arguments as? [String: Any],
          let data = (args["image"] as? FlutterStandardTypedData)?.data,
          let image = UIImage(data: data),
          let cg = image.cgImage
    else {
      result(FlutterError(code: "bad_args", message: "Obrázek se nepodařilo načíst", details: nil))
      return
    }
    let maxSide = (args["maxSide"] as? Int) ?? 512
    DispatchQueue.global(qos: .userInitiated).async {
      do {
        let (mask, method) = try SubjectMaskPlugin.mask(for: cg)
        let out = try SubjectMaskPlugin.gray(mask, width: cg.width, height: cg.height, maxSide: maxSide)
        DispatchQueue.main.async {
          result([
            "mask": FlutterStandardTypedData(bytes: out.data),
            "width": out.width,
            "height": out.height,
            "method": method,
          ])
        }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(code: "vision", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  static func fail(_ text: String) -> NSError {
    NSError(domain: "subject_mask", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
  }

  static func mask(for cg: CGImage) throws -> (CIImage, String) {
    let handler = VNImageRequestHandler(cgImage: cg, options: [:])
    if #available(iOS 17.0, *) {
      let request = VNGenerateForegroundInstanceMaskRequest()
      try handler.perform([request])
      if let obs = request.results?.first {
        let buffer = try obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler)
        return (CIImage(cvPixelBuffer: buffer), "objekt")
      }
    }
    if #available(iOS 15.0, *) {
      let request = VNGeneratePersonSegmentationRequest()
      request.qualityLevel = .accurate
      request.outputPixelFormat = kCVPixelFormatType_OneComponent8
      try handler.perform([request])
      if let obs = request.results?.first {
        return (CIImage(cvPixelBuffer: obs.pixelBuffer), "osoba")
      }
      throw fail("Na fotce se nepodařilo najít objekt ani osobu")
    }
    throw fail("Automatický výběr potřebuje iOS 15 nebo novější")
  }

  /// Prevede masku na 8bitovou sedou, radky shora dolu, zmensenou na maxSide.
  static func gray(_ mask: CIImage, width: Int, height: Int, maxSide: Int) throws
    -> (data: Data, width: Int, height: Int)
  {
    let scale = min(1.0, Double(maxSide) / Double(max(width, height)))
    let w = max(1, Int((Double(width) * scale).rounded()))
    let h = max(1, Int((Double(height) * scale).rounded()))
    let extent = mask.extent
    let scaled = mask
      .transformed(by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y))
      .transformed(by: CGAffineTransform(scaleX: CGFloat(w) / extent.width, y: CGFloat(h) / extent.height))
    let context = CIContext(options: nil)
    guard let image = context.createCGImage(scaled, from: CGRect(x: 0, y: 0, width: w, height: h)) else {
      throw fail("Masku se nepodařilo vykreslit")
    }
    var data = Data(count: w * h)
    let ok = data.withUnsafeMutableBytes { (ptr: UnsafeMutableRawBufferPointer) -> Bool in
      guard let ctx = CGContext(
        data: ptr.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
      else { return false }
      ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
      return true
    }
    if !ok { throw fail("Masku se nepodařilo převést") }
    return (data, w, h)
  }
}
