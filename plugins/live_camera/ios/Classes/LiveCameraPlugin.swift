import AVFoundation
import Accelerate
import CoreMotion
import Flutter
import UIKit

/// Fotak: zivy obraz jako male RGBA snimky na vyzadani, fotka v plnem rozliseni.
public class LiveCameraPlugin: NSObject, FlutterPlugin, AVCaptureVideoDataOutputSampleBufferDelegate {
  private let queue = DispatchQueue(label: "cz.m.live_camera", qos: .userInitiated)
  private let frames = DispatchQueue(label: "cz.m.live_camera.frames", qos: .userInteractive)

  private var session: AVCaptureSession?
  private var device: AVCaptureDevice?
  private var photo: AVCapturePhotoOutput?
  private var video: AVCaptureVideoDataOutput?
  private var front = false
  private var base: CGFloat = 1 // zoomFactor, ktery odpovida hlavnimu objektivu
  private var shots: [Int64: Shot] = [:]

  // posledni snimek zije jen ve fronte frames
  private var last: CVPixelBuffer?
  private var fresh = false
  private var turn = 0
  private var roll: Double?
  private var pose: [Double]? // osy telefonu ve svete, 3 x 3 po radcich
  private var poseRun = 0
  private var flipped: Bool? // jak je ulozena matice od systemu, overuje se podle gravitace

