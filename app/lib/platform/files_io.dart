import 'dart:ffi';
import 'dart:io';

/// The bytes of a file, piece by piece.
Stream<List<int>> read(String path) => File(path).openRead();

/// What Android calls the kind of processor that this runs on.
String? get processor => switch (Abi.current()) {
  Abi.androidArm64 => 'arm64-v8a',
  Abi.androidArm => 'armeabi-v7a',
  Abi.androidX64 => 'x86_64',
  _ => null,
};
