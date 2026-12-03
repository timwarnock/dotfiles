import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import IOKit.hid
import Vision

let VENDOR_ID = 0x413c
let PRODUCT_ID = 0xd001
let SENSOR_REPORT_ID: UInt32 = 1
let PRESENCE_OFFSET = 13
let PROXIMITY_OFFSET = 5
let REPORTING_STATE_BYTE = 2
let POWER_STATE_BYTE = 3
let REPORT_INTERVAL_OFFSET = 5
let MIN_REPORT_INTERVAL_OFFSET = 9
let ALL_EVENTS: UInt8 = 2
let FULL_POWER: UInt8 = 2
let CAMERA_NAME_HINT = "WB7022"
let CAMERA_WARMUP_SECONDS: TimeInterval = 1.0
let KEEP_PHOTOS = 21
let PHOTO_ROOT = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/desk-snapshots")
let LOCKED_DIR = PHOTO_ROOT.appendingPathComponent("locked")
let UNLOCKED_DIR = PHOTO_ROOT.appendingPathComponent("unlocked")
let PHOTO_NAME = try! NSRegularExpression(pattern: "^\\d{4}-\\d{2}-\\d{2}_\\d{2}-\\d{2}-\\d{2}\\.jpg$")
let LOGIN_FRAMEWORK = "/System/Library/PrivateFrameworks/login.framework/Versions/Current/login"
let MIN_UPPER_BODY_HEIGHT: CGFloat = 0.4
let MIN_FACE_HEIGHT: CGFloat = 0.12
let STALL_SECONDS_KEY = "stallSeconds"
let DEFAULT_STALL_SECONDS: TimeInterval = 5
let SEATED_LIMIT_KEY = "seatedLimitMillimeters"
let DEFAULT_SEATED_LIMIT: UInt32 = 900
let READINGS_TO_CHECK = 3
let RESET_BELOW_KEY = "resetBelowMillimeters"
let DEFAULT_RESET_BELOW: UInt32 = 800
let LOG_READINGS_KEY = "logReadings"
let LOG_MAX_BYTES = 500_000

enum PhotoKind: String {
    case check = "check"
    case unlocked = "unlock"
}

var sensor: IOHIDDevice? = nil
var lastReadingAt = Date()
var present: Bool? = nil
var farReadings = 0
var checked = false
var screenIsLocked = false
var deskDisplays = Set<String>()
var awaitingUnlockPhoto = false
var wantedPhoto: PhotoKind? = nil
var capturing = false
var retryAfterCapture = false
var session: AVCaptureSession? = nil
let sessionQueue = DispatchQueue(label: "deskwatch.camera")

func stamp(_ format: String) -> String {
    let f = DateFormatter()
    f.dateFormat = format
    return f.string(from: Date())
}

func log(_ message: String) {
    print("\(stamp("yyyy-MM-dd HH:mm:ss")) \(message)")
}

// launchd sends stdout and stderr to the log file. Past LOG_MAX_BYTES, keep the newest half, cut at a line.
func trimLog() {
    fflush(stdout)
    var info = stat()
    guard fstat(STDOUT_FILENO, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size > LOG_MAX_BYTES else { return }
    var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
    guard fcntl(STDOUT_FILENO, F_GETPATH, &path) != -1,
          let data = FileManager.default.contents(atPath: String(cString: path)) else { return }
    let tail = data.suffix(LOG_MAX_BYTES / 2)
    let kept = tail.firstIndex(of: UInt8(ascii: "\n")).map { tail[($0 + 1)...] } ?? tail
    ftruncate(STDOUT_FILENO, 0)
    lseek(STDOUT_FILENO, 0, SEEK_SET)
    kept.withUnsafeBytes { _ = write(STDOUT_FILENO, $0.baseAddress, $0.count) }
    lseek(STDERR_FILENO, 0, SEEK_END)
    log("log trimmed: kept the newest \(kept.count) bytes")
}

func hex(_ result: IOReturn) -> String {
    String(format: "0x%08x", result)
}

func u32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
    UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
}

func seatedLimit() -> UInt32 {
    let value = UserDefaults.standard.integer(forKey: SEATED_LIMIT_KEY)
    return value > 0 ? UInt32(value) : DEFAULT_SEATED_LIMIT
}

func resetBelow() -> UInt32 {
    let value = UserDefaults.standard.integer(forKey: RESET_BELOW_KEY)
    return value > 0 ? UInt32(value) : DEFAULT_RESET_BELOW
}

