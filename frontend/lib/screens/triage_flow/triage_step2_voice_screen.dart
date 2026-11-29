import 'package:flutter/material.dart';
import 'dart:io';
import 'dart:async';
import 'package:record/record.dart';
import 'package:path_provider/path_provider.dart';
import 'package:whisper_ggml/whisper_ggml.dart';

import '../../core/constants/app_colors.dart';
import '../../models/patient_triage.dart';
import '../../providers/triage_provider.dart';
import '../../widgets/vita_step_app_bar.dart';
import '../profile/nurse_profile_screen.dart';
import 'triage_step3_verify_screen.dart';

class TriageStep2VoiceScreen extends StatefulWidget {
  final TriageProvider provider;
  final PatientTriage patient;

  const TriageStep2VoiceScreen({
    super.key,
    required this.provider,
    required this.patient,
  });

  @override
  State<TriageStep2VoiceScreen> createState() => _TriageStep2VoiceScreenState();
}

class _TriageStep2VoiceScreenState extends State<TriageStep2VoiceScreen> {
  late final TextEditingController _transcriptController;
  bool _extracting = false;
  String? _status;
  String? _error;
  final _recorder = AudioRecorder();
  final _whisper = WhisperController();
  bool _recording = false;
  bool _speechBusy = false;
  String? _audioPath;
  String _source = 'manual_text';
  Timer? _recordingLimit;

