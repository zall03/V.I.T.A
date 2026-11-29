import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/app_colors.dart';
import '../../models/patient_triage.dart';
import '../../providers/triage_provider.dart';
import '../../widgets/vita_step_app_bar.dart';
import '../profile/nurse_profile_screen.dart';
import 'triage_step4_result_screen.dart';

class TriageStep3VerifyScreen extends StatefulWidget {
  final TriageProvider provider;
  final PatientTriage patient;
  final Map<String, dynamic>? extractedData;
  final String? extractionId;
  final String transcript;
  final List<String> extractionWarnings;
  final String? extractionProvider;

  const TriageStep3VerifyScreen({
    super.key,
    required this.provider,
    required this.patient,
    required this.extractedData,
    required this.extractionId,
    required this.transcript,
    this.extractionWarnings = const [],
    this.extractionProvider,
  });

  @override
  State<TriageStep3VerifyScreen> createState() =>
      _TriageStep3VerifyScreenState();
}

class _TriageStep3VerifyScreenState extends State<TriageStep3VerifyScreen> {
  late final TextEditingController _complaintController;
  late final TextEditingController _historyController;
  late final TextEditingController _symptomsController;
  late VitalsData _vitals;
  late List<dynamic> _medicalHistory;
  late Map<String, dynamic> _allergies;
  late List<dynamic> _medications;
  bool _saving = false;
  String? _error;

  Map<String, dynamic> _clinicalSource() {
    final raw = widget.extractedData ?? const <String, dynamic>{};
    return raw['data'] is Map
        ? Map<String, dynamic>.from(raw['data'] as Map)
        : raw;
  }

  @override
  void initState() {
    super.initState();
    final data = _clinicalSource();
    _complaintController = TextEditingController(
      text: (data['chief_complaint'] as String?)?.trim() ?? '',
    );
    _historyController = TextEditingController(
      text: (data['history_of_present_illness'] as String?)?.trim() ?? '',
    );
    final symptoms = (data['symptoms'] as List?)
        ?.whereType<Map>()
        .map((item) => item['text'])
        .whereType<String>()
        .where((text) => text.trim().isNotEmpty)
        .join(', ');
    _symptomsController = TextEditingController(text: symptoms ?? '');
    final vitalMap = Map<String, dynamic>.from(
      (data['vital_signs'] as Map?) ?? const {},
    );
    _vitals = VitalsData(
      systolicBp: _measured(vitalMap['systolic_bp']),
      diastolicBp: _measured(vitalMap['diastolic_bp']),
      heartRate: _measured(vitalMap['heart_rate']),
      respiratoryRate: _measured(vitalMap['respiratory_rate']),
      spo2: _measured(vitalMap['spo2']),
      temperatureC: _measuredDecimal(vitalMap['temperature']),
      avpu: '',
    );
    _medicalHistory = _sanitizeFindings(data['medical_history']);
    _medications = _sanitizeFindings(data['medications']);
    final allergies = data['allergies'];
    _allergies = allergies is Map
        ? {
            'status': _allergyStatus(allergies['status']),
            'items': _sanitizeFindings(allergies['items']),
          }
        : {'status': 'unknown', 'items': <dynamic>[]};
  }

  @override
  void dispose() {
    _complaintController.dispose();
    _historyController.dispose();
    _symptomsController.dispose();
    super.dispose();
  }

  int _measured(dynamic measurement) {
    if (measurement is! Map) return 0;
    if (measurement['availability'] != 'measured') return 0;
    final value = measurement['value'];
    return value is num ? value.round() : 0;
  }

  double _measuredDecimal(dynamic measurement) {
    if (measurement is! Map) return 0;
    if (measurement['availability'] != 'measured') return 0;
    final value = measurement['value'];
    return value is num ? value.toDouble() : 0;
  }

  String _allergyStatus(dynamic status) {
    const allowed = {'unknown', 'present', 'absent', 'uncertain'};
    return status is String && allowed.contains(status) ? status : 'unknown';
  }

  List<dynamic> _sanitizeFindings(dynamic raw) {
    if (raw is! List) return <dynamic>[];
    final result = <Map<String, dynamic>>[];
    for (final item in raw) {
      if (item is! Map) continue;
      final text = item['text'];
      if (text is! String || text.trim().isEmpty || text.length > 2000) {
        continue;
      }
      const statuses = {'present', 'absent', 'uncertain', 'conflicting'};
      const sources = {
        'patient_report',
        'observation',
        'history',
        'unknown',
      };
      final status = item['status'];
      final source = item['source'];
      result.add({
        'text': text.trim(),
        'status': status is String && statuses.contains(status)
            ? status
            : 'uncertain',
        'timing': item['timing'] is String ? item['timing'] : null,
        'source': source is String && sources.contains(source)
            ? source
            : 'unknown',
      });
    }
    return result;
  }

