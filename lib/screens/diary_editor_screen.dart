import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../models/diary_models.dart';
import '../providers/diary_providers.dart';
import '../providers/security_provider.dart';
import '../services/offline_speech_service.dart';
import '../theme/app_theme.dart';
import '../widgets/inline_banner.dart';

/// Distraction-free Create / Edit Diary Entry screen with optional mood tag,
/// local auto-titling, unsaved-changes protection, and strictly on-device
/// offline voice-to-text dictation.
class DiaryEditorScreen extends ConsumerStatefulWidget {
  const DiaryEditorScreen({super.key, this.existing});

  final DiaryEntry? existing;

  bool get isEditing => existing != null;

  @override
  ConsumerState<DiaryEditorScreen> createState() => _DiaryEditorScreenState();
}

class _DiaryEditorScreenState extends ConsumerState<DiaryEditorScreen> {
  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  late final OfflineSpeechService _speechService;
  StreamSubscription<OfflineSpeechEvent>? _speechSubscription;

  DiaryMood? _selectedMood;
  bool _saving = false;
  bool _isListening = false;
  bool _isProcessingSpeech = false;
  String _partialTranscript = '';
  String? _speechNotice;
  InlineBannerTone _speechNoticeTone = InlineBannerTone.info;
  String? _validationError;

  late final String _initialTitle;
  late final String _initialContent;
  late final DiaryMood? _initialMood;

  bool get _hasUnsavedChanges {
    return _titleController.text != _initialTitle ||
        _contentController.text != _initialContent ||
        _selectedMood != _initialMood ||
        _partialTranscript.isNotEmpty;
  }

  int get _wordCount {
    final trimmed = _contentController.text.trim();
    if (trimmed.isEmpty) return 0;
    return trimmed.split(RegExp(r'\s+')).length;
  }

  @override
  void initState() {
    super.initState();
    _initialTitle = widget.existing?.title ?? '';
    _initialContent = widget.existing?.content ?? '';
    _initialMood = widget.existing?.mood;

    _titleController = TextEditingController(text: _initialTitle);
    _contentController = TextEditingController(text: _initialContent);
    _selectedMood = _initialMood;

    _speechService = ref.read(offlineSpeechServiceProvider);
    _speechSubscription = _speechService.events.listen(_handleSpeechEvent);
  }

