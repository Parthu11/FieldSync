import 'dart:io';

import 'package:path/path.dart' as paths;
import 'package:path_provider/path_provider.dart';

import '../domain/visit_photo_store.dart';

class AppPhotoStore implements VisitPhotoStore {
  AppPhotoStore({Future<Directory> Function()? supportDirectory})
    : _supportDirectory = supportDirectory ?? getApplicationSupportDirectory;

  final Future<Directory> Function() _supportDirectory;
  Directory? _directory;

  Future<File> resolve(String photoPath) async {
    if (photoPath.isEmpty ||
        paths.basename(photoPath) != photoPath ||
        photoPath == '.' ||
        photoPath == '..') {
      throw ArgumentError.value(photoPath, 'photoPath', 'Expected a file name');
    }
    final directory = _directory ??= Directory(
      paths.join((await _supportDirectory()).path, 'shop_photos'),
    );
    return File(paths.join(directory.path, photoPath));
  }

  @override
  Future<String> save(String sourcePath, String visitId) async {
    final target = await resolve(visitId);
    await target.parent.create(recursive: true);
    await target.create(exclusive: true);
    try {
      await File(sourcePath).copy(target.path);
      return visitId;
    } on FileSystemException {
      try {
        if (await target.exists()) await target.delete();
      } on FileSystemException {
        // The original copy failure is the one the form can report.
      }
      rethrow;
    }
  }

  @override
  Future<void> remove(String photoPath) async {
    final file = await resolve(photoPath);
    if (await file.exists()) await file.delete();
  }
}
