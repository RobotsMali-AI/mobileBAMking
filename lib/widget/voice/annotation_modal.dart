import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../models/voice_intent.dart';
import '../../services/audio_record_service.dart';
import '../../services/storage_service.dart';
import '../../services/database_service.dart';
import '../../services/action_handler.dart';
import '../../utils/app_feedback.dart';
import '../../utils/constants.dart';

class AnnotationModal extends StatefulWidget {
  final String primaryAudioPath;
  const AnnotationModal({super.key, required this.primaryAudioPath});

  @override
  State<AnnotationModal> createState() => _AnnotationModalState();
}

class _AnnotationModalState extends State<AnnotationModal> {
  String _selectedScenario = 'Operation'; // [cite: 46]
  String _selectedAction = 'get_balance'; // [cite: 46]

  // Entity State Variables
  String _pageValue = AppConstants.navigationPages.first;
  String _topicValue = AppConstants.faqTopics.first;
  String _categoryValue = AppConstants.faqCategories.first;

  // Audio & Input State for Transfers
  bool _isRecordingAmount = false;
  bool _isRecordingNumber = false;
  String? _amountAudioPath;
  String? _numberAudioPath;
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _numberController = TextEditingController();

  bool _isUploading = false;

  final Map<String, List<String>> _actions = {
    'Navigate': ['Maps_to', 'logout'],
    'Operation': ['get_balance', 'transfer_to_account', 'transfer_to_momo'],
    'FAQ': ['search_faq'],
  };

  // Helper to format digit inputs (e.g., "100" -> "1-0-0")
  String _formatDashSeparated(String input) {
    return input.replaceAll('-', '').split('').join('-');
  }

  // Generates the correct entity mapping based on the chosen action
  List<Map<String, String>> _buildEntitiesPayload() {
    List<Map<String, String>> entities = [];

    if (_selectedAction == 'Maps_to') {
      entities.add({"type": "page", "filler": _pageValue});
    } else if (_selectedAction == 'search_faq') {
      entities.add({"type": "topic", "filler": _topicValue});
      entities.add({"type": "category", "filler": _categoryValue});
    } else if (_selectedAction.contains('transfer')) {
      entities.add({"type": "amount", "filler": _amountController.text});
      entities.add({
        "type":
            _selectedAction == 'transfer_to_momo'
                ? "phone_number"
                : "account_number",
        "filler": _formatDashSeparated(_numberController.text),
      });
    }
    return entities;
  }

