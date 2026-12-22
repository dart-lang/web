// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:js_interop';

@JS('Object.isExtensible')
external bool _isExtensible(JSObject object);

@JS('Object.isFrozen')
external bool _isFrozen(JSObject object);

@JS('Object.isSealed')
external bool _isSealed(JSObject object);

@JS('Object.preventExtensions')
external void _preventExtensions(JSObject object);

@JS('Object.seal')
external void _seal(JSObject object);

/// Additional instance methods for the `dart:js_interop` [JSObject]
/// type.
extension JSObjectExtension on JSObject {
  /// See [`Object.isExtensible()`].
  ///
  /// [`Object.isExtensible()`]: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Object/isExtensible
  bool get isExtensible => _isExtensible(this);

  /// See [`Object.isFrozen()`].
  ///
  /// [`Object.isFrozen()`]: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Object/isFrozen
  bool get isFrozen => _isFrozen(this);

  /// See [`Object.isSealed()`].
  ///
  /// [`Object.isSealed()`]: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Object/isSealed
  bool get isSealed => _isSealed(this);

  /// See [`Object.preventExtensions()`].
  ///
  /// [`Object.preventExtension()`]: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Object/preventExtensions
  void preventExtensions() => _preventExtensions(this);

  /// See [`Object.seal()`].
  ///
  /// [`Object.seal()`]: https://developer.mozilla.org/en-US/docs/Web/JavaScript/Reference/Global_Objects/Object/seal
  void seal() => _seal(this);
}