  // poloha z akcelerometru: funguje i se zapnutym zamkem otaceni
  private let motion = CMMotionManager()

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "cz.m.live_camera", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(LiveCameraPlugin(), channel: channel)
  }

  private func fail(_ code: String, _ text: String) -> FlutterError { FlutterError(code: code, message: text, details: nil) }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let a = call.arguments as? [String: Any] ?? [:]
    func done(_ v: Any?) { DispatchQueue.main.async { result(v) } }
    switch call.method {
    case "open":
      let wantFront = a["front"] as? Bool ?? false
      guard AVCaptureDevice.default(for: .video) != nil else { return result(fail("none", "Tohle zařízení nemá fotoaparát")) }
      AVCaptureDevice.requestAccess(for: .video) { ok in
        guard ok else { return done(self.fail("denied", "MLAB nemá povolený fotoaparát. Povol ho v Nastavení telefonu.")) }
        DispatchQueue.main.async {
          if self.motion.isAccelerometerAvailable && !self.motion.isAccelerometerActive {
            self.motion.accelerometerUpdateInterval = 1.0 / 30
            self.motion.startAccelerometerUpdates()
          }
          if self.motion.isDeviceMotionAvailable && !self.motion.isDeviceMotionActive {
            self.poseRun += 1
            self.motion.deviceMotionUpdateInterval = 1.0 / 60
            self.motion.startDeviceMotionUpdates(using: .xArbitraryZVertical)
          }
        }
        self.queue.async { done(self.open(wantFront)) }
      }
    case "grab":
      let w = a["width"] as? Int ?? 480
      readTurn()
      readPose()
      frames.async { done(self.grab(w)) }
    case "capture":
      let path = a["path"] as? String ?? "", flash = a["flash"] as? Int ?? 0
      readTurn()
      queue.async { self.capture(path, flash, done) }
    case "zoom":
      queue.async {
        self.configure { d in
          let f = CGFloat(a["z"] as? Double ?? 1) * self.base
          d.videoZoomFactor = min(max(f, d.minAvailableVideoZoomFactor), self.top(d))
        }
        done(nil)
      }
    case "ev":
      queue.async {
        self.configure { d in
          let v = Float(a["v"] as? Double ?? 0)
          d.setExposureTargetBias(min(max(v, d.minExposureTargetBias), d.maxExposureTargetBias), completionHandler: nil)
        }
        done(nil)
      }
    case "meter":
      queue.async {
        self.meter(a)
        done(nil)
      }
    case "close":
      motion.stopAccelerometerUpdates()
      if !(a["keep"] as? Bool ?? false) {
        motion.stopDeviceMotionUpdates()
        frames.async { self.pose = nil }
      }
      queue.async {
        self.stop()
        done(nil)
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Jak uzivatel telefon drzi, i kdyz se obrazovka neotaci. Vola se z hlavniho vlakna.
  private func readTurn() {
    guard let a = motion.accelerometerData?.acceleration else { return }
    // telefon miri do zeme nebo do nebe: uhel nejde urcit, zustane posledni poloha
    guard (a.x * a.x + a.y * a.y).squareRoot() > 0.3 else {
      frames.async { self.roll = nil }
      return
    }
    let deg = atan2(-a.x, -a.y) * 180 / .pi // 0 na vysku, 90 polozeny doleva
    let t = (Int((deg / 90).rounded()) + 4) % 4
    // kolem 45 stupnu se poloha neprehazuje tam a zpatky
    let off = abs(deg - (deg / 90).rounded() * 90)
    frames.async {
      self.roll = deg
      if off < 38 { self.turn = t }
    }
  }

  /// Poloha v prostoru z gyroskopu a akcelerometru. Vola se z hlavniho vlakna.
  private func readPose() {
    guard let d = motion.deviceMotion else { return }
    let m = d.attitude.rotationMatrix, g = d.gravity
    // smer nahoru je proti gravitaci a musi sedet s poslednim radkem nebo sloupcem matice
    let row = -(m.m31 * g.x + m.m32 * g.y + m.m33 * g.z), col = -(m.m13 * g.x + m.m23 * g.y + m.m33 * g.z)
    if abs(row - col) > 0.2 { flipped = col > row }
    let p = flipped ?? true
      ? [m.m11, m.m21, m.m31, m.m12, m.m22, m.m32, m.m13, m.m23, m.m33]
      : [m.m11, m.m12, m.m13, m.m21, m.m22, m.m23, m.m31, m.m32, m.m33]
    let run = poseRun
    frames.async {
      self.pose = p
      self.lastRun = run
    }
  }

  private var lastRun = 0

  private func top(_ d: AVCaptureDevice) -> CGFloat { min(d.maxAvailableVideoZoomFactor, base * 15) }

  private func configure(_ f: (AVCaptureDevice) -> Void) {
    guard let d = device, (try? d.lockForConfiguration()) != nil else { return }
    f(d)
    d.unlockForConfiguration()
  }

  private var meterRun = 0

  /// Ostreni a mereni jasu, kazde ve svem bode a se svym zamkem.
  private func meter(_ a: [String: Any]) {
    func flag(_ k: String) -> Bool { a[k] as? Bool ?? false }
    func point(_ kx: String, _ ky: String) -> CGPoint {
      let x = CGFloat(a[kx] as? Double ?? 0.5), y = CGFloat(a[ky] as? Double ?? 0.5)
      // obraz je na vysku, snimac lezi na sirku
      return front ? CGPoint(x: y, y: x) : CGPoint(x: y, y: 1 - x)
    }
    let afLock = flag("afLock"), aeLock = flag("aeLock"), wbLock = flag("wbLock")
    meterRun += 1
    let my = meterRun
    configure { d in
      if flag("refocus") || !afLock {
        if d.isFocusPointOfInterestSupported { d.focusPointOfInterest = point("fx", "fy") }
        // jednorazove zaostreni po dokonceni zustane zamcene
        let m: AVCaptureDevice.FocusMode = afLock && a["fx"] is Double ? .autoFocus : (afLock ? .locked : .continuousAutoFocus)
        if d.isFocusModeSupported(m) { d.focusMode = m }
      } else if d.focusMode == .continuousAutoFocus && d.isFocusModeSupported(.locked) {
        d.focusMode = .locked
      }
      if flag("remeter") || !aeLock {
        if d.isExposurePointOfInterestSupported { d.exposurePointOfInterest = point("ex", "ey") }
        if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
      } else if d.isExposureModeSupported(.locked) {
        d.exposureMode = .locked
      }
      let w: AVCaptureDevice.WhiteBalanceMode = wbLock ? .locked : .continuousAutoWhiteBalance
      if d.isWhiteBalanceModeSupported(w) { d.whiteBalanceMode = w }
    }
    if aeLock && flag("remeter") {
      // nejdriv zmerit novy bod, az potom jas zamknout
      queue.asyncAfter(deadline: .now() + 0.8) {
        guard my == self.meterRun else { return }
        self.configure { d in if d.isExposureModeSupported(.locked) { d.exposureMode = .locked } }
      }
    }
  }

  private func stop() {
    meterRun += 1
    session?.stopRunning()
    session = nil
    device = nil
    photo = nil
    video = nil
    frames.sync {
      last = nil
      fresh = false
    }
  }

  private func find(_ wantFront: Bool) -> AVCaptureDevice? {
    if wantFront { return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) }
    // nejdriv skupiny objektivu: prepinaji se samy podle zoomu
    let kinds: [AVCaptureDevice.DeviceType] = [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
    for k in kinds {
      if let d = AVCaptureDevice.default(k, for: .video, position: .back) { return d }
    }
    return AVCaptureDevice.default(for: .video)
  }

  private func open(_ wantFront: Bool) -> Any? {
    stop()
    guard let d = find(wantFront) else { return fail("none", "Tohle zařízení nemá fotoaparát") }
    guard let input = try? AVCaptureDeviceInput(device: d) else { return fail("busy", "Fotoaparát se nepodařilo spustit") }
    let s = AVCaptureSession()
    s.beginConfiguration()
    s.sessionPreset = .photo // fotka v plnem rozliseni, zivy obraz ve velikosti displeje
    let p = AVCapturePhotoOutput(), v = AVCaptureVideoDataOutput()
    v.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
    v.alwaysDiscardsLateVideoFrames = true
    guard s.canAddInput(input) else { return fail("busy", "Fotoaparát se nepodařilo spustit") }
    s.addInput(input)
    guard s.canAddOutput(p), s.canAddOutput(v) else { return fail("busy", "Fotoaparát se nepodařilo spustit") }
    s.addOutput(p)
    s.addOutput(v)
    p.maxPhotoQualityPrioritization = .balanced
    if let c = v.connection(with: .video) {
      if c.isVideoOrientationSupported { c.videoOrientation = .portrait }
      if wantFront && c.isVideoMirroringSupported {
        c.automaticallyAdjustsVideoMirroring = false
        c.isVideoMirrored = true
      }
    }
    v.setSampleBufferDelegate(self, queue: frames)
    s.commitConfiguration()
    session = s
    device = d
    photo = p
    video = v
    front = wantFront
    // skupina s ultra sirokym objektivem: 1x je az za prvnim prepnutim
    base = 1
    if let first = d.virtualDeviceSwitchOverVideoZoomFactors.first, d.constituentDevices.contains(where: { $0.deviceType == .builtInUltraWideCamera }) {
      base = CGFloat(truncating: first)
    }
    configure { d in
      d.videoZoomFactor = min(max(base, d.minAvailableVideoZoomFactor), d.maxAvailableVideoZoomFactor)
      if d.isFocusModeSupported(.continuousAutoFocus) { d.focusMode = .continuousAutoFocus }
      if d.isExposureModeSupported(.continuousAutoExposure) { d.exposureMode = .continuousAutoExposure }
    }
    s.startRunning()
    return [
      "minZoom": Double(d.minAvailableVideoZoomFactor / base),
      "maxZoom": Double(top(d) / base),
      "flash": d.hasFlash,
      "minEv": Double(max(d.minExposureTargetBias, -3)),
      "maxEv": Double(min(d.maxExposureTargetBias, 3)),
      "hasFront": AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) != nil,
    ]
  }

  public func captureOutput(_ output: AVCaptureOutput, didOutput b: CMSampleBuffer, from connection: AVCaptureConnection) {
    guard let pb = CMSampleBufferGetImageBuffer(b) else { return }
    last = pb
    fresh = true
  }

  /// Zmenseny snimek jako RGBA.
  private func grab(_ maxW: Int) -> Any? {
    guard fresh, let pb = last else { return nil }
    fresh = false
    last = nil // bufer hned vratit fotaku, ma jich malo
    CVPixelBufferLockBaseAddress(pb, .readOnly)
    defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
    guard let from = CVPixelBufferGetBaseAddress(pb) else { return nil }
    let sw = CVPixelBufferGetWidth(pb), sh = CVPixelBufferGetHeight(pb)
    let w = max(2, min(sw, maxW)), h = max(2, Int((Double(sh) * Double(w) / Double(sw)).rounded()))
    var src = vImage_Buffer(data: from, height: vImagePixelCount(sh), width: vImagePixelCount(sw), rowBytes: CVPixelBufferGetBytesPerRow(pb))
    var data = Data(count: w * h * 4)
    let ok = data.withUnsafeMutableBytes { raw -> Bool in
      var dst = vImage_Buffer(data: raw.baseAddress, height: vImagePixelCount(h), width: vImagePixelCount(w), rowBytes: w * 4)
      guard vImageScale_ARGB8888(&src, &dst, nil, vImage_Flags(kvImageNoFlags)) == kvImageNoError else { return false }
      var same = dst
      let order: [UInt8] = [2, 1, 0, 3]
      return vImagePermuteChannels_ARGB8888(&dst, &same, order, vImage_Flags(kvImageNoFlags)) == kvImageNoError
    }
    guard ok else { return nil }
    var out: [String: Any] = ["w": w, "h": h, "rgba": FlutterStandardTypedData(bytes: data), "turn": turn]
    if let r = roll { out["roll"] = r }
    if let p = pose {
      out["pose"] = p
      out["poseRun"] = lastRun
      out["gyro"] = true
    }
    return out
  }

  private func capture(_ path: String, _ flash: Int, _ done: @escaping (Any?) -> Void) {
    guard let p = photo, let s = session, s.isRunning else { return done(fail("busy", "Fotoaparát neběží")) }
    let t = frames.sync { turn }
    if let c = p.connection(with: .video) {
      let o: [AVCaptureVideoOrientation] = [.portrait, .landscapeRight, .portraitUpsideDown, .landscapeLeft]
      if c.isVideoOrientationSupported { c.videoOrientation = o[t] }
      if front && c.isVideoMirroringSupported {
        c.automaticallyAdjustsVideoMirroring = false
        c.isVideoMirrored = true // stejne jako v hledacku
      }
    }
    let set = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
    let mode: AVCaptureDevice.FlashMode = flash == 2 ? .on : (flash == 1 ? .auto : .off)
    if p.supportedFlashModes.contains(mode) { set.flashMode = mode }
    set.photoQualityPrioritization = .balanced
    let id = set.uniqueID
    let shot = Shot { data, error in
      self.queue.async {
        self.shots[id] = nil
        guard let d = data else { return done(self.fail("busy", error ?? "Fotku se nepodařilo uložit")) }
        do {
          try d.write(to: URL(fileURLWithPath: path))
          done(nil)
        } catch {
          done(self.fail("busy", "Fotku se nepodařilo uložit"))
        }
      }
    }
    shots[id] = shot
    p.capturePhoto(with: set, delegate: shot)
  }
}

/// Jedna porizovana fotka.
private class Shot: NSObject, AVCapturePhotoCaptureDelegate {
  private let end: (Data?, String?) -> Void
  init(_ end: @escaping (Data?, String?) -> Void) { self.end = end }

  func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
    end(error == nil ? photo.fileDataRepresentation() : nil, error?.localizedDescription)
  }
}