  Future<void> _toggleMicrophone() async {
    if (_speechBusy || _extracting) return;
    setState(() { _speechBusy = true; _error = null; });
    try {
      if (_recording) {
        _recordingLimit?.cancel();
        final path = await _recorder.stop();
        if (!mounted) return;
        setState(() => _recording = false);
        if (path == null) throw StateError('recording_unavailable');
        final result = await _whisper.transcribe(
          model: WhisperModel.base, audioPath: path, lang: 'id',
          noContext: true,
        );
        if (!mounted) return;
        final text = result?.transcription.text.trim() ?? '';
        if (text.isEmpty) throw StateError('empty_transcript');
        _transcriptController.text = [_transcriptController.text.trim(), text]
            .where((part) => part.isNotEmpty).join('\n');
        _source = 'on_device_stt';
      } else {
        final modelPath = await _whisper.getPath(WhisperModel.base);
        if (!await File(modelPath).exists()) {
          if (!mounted) return;
          final consent = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
            title: const Text('Unduh model suara'),
            content: const Text('Model Base multilingual membutuhkan sekitar 150 MB unduhan dan ruang penyimpanan. Setelah terpasang, transkripsi berjalan lokal tanpa internet. Unduh sekarang?'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Batal')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Unduh')),
            ],
          ));
          if (consent != true) return;
          await _whisper.downloadModel(WhisperModel.base);
        }
        if (!mounted) return;
        if (!await _recorder.hasPermission()) throw StateError('microphone_permission_denied');
        final directory = await getTemporaryDirectory();
        _audioPath = '${directory.path}/vita-${DateTime.now().microsecondsSinceEpoch}.wav';
        await _recorder.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: _audioPath!);
        if (!mounted) { await _recorder.cancel(); return; }
        setState(() => _recording = true);
        _recordingLimit = Timer(const Duration(minutes: 2), () {
          if (mounted && _recording && !_speechBusy) _toggleMicrophone();
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Rekam/transkripsi gagal. Periksa izin mikrofon, unduhan model, dan ruang penyimpanan. Input manual tetap tersedia.');
    } finally {
      if (!_recording && _audioPath != null) {
        final audio = File(_audioPath!);
        if (await audio.exists()) await audio.delete();
        _audioPath = null;
      }
      if (mounted) setState(() => _speechBusy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _transcriptController = TextEditingController(
      text: widget.patient.originalTranscript,
    );
  }

  @override
  void dispose() {
    _recordingLimit?.cancel();
    _recorder.dispose();
    _transcriptController.dispose();
    super.dispose();
  }

  Future<void> _extractWithAi() async {
    final transcript = _transcriptController.text.trim();
    if (transcript.isEmpty) {
      setState(() => _error = 'Isi transkrip terlebih dahulu.');
      return;
    }
    setState(() {
      _extracting = true;
      _status = 'Menyimpan transkrip...';
      _error = null;
    });
    try {
      final result = await widget.provider.extractTranscript(
        widget.patient.encounterId,
        transcript,
        source: _source,
        onStatus: (status) {
          if (mounted) setState(() => _status = status);
        },
      );
      if (!mounted) return;
      final data = result['data'];
      final warnings = (result['warnings'] as List?)
              ?.whereType<String>()
              .toList() ??
          const <String>[];
      _openVerification(
        extractedData: data is Map
            ? Map<String, dynamic>.from(data)
            : null,
        extractionId: result['id'] as String?,
        transcript: transcript,
        extractionWarnings: warnings,
        extractionProvider: result['provider'] as String?,
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error =
            '${widget.provider.friendlyError(error)} Anda tetap dapat mengisi form secara manual.';
      });
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
  }

  Future<void> _openManualForm() async {
    final transcript = _transcriptController.text.trim();
    if (transcript.isEmpty) {
      setState(() => _error = 'Isi transkrip terlebih dahulu.');
      return;
    }
    setState(() => _extracting = true);
    try {
      await widget.provider.saveManualTranscript(widget.patient.encounterId, transcript, source: _source);
      if (!mounted) return;
    } catch (error) {
      if (mounted) setState(() => _error = widget.provider.friendlyError(error));
      return;
    } finally {
      if (mounted) setState(() => _extracting = false);
    }
    _openVerification(
      extractedData: null,
      extractionId: null,
      transcript: transcript,
    );
  }

  void _openVerification({
    required Map<String, dynamic>? extractedData,
    required String? extractionId,
    required String transcript,
    List<String> extractionWarnings = const [],
    String? extractionProvider,
  }) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => TriageStep3VerifyScreen(
          provider: widget.provider,
          patient: widget.patient,
          extractedData: extractedData,
          extractionId: extractionId,
          transcript: transcript,
          extractionWarnings: extractionWarnings,
          extractionProvider: extractionProvider,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: VitaStepAppBar(
        title: 'Transkrip Triase',
        stepText: 'Langkah 2/4',
        progress: 0.50,
        onProfileTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => NurseProfileScreen(provider: widget.provider),
            ),
          );
        },
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.borderLight),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.badge_outlined,
                              size: 18,
                              color: AppColors.primaryDeep,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '${p.queueNumber} • ${p.displayName}',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.navyDark,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${p.gender} • ${p.ageLabel} • ${p.handlingStatus}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primaryBorder),
                    ),
                    child: const Text(
                      'Rekam suara memakai whisper.cpp lokal, bahasa Indonesia. Periksa hasil transkripsi sebelum ekstraksi. Input manual tetap tersedia.',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.navyDark,
                        height: 1.4,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (Platform.isAndroid) ...[
                    FilledButton.icon(
                      onPressed: _speechBusy || _extracting ? null : _toggleMicrophone,
                      icon: Icon(_recording ? Icons.stop : Icons.mic),
                      label: Text(_speechBusy ? 'Menyiapkan model / memproses suara...' : _recording ? 'Hentikan & Transkripsikan' : 'Rekam Suara'),
                    ),
                    const SizedBox(height: 12),
                  ],
                  const Text(
                    'TRANSKRIP WAWANCARA',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: TextField(
                      controller: _transcriptController,
                      maxLines: 12,
                      minLines: 8,
                      enabled: !_extracting,
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1.5,
                        color: AppColors.textPrimary,
                      ),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        isDense: true,
                        hintText:
                            'Contoh: Pasien mengeluh nyeri dada sejak 30 menit, sesak napas. TD 150/95, nadi 118, RR 28, SpO2 89%, suhu 36,8 derajat.',
                        hintStyle: TextStyle(
                          color: AppColors.textSubtle,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tanda vital yang disebutkan akan diekstrak oleh AI dan dapat diperiksa kembali di langkah berikutnya.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      height: 1.4,
                    ),
                  ),
                  if (_extracting && _status != null) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _status!,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3F3),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFF3C4C4)),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF7A271A),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.borderLight)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryDeep,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _extracting || _recording || _speechBusy ? null : _extractWithAi,
                      child: _extracting
                          ? const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                ),
                                SizedBox(width: 10),
                                Text(
                                  'Mengekstrak...',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            )
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.auto_awesome_rounded, size: 19),
                                SizedBox(width: 8),
                                Text(
                                  'Ekstrak dengan AI',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward_rounded, size: 19),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton.icon(
                      onPressed: _extracting || _recording || _speechBusy ? null : _openManualForm,
                      icon: const Icon(Icons.edit_note_rounded, size: 19),
                      label: const Text('Isi Form Manual'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
