import 'package:flutter/services.dart';

/// Method channel the remote UI talks to. Calls go to the native Kotlin bridge
/// (`zangetsu/companion`) on Android. Bluetooth HID/RFCOMM stays in that
/// platform bridge.
class CompanionChannel extends MethodChannel {
  /// Creates the shared `zangetsu/companion` channel.
  const CompanionChannel() : super('zangetsu/companion');
}
