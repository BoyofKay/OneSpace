import 'dart:typed_data';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:onespace/features/share_in/saved_file_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const picker = MethodChannel('onespace/travel_documents');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  void respond(Object? reply) {
    messenger.setMockMethodCallHandler(picker, (call) async {
      expect(call.method, 'pickDocument');
      return reply;
    });
  }

  tearDown(() => messenger.setMockMethodCallHandler(picker, null));

  test('Cancelling the picker returns no file', () async {
    respond(null);
    expect(await pickSavedFile(), isNull);
  });
  test('A PDF is identified by content and staged with a safe name', () async {
    final data = Uint8List.fromList('%PDF-1.4'.codeUnits);
    respond({'name': 'Studio/Schedule.png', 'bytes': data});
    final file = (await pickSavedFile())!;
    expect(file.name, 'Studio-Schedule.png');
    expect(file.bytes, data);
    expect(file.extension, 'pdf');
    expect(file.isImage, isFalse);
  });
  test('Photo selection does not inherit the travel picker title', () async {
    respond({
      'name': 'Travel document',
      'bytes': Uint8List.fromList([0xff, 0xd8, 0xff]),
    });
    final file = (await pickSavedFile())!;
    expect(file.title, 'Photo');
    expect(file.isImage, isTrue);
  });
  test(
    'Reject empty, unknown and missing bytes before the editor opens',
    () async {
      for (final bytes in [
        null,
        Uint8List(0),
        Uint8List.fromList([1, 2, 3]),
      ]) {
        respond({'name': 'sample.pdf', 'bytes': bytes});
        await expectLater(pickSavedFile(), throwsFormatException);
      }
    },
  );
}
