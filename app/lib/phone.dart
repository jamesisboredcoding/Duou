import 'package:flutter/services.dart';

const _channel = MethodChannel('duou/phone');

/// Runs a phone tool call from the server on this device (MainActivity.kt does the work).
Future<({bool ok, String text})> onPhone(Map<String, dynamic> args) async {
  try {
    return (ok: true, text: await _channel.invokeMethod<String>('run', args) ?? 'Done.');
  } on PlatformException catch (e) {
    return (ok: false, text: e.message ?? e.code);
  } on MissingPluginException {
    return (ok: false, text: 'This phone can\'t do that yet: only the Android app can.');
  }
}
