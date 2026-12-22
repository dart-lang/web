// Copyright (c) 2026, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:js_interop/js_interop.dart';
import 'package:js_interop/unsafe.dart';
import 'package:test/test.dart';

@JS('Object.freeze')
external void _freeze(JSObject object);

void main() {
  late JSObject object;
  setUp(() {
    object = JSObject();
  });

  test('isExtensible', () {
    expect(object.isExtensible, isTrue);
    object.preventExtensions();
    expect(object.isExtensible, isFalse);
  });

  test('isFrozen', () {
    expect(object.isFrozen, isFalse);
    _freeze(object);
    expect(object.isFrozen, isTrue);
  });

  test('isSealed', () {
    expect(object.isSealed, isFalse);
    object.seal();
    expect(object.isSealed, isTrue);
  });

  test('preventExtensions', () {
    object.preventExtensions();

    // https://github.com/dart-lang/sdk/issues/65319
    if (const bool.fromEnvironment('dart.tool.dart2wasm')) {
      expect(
        () => object.setProperty('foo'.toJS, 1.toJS),
        throwsA(isA<JSAny>()),
      );
    } else {
      object.setProperty('foo'.toJS, 1.toJS);
      expect(object.hasOwnProperty('foo'.toJS), isFalse);
    }
  });

  test('seal', () {
    object.setProperty('foo'.toJS, 1.toJS);
    object.seal();
    expect(object.hasOwnProperty('foo'.toJS), isTrue);

    // https://github.com/dart-lang/sdk/issues/65319
    if (const bool.fromEnvironment('dart.tool.dart2wasm')) {
      expect(() => object.delete('foo'.toJS), throwsA(isA<JSAny>()));
    } else {
      object.delete('foo'.toJS);
      expect(object.hasOwnProperty('foo'.toJS), isTrue);
    }
  });
}
