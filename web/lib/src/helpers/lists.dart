// Copyright (c) 2023, the Dart project authors.  Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'dart:collection';
import 'dart:js_interop';
import 'dart:math' show Random;

import '../dom/dom.dart';

/// `_JSList` acts as a wrapper around a JS list object providing an interface to
/// access the list items and list length while also allowing us to specify the
/// list item type from outside.
extension type _JSList<T extends JSObject>(JSObject _) implements JSObject {
  /// The **`item()`** method returns the [JSObject]
  /// at the specified index in the list.
  external T item(int index);

  /// The **`length`** read-only property indicates the number of
  /// items in a given list.
  external int get length;
}

/// A wrapper to present a JS immutable list of type `T` and list item type `U` as
/// a `List<U>`.
class JSImmutableListWrapper<T extends JSObject, U extends JSObject>
    with ListMixin<U> {
  final _JSList<U> _jsList;

  JSImmutableListWrapper(T original) : _jsList = _JSList<U>(original);

  @override
  Iterator<U> get iterator => _NodeListIterator(this);

  @override
  int get length => _jsList.length;

  @override
  U operator [](int index) {
    IndexError.check(index, length, indexable: this);
    return _jsList.item(index);
  }

  @override
  void operator []=(int index, U value) {
    throw UnsupportedError('Cannot assign element of immutable List.');
  }

  @override
  set length(int value) {
    throw UnsupportedError('Cannot resize immutable List.');
  }

  @override
  U get first {
    if (length > 0) return _jsList.item(0);
    throw StateError('No elements');
  }

  @override
  U get last {
    final len = length;
    if (len > 0) return _jsList.item(len - 1);
    throw StateError('No elements');
  }

  @override
  U get single {
    if (length > 1) throw StateError('More than one element');
    return first;
  }
}

/// This mixin exists to avoid repetition in `NodeListListWrapper` and
/// `HTMLCollectionListWrapper` It can be also used for `HTMLCollection` and
/// `NodeList` that is
/// [live](https://developer.mozilla.org/en-US/docs/Web/API/NodeList#live_vs._static_nodelists)
/// and can be safely modified at runtime. This requires an instance of `P`, a
/// container that elements would be added to or removed from.
abstract mixin class _LiveNodeListMixin<P extends Node, U extends Node> {
  P get _parent;
  _JSList<U> get _list;

  bool _isValidElement(Object? element);

  U get last;

  bool contains(Object? element) =>
      _isValidElement(element) &&
      (element as Node).parentNode.strictEquals(_parent).toDart;

  bool remove(Object? element) {
    if (contains(element)) {
      _parent.removeChild(element as Node);
      return true;
    } else {
      return false;
    }
  }

  int get length => _list.length;

  set length(int value) {
    RangeError.checkNotNegative(value, 'length');
    if (value > length) {
      throw UnsupportedError('Cannot add empty nodes.');
    }
    for (var i = length - 1; i >= value; i--) {
      _parent.removeChild(_list.item(i));
    }
  }

  U operator [](int index) {
    IndexError.check(index, length, indexable: this);
    return _list.item(index);
  }

  void operator []=(int index, U value) {
    IndexError.check(index, length, indexable: this);
    _parent.replaceChild(value, _list.item(index));
  }

  void add(U value) {
    _parent.appendChild(value);
  }

  void removeRange(int start, int end) {
    RangeError.checkValidRange(start, end, length);
    for (var i = 0; i < end - start; i++) {
      _parent.removeChild(this[start]);
    }
  }

  U removeAt(int index) {
    final result = this[index];
    _parent.removeChild(result);
    return result;
  }

  void sort([int Function(U a, U b)? compare]) {
    throw UnsupportedError('Cannot sort Node list');
  }

  void shuffle([Random? random]) {
    throw UnsupportedError('Cannot shuffle Node list');
  }

  void setAll(int index, Iterable<U> iterable) {
    throw UnsupportedError('Cannot setAll on Node list');
  }

  void setRange(int start, int end, Iterable<U> iterable, [int skipCount = 0]) {
    throw UnsupportedError('Cannot setRange on Node list');
  }

  void replaceRange(int start, int end, Iterable<U> newContents) {
    throw UnsupportedError('Cannot replaceRange on Node list');
  }

  void fillRange(int start, int end, [U? fill]) {
    // without cloning the element we would end up with one `fill` instance
    // this method does not make much sense in nodes lists
    throw UnsupportedError('Cannot fillRange on Node list');
  }

  U removeLast() {
    final result = last;
    _parent.removeChild(result);
    return result;
  }

  void removeWhere(bool Function(U element) test) {
    _filter(test, false);
  }

  void retainWhere(bool Function(U element) test) {
    _filter(test, true);
  }

  void _filter(bool Function(U element) test, bool requiredTestValue) {
    final toRemove = <U>[];
    final length = this.length;
    for (var i = 0; i < length; i++) {
      final element = this[i];
      if (test(element) != requiredTestValue) {
        toRemove.add(element);
      }
    }
    for (var element in toRemove) {
      _parent.removeChild(element);
    }
  }

  void clear() {
    while (_parent.firstChild != null) {
      _parent.removeChild(_parent.firstChild!);
    }
  }

  void insert(int index, U element) {
    if (index < 0 || index > length) {
      throw RangeError.range(index, 0, length);
    }
    if (index == length) {
      _parent.appendChild(element);
    } else {
      _parent.insertBefore(element, this[index]);
    }
  }
}

