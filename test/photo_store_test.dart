import 'dart:io';

import 'package:field_sync/features/visits/data/app_photo_store.dart';
import 'package:field_sync/features/visits/domain/visit.dart';
import 'package:field_sync/features/visits/domain/visit_recorder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as paths;

import 'support/test_storage.dart';

void main() {
  late TestStorage storage;
  late AppPhotoStore photos;
  late File picked;

  setUp(() async {
    storage = await TestStorage.create();
    photos = AppPhotoStore(supportDirectory: () async => storage.directory);
    picked = await File(paths.join(storage.directory.path, 'picker-cache.jpg'))
        .writeAsBytes([23, 41, 62]);
  });
  tearDown(() => storage.dispose());

  VisitRecorder recorderFor(String id) => VisitRecorder(
    storage.repository,
    now: DateTime.now,
    newId: () => id,
    photos: photos,
  );

  test(
    'a saved photo survives the picker cache and database reopening',
    () async {
      await recorderFor('attached').save(
        shopName: 'Corner Market',
        outcome: VisitOutcome.orderCollected,
        note: '',
        photoSource: picked.path,
      );
      await picked.delete();
      await storage.reopenVisits();

      final visit = (await storage.repository.find('attached'))!;
      expect(visit.photoPath, 'attached');
      final reopenedStore = AppPhotoStore(
        supportDirectory: () async => storage.directory,
      );
      expect(
        await (await reopenedStore.resolve(visit.photoPath!)).readAsBytes(),
        [23, 41, 62],
      );
    },
  );

  test('a rejected visit write removes the unattached copy', () async {
    await storage.repository.insert(testVisit('duplicate', DateTime.now()));

    await expectLater(
      recorderFor('duplicate').save(
        shopName: 'Another shop',
        outcome: VisitOutcome.shopClosed,
        note: '',
        photoSource: picked.path,
      ),
      throwsException,
    );

    expect(await (await photos.resolve('duplicate')).exists(), isFalse);
    expect(await picked.exists(), isTrue);
    expect(
      (await storage.repository.find('duplicate'))!.shopName,
      'Market duplicate',
    );
  });

  test('a duplicate photo identifier preserves the original file', () async {
    await photos.save(picked.path, 'attached');
    await picked.writeAsBytes([99]);

    await expectLater(
      photos.save(picked.path, 'attached'),
      throwsA(isA<FileSystemException>()),
    );
    expect(await (await photos.resolve('attached')).readAsBytes(), [
      23,
      41,
      62,
    ]);
  });
}