  Future<void> _handleConfirm() async {
    setState(() => _isUploading = true);
    final storage = context.read<StorageService>();
    final db = context.read<DatabaseService>();
    final actions = context.read<ActionHandler>();
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final uploads = await Future.wait<String?>([
        storage.uploadVoiceFile(
          widget.primaryAudioPath,
          'intents/$timestamp.wav',
        ),
        _amountAudioPath == null
            ? Future<String?>.value()
            : storage.uploadVoiceFile(
              _amountAudioPath!,
              'digits/amount_$timestamp.wav',
            ),
        _numberAudioPath == null
            ? Future<String?>.value()
            : storage.uploadVoiceFile(
              _numberAudioPath!,
              'digits/number_$timestamp.wav',
            ),
      ]);
      final entitiesPayload = _buildEntitiesPayload();
      await db.saveVoiceAnnotation(
        mainAudioUrl: uploads[0]!,
        amountAudioUrl: uploads[1],
        numberAudioUrl: uploads[2],
        annotation: {
          'scenario': _selectedScenario,
          'action': _selectedAction,
          'entities': entitiesPayload,
        },
      );

      final intent = VoiceIntent(
        scenario: _selectedScenario,
        action: _selectedAction,
        entities: [
          for (final entity in entitiesPayload)
            VoiceEntity(type: entity['type']!, filler: entity['filler']!),
        ],
      );
      TransferDraft? transfer;
      if (intent.isTransfer) {
        transfer = await actions.prepareTransfer(
          action: intent.action,
          rawAmount: _amountController.text,
          rawTarget: _numberController.text,
        );
      }
      await actions.execute(intent, transfer: transfer);
      if (mounted) Navigator.pop(context);
    } on ActionException catch (error, stackTrace) {
      debugPrint('[ANNOTATION] action failed: ${error.technicalMessage}');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) AppFeedback.showError(context, error.userMessage);
    } catch (error, stackTrace) {
      debugPrint('[ANNOTATION] upload/save failed: $error');
      debugPrintStack(stackTrace: stackTrace);
      if (mounted) AppFeedback.showError(context, AppFeedback.actionFailure);
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _numberController.dispose();
    super.dispose();
  }

  Widget _buildDynamicEntityFields() {
    if (_selectedAction == 'Maps_to') {
      return DropdownButtonFormField<String>(
        value: _pageValue,
        decoration: const InputDecoration(labelText: "Target Page"),
        items:
            AppConstants.navigationPages
                .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                .toList(),
        onChanged: (val) => setState(() => _pageValue = val!),
      );
    } else if (_selectedAction == 'search_faq') {
      return Column(
        children: [
          DropdownButtonFormField<String>(
            value: _topicValue,
            decoration: const InputDecoration(labelText: "FAQ Topic"),
            items:
                AppConstants.faqTopics
                    .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                    .toList(),
            onChanged: (val) => setState(() => _topicValue = val!),
          ),
          DropdownButtonFormField<String>(
            value: _categoryValue,
            decoration: const InputDecoration(labelText: "FAQ Category"),
            items:
                AppConstants.faqCategories
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
            onChanged: (val) => setState(() => _categoryValue = val!),
          ),
        ],
      );
    } else if (_selectedAction.contains('transfer')) {
      String targetLabel =
          _selectedAction == 'transfer_to_momo'
              ? "Phone Number"
              : "Account Number";
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const Text(
            "1. Amount Entry",
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
          Row(
            children: [
              IconButton(
                icon: Icon(
                  _isRecordingAmount ? Icons.stop : Icons.mic,
                  color: _isRecordingAmount ? Colors.red : Colors.blue,
                ),
                onPressed: () async {
                  final rec = Provider.of<AudioRecordService>(
                    context,
                    listen: false,
                  );
                  if (!_isRecordingAmount) {
                    await rec.startRecording(
                      "amount_${DateTime.now().millisecondsSinceEpoch}",
                    );
                    setState(() => _isRecordingAmount = true);
                  } else {
                    _amountAudioPath = await rec.stopRecording();
                    setState(() => _isRecordingAmount = false);
                  }
                },
              ),
              Expanded(
                child: TextField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: "Amount record, then Type it",
                    hintText: "e.g. 10000",
                  ),
                  enabled:
                      _amountAudioPath != null, // Only enable after recording
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            "2. $targetLabel Entry",
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          Row(
            children: [
              IconButton(
                icon: Icon(
                  _isRecordingNumber ? Icons.stop : Icons.mic,
                  color: _isRecordingNumber ? Colors.red : Colors.blue,
                ),
                onPressed: () async {
                  final rec = Provider.of<AudioRecordService>(
                    context,
                    listen: false,
                  );
                  if (!_isRecordingNumber) {
                    await rec.startRecording(
                      "number_${DateTime.now().millisecondsSinceEpoch}",
                    );
                    setState(() => _isRecordingNumber = true);
                  } else {
                    _numberAudioPath = await rec.stopRecording();
                    setState(() => _isRecordingNumber = false);
                  }
                },
              ),
              Expanded(
                child: TextField(
                  controller: _numberController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: "Digit-wise number record, then Type it",
                    hintText: "e.g. 7617...",
                  ),
                  enabled:
                      _numberAudioPath != null, // Only enable after recording
                ),
              ),
            ],
          ),
        ],
      );
    }
    return const SizedBox.shrink(); // No entities required for get_balance or logout
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: Container(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              "Annotate Intent",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const Divider(),

            DropdownButtonFormField<String>(
              value: _selectedScenario,
              decoration: const InputDecoration(labelText: "Scenario"),
              items:
                  _actions.keys
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
              onChanged:
                  (val) => setState(() {
                    _selectedScenario = val!;
                    _selectedAction = _actions[val]!.first;
                  }),
            ),

            DropdownButtonFormField<String>(
              value: _selectedAction,
              decoration: const InputDecoration(labelText: "Action"),
              items:
                  _actions[_selectedScenario]!
                      .map((a) => DropdownMenuItem(value: a, child: Text(a)))
                      .toList(),
              onChanged: (val) => setState(() => _selectedAction = val!),
            ),

            const SizedBox(height: 16),
            _buildDynamicEntityFields(),

            const SizedBox(height: 30),
            if (_isUploading)
              const CircularProgressIndicator()
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  TextButton(
                    onPressed: () {
                      unawaited(
                        context
                            .read<AudioRecordService>()
                            .deleteTemporaryFile(),
                      );
                      Navigator.pop(context);
                    },
                    child: const Text(
                      "Discard",
                      style: TextStyle(color: Colors.red),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: _handleConfirm,
                    child: const Text("Confirm & Upload"),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
