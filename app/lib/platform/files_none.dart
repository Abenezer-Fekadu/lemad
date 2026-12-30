import 'dart:typed_data';

/// The bytes of a file, piece by piece.
Stream<List<int>> read(String path) => Stream.value(Uint8List(0));

/// What Android calls the kind of processor that this runs on.
String? get processor => null;
