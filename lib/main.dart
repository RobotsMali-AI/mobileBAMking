import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_config.dart';
import 'firebase_options.dart';
import 'screens/auth/login_screen.dart';
import 'screens/main_scaffold.dart';
import 'services/action_handler.dart';
import 'services/app_state.dart';
import 'services/audio_record_service.dart';
import 'services/auth_service.dart';
import 'services/database_service.dart';
import 'services/model_download_service.dart';
import 'services/serious_python.dart';
import 'services/slu_asr_service.dart';
import 'services/storage_service.dart';
import 'services/tts_service.dart';
import 'widget/model_download_overlay.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AppBootstrap());
}

class AppBootstrap extends StatefulWidget {
  const AppBootstrap({super.key});

  @override
  State<AppBootstrap> createState() => _AppBootstrapState();
}

class _AppBootstrapState extends State<AppBootstrap> {
  DatabaseService? _database;
  AuthService? _auth;
  StorageService? _storage;
  AudioRecordService? _recorder;
  ModelDownloadService? _models;
  TTSService? _tts;
  SluAsrService? _slu;
  NumberService? _numbers;
  AppState? _appState;
  ActionHandler? _actions;
  Object? _firebaseError;
  bool _initializingFirebase = true;

  @override
  void initState() {
    super.initState();
    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    final stopwatch = Stopwatch()..start();
    if (mounted) {
      setState(() {
        _initializingFirebase = true;
        _firebaseError = null;
      });
    }
    try {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      try {
        await Firebase.initializeApp(
          name: AppConfig.storageProjectName,
          options: const FirebaseOptions(
            apiKey: 'AIzaSyBn04pDewIlR1RnwkxxfdTsT_uMuJSb7bg',
            appId: '1:925815312241:android:b4d95e1e63ea40e46d30d0',
            messagingSenderId: '925815312241',
            projectId: 'africa-voice-mali',
            storageBucket: AppConfig.storageBucketUrl,
          ),
        );
      } on FirebaseException catch (error) {
        if (error.code != 'duplicate-app') rethrow;
      }

      stopwatch.stop();
      debugPrint(
        '[BOOT:FIREBASE] ready default=${Firebase.app().name} '
        'storage=${AppConfig.storageProjectName} '
        'elapsedMs=${stopwatch.elapsedMilliseconds}',
      );

      final database = DatabaseService();
      final auth = AuthService(database: database);
      final storage = StorageService();
      final recorder = AudioRecordService();
      final models = ModelDownloadService(storage: storage);
      final tts = TTSService(models: models);
      final slu = SluAsrService(models: models);
      final numbers = NumberService();
      final appState = AppState();
      final actions = ActionHandler(
        auth: auth,
        database: database,
        numbers: numbers,
        tts: tts,
        appState: appState,
      );

      if (!mounted) return;
      setState(() {
        _database = database;
        _auth = auth;
        _storage = storage;
        _recorder = recorder;
        _models = models;
        _tts = tts;
        _slu = slu;
        _numbers = numbers;
        _appState = appState;
        _actions = actions;
        _initializingFirebase = false;
      });

      unawaited(_initializeVoiceServices(models, slu, tts, numbers));
    } catch (error, stackTrace) {
      debugPrint('[BOOT] Firebase initialization failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _firebaseError = error;
        _initializingFirebase = false;
      });
    }
  }

  Future<void> _initializeVoiceServices(
    ModelDownloadService models,
    SluAsrService slu,
    TTSService tts,
    NumberService numbers,
  ) async {
    Future<void> guarded(
      String name,
      Future<void> Function() initialize,
    ) async {
      try {
        await initialize();
      } catch (error, stackTrace) {
        debugPrint('[BOOT:$name] unavailable: $error');
        debugPrintStack(stackTrace: stackTrace);
      }
    }

    await Future.wait([
      guarded('MODELS', models.init),
      guarded('SLU', slu.init),
      guarded('TTS', tts.init),
      guarded('PY', numbers.init),
    ]);
  }

  @override
  void dispose() {
    _recorder?.dispose();
    _slu?.dispose();
    _tts?.dispose();
    _models?.dispose();
    _numbers?.dispose();
    _appState?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_initializingFirebase || _database == null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: _theme,
        home: _StartupScreen(error: _firebaseError, onRetry: _initialize),
      );
    }

    return MultiProvider(
      providers: [
        Provider<DatabaseService>.value(value: _database!),
        Provider<AuthService>.value(value: _auth!),
        Provider<StorageService>.value(value: _storage!),
        Provider<AudioRecordService>.value(value: _recorder!),
        ChangeNotifierProvider<ModelDownloadService>.value(value: _models!),
        ChangeNotifierProvider<TTSService>.value(value: _tts!),
        ChangeNotifierProvider<SluAsrService>.value(value: _slu!),
        ChangeNotifierProvider<NumberService>.value(value: _numbers!),
        ChangeNotifierProvider<AppState>.value(value: _appState!),
        Provider<ActionHandler>.value(value: _actions!),
      ],
      child: const MobileBamkingApp(),
    );
  }
}

ThemeData get _theme => ThemeData(
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF1E88E5),
    primary: const Color(0xFF1E88E5),
  ),
  useMaterial3: true,
);

class _StartupScreen extends StatelessWidget {
  const _StartupScreen({required this.error, required this.onRetry});

  final Object? error;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          child:
              error == null
                  ? const Column(
                    key: ValueKey('loading'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(),
                      SizedBox(height: 16),
                      Text('Initializing Firebase...'),
                    ],
                  )
                  : Column(
                    key: const ValueKey('error'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.cloud_off,
                        color: Colors.redAccent,
                        size: 48,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Firebase initialization failed. Check [BOOT] logs.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: onRetry,
                        child: const Text('A lajɛ kokura'),
                      ),
                    ],
                  ),
        ),
      ),
    );
  }
}

class MobileBamkingApp extends StatelessWidget {
  const MobileBamkingApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mobile Bamking',
      debugShowCheckedModeBanner: false,
      theme: _theme,
      builder:
          (context, child) =>
              ModelDownloadOverlay(child: child ?? const SizedBox.shrink()),
      home: const AuthWrapper(),
    );
  }
}

class AuthWrapper extends StatelessWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context) {
    final authService = context.read<AuthService>();
    return StreamBuilder<User?>(
      stream: authService.user,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.active) {
          return snapshot.data == null
              ? const LoginScreen()
              : const MainScaffold();
        }
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      },
    );
  }
}
