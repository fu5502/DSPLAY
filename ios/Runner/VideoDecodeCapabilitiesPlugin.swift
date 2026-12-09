import CoreMedia
import Flutter
import VideoToolbox

/// Answers `io.github.fu5502.dsplay/device`'s `getVideoDecodeCapabilities` on iOS and tvOS.
///
/// Compiled into the iOS and tvOS Runners only — macOS keeps its own sources
/// and is deliberately left unprobed, because desktop CPUs software-decode
/// both codecs in real time and narrowing the profile there would force
/// transcodes for nothing.
class VideoDecodeCapabilitiesPlugin: NSObject, FlutterPlugin {
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "io.github.fu5502.dsplay/device",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(VideoDecodeCapabilitiesPlugin(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getVideoDecodeCapabilities":
      result([
        "hevc": VTIsHardwareDecodeSupported(kCMVideoCodecType_HEVC),
        "av1": VTIsHardwareDecodeSupported(kCMVideoCodecType_AV1),
      ])
    default:
      // The rest of `io.github.fu5502.dsplay/device` is Android-only.
      result(FlutterMethodNotImplemented)
    }
  }
}