/// Iterates [NodeListListWrapper] and [JSImmutableListWrapper]. Compared to
/// default `ListIterator`, this iterator skips `length` check for
/// `ConcurrentModificationError` to improve performance in WASM.
class _NodeListIterator<E> implements Iterator<E> {
  final Iterable<E> _iterable;
  final int _length;
  int _index;
  E? _current;

  _NodeListIterator(Iterable<E> iterable)
    : _iterable = iterable,
      _length = iterable.length,
      _index = 0;

  @override
  E get current => _current!;

  @override
  @pragma('vm:prefer-inline')
  @pragma('wasm:prefer-inline')
  bool moveNext() {
    if (_index >= _length) {
      _current = null;
      return false;
    } else {
      _current = _iterable.elementAt(_index);
      _index++;
      return true;
    }
  }
}

/// Wrapper for `HTMLCollection` returned from `children` that implements
/// modifiable list interface and allows easier DOM manipulation.
/// This is based on `_ChildrenElementList` from `dart:html` to preserve
/// compatibility.
class HTMLCollectionListWrapper
    with ListMixin<Element>, _LiveNodeListMixin<Element, Element> {
  @override
  final Element _parent;
  @override
  _JSList<Element> get _list => _JSList<Element>(_htmlCollection);

  final HTMLCollection _htmlCollection;

  HTMLCollectionListWrapper(this._parent, this._htmlCollection);

  @override
  bool _isValidElement(Object? element) => element.isA<Element>();

  @override
  Iterator<Element> get iterator => toList().iterator;

  @override
  bool get isEmpty {
    return _parent.firstElementChild == null;
  }

  @override
  Element get first {
    final result = _parent.firstElementChild;
    if (result == null) throw StateError('No elements');
    return result;
  }

  @override
  Element get last {
    final result = _parent.lastElementChild;
    if (result == null) throw StateError('No elements');
    return result;
  }

  @override
  Element get single {
    final l = length;
    if (l == 0) throw StateError('No elements');
    if (l > 1) throw StateError('More than one element');
    return _parent.firstElementChild!;
  }

  @override
  void addAll(Iterable<Element> iterable) {
    for (final element in iterable) {
      _parent.appendChild(element);
    }
  }

  // Unimplemented in `dart:html`'s `_ChildrenElementList`, but implemented
  // here for consistency with [NodeListListWrapper.insertAll].
  @override
  void insertAll(int index, Iterable<Element> iterable) {
    if (index == length) {
      addAll(iterable);
    } else {
      final child = this[index];
      if (iterable is HTMLCollectionListWrapper &&
          iterable._parent.strictEquals(_parent).toDart) {
        throw ArgumentError('Cannot add nodes from same parent');
      }
      for (final element in iterable) {
        _parent.insertBefore(element, child);
      }
    }
  }
}

/// Wrapper for `NodeList` returned from `childNodes` that implements modifiable
/// list interface and allows easier DOM manipulation. This is based on
/// `_ChildNodeListLazy` from `dart:html` to preserve compatibility.
class NodeListListWrapper with ListMixin<Node>, _LiveNodeListMixin<Node, Node> {
  @override
  final Node _parent;
  @override
  _JSList<Node> get _list => _JSList<Node>(_nodeList);

  final NodeList _nodeList;

  NodeListListWrapper(this._parent, this._nodeList);

  @override
  bool _isValidElement(Object? element) => element.isA<Node>();

  ///See [_NodeListIterator] for information.
  @override
  Iterator<Node> get iterator => _NodeListIterator(this);

  @override
  bool get isEmpty {
    return _parent.firstChild == null;
  }

  @override
  Node get first {
    final result = _parent.firstChild;
    if (result == null) throw StateError('No elements');
    return result;
  }

  @override
  Node get last {
    final result = _parent.lastChild;
    if (result == null) throw StateError('No elements');
    return result;
  }

  @override
  Node get single {
    final l = length;
    if (l == 0) throw StateError('No elements');
    if (l > 1) throw StateError('More than one element');
    return _parent.firstChild!;
  }

  @override
  void addAll(Iterable<Node> iterable) {
    if (iterable is NodeListListWrapper) {
      if (iterable._parent.strictEquals(_parent).toDart) return;
      // Optimized route for moving between nodes.
      for (var len = iterable.length; len > 0; --len) {
        _parent.appendChild(iterable._parent.firstChild!);
      }
      return;
    }
    for (final node in iterable) {
      _parent.appendChild(node);
    }
  }

  @override
  void insertAll(int index, Iterable<Node> iterable) {
    if (index == length) {
      addAll(iterable);
    } else {
      final child = this[index];
      if (iterable is NodeListListWrapper) {
        if (iterable._parent.strictEquals(_parent).toDart) {
          throw ArgumentError('Cannot add nodes from same parent');
        }
        // Optimized route for moving between nodes.
        for (var len = iterable.length; len > 0; --len) {
          _parent.insertBefore(iterable._parent.firstChild!, child);
        }
      } else {
        for (final node in iterable) {
          _parent.insertBefore(node, child);
        }
      }
    }
  }
}
