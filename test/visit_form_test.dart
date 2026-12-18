import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:field_sync/core/database/app_database.dart';
import 'package:field_sync/core/network/connectivity_service.dart';
import 'package:field_sync/features/visits/data/app_photo_store.dart';
import 'package:field_sync/features/visits/domain/visit.dart';
import 'package:field_sync/features/visits/domain/visit_recorder.dart';
import 'package:field_sync/features/visits/domain/visit_repository.dart';
import 'package:field_sync/features/visits/presentation/screens/log_visit_screen.dart';
import 'package:field_sync/features/visits/presentation/screens/today_visits_screen.dart';
import 'package:field_sync/features/visits/presentation/visit_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  final shop = find.byType(TextFormField).first;
  final note = find.byType(TextFormField).last;
  final outcome = find.byType(DropdownButtonFormField<VisitOutcome>);
  final save = find.text('Save visit');

  Future<void> openForm(
    WidgetTester tester,
    FormRepository repository, {
    VoidCallback? onSaved,
  }) async {
    final recorder = VisitRecorder(
      repository,
      now: () => DateTime(2026, 3, 8),
      newId: () => 'test-id',
      photos: AppPhotoStore(),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push<bool>(
                MaterialPageRoute(
                  builder: (_) => LogVisitScreen(
                    recorder: recorder,
                    onSaved: onSaved ?? () {},
                  ),
                ),
              ),
              child: const Text('Open form'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open form'));
    await tester.pumpAndSettle();
  }

  Future<void> fillForm(WidgetTester tester) async {
    await tester.enterText(shop, '  Corner Mart  ');
    await tester.tap(outcome);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Order Collected').last);
    await tester.pumpAndSettle();
    await tester.enterText(note, '  Ask for Mina.  ');
  }

  testWidgets('blank shop and outcome show inline validation', (tester) async {
    final repository = FormRepository();
    await openForm(tester, repository);
    await tester.enterText(shop, '   ');
    await tester.tap(save);
    await tester.pumpAndSettle();

    expect(find.text('Enter a shop name.'), findsOneWidget);
    expect(find.text('Select a visit outcome.'), findsOneWidget);
    expect(repository.writes, isEmpty);
  });

  testWidgets('repeated taps save once and only signal success after commit', (
    tester,
  ) async {
    final repository = FormRepository();
    final committed = Completer<void>();
    repository.write = committed.future;
    var saved = 0;
    await openForm(tester, repository, onSaved: () => saved++);
    await fillForm(tester);

    await tester.tap(save);
    await tester.tap(save);
    await tester.pump();

    expect(repository.writes, hasLength(1));
    expect(saved, 0);
    expect(find.text('Saving…'), findsOneWidget);
    final visit = repository.writes.single;
    expect(visit.shopName, 'Corner Mart');
    expect(visit.note, 'Ask for Mina.');
    expect(visit.outcome, VisitOutcome.orderCollected);
    expect(visit.syncStatus, SyncStatus.pending);
    expect(visit.createdAt.isUtc, isTrue);

    committed.complete();
    await tester.pumpAndSettle();
    expect(saved, 1);
    expect(find.text('Open form'), findsOneWidget);
  });

  testWidgets('failed local write preserves form contents for a retry', (
    tester,
  ) async {
    final repository = FormRepository();
    final committed = Completer<void>();
    repository.write = committed.future;
    await openForm(tester, repository);
    await fillForm(tester);
    await tester.tap(save);
    await tester.pump();
    committed.completeError(StateError('Storage unavailable'));
    await tester.pumpAndSettle();

    expect(
      find.text('Couldn’t save this visit on this device. Try again.'),
      findsOneWidget,
    );
    expect(find.text('  Corner Mart  '), findsOneWidget);
    expect(find.text('  Ask for Mina.  '), findsOneWidget);
    expect(find.text('Order Collected'), findsOneWidget);

    repository.write = null;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(repository.writes, hasLength(2));
    expect(find.text('Open form'), findsOneWidget);
  });

  testWidgets('a new visit form clears the previous save confirmation', (
    tester,
  ) async {
    final repository = FormRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          databaseProvider.overrideWithValue(AppDatabase(databaseFactoryFfi)),
          visitRepositoryProvider.overrideWithValue(repository),
          connectivityProvider.overrideWith((ref) {
            final network = ConnectivityService(OfflineConnectivity())
              ..setMode(NetworkMode.offline);
            ref.onDispose(() => unawaited(network.dispose()));
            return network;
          }),
        ],
        child: const MaterialApp(home: TodayVisitsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add visit'));
    await tester.pumpAndSettle();
    await fillForm(tester);
    await tester.tap(save);
    await tester.pumpAndSettle();

    final confirmation = find.text('Visit saved on this device.');
    expect(confirmation, findsOneWidget);

    await tester.tap(find.text('Add visit'));
    await tester.pumpAndSettle();

    expect(find.text('Log Visit'), findsOneWidget);
    expect(confirmation, findsNothing);
    expect(repository.writes, hasLength(1));
  });
}

class OfflineConnectivity implements Connectivity {
  @override
  Stream<List<ConnectivityResult>> get onConnectivityChanged =>
      const Stream.empty();

  @override
  Future<List<ConnectivityResult>> checkConnectivity() async => [
    ConnectivityResult.none,
  ];
}

class FormRepository implements VisitRepository {
  final writes = <Visit>[];
  Future<void>? write;

  @override
  Future<void> insert(Visit visit) {
    writes.add(visit);
    return write ?? Future<void>.value();
  }

  @override
  Stream<void> get changes => const Stream.empty();

  @override
  Future<VisitDay> forDay(DateTime localDay) async => VisitDay(writes);

  @override
  Future<int> recoverInterrupted(DateTime now) async => 0;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
