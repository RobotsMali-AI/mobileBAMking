import 'package:flutter_test/flutter_test.dart';
import 'package:mobilebamking/models/voice_intent.dart';
import 'package:mobilebamking/services/app_state.dart';
import 'package:mobilebamking/services/model_download_service.dart';
import 'package:mobilebamking/services/tts_service.dart';

void main() {
  group('VoiceIntent validation', () {
    test('accepts supported actions with an empty entity list', () {
      final intent = VoiceIntent.fromRawJson(
        '{"scenario":"Operation","action":"get_balance","entities":[]}',
      );

      expect(intent.scenario, 'Operation');
      expect(intent.action, 'get_balance');
      expect(intent.entities, isEmpty);
    });

    test('maps valid typed entities', () {
      final intent = VoiceIntent.fromRawJson(
        '{"scenario":"Navigate","action":"Maps_to",'
        '"entities":[{"type":"page","filler":"FAQ"}]}',
      );

      expect(intent.entityMap, {'page': 'FAQ'});
    });

    test('accepts the deployed Python-style SLU map literal', () {
      final intent = VoiceIntent.fromRawJson(
        "{'scenario': 'Navigate', 'action': 'Maps_to', "
        "'entities': [{'filler': 'Profile', 'type': 'page'}]}",
      );

      expect(intent.scenario, 'Navigate');
      expect(intent.action, 'Maps_to');
      expect(intent.entityMap, {'page': 'Profile'});
    });

    test('accepts an empty entity list in a Python-style map literal', () {
      final intent = VoiceIntent.fromRawJson(
        "{'scenario': 'Operation', 'action': 'get_balance', 'entities': []}",
      );

      expect(intent.action, 'get_balance');
      expect(intent.entities, isEmpty);
    });

    test('preserves escaped apostrophes in Python-style string values', () {
      final intent = VoiceIntent.fromRawJson(
        "{'scenario': 'Navigate', 'action': 'Maps_to', "
        "'entities': [{'filler': 'N\\'tomo', 'type': 'page'}]}",
      );

      expect(intent.entityMap, {'page': "N'tomo"});
    });

    test('rejects malformed structured output instead of healing it', () {
      expect(
        () => VoiceIntent.fromRawJson(
          "{'scenario':'Navigate','action':'Maps_to','entities':[]",
        ),
        throwsA(isA<VoiceIntentFormatException>()),
      );
    });

    test('rejects missing entities instead of producing a fallback intent', () {
      expect(
        () => VoiceIntent.fromRawJson(
          '{"scenario":"Operation","action":"get_balance"}',
        ),
        throwsA(isA<VoiceIntentFormatException>()),
      );
    });

    test('rejects unknown actions', () {
      expect(
        () => VoiceIntent.fromRawJson(
          '{"scenario":"Operation","action":"unknown","entities":[]}',
        ),
        throwsA(isA<VoiceIntentFormatException>()),
      );
    });

    test('rejects duplicate entity types', () {
      expect(
        () => VoiceIntent.fromRawJson(
          '{"scenario":"FAQ","action":"search_faq","entities":['
          '{"type":"topic","filler":"A"},'
          '{"type":"topic","filler":"B"}]}',
        ),
        throwsA(isA<VoiceIntentFormatException>()),
      );
    });
  });

  group('TTS chunking', () {
    test('splits at sentence boundaries', () {
      expect(TTSService.chunkText('Kuma fɔlɔ. Kuma filanan! Kuma sabanan?'), [
        'kuma fɔlɔ.',
        'kuma filanan!',
        'kuma sabanan?',
      ]);
    });

    test('bounds long unpunctuated text at word boundaries', () {
      final chunks = TTSService.chunkText(
        'kelen fila saba naani duuru wɔɔrɔ wolonfila segin kɔnɔntɔn tan',
        maxCharacters: 20,
      );

      expect(chunks, hasLength(greaterThan(1)));
      expect(chunks.every((chunk) => chunk.length <= 20), isTrue);
      expect(
        chunks.join(' '),
        'kelen fila saba naani duuru wɔɔrɔ wolonfila segin kɔnɔntɔn tan',
      );
    });
  });

  group('Remote model manifest', () {
    test('has unique identifiers and paths', () {
      expect(AppModels.all.map((model) => model.id).toSet(), hasLength(6));
      expect(
        AppModels.all.map((model) => model.remotePath).toSet(),
        hasLength(6),
      );
      expect(
        AppModels.all.every(
          (model) => model.remotePath.startsWith('${AppModels.remoteRoot}/'),
        ),
        isTrue,
      );
    });

    test('total byte count matches the artifacts', () {
      final total = AppModels.all.fold<int>(
        0,
        (sum, model) => sum + model.expectedBytes,
      );
      expect(AppModels.totalBytes, total);
    });
  });

  test('AppState avoids redundant navigation notifications', () {
    final state = AppState();
    var notifications = 0;
    state.addListener(() => notifications++);

    state.navigateTo(0);
    state.navigateTo(2);
    state.navigateTo(2);

    expect(state.currentTab, 2);
    expect(notifications, 1);
    state.dispose();
  });
}
