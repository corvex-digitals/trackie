import 'dart:io';
import 'dart:typed_data';

/// Where proof photos attached to team tasks are kept. Ids are generated
/// by the server (URL-safe base64), never taken from a request.
abstract interface class PhotoStore {
  Future<void> put(String id, Uint8List bytes);

  /// The photo's bytes, or null if it is gone.
  Future<Uint8List?> get(String id);

  Future<void> delete(String id);
}

/// One file per photo in [directory].
class DirectoryPhotoStore implements PhotoStore {
  DirectoryPhotoStore(this.directory);

  final Directory directory;

  File _file(String id) {
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id)) {
      throw ArgumentError.value(id, 'id', 'not a photo id');
    }
    return File('${directory.path}/$id');
  }

  @override
  Future<void> put(String id, Uint8List bytes) async {
    await directory.create(recursive: true);
    final tmp = File('${_file(id).path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(_file(id).path);
  }

  @override
  Future<Uint8List?> get(String id) async {
    final file = _file(id);
    return await file.exists() ? file.readAsBytes() : null;
  }

  @override
  Future<void> delete(String id) async {
    final file = _file(id);
    if (await file.exists()) await file.delete();
  }
}

/// Keeps photos in memory, for tests.
class MemoryPhotoStore implements PhotoStore {
  final photos = <String, Uint8List>{};

  @override
  Future<void> put(String id, Uint8List bytes) async => photos[id] = bytes;

  @override
  Future<Uint8List?> get(String id) async => photos[id];

  @override
  Future<void> delete(String id) async => photos.remove(id);
}

/// `image/jpeg`, `image/png` or `image/webp` from the file's first bytes,
/// or null for anything else. The request's Content-Type is not trusted.
String? sniffImageType(List<int> b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (b.length >= 8 &&
      b[0] == 0x89 && b[1] == 0x50 && b[2] == 0x4E && b[3] == 0x47 &&
      b[4] == 0x0D && b[5] == 0x0A && b[6] == 0x1A && b[7] == 0x0A) {
    return 'image/png';
  }
  if (b.length >= 12 &&
      String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(b.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}
