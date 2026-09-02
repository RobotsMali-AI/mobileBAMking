import 'dart:async';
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

  Future<void> downloadFile({
    required String remotePath,
    required File destination,
    required void Function(int transferred, int total) onProgress,
  }) async {
    final stopwatch = Stopwatch()..start();
    StreamSubscription<TaskSnapshot>? subscription;
    try {
      await destination.parent.create(recursive: true);
      final reference = _storage.ref().child(remotePath);
      final task = reference.writeToFile(destination);
      subscription = task.snapshotEvents.listen(
        (snapshot) =>
            onProgress(snapshot.bytesTransferred, snapshot.totalBytes),
      );
      final snapshot = await task;
      if (snapshot.state != TaskState.success) {
        throw StateError('Download finished with state ${snapshot.state}.');
      }
      onProgress(snapshot.bytesTransferred, snapshot.totalBytes);
      stopwatch.stop();
      debugPrint(
        '[STORAGE:download] completed remotePath=$remotePath '
        'bytes=${snapshot.bytesTransferred} '
        'elapsedMs=${stopwatch.elapsedMilliseconds}',
      );
    } catch (error, stackTrace) {
      stopwatch.stop();
      debugPrint(
        '[STORAGE:download] failed remotePath=$remotePath '
        'elapsedMs=${stopwatch.elapsedMilliseconds}: $error',
      );
      debugPrintStack(stackTrace: stackTrace);
      rethrow;
    } finally {
      await subscription?.cancel();
    }
  }
}
