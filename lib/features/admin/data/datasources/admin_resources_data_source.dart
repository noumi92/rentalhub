import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/entities/admin_resource_item.dart';

/// Firestore data source for `admin_resources` (drivers, software, PDFs).
class AdminResourcesDataSource {
  static const String collectionName = 'admin_resources';
  final FirebaseFirestore _firestore;

  AdminResourcesDataSource({FirebaseFirestore? firestore})
      : _firestore = firestore ?? FirebaseFirestore.instance;

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection(collectionName);

  Stream<List<AdminResourceItem>> watchResources() {
    return _col
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snap) => snap.docs
            .map((d) => AdminResourceItem.fromMap(d.data(), d.id))
            .toList());
  }

  Future<AdminResourceItem> createResource({
    required String title,
    required AdminResourceType type,
    required String purpose,
    required String fileName,
    required String fileKey,
    required String downloadUrl,
    required int sizeBytes,
    required String uploadedByEmail,
  }) async {
    final now = DateTime.now();
    final ref = _col.doc();
    final item = AdminResourceItem(
      id: ref.id,
      title: title.trim(),
      type: type,
      purpose: purpose.trim(),
      fileName: fileName,
      fileKey: fileKey,
      downloadUrl: downloadUrl,
      sizeBytes: sizeBytes,
      uploadedByEmail: uploadedByEmail,
      createdAt: now,
    );
    await ref.set(item.toMap());
    return item;
  }

  Future<void> deleteResource(String id) async {
    await _col.doc(id).delete();
  }
}
