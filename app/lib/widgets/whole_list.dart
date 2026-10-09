import 'package:flutter/rendering.dart' show ScrollCacheExtent;

/// For a list short enough to lay out whole: every row of it, not only those
/// near the screen.
///
/// A list that lays out only what is near the screen does not know how long
/// it is; it estimates that from the rows it has measured and changes the
/// estimate with every new row it meets. A scrollbar is drawn from that
/// length, so its thumb grew, shrank and jumped as the list was scrolled -
/// on a desktop, where Flutter puts a scrollbar on every list, on every
/// screen with rows of different heights (the lessons, a long word page).
/// Laid out whole, a list knows its length from the start and the thumb
/// keeps still. It costs nothing for lists of a few hundred rows; a long list
/// has other ways to know its length - fixed row heights (the word list),
/// measured ones added up (the book's contents), or a scrollbar that counts
/// pieces instead of pixels (the reader). test/scroll_length_test.dart
/// scrolls every one of them on every platform.
const wholeList = ScrollCacheExtent.pixels(1e7);
