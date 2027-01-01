// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:math' show Point;

import 'package:test/test.dart';
import 'package:web/web.dart';

@JS('Object.is')
external bool _is(JSAny? a, JSAny? b);

void main() {
  test('instanceOfString works with package:web types', () {
    final div = document.createElement('div') as JSObject;

    expect(div.instanceOfString('bob'), false);
    expect(div.instanceOfString('HTMLDivElement'), true);
  });

  test('Converts a JS list to a dart list using JSImmutableListWrapper', () {
    final div = (document.createElement('div'))
      ..append(document.createElement('div')..textContent = '1')
      ..append(document.createElement('div')..textContent = '2')
      ..append(document.createElement('div')..textContent = '3');

    final List<Node> dartList = JSImmutableListWrapper<NodeList, Node>(
      div.querySelectorAll('div'),
    );

    // Ensure accessing length does not throw.
    expect(() => dartList.length, returnsNormally);

    // Ensure list length is correct.
    expect(dartList.length, 3);

    // Ensure accessing any arbitrary item in the list does not throw.
    expect(() => dartList[0], returnsNormally);
    expect(dartList.map((n) => n.textContent).toList(), ['1', '2', '3']);

    // Live NodeList iteration caches length without ConcurrentModificationError.
    final liveImmutable = div.childNodes.asList();
    final visited = <String?>[];
    for (final node in liveImmutable) {
      visited.add(node.textContent);
      if (visited.length == 1) {
        div.append(document.createElement('div')..textContent = '4');
      }
    }
    expect(visited, ['1', '2', '3']);

    // Bounds checks (including -1 and == length).
    expect(() => dartList[-1], throwsRangeError);
    expect(() => dartList[dartList.length], throwsRangeError);
    expect(
      () => dartList[0] = document.createElement('div'),
      throwsUnsupportedError,
    );
    expect(() => dartList.length = 0, throwsUnsupportedError);
  });

  test('modify child nodes using JSLiveNodeListWrapper', () {
    void expectNodeListEquals(List<Node> list, List<String> contents) {
      expect(list.length, contents.length);
      for (var i = 0; i < contents.length; i++) {
        expect(list[i].textContent, contents[i]);
      }
    }

    final div = (document.createElement('div'))
      ..append(document.createElement('div')..textContent = 'e1')
      ..append(document.createElement('div')..textContent = 'e2')
      ..append(document.createElement('div')..textContent = 'e3');

    final childNodesList = div.childNodesAsList;
    final childrenList = div.childrenAsList;

    // Ensure initial lists are correct.
    expectNodeListEquals(childNodesList, ['e1', 'e2', 'e3']);
    expectNodeListEquals(childrenList, ['e1', 'e2', 'e3']);

    childrenList.removeWhere((node) => node.textContent == 'e2');

    // Ensure both list were updated.
    expectNodeListEquals(childNodesList, ['e1', 'e3']);
    expectNodeListEquals(childrenList, ['e1', 'e3']);

    // add only text nodes
    childNodesList.addAll([
      document.createTextNode('t1'),
      document.createTextNode('t2'),
    ]);

    // Ensure only childNodes list changed
    expectNodeListEquals(childNodesList, ['e1', 'e3', 't1', 't2']);
    expectNodeListEquals(childrenList, ['e1', 'e3']);

    // add node via children
    childrenList.add(document.createElement('div')..textContent = 'e4');
    // add node via childNodes
    childNodesList.add(document.createElement('div')..textContent = 'e5');
    // add node directly to parent
    div.appendChild(document.createElement('div')..textContent = 'e6');

    // Ensure 3 elements were added to both lists
    expectNodeListEquals(childNodesList, [
      'e1',
      'e3',
      't1',
      't2',
      'e4',
      'e5',
      'e6',
    ]);
    expectNodeListEquals(childrenList, ['e1', 'e3', 'e4', 'e5', 'e6']);

    // replace element with text node
    childNodesList[4] = document.createTextNode('t3');

    // test retainWhere, keep Elements only
    childNodesList.retainWhere((e) => e.isA<Element>());

    // Ensure only text nodes were removed
    expectNodeListEquals(childNodesList, ['e1', 'e3', 'e5', 'e6']);
    expectNodeListEquals(childrenList, ['e1', 'e3', 'e5', 'e6']);

    // test removeRange
    childrenList.removeRange(1, 3);

    // Ensure 2 elements were removed
    expectNodeListEquals(childNodesList, ['e1', 'e6']);
    expectNodeListEquals(childrenList, ['e1', 'e6']);

    // test []= range exception
    expect(
      () => childNodesList[10] = document.createTextNode('nope'),
      throwsRangeError,
    );

    // test remove
    final removeMe = childNodesList[0];
    expect(childNodesList.remove(removeMe), true);
    expectNodeListEquals(childNodesList, ['e6']);

    // test remove with objects that are not in list
    expect(childNodesList.remove(removeMe), false);
    // ignore: collection_methods_unrelated_type
    expect(childNodesList.remove(null), false);
    // ignore: collection_methods_unrelated_type
    expect(childNodesList.remove('test'), false);

    final differentParentDiv = document.createElement('div');
    document.createElement('div').append(differentParentDiv);
    expect(childNodesList.remove(differentParentDiv), false);

    // test if nothing was removed
    expectNodeListEquals(childNodesList, ['e6']);

    final newTextNodes = [
      document.createTextNode('t3'),
      document.createTextNode('t4'),
    ];
    final newDiv = (document.createElement('div'))
      ..append(document.createElement('div')..textContent = 'e7')
      ..append(document.createElement('div')..textContent = 'e8');

    // adding text nodes via addAll
    childNodesList.addAll(newTextNodes);
    expectNodeListEquals(childNodesList, ['e6', 't3', 't4']);
    expectNodeListEquals(childrenList, ['e6']);

    // adding div nodes from other element
    childrenList.addAll(newDiv.childrenAsList);
    expectNodeListEquals(childNodesList, ['e6', 't3', 't4', 'e7', 'e8']);
    expectNodeListEquals(childrenList, ['e6', 'e7', 'e8']);

    // adding from self: childNodes is a no-op; children re-appends elements.
    childNodesList.addAll(div.childNodesAsList);
    expectNodeListEquals(childNodesList, ['e6', 't3', 't4', 'e7', 'e8']);
    childrenList.addAll(div.childrenAsList);
    expectNodeListEquals(childNodesList, ['t3', 't4', 'e6', 'e7', 'e8']);
    expectNodeListEquals(childrenList, ['e6', 'e7', 'e8']);

    // insertAll from self at index < length throws ArgumentError.
    expect(
      () => childrenList.insertAll(0, div.childrenAsList),
      throwsArgumentError,
    );
    expect(
      () => childNodesList.insertAll(0, div.childNodesAsList),
      throwsArgumentError,
    );

    // insertAll test
    childNodesList.insertAll(1, [
      document.createTextNode('t5'),
      document.createTextNode('t6'),
    ]);
    expectNodeListEquals(childNodesList, [
      't3',
      't5',
      't6',
      't4',
      'e6',
      'e7',
      'e8',
    ]);
    expectNodeListEquals(childrenList, ['e6', 'e7', 'e8']);

    // childrenAsList.clear() removes all child nodes (including text nodes).
    childrenList.clear();
    expectNodeListEquals(childNodesList, []);
    expectNodeListEquals(childrenList, []);

    // childNodesAsList.clear() also removes all child nodes.
    div
      ..append(document.createTextNode('t'))
      ..append(document.createElement('div'));
    childNodesList.clear();
    expectNodeListEquals(childNodesList, []);
    expectNodeListEquals(childrenList, []);
  });

  test('live list edge cases and dart:html alignment', () {
    List<String?> texts(List<Node> list) =>
        list.map((n) => n.textContent).toList();

    final text = document.createTextNode('t1');
    final e1 = document.createElement('div')..textContent = 'e1';
    final e2 = document.createElement('div')..textContent = 'e2';
    final div = document.createElement('div')
      ..append(text)
      ..append(e1)
      ..append(e2);

    // childrenAsList.contains / remove ignore non-Element child nodes.
    expect(texts(div.childNodesAsList), ['t1', 'e1', 'e2']);
    expect(div.childrenAsList.contains(text), isFalse);
    expect(div.childrenAsList.remove(text), isFalse);
    expect(div.childrenAsList.contains(e1), isTrue);
    expect(texts(div.childNodesAsList), ['t1', 'e1', 'e2']);

    // addAll / insertAll from another element's childrenAsList move only
    // Elements, leaving the source's text nodes behind.
    expect(texts(div.childNodesAsList), ['t1', 'e1', 'e2']);
    final other1 = document.createElement('div')
      ..append(document.createTextNode('ot1'))
      ..append(document.createElement('div')..textContent = 'oe1')
      ..append(document.createTextNode('ot2'))
      ..append(document.createElement('div')..textContent = 'oe2');
    div.childrenAsList.addAll(other1.childrenAsList);
    expect(texts(other1.childNodesAsList), ['ot1', 'ot2']);
    expect(texts(div.childNodesAsList), ['t1', 'e1', 'e2', 'oe1', 'oe2']);

    final other2 = document.createElement('div')
      ..append(document.createTextNode('ot3'))
      ..append(document.createElement('div')..textContent = 'oe3');
    div.childrenAsList.insertAll(0, other2.childrenAsList);
    expect(texts(other2.childNodesAsList), ['ot3']);
    expect(texts(div.childNodesAsList), [
      't1',
      'oe3',
      'e1',
      'e2',
      'oe1',
      'oe2',
    ]);

    // HTMLCollectionListWrapper.insertAll at index == length delegates to
    // addAll.
    expect(texts(div.childrenAsList), ['oe3', 'e1', 'e2', 'oe1', 'oe2']);
    div.childrenAsList.insertAll(div.childrenAsList.length, [
      document.createElement('div')..textContent = 'e3',
    ]);
    expect(texts(div.childrenAsList), ['oe3', 'e1', 'e2', 'oe1', 'oe2', 'e3']);

    // NodeListListWrapper.addAll / insertAll fast path moves all child nodes.
    expect(texts(div.childNodesAsList), [
      't1',
      'oe3',
      'e1',
      'e2',
      'oe1',
      'oe2',
      'e3',
    ]);
    final other3 = document.createElement('div')
      ..append(document.createTextNode('ot4'))
      ..append(document.createElement('div')..textContent = 'oe4');
    div.childNodesAsList.addAll(other3.childNodesAsList);
    expect(texts(other3.childNodesAsList), isEmpty);

    final other4 = document.createElement('div')
      ..append(document.createTextNode('ot5'))
      ..append(document.createElement('div')..textContent = 'oe5');
    div.childNodesAsList.insertAll(0, other4.childNodesAsList);
    expect(texts(other4.childNodesAsList), isEmpty);

    div.childNodesAsList.insertAll(
      div.childNodesAsList.length,
      div.childNodesAsList,
    );
    expect(texts(div.childNodesAsList), [
      'ot5',
      'oe5',
      't1',
      'oe3',
      'e1',
      'e2',
      'oe1',
      'oe2',
      'e3',
      'ot4',
      'oe4',
    ]);

    // Shrinking length removes trailing items; invalid bounds throw.
    div.childNodesAsList.length = 9; // drops 'ot4', 'oe4'
    div.childrenAsList.length = 6; // drops 'e3'
    expect(texts(div.childNodesAsList), [
      'ot5',
      'oe5',
      't1',
      'oe3',
      'e1',
      'e2',
      'oe1',
      'oe2',
    ]);

    for (final list in <List<Node>>[div.childrenAsList, div.childNodesAsList]) {
      expect(() => list[-1], throwsRangeError);
      expect(() => list[list.length], throwsRangeError);
      expect(() => list[-1] = document.createElement('div'), throwsRangeError);
      expect(
        () => list[list.length] = document.createElement('div'),
        throwsRangeError,
      );
      expect(() => list.length = -1, throwsRangeError);
      expect(() => list.length = list.length + 1, throwsUnsupportedError);
    }

    // Unsupported in-place mutators throw UnsupportedError.
    for (final list in <List<Node>>[div.childrenAsList, div.childNodesAsList]) {
      for (final op in <void Function()>[
        list.sort,
        list.shuffle,
        () => list.setAll(0, []),
        () => list.setRange(0, 0, []),
        () => list.replaceRange(0, 0, []),
        () => list.fillRange(0, 0),
      ]) {
        expect(op, throwsUnsupportedError);
      }
    }

    // childrenAsList.iterator is a snapshot, so mutation during iteration
    // works.
    expect(texts(div.childNodesAsList), [
      'ot5',
      'oe5',
      't1',
      'oe3',
      'e1',
      'e2',
      'oe1',
      'oe2',
    ]);
    final removed = <String?>[];
    for (final child in div.childrenAsList) {
      removed.add(child.textContent);
      child.remove();
    }
    expect(removed, ['oe5', 'oe3', 'e1', 'e2', 'oe1', 'oe2']);
    expect(texts(div.childNodesAsList), ['ot5', 't1']);
  });

  test('MouseEvent.offset and MouseEvent.movement are points', () {
    final target = HTMLDivElement()
      ..style.cssText =
          'position: fixed; left: 5px; top: 7px; width: 50px; height: 50px';
    document.body!.appendChild(target);
    addTearDown(() => document.body!.removeChild(target));

    Point? offset;
    target.addEventListenerWithFunction(
      'pointermove',
      (MouseEvent event) => offset = event.offset,
    );
    final MouseEvent event = PointerEvent(
      'pointermove',
      PointerEventInit(clientX: 15, clientY: 27, movementX: 3, movementY: 4),
    );
    target.dispatchEvent(event);

    expect(offset, const Point(10, 20));
    expect(event.movement, const Point(3, 4));
  });

  test('Touch points are rounded to integers', () {
    final touch = Touch(
      TouchInit(
        identifier: 1,
        target: document.body!,
        clientX: 1.4,
        clientY: 2.5,
        pageX: 3.6,
        pageY: -4.5,
        screenX: 5.5,
        screenY: 6,
      ),
    );
    expect(touch.clientRounded, const Point(1, 3));
    expect(touch.pageRounded, const Point(4, -5));
    expect(touch.screenRounded, const Point(6, 6));
    expect(touch.clientRounded.x, isA<int>());
  }, skip: !TouchEventExtension.supported);

  test('removeEventListenerWithFunction removes an added listener', () {
    final target = HTMLDivElement();
    var calls = 0;
    void listener(Event event) => calls++;

    target.addEventListenerWithFunction('custom', listener);
    // Adding the same function again adds no second listener, and `null` is a
    // no-op.
    target.addEventListenerWithFunction('custom', listener);
    target.addEventListenerWithFunction('custom', null);
    target.dispatchEvent(Event('custom'));
    expect(calls, 1);

    // A function that was never added, and no function at all: nothing to
    // remove.
    target.removeEventListenerWithFunction('custom', (Event event) => calls++);
    target.removeEventListenerWithFunction('custom', null);
    target.dispatchEvent(Event('custom'));
    expect(calls, 2);

    target.removeEventListenerWithFunction('custom', listener);
    target.dispatchEvent(Event('custom'));
    expect(calls, 2);

    // A capturing listener is a listener of its own.
    target.addEventListenerWithFunction('custom', listener, true);
    target.removeEventListenerWithFunction('custom', listener);
    target.dispatchEvent(Event('custom'));
    expect(calls, 3);
    target.removeEventListenerWithFunction('custom', listener, true);
    target.dispatchEvent(Event('custom'));
    expect(calls, 3);

    // The same function on another target and for another type.
    final other = HTMLDivElement()
      ..addEventListenerWithFunction('custom', listener)
      ..addEventListenerWithFunction('other', listener);
    other.removeEventListenerWithFunction('custom', listener);
    other.dispatchEvent(Event('custom'));
    expect(calls, 3);
    other.dispatchEvent(Event('other'));
    expect(calls, 4);
  });

  test('attributesAsMap setter replaces all attributes', () {
    final div = HTMLDivElement()
      ..setAttribute('a', '1')
      ..setAttribute('b', '2');

    div.attributesAsMap = {'b': '3', 'c': '4'};
    expect(div.attributesAsMap, {'b': '3', 'c': '4'});
    expect(div.hasAttribute('a'), isFalse);

    // Self-assignment from the live map preserves attributes.
    div.attributesAsMap = div.attributesAsMap;
    expect(div.attributesAsMap, {'b': '3', 'c': '4'});

    // In a cascade, as `dart:html` code often sets `attributes`.
    final span = HTMLSpanElement()..attributesAsMap = {'title': 'tip'};
    expect(span.title, 'tip');

    div.attributesAsMap = {};
    expect(div.attributes.length, 0);
  });

  test('datasetAsMap getter and setter manage data attributes', () {
    final div = HTMLDivElement()
      ..id = 'kept'
      ..setAttribute('data-old', '1')
      ..setAttribute('data-both', '2');

    div.datasetAsMap = {'both': '3', 'newName': '4'};
    // `HTMLElement.dataset` is the `DOMStringMap` of the browser.
    expect(div.dataset['both'], '3');
    expect(div.dataset['newName'], '4');
    expect(div.datasetAsMap, {'both': '3', 'newName': '4'});
    expect(div.getAttribute('data-new-name'), '4');
    expect(div.hasAttribute('data-old'), isFalse);
    // Other attributes are kept.
    expect(div.id, 'kept');

    // Self-assignment from the live map preserves data attributes.
    div.datasetAsMap = div.datasetAsMap;
    expect(div.datasetAsMap, {'both': '3', 'newName': '4'});

    div.datasetAsMap = {};
    expect(div.datasetAsMap, isEmpty);
    expect(div.id, 'kept');
  });

  test('filesAsList setter sets the files of a file input', () {
    File file(String name) => File(['contents'.toJS].toJS, name);
    final input = HTMLInputElement()..type = 'file';
    expect(input.filesAsList, isEmpty);

    input.filesAsList = [file('a.txt'), file('b.txt')];
    expect(input.files!.length, 2);
    expect(input.filesAsList!.map((file) => file.name), ['a.txt', 'b.txt']);

    // As when setting `files`, `null` changes nothing.
    input.filesAsList = null;
    expect(input.files!.length, 2);

    input.filesAsList = [];
    expect(input.files!.length, 0);
  });

  test('DOMStringList.asList and Location.ancestorOriginsAsList', () {
    final origins = window.location.ancestorOriginsAsList;
    if (origins == null) {
      // Firefox has no `ancestorOrigins`.
      return;
    }
    final list = window.location.ancestorOrigins;
    expect(origins, hasLength(list.length));
    expect(origins, list.asList());
    expect(() => origins.add('https://example.org'), throwsUnsupportedError);
  });

  test(
    'Geolocation.getCurrentPositionFuture forwards options and results',
    () async {
      PositionOptions? lastOptions;
      late void Function(
        JSFunction success,
        JSFunction error,
        PositionOptions options,
      )
      handler;

      final geolocation = JSObject();
      geolocation['getCurrentPosition'] =
          ((JSFunction success, JSFunction error, PositionOptions options) {
            lastOptions = options;
            handler(success, error, options);
          }).toJS;
      final geo = geolocation as Geolocation;

      final fakePosition = JSObject() as GeolocationPosition;
      handler = (success, _, _) => success.callAsFunction(null, fakePosition);
      final position = await geo.getCurrentPositionFuture(
        enableHighAccuracy: true,
        timeout: const Duration(milliseconds: 500),
        maximumAge: const Duration(seconds: 2),
      );
      expect(position, fakePosition);
      expect(lastOptions!.enableHighAccuracy, isTrue);
      expect(lastOptions!.timeout, 500);
      expect(lastOptions!.maximumAge, 2000);

      // Omitted options are not set on `PositionOptions`.
      await geo.getCurrentPositionFuture();
      expect(lastOptions!.has('enableHighAccuracy'), isFalse);
      expect(lastOptions!.has('timeout'), isFalse);
      expect(lastOptions!.has('maximumAge'), isFalse);

      // Error callback completes the future with an error.
      final fakeError = JSObject() as GeolocationPositionError;
      handler = (_, error, _) => error.callAsFunction(null, fakeError);
      await expectLater(geo.getCurrentPositionFuture(), throwsA(fakeError));

      // Synchronous throw completes the future with an error.
      handler = (_, _, _) => throw StateError('sync failure');
      await expectLater(geo.getCurrentPositionFuture(), throwsStateError);
    },
  );

  test(
    'Geolocation.watchPositionStream watches on listen and clears on cancel',
    () async {
      JSFunction? onSuccess;
      JSFunction? onError;
      PositionOptions? lastOptions;
      int? clearedId;
      var watchCalls = 0;

      final geolocation = JSObject();
      geolocation['watchPosition'] =
          ((JSFunction success, JSFunction error, PositionOptions options) {
            watchCalls++;
            onSuccess = success;
            onError = error;
            lastOptions = options;
            return 42;
          }).toJS;
      geolocation['clearWatch'] = ((int id) {
        clearedId = id;
      }).toJS;

      final stream = (geolocation as Geolocation).watchPositionStream(
        enableHighAccuracy: false,
        timeout: const Duration(milliseconds: 250),
        maximumAge: const Duration(seconds: 1),
      );
      expect(watchCalls, 0);

      final events = <Object>[];
      final subscription = stream.listen(events.add, onError: events.add);
      expect(watchCalls, 1);
      expect(lastOptions!.enableHighAccuracy, isFalse);
      expect(lastOptions!.timeout, 250);
      expect(lastOptions!.maximumAge, 1000);

      final pos1 = JSObject() as GeolocationPosition;
      final err = JSObject() as GeolocationPositionError;
      final pos2 = JSObject() as GeolocationPosition;
      onSuccess!.callAsFunction(null, pos1);
      onError!.callAsFunction(null, err);
      onSuccess!.callAsFunction(null, pos2);
      expect(events, [pos1, err, pos2]);

      await subscription.cancel();
      expect(clearedId, 42);
    },
  );

  test('Dimension is exported', () {
    expect(Dimension.css('12.5px').value, 12.5);
    expect(Dimension.px(5).toString(), '5px');

    final div = HTMLDivElement();
    document.body!.appendChild(div);
    addTearDown(() => document.body!.removeChild(div));
    expect(
      () => div.borderEdge.width = Dimension.px(5),
      throwsUnsupportedError,
    );
  });

  test('responseHeaders transforms headers into a map', () async {
    final request = XMLHttpRequest()
      ..open('GET', 'www.google.com')
      ..send();

    await request.onLoad.first;

    expect(
      request.responseHeaders,
      allOf(
        containsPair('content-length', '10'),
        containsPair('content-type', 'text/plain; charset=utf-8'),
        containsPair('x-content-type-options', 'nosniff'),
        containsPair('x-frame-options', 'SAMEORIGIN'),
        containsPair('x-xss-protection', '1; mode=block'),
      ),
    );
  });

  test('cross-origin windows and locations can be accessed safely', () {
    // TODO(https://github.com/dart-lang/test/issues/2282): For some reason,
    // running `dart test` doesn't flag violations of same-origin policy,
    // allowing any unsafe accesses. When tested with `--pause-after-load` and
    // single stepped, however, the test correctly flags violations. Figure out
    // why and make this test always respect same-origin policy. Add some tests
    // to ensure that violations are being handled properly.
    const url = 'https://www.google.com';
    const url2 = 'https://www.example.org';

    void testCommon(CrossOriginWindow crossOriginWindow) {
      expect(crossOriginWindow.length, 0);
      expect(crossOriginWindow.closed, false);
      // We can't add an event listener on a cross-origin window, so just test
      // that a message can be sent without any errors.
      crossOriginWindow.postMessage('hello world'.toJS);
      crossOriginWindow.postMessage('hello world'.toJS, url.toJS);
      crossOriginWindow.postMessage('hello world'.toJS, url.toJS, JSArray());
      crossOriginWindow.location!.replace(url2);
      crossOriginWindow.location!.href = url;
      crossOriginWindow.blur();
      crossOriginWindow.focus();
      crossOriginWindow.close();
    }

    final openedWindow = window.openCrossOrigin(url)!;
    // Use `Object.is` to test that values can be passed to interop.
    expect(_is(openedWindow.opener!.unsafeWindow, window), true);
    expect(
      _is(openedWindow.top!.unsafeWindow, openedWindow.unsafeWindow),
      true,
    );
    expect(
      _is(openedWindow.parent!.unsafeWindow, openedWindow.unsafeWindow),
      true,
    );
    expect(
      _is(openedWindow.opener!.location!.unsafeLocation, window.location),
      true,
    );
    expect(
      _is(
        openedWindow.opener!.parent?.unsafeWindow,
        window.parentCrossOrigin?.unsafeWindow,
      ),
      true,
    );
    expect(
      _is(
        openedWindow.opener!.top?.unsafeWindow,
        window.topCrossOrigin?.unsafeWindow,
      ),
      true,
    );
    expect(
      openedWindow.opener!.opener?.unsafeWindow,
      window.openerCrossOrigin?.unsafeWindow,
    );
    testCommon(openedWindow);
    expect(openedWindow.closed, true);

    final iframe = HTMLIFrameElement();
    iframe.src = url;
    document.body!.append(iframe);
    final contentWindow = iframe.contentWindowCrossOrigin!;
    expect(contentWindow.opener, null);
    expect(
      _is(contentWindow.top?.unsafeWindow, window.topCrossOrigin?.unsafeWindow),
      true,
    );
    expect(_is(contentWindow.parent!.unsafeWindow, window), true);
    expect(
      _is(contentWindow.parent!.location!.unsafeLocation, window.location),
      true,
    );
    expect(
      _is(
        contentWindow.parent!.parent?.unsafeWindow,
        window.parentCrossOrigin?.unsafeWindow,
      ),
      true,
    );
    expect(
      _is(
        contentWindow.parent!.top?.unsafeWindow,
        window.topCrossOrigin?.unsafeWindow,
      ),
      true,
    );
    expect(
      _is(
        contentWindow.parent!.opener?.unsafeWindow,
        window.openerCrossOrigin?.unsafeWindow,
      ),
      true,
    );
    testCommon(contentWindow);
    // `close` on a `contentWindow` does nothing.
    expect(contentWindow.closed, false);
  });

  test('converts from a JS to a Dart URL', () {
    final url = URL('https://foo:bar@example.org:1234/path?query#fragment')
        .toDart;
    expect(url.scheme, equals('https'));
    expect(url.userInfo, equals('foo:bar'));
    expect(url.host, equals('example.org'));
    expect(url.port, equals(1234));
    expect(url.path, equals('/path'));
    expect(url.query, equals('query'));
    expect(url.fragment, equals('fragment'));
  });

  test('converts from a Dart to a JS URL', () {
    final url = Uri.parse(
      'https://foo:bar@example.org:1234/path?query#fragment',
    ).toJS;
    expect(url.protocol, equals('https:'));
    expect(url.username, equals('foo'));
    expect(url.password, equals('bar'));
    expect(url.hostname, equals('example.org'));
    expect(url.port, equals('1234'));
    expect(url.pathname, equals('/path'));
    expect(url.search, equals('?query'));
    expect(url.hash, equals('#fragment'));
  });

  test('Uri.toJS throws an ArgumentError for a relative URL', () {
    expect(() => Uri.parse('/path').toJS, throwsArgumentError);
  });

  test('createBlob', () {
    final blob = BlobExtension.createBlob(['blob'], 'text/plain');
    expect(blob.type, 'text/plain');
    expect(blob.size, 4);
  });

  test('requestAnimationFrameBindZone', () async {
    final completer = Completer<void>();
    final testZone = Zone.current.fork();

    testZone.run(() {
      window.requestAnimationFrameBindZone((num timestamp) {
        expect(Zone.current, testZone);
        completer.complete();
      });
    });

    await completer.future;
  });

  group('EventStreamProvider and stream type casting', () {
    test('works with explicit correct types (Event and MouseEvent)', () async {
      final div = document.createElement('div') as HTMLElement;
      document.body!.append(div);

      var eventFired = false;

      // Use the generic Element.clickEvent which yields Web's Event.
      final subscription = const EventStreamProvider<Event>('click')
          .forElement(div)
          .listen((Event e) {
            eventFired = true;
          });

      div.click();

      // Give the event loop a moment
      await Future<void>.delayed(Duration.zero);
      expect(eventFired, isTrue);

      await subscription.cancel();
      div.remove();
    });

    test(
      'works when listener is dynamically typed as Function(dynamic)',
      () async {
        final div = document.createElement('div') as HTMLElement;
        document.body!.append(div);

        var eventFired = false;

        // Listener takes 'dynamic'. Our fix checked `is void Function(Event)`.
        final subscription = const EventStreamProvider<Event>('click')
            .forElement(div)
            .listen(
              ((dynamic e) {
                eventFired = true;
              }) as void Function(Event),
            );

        div.click();
        await Future<void>.delayed(Duration.zero);
        expect(eventFired, isTrue);

        await subscription.cancel();
        div.remove();
      },
    );
  });

  group('Event creation helpers', () {
    test('createEvent', () {
      final event = EventExtension.createEvent('look');
      expect(event.type, 'look');
      expect(event.bubbles, true);
      expect(event.cancelable, true);
    });

    test('createCustomEvent', () {
      final event = CustomEventExtension.createCustomEvent(
        'look',
        detail: 'detail',
      );
      expect(event.type, 'look');
      expect(event.dartDetail, 'detail');
      expect(event.bubbles, true);
      expect(event.cancelable, true);

      // Test `jsify`-able `detail`.
      final event2 = CustomEventExtension.createCustomEvent(
        'look',
        detail: [0],
      );
      expect(event2.type, 'look');
      expect(event2.dartDetail, [0]);

      // Test non-`jsify`-able `detail`.
      final object = Object();
      final event3 = CustomEventExtension.createCustomEvent(
        'look',
        detail: object,
      );
      expect(event3.type, 'look');
      expect(event3.dartDetail, object);
    });

    test('createKeyboardEvent', () {
      final event = KeyboardEventExtension.createKeyboardEvent('keydown');
      expect(event.type, 'keydown');
      expect(event.bubbles, true);
      expect(event.cancelable, true);
      expect(event.ctrlKey, false);
      expect(event.altKey, false);
      expect(event.shiftKey, false);
      expect(event.metaKey, false);
    });
  });
}