  @override
  void dispose() {
    _speechSubscription?.cancel();
    if (_isListening || _isProcessingSpeech) {
      _speechService.cancel();
    }
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  void _handleSpeechEvent(OfflineSpeechEvent event) {
    if (!mounted) return;
    switch (event) {
      case OfflineSpeechListening():
        setState(() {
          _isListening = true;
          _isProcessingSpeech = false;
          _speechNotice = null;
        });
      case OfflineSpeechProcessing():
        setState(() {
          _isListening = false;
          _isProcessingSpeech = true;
        });
      case OfflineSpeechTranscript(:final text, :final isFinal):
        if (isFinal) {
          final updated = DiaryTextFormatter.appendTranscript(
            existing: _contentController.text,
            transcript: text,
          );
          setState(() {
            _contentController.value = TextEditingValue(
              text: updated,
              selection: TextSelection.collapsed(offset: updated.length),
            );
            _partialTranscript = '';
            _validationError = null;
          });
        } else {
          setState(() => _partialTranscript = text);
        }
      case OfflineSpeechErrorEvent(:final failure):
        setState(() {
          _isListening = false;
          _isProcessingSpeech = false;
          _partialTranscript = '';
          _speechNotice = failure.message;
          _speechNoticeTone = InlineBannerTone.warning;
        });
      case OfflineSpeechStopped():
        setState(() {
          _isListening = false;
          _isProcessingSpeech = false;
        });
    }
  }

  Future<void> _toggleVoiceInput() async {
    final speechService = ref.read(offlineSpeechServiceProvider);

    if (_isListening || _isProcessingSpeech) {
      await speechService.stopListening();
      return;
    }

    setState(() {
      _speechNotice = null;
      _validationError = null;
    });

    final availability = await speechService.checkAvailability();
    if (!mounted) return;

    if (!availability.canUseVoiceInput) {
      setState(() {
        _speechNotice = availability.message;
        _speechNoticeTone = InlineBannerTone.info;
      });
      return;
    }

    if (availability.needsPermission) {
      // Suspend immediate auto-lock while Android displays the mic permission dialog.
      final granted = await ref
          .read(appLockControllerProvider.notifier)
          .runWithFilePickerSuspension(speechService.requestPermission);
      if (!mounted) return;
      if (!granted) {
        setState(() {
          _speechNotice =
              'Microphone permission was denied. You can still type your diary '
              'entry manually.';
          _speechNoticeTone = InlineBannerTone.warning;
        });
        return;
      }
      ref.invalidate(offlineSpeechAvailabilityProvider);
    }

    try {
      await speechService.startListening();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isListening = false;
        _isProcessingSpeech = false;
        _speechNotice = error.toString();
        _speechNoticeTone = InlineBannerTone.warning;
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    FocusScope.of(context).unfocus();

    if (_isListening) {
      await ref.read(offlineSpeechServiceProvider).stopListening();
    }

    // Commit any lingering partial transcript only if user typed nothing newer.
    var content = _contentController.text;
    if (_partialTranscript.trim().isNotEmpty) {
      content = DiaryTextFormatter.appendTranscript(
        existing: content,
        transcript: _partialTranscript,
      );
      _partialTranscript = '';
    }

    if (_titleController.text.trim().isEmpty && content.trim().isEmpty) {
      setState(
        () => _validationError = 'Write a few words or add a title before saving.',
      );
      return;
    }

    setState(() {
      _saving = true;
      _validationError = null;
    });

    try {
      final draft = DiaryDraft(
        title: _titleController.text,
        content: content,
        mood: _selectedMood,
      );
      final controller = ref.read(diaryControllerProvider);
      if (widget.isEditing) {
        await controller.updateEntry(id: widget.existing!.id, draft: draft);
      } else {
        await controller.createEntry(draft);
      }
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _validationError = 'Could not save entry. Please try again.';
        });
      }
    }
  }

  Future<void> _confirmDiscardIfNeeded() async {
    if (!_hasUnsavedChanges) {
      Navigator.of(context).pop();
      return;
    }
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Discard unsaved changes?'),
        content: const Text(
          'Your latest writing has not been saved yet. Leaving now will '
          'discard those edits.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep writing'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final availability = ref.watch(offlineSpeechAvailabilityProvider).value;
    final voiceUnavailable =
        availability != null && !availability.canUseVoiceInput;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return PopScope(
      canPop: !_hasUnsavedChanges && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscardIfNeeded();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(Icons.close_rounded),
            onPressed: _confirmDiscardIfNeeded,
          ),
          title: Text(widget.isEditing ? 'Edit entry' : 'New entry'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving…' : 'Save'),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.md,
                    AppSpacing.md,
                  ),
                  children: [
                    if (_validationError != null) ...[
                      InlineBanner(
                        message: _validationError!,
                        tone: InlineBannerTone.error,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    if (_speechNotice != null) ...[
                      InlineBanner(
                        message: _speechNotice!,
                        tone: _speechNoticeTone,
                        icon: Icons.mic_off_outlined,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ] else if (voiceUnavailable) ...[
                      InlineBanner(
                        message: availability.message,
                        tone: InlineBannerTone.info,
                        icon: Icons.mic_off_outlined,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                    ],
                    TextField(
                      controller: _titleController,
                      maxLength: DiaryTitleGenerator.maxTitleLength,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() => _validationError = null),
                      style: textTheme.titleLarge,
                      decoration: const InputDecoration(
                        hintText: 'Title (optional — auto-generated)',
                        counterText: '',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(
                          vertical: AppSpacing.xs,
                        ),
                      ),
                    ),
                    const Divider(),
                    const SizedBox(height: AppSpacing.xs),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final mood in DiaryMood.values) ...[
                            ChoiceChip(
                              label: Text('${mood.emoji} ${mood.label}'),
                              selected: _selectedMood == mood,
                              onSelected: (selected) {
                                setState(() {
                                  _selectedMood = selected ? mood : null;
                                });
                              },
                            ),
                            const SizedBox(width: AppSpacing.xs),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextField(
                      controller: _contentController,
                      maxLines: null,
                      minLines: 10,
                      keyboardType: TextInputType.multiline,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() => _validationError = null),
                      style: textTheme.bodyLarge?.copyWith(height: 1.58),
                      decoration: const InputDecoration(
                        hintText: 'Write freely about your day, thoughts, or feelings…',
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.symmetric(
                          vertical: AppSpacing.xs,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_partialTranscript.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.md,
                    AppSpacing.xs,
                    AppSpacing.md,
                    AppSpacing.xxs,
                  ),
                  child: Container(
                    width: double.infinity,
                    padding: AppSpacing.compactCardPadding,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer.withValues(
                        alpha: 0.45,
                      ),
                      borderRadius: AppRadii.control,
                    ),
                    child: Text(
                      _partialTranscript,
                      style: textTheme.bodyMedium?.copyWith(
                        fontStyle: FontStyle.italic,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                ),
              const Divider(),
              // Bottom offline dictation & word-count toolbar
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Text(
                      '$_wordCount ${_wordCount == 1 ? 'word' : 'words'}',
                      style: textTheme.labelSmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    if (_isListening)
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: Text(
                          'Listening offline…',
                          style: textTheme.labelSmall?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      )
                    else if (_isProcessingSpeech)
                      Padding(
                        padding: const EdgeInsets.only(right: AppSpacing.xs),
                        child: Text(
                          'Processing…',
                          style: textTheme.labelSmall,
                        ),
                      ),
                    Tooltip(
                      message: voiceUnavailable
                          ? 'Offline voice input unavailable on this device'
                          : _isListening
                          ? 'Stop dictation'
                          : 'Start offline voice dictation',
                      child: FilledButton.tonalIcon(
                        onPressed: voiceUnavailable ? null : _toggleVoiceInput,
                        icon: Icon(
                          _isListening
                              ? Icons.stop_rounded
                              : voiceUnavailable
                              ? Icons.mic_off_outlined
                              : Icons.mic_none_rounded,
                          size: AppIconSizes.sm,
                        ),
                        label: Text(_isListening ? 'Stop' : 'Dictate'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
