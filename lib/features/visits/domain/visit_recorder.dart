import 'visit.dart';
import 'visit_repository.dart';

class VisitRecorder {
  const VisitRecorder(
    this.repository, {
    required this.now,
    required this.newId,
  });

  final VisitRepository repository;
  final DateTime Function() now;
  final String Function() newId;

  Future<void> save({
    required String shopName,
    required VisitOutcome outcome,
    required String note,
  }) {
    final name = shopName.trim();
    if (name.isEmpty) throw ArgumentError('Shop name is required.');
    final timestamp = now().toUtc();
    return repository.insert(
      Visit(
        id: newId(),
        shopName: name,
        outcome: outcome,
        note: note.trim(),
        createdAt: timestamp,
        updatedAt: timestamp,
      ),
    );
  }
}
