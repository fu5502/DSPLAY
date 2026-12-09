import 'package:flutter/services.dart';

/// Native device bridge (TV detection, device name, performance signals,
/// process-exit diagnostics). Implemented per platform under `io.github.fu5502.dsplay/device`.
const MethodChannel deviceChannel = MethodChannel('io.github.fu5502.dsplay/device');
