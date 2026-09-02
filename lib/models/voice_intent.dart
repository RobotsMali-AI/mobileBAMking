import 'dart:convert';

class VoiceIntentFormatException implements Exception {
  const VoiceIntentFormatException(this.message, {this.rawOutput});

  final String message;
  final String? rawOutput;

  @override
  String toString() => 'VoiceIntentFormatException: $message';
}

class VoiceEntity {
  const VoiceEntity({required this.type, required this.filler});

  final String type;
  final String filler;
}

class VoiceIntent {
  const VoiceIntent({
    required this.scenario,
    required this.action,
    required this.entities,
  });

  static const Map<String, Set<String>> supportedActions = {
    'Navigate': {'Maps_to', 'logout'},
    'Operation': {'get_balance', 'transfer_to_account', 'transfer_to_momo'},
    'FAQ': {'search_faq'},
  };

  final String scenario;
  final String action;
  final List<VoiceEntity> entities;

  bool get isTransfer => action.startsWith('transfer_');
  bool get isLogout => scenario == 'Navigate' && action == 'logout';

  Map<String, String> get entityMap => {
    for (final entity in entities) entity.type: entity.filler,
  };

  factory VoiceIntent.fromRawJson(String rawOutput) {
    final dynamic decoded;
    try {
      decoded = _decodeStructuredOutput(rawOutput);
    } on FormatException catch (error) {
      throw VoiceIntentFormatException(
        'Model output is neither JSON nor a supported SLU map literal: $error',
        rawOutput: rawOutput,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw VoiceIntentFormatException(
        'Model output must be a JSON object.',
        rawOutput: rawOutput,
      );
    }

    final scenario = decoded['scenario'];
    final action = decoded['action'];
    final rawEntities = decoded['entities'];
    if (scenario is! String || scenario.trim().isEmpty) {
      throw VoiceIntentFormatException(
        'Missing or invalid scenario.',
        rawOutput: rawOutput,
      );
    }
    if (action is! String || action.trim().isEmpty) {
      throw VoiceIntentFormatException(
        'Missing or invalid action.',
        rawOutput: rawOutput,
      );
    }
    if (rawEntities is! List) {
      throw VoiceIntentFormatException(
        'Missing or invalid entities list.',
        rawOutput: rawOutput,
      );
    }

    final supported = supportedActions[scenario];
    if (supported == null || !supported.contains(action)) {
      throw VoiceIntentFormatException(
        'Unsupported scenario/action: $scenario/$action.',
        rawOutput: rawOutput,
      );
    }

    final entities = <VoiceEntity>[];
    final seenTypes = <String>{};
    for (final rawEntity in rawEntities) {
      if (rawEntity is! Map) {
        throw VoiceIntentFormatException(
          'Every entity must be an object.',
          rawOutput: rawOutput,
        );
      }
      final type = rawEntity['type'];
      final filler = rawEntity['filler'];
      if (type is! String ||
          type.trim().isEmpty ||
          filler is! String ||
          filler.trim().isEmpty) {
        throw VoiceIntentFormatException(
          'Every entity needs non-empty type and filler strings.',
          rawOutput: rawOutput,
        );
      }
      if (!seenTypes.add(type)) {
        throw VoiceIntentFormatException(
          'Duplicate entity type: $type.',
          rawOutput: rawOutput,
        );
      }
      entities.add(VoiceEntity(type: type, filler: filler));
    }

    return VoiceIntent(
      scenario: scenario,
      action: action,
      entities: List.unmodifiable(entities),
    );
  }

  @override
  String toString() =>
      'VoiceIntent(scenario: $scenario, action: $action, entities: $entityMap)';
}

dynamic _decodeStructuredOutput(String rawOutput) {
  final trimmed = rawOutput.trim();
  try {
    return jsonDecode(trimmed);
  } on FormatException {
    // The deployed SLU serializes its result with Python's dict repr, so keys
    // and string values use single quotes. Normalize quoting only; schema and
    // supported-action validation still happen in VoiceIntent.fromRawJson.
    return jsonDecode(_normalizePythonStringQuotes(trimmed));
  }
}

String _normalizePythonStringQuotes(String input) {
  final output = StringBuffer();
  var quote = _Quote.none;
  var escaped = false;

  for (var index = 0; index < input.length; index++) {
    final character = input[index];

    if (quote == _Quote.doubleQuoted) {
      output.write(character);
      if (escaped) {
        escaped = false;
      } else if (character == '\\') {
        escaped = true;
      } else if (character == '"') {
        quote = _Quote.none;
      }
      continue;
    }

    if (quote == _Quote.singleQuoted) {
      if (escaped) {
        if (character == "'") {
          output.write("'");
        } else if (character == '"') {
          output.write(r'\"');
        } else if (character == '\\') {
          output.write(r'\\');
        } else if ('bfnrtu'.contains(character)) {
          output
            ..write('\\')
            ..write(character);
        } else {
          output
            ..write(r'\\')
            ..write(character);
        }
        escaped = false;
      } else if (character == '\\') {
        escaped = true;
      } else if (character == "'") {
        output.write('"');
        quote = _Quote.none;
      } else if (character == '"') {
        output.write(r'\"');
      } else {
        output.write(character);
      }
      continue;
    }

    if (character == "'") {
      output.write('"');
      quote = _Quote.singleQuoted;
    } else {
      output.write(character);
      if (character == '"') quote = _Quote.doubleQuoted;
    }
  }

  if (quote != _Quote.none || escaped) {
    throw const FormatException('Unterminated quoted string.');
  }
  return output.toString();
}

enum _Quote { none, singleQuoted, doubleQuoted }