  Map<String, dynamic> _measurementPayload(num value, String unit) {
    if (value <= 0) {
      return {
        'value': null,
        'unit': unit,
        'availability': 'missing',
        'observed_at': null,
        'timing': null,
        'source': 'unknown',
      };
    }
    return {
      'value': value,
      'unit': unit,
      'availability': 'measured',
      'observed_at': null,
      'timing': null,
      'source': 'unknown',
    };
  }

  Map<String, dynamic> _buildClinicalData() {
    final originals = _sanitizeFindings(_clinicalSource()['symptoms']);
    final symptoms = _symptomsController.text
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .map(
          (text) => originals.cast<Map<String, dynamic>>().firstWhere(
            (finding) => finding['text'] == text,
            orElse: () => {
            'text': text,
            'status': 'present',
            'timing': null,
            'source': 'patient_report',
            },
          ),
        )
        .toList();
    final allergiesItems = _sanitizeFindings(_allergies['items']);
    return {
      'chief_complaint': _complaintController.text.trim(),
      'history_of_present_illness': _historyController.text.trim().isEmpty
          ? null
          : _historyController.text.trim(),
      'symptoms': symptoms,
      'medical_history': _medicalHistory,
      'allergies': {
        'status': _allergyStatus(_allergies['status']),
        'items': allergiesItems,
      },
      'medications': _medications,
      'vital_signs': {
        'systolic_bp': _measurementPayload(_vitals.systolicBp, 'mmHg'),
        'diastolic_bp': _measurementPayload(_vitals.diastolicBp, 'mmHg'),
        'heart_rate': _measurementPayload(_vitals.heartRate, 'beats/min'),
        'respiratory_rate': _measurementPayload(
          _vitals.respiratoryRate,
          'breaths/min',
        ),
        'temperature': _measurementPayload(_vitals.temperatureC, 'Cel'),
        'spo2': _measurementPayload(_vitals.spo2, '%'),
      },
    };
  }

