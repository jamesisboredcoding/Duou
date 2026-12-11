import 'dart:ffi';

import 'package:ffi/ffi.dart';

/// Which physical key, and which modifiers, type a character on a keyboard layout: libxkbcommon's answer.
/// KDE's own keysym typing adds Shift a beat late and never lifts it, so Duou presses real keys instead.
/// shortcut: ignores Caps Lock being on; check the keyboard's lock state if that ever bites.
class Keymap {
  Keymap._(this._keys);

  /// keysym → (evdev keycode, level), lowest level first. Level 1 is Shift, 2 AltGr, 3 both.
  final Map<int, (int, int)> _keys;

  static final _xkb = DynamicLibrary.open('libxkbcommon.so.0');
  static final _contextNew = _xkb.lookupFunction<Pointer<Void> Function(Int32), Pointer<Void> Function(int)>('xkb_context_new');
  static final _contextUnref = _xkb.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('xkb_context_unref');
  static final _fromNames = _xkb.lookupFunction<Pointer<Void> Function(Pointer<Void>, Pointer<Pointer<Utf8>>, Int32),
      Pointer<Void> Function(Pointer<Void>, Pointer<Pointer<Utf8>>, int)>('xkb_keymap_new_from_names');
  static final _keymapUnref = _xkb.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('xkb_keymap_unref');
  static final _min = _xkb.lookupFunction<Uint32 Function(Pointer<Void>), int Function(Pointer<Void>)>('xkb_keymap_min_keycode');
  static final _max = _xkb.lookupFunction<Uint32 Function(Pointer<Void>), int Function(Pointer<Void>)>('xkb_keymap_max_keycode');
  static final _levels = _xkb.lookupFunction<Uint32 Function(Pointer<Void>, Uint32, Uint32), int Function(Pointer<Void>, int, int)>(
      'xkb_keymap_num_levels_for_key');
  static final _syms = _xkb.lookupFunction<Int32 Function(Pointer<Void>, Uint32, Uint32, Uint32, Pointer<Pointer<Uint32>>),
      int Function(Pointer<Void>, int, int, int, Pointer<Pointer<Uint32>>)>('xkb_keymap_key_get_syms_by_level');
  static final _utf32 = _xkb.lookupFunction<Uint32 Function(Uint32), int Function(int)>('xkb_utf32_to_keysym');

  /// The keymap for one layout, like ('lt', '') or ('de', 'nodeadkeys').
  factory Keymap(String layout, [String variant = '']) {
    final ctx = _contextNew(0);
    final names = calloc<Pointer<Utf8>>(5);
    final strings = [for (final s in ['evdev', 'pc105', layout, variant, '']) s.toNativeUtf8()];
    for (var i = 0; i < 5; i++) {
      names[i] = strings[i];
    }
    final km = _fromNames(ctx, names, 0);
    final out = calloc<Pointer<Uint32>>();
    final keys = <int, (int, int)>{};
    try {
      if (km == nullptr) throw ArgumentError('Unknown keyboard layout $layout');
      for (var kc = _min(km); kc <= _max(km); kc++) {
        for (var level = 0; level < _levels(km, kc, 0) && level < 4; level++) {
          for (var i = 0, n = _syms(km, kc, 0, level, out); i < n; i++) {
            final sym = out.value[i], old = keys[sym];
            if (old == null || level < old.$2) keys[sym] = (kc - 8, level); // xkb keycodes are evdev's + 8
          }
        }
      }
    } finally {
      calloc.free(out);
      if (km != nullptr) _keymapUnref(km);
      _contextUnref(ctx);
      for (final s in strings) {
        calloc.free(s);
      }
      calloc.free(names);
    }
    return Keymap._(keys);
  }

  static int keysymOf(int codePoint) => _utf32(codePoint);

  /// The key and level that type [keysym], or null if this layout has no key for it.
  (int, int)? find(int keysym) => _keys[keysym];
}
