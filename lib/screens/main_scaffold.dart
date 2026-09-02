import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_config.dart';
import '../models/voice_intent.dart';
import '../services/action_handler.dart';
import '../services/app_state.dart';
import '../services/audio_record_service.dart';
import '../services/model_download_service.dart';
import '../services/serious_python.dart';
import '../services/slu_asr_service.dart';
import '../services/tts_service.dart';
import '../utils/app_feedback.dart';
import '../widget/voice/annotation_modal.dart';
import '../widget/voice/transfer_modal.dart';
import 'faq/faq_screen.dart';
import 'home/home_screen.dart';
import 'operations/operations_screen.dart';
import 'profile/profile_screen.dart';

enum VoiceProcessingState {
  idle,
  recording,
  processing,
  collectingSlots,
  confirming,
  executing,
}

class MainScaffold extends StatefulWidget {
  const MainScaffold({super.key});

  @override
  State<MainScaffold> createState() => _MainScaffoldState();
}

class _MainScaffoldState extends State<MainScaffold> {
  final PageController _pageController = PageController();
  final List<Widget> _screens = const [
    HomeScreen(),
    OperationsScreen(),
    FaqScreen(),
    ProfileScreen(),
  ];
  AppState? _appState;
  VoiceProcessingState _voiceState = VoiceProcessingState.idle;

