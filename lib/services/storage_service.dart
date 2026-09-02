import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import '../app_config.dart';

class StorageService {
  StorageService()
    : _storage = FirebaseStorage.instanceFor(
        app: Firebase.app(AppConfig.storageProjectName),
      );

  final FirebaseStorage _storage;

  Future<String> uploadVoiceFile(String localPath, String remotePath) async {
    final stopwatch = Stopwatch()..start();
    try {
      final file = File(localPath);
      if (!await file.exists()) {
        throw StateError('Audio file does not exist: $localPath');
      }
      final ref = _storage.ref().child(remotePath);
      final snapshot = await ref.putFile(
        file,
        SettableMetadata(contentType: 'audio/wav'),
      );
      if (snapshot.state != TaskState.success) {
        throw StateError('Upload finished with state ${snapshot.state}.');
      }
      final url = await ref.getDownloadURL();
      debugPrint(
        '[STORAGE] uploaded remotePath=$remotePath url=$url '
        'elapsedMs=${stopwatch.elapsedMilliseconds}',
      );
      return url;
    } catch (error, stackTrace) {
      debugPrint('[STORAGE] upload failed path=$remotePath: $error');
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    }
  }
}
