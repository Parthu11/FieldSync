import 'visit.dart';
import 'visit_photo_store.dart';
import 'visit_repository.dart';

class VisitRecorder {
  const VisitRecorder(
    this.repository, {
    required this.now,
    required this.newId,
    required this.photos,
  });

  final VisitRepository repository;
  final DateTime Function() now;
  final String Function() newId;
  final VisitPhotoStore photos;

  Future<void> save({
    required String shopName,
    required VisitOutcome outcome,
    required String note,
    String? photoSource,
  }) async {
    final name = shopName.trim();
    if (name.isEmpty) throw ArgumentError('Shop name is required.');
    final id = newId();
    final timestamp = now().toUtc();
    final photoPath = photoSource == null
        ? null
        : await photos.save(photoSource, id);

    try {
      await repository.insert(
        Visit(
          id: id,
          shopName: name,
          outcome: outcome,
          note: note.trim(),
          createdAt: timestamp,
          updatedAt: timestamp,
          photoPath: photoPath,
        ),
      );
    } catch (_) {
      if (photoPath != null) await _discardUnattachedPhoto(id, photoPath);
      rethrow;
    }
  }

  Future<void> _discardUnattachedPhoto(String visitId, String photoPath) async {
    try {
      if ((await repository.find(visitId))?.photoPath != photoPath) {
        await photos.remove(photoPath);
      }
    } catch (_) {
      // Preserve the file if the database can't confirm whether it committed.
    }
  }
}
