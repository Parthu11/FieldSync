abstract interface class VisitPhotoStore {
  Future<String> save(String sourcePath, String visitId);
  Future<void> remove(String photoPath);
}