func stallSeconds() -> TimeInterval {
    let value = UserDefaults.standard.double(forKey: STALL_SECONDS_KEY)
    return value > 0 ? value : DEFAULT_STALL_SECONDS
}

func lockScreen() {
    typealias LockFunction = @convention(c) () -> Int32
    guard let handle = dlopen(LOGIN_FRAMEWORK, RTLD_NOW), let symbol = dlsym(handle, "SACLockScreenImmediate") else {
        log("lock failed: lock function not found")
        return
    }
    log("locked (result \(unsafeBitCast(symbol, to: LockFunction.self)()))")
}

func externalDisplays() -> Set<String> {
    var count: UInt32 = 0
    guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return [] }
    var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
    guard CGGetOnlineDisplayList(count, &ids, &count) == .success else { return [] }
    return Set(ids.prefix(Int(count)).filter { CGDisplayIsBuiltin($0) == 0 }.map {
        "\(CGDisplayVendorNumber($0))-\(CGDisplayModelNumber($0))-\(CGDisplaySerialNumber($0))"
    })
}

func rememberDeskDisplays() {
    let new = externalDisplays().subtracting(deskDisplays)
    guard !new.isEmpty else { return }
    deskDisplays.formUnion(new)
    log("desk monitor remembered: \(new.sorted().joined(separator: ", "))")
}

func atDesk() -> Bool {
    !externalDisplays().isDisjoint(with: deskDisplays)
}

// Sensor

func readReport(_ device: IOHIDDevice, _ type: IOHIDReportType) -> (IOReturn, [UInt8]) {
    var buffer = [UInt8](repeating: 0, count: 256)
    var length = CFIndex(buffer.count)
    let result = IOHIDDeviceGetReport(device, type, CFIndex(SENSOR_REPORT_ID), &buffer, &length)
    return (result, Array(buffer.prefix(Int(length))))
}

func describeSettings(_ feature: [UInt8]) -> String {
    "reporting \(feature[REPORTING_STATE_BYTE]), power \(feature[POWER_STATE_BYTE]), report interval \(u32(feature, REPORT_INTERVAL_OFFSET))ms (minimum \(u32(feature, MIN_REPORT_INTERVAL_OFFSET))ms)"
}

func startSensor(_ device: IOHIDDevice) {
    let (readResult, current) = readReport(device, kIOHIDReportTypeFeature)
    guard readResult == kIOReturnSuccess, current.count > MIN_REPORT_INTERVAL_OFFSET + 3 else {
        log("sensor start failed: settings unreadable (\(hex(readResult)))")
        return
    }
    var feature = current
    feature[POWER_STATE_BYTE] = FULL_POWER
    feature[REPORTING_STATE_BYTE] = ALL_EVENTS
    let writeResult = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(SENSOR_REPORT_ID), feature, feature.count)
    let (_, after) = readReport(device, kIOHIDReportTypeFeature)
    log("sensor started (\(hex(writeResult))): \(after.count > MIN_REPORT_INTERVAL_OFFSET + 3 ? describeSettings(after) : "settings unreadable")")
    lastReadingAt = Date()
    let (inputResult, input) = readReport(device, kIOHIDReportTypeInput)
    if inputResult == kIOReturnSuccess {
        handleReading(input, "start-up read")
    } else {
        log("start-up read failed (\(hex(inputResult)))")
    }
}

func checkForStall() {
    guard let device = sensor, present == true else { return }
    let silent = Date().timeIntervalSince(lastReadingAt)
    guard silent >= stallSeconds() else { return }
    log(String(format: "no readings for %.0fs while someone is present; starting the sensor again", silent))
    startSensor(device)
}

func handleReading(_ bytes: [UInt8], _ source: String) {
    guard bytes.count >= PRESENCE_OFFSET + 4, bytes[0] == SENSOR_REPORT_ID else { return }
    lastReadingAt = Date()
    let presence = u32(bytes, PRESENCE_OFFSET)
    let proximity = u32(bytes, PROXIMITY_OFFSET)
    if UserDefaults.standard.bool(forKey: LOG_READINGS_KEY) {
        log("reading (\(source)): presence \(presence), proximity \(proximity)")
    }
    guard proximity != 0 else { return }
    sensorSays(presence != 0, proximity)
}

// Might be away: the sensor says absent, or says present with the distance past the seated limit for 3 readings in a row.
// One photo decides: nobody in it locks, someone in it doesn't. The next check waits until the sensor
// flips between present and absent, or the distance drops under the reset line.

