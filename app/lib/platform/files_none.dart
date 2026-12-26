abstract class OutFile {
  String get path;
  Future<void> add(List<int> bytes);
  Future<void> close();
  Future<void> delete();
}

Future<OutFile> create(String name) => throw UnsupportedError('There are no files on the web.');
