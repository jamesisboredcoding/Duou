import 'dart:io';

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

/// The web link a source points at: a URL in its text, or its name when that's a bare domain like lemona.lt.
String? sourceUrl(String name, String meta) {
  final url = RegExp(r'https?://[^\s]+').firstMatch('$meta $name')?[0];
  if (url != null) return url;
  // A host, maybe with a path: krillion.io, nytimes.com/svc/wordle.
  return RegExp(r'^[\w-]+(\.[\w-]+)*\.[a-z]{2,}(/\S*)?$', caseSensitive: false).hasMatch(name.trim()) ? 'https://${name.trim()}' : null;
}

/// Opens a web link in the browser: xdg-open on the PC, the phone's browser on Android.
Future<void> openLink(String url) async {
  if (!url.startsWith('https://') && !url.startsWith('http://')) return;
  if (Platform.isLinux) {
    await Process.start('xdg-open', [url], mode: ProcessStartMode.detached);
  } else {
    await onPhone({'action': 'open_url', 'url': url});
  }
}
