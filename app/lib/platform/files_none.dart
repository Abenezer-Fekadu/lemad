import 'dart:typed_data';

/// The bytes of a file, piece by piece.
Stream<List<int>> read(String path) => Stream.value(Uint8List(0));
