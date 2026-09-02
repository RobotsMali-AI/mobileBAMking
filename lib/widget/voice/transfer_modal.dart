import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../services/audio_record_service.dart';
import '../../services/slu_asr_service.dart';
import '../../services/tts_service.dart';
import '../../utils/app_feedback.dart';

class TransferSlotModal extends StatefulWidget {
  const TransferSlotModal({super.key, required this.action});

  final String action;

  @override
  State<TransferSlotModal> createState() => _TransferSlotModalState();
}

class _TransferSlotModalState extends State<TransferSlotModal> {
  int _currentStep = 1;
  bool _isRecording = false;
  bool _isProcessing = false;
  String _transcribedNumber = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(context.read<TTSService>().speak('Nimɔrɔ fɔ kelen kelen'));
      }
    });
  }

  Future<void> _toggleRecording() async {
    final recorder = context.read<AudioRecordService>();
    final slu = context.read<SluAsrService>();
    try {
      if (!_isRecording) {
        await recorder.startRecording(
          'slot_${_currentStep}_${DateTime.now().millisecondsSinceEpoch}',
        );
        if (!mounted) return;
        setState(() {
          _isRecording = true;
          _isProcessing = false;
        });
        return;
      }

      setState(() {
        _isRecording = false;
        _isProcessing = true;
      });
      final path = await recorder.stopRecording();
      try {
        final transcription = (await slu.transcribeSpeech(path)).trim();
        if (transcription.isEmpty) {
          throw StateError('ASR returned an empty slot transcription.');
        }
        if (!mounted) return;
        if (_currentStep == 1) {
          setState(() {
            _transcribedNumber = transcription;
            _currentStep = 2;
            _isProcessing = false;
          });
          unawaited(context.read<TTSService>().speak('Wari hakɛ fɔ'));
        } else {
          Navigator.pop(context, {
            'number': _transcribedNumber,
            'amount': transcription,
          });
        }
      } finally {
        await recorder.deleteTemporaryFile(path);
      }
    } catch (error, stackTrace) {
      debugPrint('[TRANSFER:SLOTS] failed step=$_currentStep: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (!mounted) return;
      setState(() {
        _isRecording = false;
        _isProcessing = false;
      });
      AppFeedback.showError(context, AppFeedback.asrFailure);
    }
  }

  Future<void> _cancel() async {
    await context.read<TTSService>().stop();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isMobileMoney = widget.action == 'transfer_to_momo';
    final title =
        _currentStep == 1
            ? (isMobileMoney ? 'Nimɔrɔ' : 'Kɔnti nimɔrɔ')
            : 'Wari hakɛ';
    final subtitle =
        _currentStep == 1
            ? 'Mikoro digi ka nimɔrɔ fɔ kelen kelen'
            : 'Mikoro digi ka wari hakɛ fɔ';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: Column(
                key: ValueKey(_currentStep),
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(subtitle, style: const TextStyle(color: Colors.grey)),
                ],
              ),
            ),
            const SizedBox(height: 32),
            if (_isProcessing)
              const CircularProgressIndicator()
            else
              AnimatedScale(
                scale: _isRecording ? 1.12 : 1,
                duration: const Duration(milliseconds: 180),
                child: GestureDetector(
                  onTap: _toggleRecording,
                  child: Container(
                    height: 80,
                    width: 80,
                    decoration: BoxDecoration(
                      color: _isRecording ? Colors.red : Colors.blue,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: (_isRecording ? Colors.red : Colors.blue)
                              .withValues(alpha: 0.35),
                          blurRadius: 10,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: Icon(
                      _isRecording ? Icons.stop : Icons.mic,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 32),
            TextButton(
              onPressed: _isProcessing ? null : _cancel,
              child: const Text(
                'A dabila',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