func sensorSays(_ isPresent: Bool, _ proximity: UInt32) {
    if present != isPresent {
        log("\(isPresent ? "present" : "left") (proximity \(proximity))")
        present = isPresent
        checked = false
    }
    farReadings = isPresent && proximity > seatedLimit() ? farReadings + 1 : 0
    if isPresent, proximity < resetBelow() { checked = false }
    guard !isPresent || farReadings >= READINGS_TO_CHECK, !checked, !screenIsLocked else { return }
    checked = true
    log("might be away (sensor says \(isPresent ? "present" : "absent"), proximity \(proximity)); checking with a photo")
    wantPhoto(.check)
}

func personAtDesk(_ data: Data) -> (Bool, String) {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return (true, "photo unreadable") }
    let upperBody = VNDetectHumanRectanglesRequest()
    upperBody.upperBodyOnly = true
    let faces = VNDetectFaceRectanglesRequest()
    do {
        try VNImageRequestHandler(cgImage: image, options: [:]).perform([upperBody, faces])
    } catch {
        return (true, "detection failed: \(error.localizedDescription)")
    }
    let bodyHeights = (upperBody.results ?? []).map { $0.boundingBox.height }
    let faceHeights = (faces.results ?? []).map { $0.boundingBox.height }
    let found = bodyHeights.contains { $0 >= MIN_UPPER_BODY_HEIGHT } || faceHeights.contains { $0 >= MIN_FACE_HEIGHT }
    let heights = { (values: [CGFloat]) in values.isEmpty ? "none" : values.map { String(format: "%.2f", $0) }.joined(separator: " ") }
    return (found, "head-and-shoulders heights \(heights(bodyHeights)); face heights \(heights(faceHeights))")
}

// Screen lock and unlock

func screenUnlocked() {
    screenIsLocked = false
    guard awaitingUnlockPhoto else { return }
    awaitingUnlockPhoto = false
    guard atDesk() else {
        log("unlocked away from the desk monitor; no unlock photo")
        return
    }
    wantPhoto(.unlocked)
}

func screenLocked() {
    screenIsLocked = true
    dropPhoto("the screen locked")
}

// Photos

func pruneOldPhotos(_ dir: URL) {
    let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? [])
        .filter { PHOTO_NAME.firstMatch(in: $0, range: NSRange($0.startIndex..., in: $0)) != nil }
        .sorted()
    for name in names.dropLast(KEEP_PHOTOS) {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
    }
}

func save(_ data: Data, _ dir: URL) {
    let file = dir.appendingPathComponent("\(stamp("yyyy-MM-dd_HH-mm-ss")).jpg")
    do {
        try data.write(to: file)
        log("photo saved: \(file.path)")
        pruneOldPhotos(dir)
    } catch {
        log("photo not saved: \(error.localizedDescription)")
    }
}

func handlePhoto(_ data: Data) {
    guard let kind = wantedPhoto else {
        log("photo no longer wanted; discarded")
        return
    }
    wantedPhoto = nil
    switch kind {
    case .unlocked:
        save(data, UNLOCKED_DIR)
    case .check:
        let (found, detail) = personAtDesk(data)
        guard !found else {
            log("check: someone is at the desk (\(detail)); not locking, photo not kept")
            return
        }
        log("check: nobody at the desk (\(detail)); locking")
        rememberDeskDisplays()
        lockScreen()
        save(data, LOCKED_DIR)
        awaitingUnlockPhoto = true
    }
}

func dropPhoto(_ reason: String) {
    guard let kind = wantedPhoto else { return }
    wantedPhoto = nil
    log("\(kind.rawValue) photo dropped: \(reason)")
}

func isDeskCamera(_ device: AVCaptureDevice) -> Bool {
    device.localizedName.contains(CAMERA_NAME_HINT)
}

func pickCamera() -> AVCaptureDevice? {
    AVCaptureDevice.DiscoverySession(
        deviceTypes: [.external, .builtInWideAngleCamera], mediaType: .video, position: .unspecified
    ).devices.first(where: isDeskCamera)
}

final class PhotoTaker: NSObject, AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error = error {
            stopCamera("photo failed: \(error.localizedDescription); trying again when the camera reconnects")
            return
        }
        guard let data = photo.fileDataRepresentation() else {
            stopCamera("photo failed: no image data; trying again when the camera reconnects")
            return
        }
        DispatchQueue.main.async { handlePhoto(data) }
        stopCamera(nil)
    }
}

