import 'package:cloud_firestore/cloud_firestore.dart';

/// Supported categories for admin-uploaded files.
enum AdminResourceType {
  driver('driver', 'Driver'),
  software('software', 'Software'),
  pdf('pdf', 'PDF Document'),
  other('other', 'Other');

  final String value;
  final String label;
  const AdminResourceType(this.value, this.label);

  static AdminResourceType fromString(String? raw) {
    final normalized = (raw ?? '').trim().toLowerCase();
    for (final t in values) {
      if (t.value == normalized) return t;
    }
    return AdminResourceType.other;
  }
}

/// Metadata for a driver, software installer, or PDF stored in the admin
/// resource library (`admin_resources` Firestore collection).
class AdminResourceItem {
  final String id;
  final String title;
  final AdminResourceType type;
  final String purpose;
  final String fileName;
  final String fileKey;
  final String downloadUrl;
  final int sizeBytes;
  final String uploadedByEmail;
  final DateTime createdAt;

  const AdminResourceItem({
    required this.id,
    required this.title,
    required this.type,
    required this.purpose,
    required this.fileName,
    required this.fileKey,
    required this.downloadUrl,
    required this.sizeBytes,
    required this.uploadedByEmail,
    required this.createdAt,
  });

  String get formattedSize => formatBytes(sizeBytes);

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'type': type.value,
        'purpose': purpose,
        'fileName': fileName,
        'fileKey': fileKey,
        'downloadUrl': downloadUrl,
        'sizeBytes': sizeBytes,
        'uploadedByEmail': uploadedByEmail,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AdminResourceItem.fromMap(Map<String, dynamic> map, String id) {
    final rawDate = map['createdAt'];
    DateTime parsedDate;
    if (rawDate is Timestamp) {
      parsedDate = rawDate.toDate();
    } else if (rawDate is String) {
      parsedDate = DateTime.tryParse(rawDate) ?? DateTime.now();
    } else {
      parsedDate = DateTime.now();
    }
    return AdminResourceItem(
      id: id,
      title: (map['title'] as String?) ?? '',
      type: AdminResourceType.fromString(map['type'] as String?),
      purpose: (map['purpose'] as String?) ?? '',
      fileName: (map['fileName'] as String?) ?? '',
      fileKey: (map['fileKey'] as String?) ?? '',
      downloadUrl: (map['downloadUrl'] as String?) ?? '',
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      uploadedByEmail: (map['uploadedByEmail'] as String?) ?? '',
      createdAt: parsedDate,
    );
  }
}
