import 'dart:io';

/// The bytes of a file, piece by piece.
Stream<List<int>> read(String path) => File(path).openRead();
