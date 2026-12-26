import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'files_none.dart';

Future<OutFile> create(String name) async {
  final dir = Directory('${(await getTemporaryDirectory()).path}/updates');
  // Only the newest one is kept.
  if (dir.existsSync()) await dir.delete(recursive: true);
  await dir.create(recursive: true);
  final f = File('${dir.path}/$name');
  return _File(f, f.openWrite());
}

class _File implements OutFile {
  _File(this.file, this.out);
  final File file;
  final IOSink out;
  @override
  String get path => file.path;
  @override
  Future<void> add(List<int> bytes) async => out.add(bytes);
  @override
  Future<void> close() async {
    await out.flush();
    await out.close();
  }

  @override
  Future<void> delete() => file.delete();
}
