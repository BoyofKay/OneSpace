import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel;

import '../trips/trip_document_rules.dart';
import 'share_intake_rules.dart';

/// Uses the existing Android OpenDocument contract. Reading the selected file
/// only stages bytes for review. The intake editor handles consent and storage.
Future<SharedFile?> pickSavedFile() async {
  final file = await const MethodChannel('onespace/travel_documents')
      .invokeMapMethod<Object?, Object?>('pickDocument');
  if (file == null) return null;
  final bytes = file['bytes'];
  if (bytes is! Uint8List) throw const FormatException();
  final mime = TripDocumentRules.validatedMime(bytes);
  final name = file['name']?.toString().trim() ?? '';
  return SharedFile(
    name: name.isEmpty || name == 'Travel document'
        ? (mime.startsWith('image/') ? 'Photo' : 'PDF')
        : TripDocumentRules.safeFileName(name),
    bytes: bytes,
    mime: mime,
  );
}