  bool get _isRecording => _voiceState == VoiceProcessingState.recording;
  bool get _isBusy => _voiceState != VoiceProcessingState.idle && !_isRecording;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = context.read<AppState>();
    if (_appState == next) return;
    _appState?.removeListener(_handleNavigationChange);
    _appState = next..addListener(_handleNavigationChange);
  }

  void _handleNavigationChange() {
    if (!_pageController.hasClients || _appState == null) return;
    final current = _pageController.page?.round() ?? 0;
    if (current == _appState!.currentTab) return;
    unawaited(
      _pageController.animateToPage(
        _appState!.currentTab,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _setVoiceState(VoiceProcessingState state) {
    if (mounted) setState(() => _voiceState = state);
  }

  Future<void> _handleMicPress() async {
    if (_isBusy) return;
    final recorder = context.read<AudioRecordService>();
    final slu = context.read<SluAsrService>();

    if (!_isRecording) {
      if (!slu.isInitialized) {
        AppFeedback.showError(context, AppFeedback.microphoneUnavailable);
        if (!slu.isLoading) unawaited(slu.init());
        return;
      }
      try {
        await recorder.startRecording(
          'intent_${DateTime.now().millisecondsSinceEpoch}',
        );
        if (!mounted) return;
        _setVoiceState(VoiceProcessingState.recording);
        AppFeedback.showInfo(context, 'I ba fɛ ka mun kɛ...');
      } catch (error, stackTrace) {
        debugPrint('[VOICE] recording start failed: $error');
        debugPrintStack(stackTrace: stackTrace);
        if (mounted) {
          AppFeedback.showError(context, AppFeedback.recordingFailure);
        }
      }
      return;
    }

    String? path;
    try {
      _setVoiceState(VoiceProcessingState.processing);
      path = await recorder.stopRecording();
      if (!mounted) return;

      if (AppConfig.dataCollectionEnabled) {
        await showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          builder:
              (sheetContext) => Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(sheetContext).viewInsets.bottom,
                ),
                child: AnnotationModal(primaryAudioPath: path!),
              ),
        );
        return;
      }

      final intent = await slu.parseIntent(path);
      if (!mounted) return;
      TransferDraft? transfer;

      if (intent.isTransfer) {
        _setVoiceState(VoiceProcessingState.collectingSlots);
        final slots = await showModalBottomSheet<Map<String, String>>(
          context: context,
          isDismissible: false,
          enableDrag: false,
          isScrollControlled: true,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (_) => TransferSlotModal(action: intent.action),
        );
        if (!mounted || slots == null) return;

        _setVoiceState(VoiceProcessingState.processing);
        transfer = await context.read<ActionHandler>().prepareTransfer(
          action: intent.action,
          rawAmount: slots['amount'] ?? '',
          rawTarget: slots['number'] ?? '',
        );
        if (!mounted) return;
        _setVoiceState(VoiceProcessingState.confirming);
        if (!await _confirmTransfer(transfer)) return;
      } else if (intent.isLogout) {
        _setVoiceState(VoiceProcessingState.confirming);
        if (!await _confirmLogout()) return;
      }

      if (!mounted) return;
      _setVoiceState(VoiceProcessingState.executing);
      final result = await context.read<ActionHandler>().execute(
        intent,
        transfer: transfer,
      );
      if (mounted && result.userMessage.isNotEmpty && !intent.isLogout) {
        AppFeedback.showInfo(context, result.userMessage);
      }
      if (result.speechStarted case final speech?) {
        unawaited(_reportSpeechFailure(speech));
      }
    } on VoiceIntentFormatException catch (error, stackTrace) {
      debugPrint('[VOICE] invalid SLU output: $error raw=${error.rawOutput}');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) AppFeedback.showError(context, AppFeedback.intentFailure);
    } on ActionException catch (error, stackTrace) {
      debugPrint('[VOICE] action failed: ${error.technicalMessage}');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) AppFeedback.showError(context, error.userMessage);
    } catch (error, stackTrace) {
      debugPrint('[VOICE] pipeline failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) AppFeedback.showError(context, AppFeedback.actionFailure);
    } finally {
      if (path != null) {
        try {
          await recorder.deleteTemporaryFile(path);
        } catch (error) {
          debugPrint('[VOICE] temporary file cleanup failed: $error');
        }
      }
      _setVoiceState(VoiceProcessingState.idle);
    }
  }

  Future<void> _reportSpeechFailure(Future<bool> speech) async {
    final started = await speech;
    if (!started && mounted) {
      AppFeedback.showError(context, AppFeedback.ttsFailure);
    }
  }

  Future<bool> _confirmTransfer(TransferDraft transfer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('Jago sɛgɛsɛgɛ'),
            content: Text(
              'Wari hakɛ: ${transfer.amount} CFA\n'
              '${transfer.isMobileMoney ? 'Nimɔrɔ' : 'Kɔnti'}: ${transfer.target}',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('A dabila'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('A ɲɛnabɔ'),
              ),
            ],
          ),
    );
    return confirmed ?? false;
  }

  Future<bool> _confirmLogout() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (dialogContext) => AlertDialog(
            title: const Text('I bɛ a fɛ ka bɔ wa?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('A dabila'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text("K'a bɔ"),
              ),
            ],
          ),
    );
    return confirmed ?? false;
  }

  String? get _statusText => switch (_voiceState) {
    VoiceProcessingState.processing => AppFeedback.processing,
    VoiceProcessingState.collectingSlots =>
      'Collecting transfer slots with ASR...',
    VoiceProcessingState.confirming => 'Waiting for user confirmation...',
    VoiceProcessingState.executing =>
      'Executing action and updating Firestore...',
    _ => null,
  };

  @override
  void dispose() {
    _appState?.removeListener(_handleNavigationChange);
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final currentTab = context.select<AppState, int>(
      (state) => state.currentTab,
    );
    final models = context.watch<ModelDownloadService>();
    final slu = context.watch<SluAsrService>();
    final tts = context.watch<TTSService>();
    final numbers = context.watch<NumberService>();

    return Scaffold(
      body: Stack(
        children: [
          PageView(
            controller: _pageController,
            physics: const NeverScrollableScrollPhysics(),
            children: _screens,
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _buildStatusBanner(models, slu, tts, numbers),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: BottomAppBar(
        shape: const CircularNotchedRectangle(),
        notchMargin: 8,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                _navigationButton(Icons.home_rounded, 0, currentTab),
                _navigationButton(Icons.history_rounded, 1, currentTab),
              ],
            ),
            const SizedBox(width: 48),
            Row(
              children: [
                _navigationButton(Icons.quiz_rounded, 2, currentTab),
                _navigationButton(Icons.person_rounded, 3, currentTab),
              ],
            ),
          ],
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: AnimatedScale(
        scale: _isRecording ? 1.12 : 1,
        duration: const Duration(milliseconds: 180),
        child: FloatingActionButton(
          onPressed: _isBusy ? null : _handleMicPress,
          backgroundColor: _isRecording ? Colors.red : Colors.blue,
          elevation: _isBusy ? 1 : 4,
          shape: const CircleBorder(),
          child:
              _isBusy
                  ? const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: Colors.white,
                    ),
                  )
                  : Icon(
                    _isRecording ? Icons.stop : Icons.mic,
                    color: Colors.white,
                    size: 30,
                  ),
        ),
      ),
    );
  }

  Widget _navigationButton(IconData icon, int index, int currentTab) {
    return IconButton(
      icon: Icon(icon, color: currentTab == index ? Colors.blue : Colors.grey),
      onPressed: () => _appState?.navigateTo(index),
    );
  }

  Widget _buildStatusBanner(
    ModelDownloadService models,
    SluAsrService slu,
    TTSService tts,
    NumberService numbers,
  ) {
    if (!models.isReady) {
      return const SizedBox.shrink(key: ValueKey('models-not-ready'));
    }
    final status = _statusText;
    if (status != null) {
      return Card(
        key: ValueKey(status),
        margin: const EdgeInsets.all(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 10),
              Flexible(child: Text(status)),
            ],
          ),
        ),
      );
    }

    final loading = <String>[];
    final failed = <String>[];
    if (!slu.isInitialized) {
      (slu.isLoading ? loading : failed).add('ASR/SLU');
    }
    if (!tts.isInitialized) {
      (tts.isEngineLoading ? loading : failed).add('TTS');
    }
    if (!numbers.isReady) {
      (numbers.isLoading ? loading : failed).add('Python number service');
    }
    if (loading.isEmpty && failed.isEmpty) {
      return const SizedBox.shrink(key: ValueKey('voice-ready'));
    }

    final parts = <String>[
      if (loading.isNotEmpty) 'Initializing: ${loading.join(', ')}.',
      if (failed.isNotEmpty)
        'Unavailable: ${failed.join(', ')}. Tap to retry; check module-prefixed logs.',
    ];
    return Card(
      key: ValueKey('services-${loading.join()}-${failed.join()}'),
      margin: const EdgeInsets.all(12),
      child: InkWell(
        onTap:
            failed.isEmpty
                ? null
                : () {
                  if (!slu.isInitialized && !slu.isLoading) {
                    unawaited(slu.init());
                  }
                  if (!tts.isInitialized && !tts.isEngineLoading) {
                    unawaited(tts.init());
                  }
                  if (!numbers.isReady && !numbers.isLoading) {
                    unawaited(numbers.init());
                  }
                },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(parts.join(' ')),
        ),
      ),
    );
  }
}