let photoTaker = PhotoTaker()

func stopCamera(_ reason: String?) {
    if let reason = reason { log(reason) }
    sessionQueue.async {
        session?.stopRunning()
        session = nil
        DispatchQueue.main.async {
            capturing = false
            if retryAfterCapture {
                retryAfterCapture = false
                startCapture()
            }
        }
    }
}

func cameraMayBeBack() {
    if capturing {
        retryAfterCapture = true
    } else {
        startCapture()
    }
}

func wantPhoto(_ kind: PhotoKind) {
    wantedPhoto = kind
    startCapture()
}

func startCapture() {
    guard let kind = wantedPhoto, !capturing else { return }
    guard let device = pickCamera() else {
        log("camera \(CAMERA_NAME_HINT) not connected; the \(kind.rawValue) photo waits for it")
        return
    }
    capturing = true
    sessionQueue.async {
        let s = AVCaptureSession()
        s.sessionPreset = .photo
        let output = AVCapturePhotoOutput()
        guard let input = try? AVCaptureDeviceInput(device: device), s.canAddInput(input), s.canAddOutput(output) else {
            stopCamera("camera \(device.localizedName) unavailable; trying again when it reconnects")
            return
        }
        s.addInput(input)
        s.addOutput(output)
        session = s
        s.startRunning()
        sessionQueue.asyncAfter(deadline: .now() + CAMERA_WARMUP_SECONDS) {
            guard output.connection(with: .video)?.isActive == true else {
                stopCamera("camera went away before the photo; trying again when it reconnects")
                return
            }
            let settings = output.availablePhotoCodecTypes.contains(.jpeg)
                ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
                : AVCapturePhotoSettings()
            if let reason = runCatchingException({ output.capturePhoto(with: settings, delegate: photoTaker) }) {
                stopCamera("photo failed: \(reason); trying again when the camera reconnects")
            }
        }
    }
}

// Start

setvbuf(stdout, nil, _IOLBF, 0)
for dir in [LOCKED_DIR, UNLOCKED_DIR] {
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
}

AVCaptureDevice.requestAccess(for: .video) { granted in log("camera access: \(granted ? "granted" : "denied")") }
log("input monitoring access: \(IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted ? "granted" : "not granted")")
log("camera: \(pickCamera()?.localizedName ?? "\(CAMERA_NAME_HINT) not connected")")
log("might be away: sensor says absent, or present with the distance past \(seatedLimit())mm for \(READINGS_TO_CHECK) readings in a row; a photo decides, and the next check waits for the sensor to flip or the distance to drop under \(resetBelow())mm")
screenIsLocked = (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool ?? false
log("screen \(screenIsLocked ? "locked" : "unlocked") at start; no photo checks while it is locked")
log("keeping the newest \(KEEP_PHOTOS) photos in \(LOCKED_DIR.path) and \(UNLOCKED_DIR.path)")

let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: VENDOR_ID, kIOHIDProductIDKey: PRODUCT_ID] as CFDictionary)
IOHIDManagerRegisterDeviceMatchingCallback(manager, { _, _, _, device in
    sensor = device
    log("sensor connected")
    rememberDeskDisplays()
    startSensor(device)
    cameraMayBeBack()
}, nil)
IOHIDManagerRegisterDeviceRemovalCallback(manager, { _, _, _, _ in
    sensor = nil
    log("sensor disconnected")
}, nil)
IOHIDManagerRegisterInputReportCallback(manager, { _, _, _, _, _, report, length in
    handleReading(Array(UnsafeBufferPointer(start: report, count: length)), "sent")
}, nil)
IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
log("sensor open: \(hex(IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))))")

NotificationCenter.default.addObserver(forName: AVCaptureDevice.wasConnectedNotification, object: nil, queue: .main) { note in
    guard let device = note.object as? AVCaptureDevice, isDeskCamera(device) else { return }
    log("camera connected: \(device.localizedName)")
    cameraMayBeBack()
}
NotificationCenter.default.addObserver(forName: AVCaptureDevice.wasDisconnectedNotification, object: nil, queue: .main) { note in
    guard let device = note.object as? AVCaptureDevice, isDeskCamera(device) else { return }
    log("camera disconnected: \(device.localizedName)")
}
DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in
    log("screen locked")
    screenLocked()
}
DistributedNotificationCenter.default().addObserver(forName: Notification.Name("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in
    log("screen unlocked")
    screenUnlocked()
}

Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
    checkForStall()
    trimLog()
}
RunLoop.main.run()