  Future<void> _saveAndVerify() async {
    if (_complaintController.text.trim().isEmpty) {
      setState(() => _error = 'Keluhan utama wajib diisi.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final data = _buildClinicalData();
    try {
      await widget.provider.saveAndVerify(
        widget.patient.encounterId,
        data,
        extractionId: widget.extractionId,
      );
      await widget.provider.refresh();
      if (!mounted) return;
      final updated =
          widget.provider.findById(widget.patient.encounterId) ??
          widget.patient.copyWith(
            encounterStatus: 'ready_for_triage',
            assessmentStatus: 'verified',
            handlingStatus: 'Terverifikasi — siap triase',
            isCompleted: true,
            verifiedAt: 'Baru saja',
            verifiedBy: 'Petugas terverifikasi',
            chiefComplaint: _complaintController.text.trim(),
            vitals: _vitals,
            clinicalData: data,
            originalTranscript: widget.transcript,
          );
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TriageStep4ResultScreen(
            provider: widget.provider,
            patient: updated,
            transcript: widget.transcript,
            clinicalData: data,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = widget.provider.friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editBloodPressure() async {
    final result = await showDialog<({int systolic, int diastolic})>(
      context: context,
      builder: (_) => _BloodPressureDialog(
        initialSystolic: _vitals.systolicBp,
        initialDiastolic: _vitals.diastolicBp,
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      _vitals = _vitals.copyWith(
        systolicBp: result.systolic,
        diastolicBp: result.diastolic,
      );
    });
  }

  Future<void> _editNumber({
    required String title,
    required String label,
    required String suffix,
    required double current,
    required bool decimal,
    required void Function(double value) onSave,
  }) async {
    final value = await showDialog<double>(
      context: context,
      builder: (_) => _VitalNumberDialog(
        title: title,
        label: label,
        suffix: suffix,
        current: current,
        decimal: decimal,
      ),
    );
    if (!mounted || value == null) return;
    onSave(value);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.patient;
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: VitaStepAppBar(
        title: 'Verifikasi Klinis',
        stepText: 'Langkah 3/4',
        progress: 0.75,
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
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.badge_outlined,
                          size: 18,
                          color: AppColors.primaryDeep,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${p.queueNumber} • ${p.displayName} • ${p.gender}, ${p.ageLabel}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.navyDark,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.borderLight),
                    ),
                    child: Text(
                      widget.extractedData == null
                          ? 'Form diisi manual. Periksa setiap nilai sebelum verifikasi.'
                          : 'Nilai di bawah berasal dari ekstraksi AI${widget.extractionProvider != null ? ' (${widget.extractionProvider})' : ''}. Periksa dan koreksi sebelum verifikasi.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
                  if (widget.extractionWarnings.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8E1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFFE082)),
                      ),
                      child: Text(
                        widget.extractionWarnings.contains(
                                'mock_unrecognized_input_manual_review_required',
                              )
                            ? 'Server AI masih menggunakan mode mock (hanya mengenali teks sintetik). Aktifkan Gemini di server untuk ekstraksi percakapan bebas, atau isi form secara manual.'
                            : 'Peringatan AI: ${widget.extractionWarnings.join(', ')}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF795548),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  const Text(
                    '1. KELUHAN & RIWAYAT',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _textArea(
                    controller: _complaintController,
                    label: 'Keluhan Utama *',
                    hint: 'Keluhan utama pasien',
                    maxLines: 3,
                  ),
                  const SizedBox(height: 10),
                  _textArea(
                    controller: _historyController,
                    label: 'Riwayat Penyakit Sekarang',
                    hint: 'Durasi, onset, faktor pencetus (opsional)',
                    maxLines: 3,
                  ),
                  const SizedBox(height: 10),
                  _textArea(
                    controller: _symptomsController,
                    label: 'Gejala (pisahkan dengan koma)',
                    hint: 'Contoh: nyeri dada, sesak napas, keringat dingin',
                    maxLines: 2,
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    '2. TANDA VITAL',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textSecondary,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Ketuk kartu untuk mengisi. Kosongkan jika belum diukur.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _vitalCard(
                          label: 'Tekanan Darah',
                          value: _vitals.bpDisplay,
                          unit: 'mmHg',
                          status: _vitals.bpStatus,
                          onTap: _editBloodPressure,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _vitalCard(
                          label: 'Frekuensi Nadi',
                          value: _vitals.hrDisplay,
                          unit: 'x/mnt',
                          status: _vitals.hrStatus,
                          onTap: () => _editNumber(
                            title: 'Frekuensi Nadi',
                            label: 'Nadi',
                            suffix: 'x/mnt',
                            current: _vitals.heartRate.toDouble(),
                            decimal: false,
                            onSave: (value) => setState(
                              () => _vitals = _vitals.copyWith(
                                heartRate: value.round(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _vitalCard(
                          label: 'Pernapasan (RR)',
                          value: _vitals.rrDisplay,
                          unit: 'x/mnt',
                          status: _vitals.rrStatus,
                          onTap: () => _editNumber(
                            title: 'Frekuensi Napas',
                            label: 'RR',
                            suffix: 'x/mnt',
                            current: _vitals.respiratoryRate.toDouble(),
                            decimal: false,
                            onSave: (value) => setState(
                              () => _vitals = _vitals.copyWith(
                                respiratoryRate: value.round(),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _vitalCard(
                          label: 'Saturasi O2 (SpO2)',
                          value: _vitals.spo2Display,
                          unit: '',
                          status: _vitals.spo2Status,
                          highlighted: true,
                          onTap: () => _editNumber(
                            title: 'Saturasi Oksigen',
                            label: 'SpO2',
                            suffix: '%',
                            current: _vitals.spo2.toDouble(),
                            decimal: false,
                            onSave: (value) => setState(
                              () => _vitals = _vitals.copyWith(
                                spo2: value.round(),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _vitalCard(
                    label: 'Suhu Tubuh',
                    value: _vitals.tempDisplay,
                    unit: '',
                    status: _vitals.tempStatus,
                    onTap: () => _editNumber(
                      title: 'Suhu Tubuh',
                      label: 'Suhu',
                      suffix: '°C',
                      current: _vitals.temperatureC,
                      decimal: true,
                      onSave: (value) => setState(
                        () => _vitals = _vitals.copyWith(temperatureC: value),
                      ),
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 14),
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
                    height: 52,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryDeep,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: _saving ? null : _saveAndVerify,
                      child: _saving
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
                                  'Menyimpan & verifikasi...',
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
                                Icon(Icons.verified_rounded, size: 19),
                                SizedBox(width: 8),
                                Text(
                                  'Simpan & Verifikasi',
                                  style: TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Assessment disimpan ke server. Klasifikasi IITT tidak dihitung otomatis.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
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

  Widget _textArea({
    required TextEditingController controller,
    required String label,
    required String hint,
    required int maxLines,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  Widget _vitalCard({
    required String label,
    required String value,
    required String unit,
    required String status,
    required VoidCallback onTap,
    bool highlighted = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: highlighted ? AppColors.primaryTintSoft : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted ? AppColors.primaryBlue : AppColors.borderLight,
            width: highlighted ? 1.3 : 1.1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: highlighted
                          ? AppColors.primaryDeep
                          : AppColors.textSecondary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(
                  Icons.edit_outlined,
                  size: 15,
                  color: AppColors.primaryBlue,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Flexible(
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: highlighted
                          ? AppColors.primaryDeep
                          : AppColors.navyDark,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (unit.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  Text(
                    unit,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(
              status,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: highlighted
                    ? AppColors.primaryBlue
                    : AppColors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

class _BloodPressureDialog extends StatefulWidget {
  final int initialSystolic;
  final int initialDiastolic;

  const _BloodPressureDialog({
    required this.initialSystolic,
    required this.initialDiastolic,
  });

  @override
  State<_BloodPressureDialog> createState() => _BloodPressureDialogState();
}

class _BloodPressureDialogState extends State<_BloodPressureDialog> {
  late final TextEditingController _systolicController;
  late final TextEditingController _diastolicController;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _systolicController = TextEditingController(
      text: widget.initialSystolic > 0 ? '${widget.initialSystolic}' : '',
    );
    _diastolicController = TextEditingController(
      text: widget.initialDiastolic > 0 ? '${widget.initialDiastolic}' : '',
    );
  }

  @override
  void dispose() {
    _systolicController.dispose();
    _diastolicController.dispose();
    super.dispose();
  }

  void _submit() {
    final sysText = _systolicController.text.trim();
    final diaText = _diastolicController.text.trim();
    if (sysText.isEmpty && diaText.isEmpty) {
      Navigator.pop(context, (systolic: 0, diastolic: 0));
      return;
    }
    final sys = int.tryParse(sysText);
    final dia = int.tryParse(diaText);
    if (sys == null || dia == null || sys <= 0 || dia <= 0) {
      setState(() {
        _errorText = 'Isi sistolik dan diastolik, atau kosongkan keduanya.';
      });
      return;
    }
    Navigator.pop(context, (systolic: sys, diastolic: dia));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Tekanan Darah'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _systolicController,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) {
                    if (_errorText != null) setState(() => _errorText = null);
                  },
                  decoration: const InputDecoration(
                    labelText: 'Sistolik',
                    suffixText: 'mmHg',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _diastolicController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) {
                    if (_errorText != null) setState(() => _errorText = null);
                  },
                  onSubmitted: (_) => _submit(),
                  decoration: const InputDecoration(
                    labelText: 'Diastolik',
                    suffixText: 'mmHg',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _errorText ?? 'Kosongkan keduanya jika belum diukur.',
            style: TextStyle(
              fontSize: 12,
              color: _errorText != null
                  ? const Color(0xFFB42318)
                  : AppColors.textSecondary,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

class _VitalNumberDialog extends StatefulWidget {
  final String title;
  final String label;
  final String suffix;
  final double current;
  final bool decimal;

  const _VitalNumberDialog({
    required this.title,
    required this.label,
    required this.suffix,
    required this.current,
    required this.decimal,
  });

  @override
  State<_VitalNumberDialog> createState() => _VitalNumberDialogState();
}

class _VitalNumberDialogState extends State<_VitalNumberDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.current > 0
          ? (widget.decimal
                ? widget.current.toStringAsFixed(1).replaceAll('.', ',')
                : widget.current.toStringAsFixed(0))
          : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final raw = _controller.text.trim();
    if (raw.isEmpty) {
      Navigator.pop(context, 0.0);
      return;
    }
    final normalized = raw.replaceAll(',', '.');
    final parsed = double.tryParse(normalized);
    if (parsed == null || parsed <= 0) {
      setState(() => _errorText = 'Format angka tidak valid.');
      return;
    }
    Navigator.pop(context, parsed);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: TextInputType.numberWithOptions(decimal: widget.decimal),
        inputFormatters: [
          FilteringTextInputFormatter.allow(
            widget.decimal ? RegExp(r'[0-9.,]') : RegExp(r'[0-9]'),
          ),
        ],
        onChanged: (_) {
          if (_errorText != null) setState(() => _errorText = null);
        },
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: widget.label,
          suffixText: widget.suffix,
          border: const OutlineInputBorder(),
          helperText: 'Kosongkan jika belum diukur.',
          errorText: _errorText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: _submit,
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
