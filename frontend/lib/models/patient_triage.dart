import 'triage_enums.dart';

class VitalHistoryEntry {
  final String timeLabel;
  final String sourceBadge;
  final String vitalsLine;
  final String note;
  final bool isLatest;

  const VitalHistoryEntry({
    required this.timeLabel,
    required this.sourceBadge,
    required this.vitalsLine,
    required this.note,
    this.isLatest = false,
  });
}

class VitalsData {
  int systolicBp;
  int diastolicBp;
  int heartRate;
  int respiratoryRate;
  int spo2;
  double temperatureC;
  String avpu;

  VitalsData({
    required this.systolicBp,
    required this.diastolicBp,
    required this.heartRate,
    required this.respiratoryRate,
    required this.spo2,
    required this.temperatureC,
    required this.avpu,
  });

  bool get hasAny =>
      systolicBp > 0 ||
      diastolicBp > 0 ||
      heartRate > 0 ||
      respiratoryRate > 0 ||
      spo2 > 0 ||
      temperatureC > 0;

  String get bpValue => '$systolicBp/$diastolicBp';
  String get tempComma => temperatureC.toStringAsFixed(1).replaceAll('.', ',');
  String get bpDisplay => systolicBp > 0 && diastolicBp > 0 ? bpValue : '—';
  String get hrDisplay => heartRate > 0 ? '$heartRate' : '—';
  String get rrDisplay => respiratoryRate > 0 ? '$respiratoryRate' : '—';
  String get spo2Display => spo2 > 0 ? '$spo2%' : '—';
  String get tempDisplay => temperatureC > 0 ? '$tempComma °C' : '—';
  String get avpuDisplay => avpu.trim().isEmpty ? 'Tidak tersedia' : avpu;

  String get bpStatus => systolicBp <= 0 || diastolicBp <= 0
      ? 'Belum diukur'
      : systolicBp >= 140 || diastolicBp >= 90
      ? 'Pre-Hipertensi'
      : systolicBp < 90
      ? 'Hipotensi'
      : 'Normal';

  String get hrStatus => heartRate <= 0
      ? 'Belum diukur'
      : heartRate > 100
      ? 'Takikardia'
      : heartRate < 60
      ? 'Bradikardia'
      : 'Normal';

  String get rrStatus => respiratoryRate <= 0
      ? 'Belum diukur'
      : respiratoryRate > 24
      ? 'Takipnea'
      : respiratoryRate < 12
      ? 'Bradipnea'
      : 'Normal';

  String get spo2Status => spo2 <= 0
      ? 'Belum diukur'
      : spo2 < 90
      ? 'Hipoksia Kritis'
      : spo2 < 94
      ? 'Hipoksia Sedang'
      : spo2 < 96
      ? 'Batas Bawah'
      : 'Normal';

  String get tempStatus => temperatureC <= 0
      ? 'Belum diukur'
      : temperatureC >= 38.0
      ? 'Febris'
      : temperatureC < 36.0
      ? 'Hipotermia'
      : 'Afebris (Normal)';

  VitalsData copyWith({
    int? systolicBp,
    int? diastolicBp,
    int? heartRate,
    int? respiratoryRate,
    int? spo2,
    double? temperatureC,
    String? avpu,
  }) {
    return VitalsData(
      systolicBp: systolicBp ?? this.systolicBp,
      diastolicBp: diastolicBp ?? this.diastolicBp,
      heartRate: heartRate ?? this.heartRate,
      respiratoryRate: respiratoryRate ?? this.respiratoryRate,
      spo2: spo2 ?? this.spo2,
      temperatureC: temperatureC ?? this.temperatureC,
      avpu: avpu ?? this.avpu,
    );
  }
}

class PatientTriage {
  final String id;
  final String patientId;
  final String encounterId;
  final String queueNumber;
  final String name;
  final int ageYears;
  final String gender;
  final IITTAgeGroup ageGroup;
  final String caseType;
  final String arrivalTime;
  final String verifiedAt;
  final String verifiedBy;
  final bool nikVerified;
  final bool isOfflineArchive;
  final TriagePriority priority;
  final List<String> objectiveTriggers;
  final String chiefComplaint;
  final int? painScaleNrs;
  final String handlingStatus;
  final bool isCompleted;
  final bool manualOverride;
  final String? overrideReason;
  final bool satusehatSynced;
  final String sandboxId;
  final String originalTranscript;
  final int audioDurationSeconds;
  final String bedLabel;
  final String outcomeSummary;
  final List<VitalHistoryEntry> vitalHistory;
  final VitalsData vitals;
  final String encounterStatus;
  final String assessmentStatus;
  final int encounterVersion;
  final String? assessmentId;
  final Map<String, dynamic> clinicalData;

  const PatientTriage({
    required this.id,
    required this.queueNumber,
    required this.name,
    required this.ageYears,
    required this.gender,
    required this.ageGroup,
    required this.arrivalTime,
    required this.priority,
    required this.objectiveTriggers,
    required this.chiefComplaint,
    required this.vitals,
    this.patientId = '',
    this.encounterId = '',
    this.caseType = 'Non-Trauma',
    this.verifiedAt = 'Belum diverifikasi',
    this.verifiedBy = 'Belum diverifikasi',
    this.nikVerified = false,
    this.isOfflineArchive = false,
    this.painScaleNrs,
    this.handlingStatus = 'Draft',
    this.isCompleted = false,
    this.manualOverride = false,
    this.overrideReason,
    this.satusehatSynced = false,
    this.sandboxId = '',
    this.originalTranscript = '',
    this.audioDurationSeconds = 0,
    this.bedLabel = 'Ruang IGD',
    this.outcomeSummary = 'Dokumentasi klinis',
    this.vitalHistory = const [],
    this.encounterStatus = 'draft',
    this.assessmentStatus = 'none',
    this.encounterVersion = 1,
    this.assessmentId,
    this.clinicalData = const {},
  });

  factory PatientTriage.fromBackend({
    required Map<String, dynamic> patient,
    required Map<String, dynamic> encounter,
    Map<String, dynamic>? assessment,
    String transcript = '',
  }) {
    final data = Map<String, dynamic>.from(
      (assessment?['data'] as Map?) ?? const {},
    );
    final vitalMap = Map<String, dynamic>.from(
      (data['vital_signs'] as Map?) ?? const {},
    );
    final birthDate = patient['birth_date'] as String?;
    final age = _ageFromBirthDate(birthDate);
    final encounterNumber = (encounter['encounter_number'] as String?) ?? '';
    final status = (encounter['status'] as String?) ?? 'draft';
    final assessmentStatus =
        (assessment?['assessment_status'] as String?) ?? 'none';
    final vitals = VitalsData(
      systolicBp: _measurement(vitalMap['systolic_bp']),
      diastolicBp: _measurement(vitalMap['diastolic_bp']),
      heartRate: _measurement(vitalMap['heart_rate']),
      respiratoryRate: _measurement(vitalMap['respiratory_rate']),
      spo2: _measurement(vitalMap['spo2']),
      temperatureC: _measurementDecimal(vitalMap['temperature']),
      avpu: '',
    );
    final complaint =
        (data['chief_complaint'] as String?)?.trim().isNotEmpty == true
        ? (data['chief_complaint'] as String).trim()
        : 'Belum ada keluhan utama tercatat';
    final verifiedAt = _formatTime(assessment?['verified_at'] as String?);
    final createdAt =
        (encounter['started_at'] as String?) ??
        (encounter['created_at'] as String?);

    return PatientTriage(
      id: (encounter['id'] as String?) ?? '',
      patientId: (patient['id'] as String?) ?? '',
      encounterId: (encounter['id'] as String?) ?? '',
      queueNumber: _queueNumber(encounterNumber),
      name: (patient['full_name'] as String?)?.trim() ?? '',
      ageYears: age,
      gender: _gender(patient['sex'] as String?),
      ageGroup: age <= 0
          ? IITTAgeGroup.unknown
          : age < 12
          ? IITTAgeGroup.pediatric
          : IITTAgeGroup.adult,
      arrivalTime: _relativeTime(createdAt),
      verifiedAt: verifiedAt,
      verifiedBy: assessment?['verified_by'] != null
          ? 'Petugas terverifikasi'
          : 'Belum diverifikasi',
      priority: TriagePriority.unknown,
      objectiveTriggers: const [],
      chiefComplaint: complaint,
      handlingStatus: _statusLabel(status),
      isCompleted: status == 'ready_for_triage',
      originalTranscript: transcript,
      vitalHistory: _historyFromAssessment(assessment, vitals, complaint),
      vitals: vitals,
      encounterStatus: status,
      assessmentStatus: assessmentStatus,
      encounterVersion: (encounter['version'] as num?)?.toInt() ?? 1,
      assessmentId: assessment?['id'] as String?,
      clinicalData: data,
    );
  }

  String get displayName => name.trim().isEmpty ? 'Identitas sementara' : name;
  String get ageLabel => ageYears > 0 ? '$ageYears th' : 'Usia belum diisi';
  bool get hasVitals => vitals.hasAny;
  bool get isVerified =>
      assessmentStatus == 'verified' || encounterStatus == 'ready_for_triage';
  bool get isActive =>
      encounterStatus == 'draft' || encounterStatus == 'in_progress';

  String get painCategoryText {
    final score = painScaleNrs;
    if (score == null) return 'Tidak tersedia';
    if (score >= 9) return 'Nyeri Sangat Berat';
    if (score >= 7) return 'Nyeri Berat (VAS)';
    if (score >= 5) return 'Nyeri Sedang (VAS)';
    if (score >= 3) return 'Nyeri Ringan-Sedang';
    return 'Nyeri Ringan (VAS)';
  }

  PatientTriage copyWith({
    TriagePriority? priority,
    List<String>? objectiveTriggers,
    String? chiefComplaint,
    int? painScaleNrs,
    String? handlingStatus,
    bool? isCompleted,
    bool? isOfflineArchive,
    bool? manualOverride,
    String? overrideReason,
    bool? satusehatSynced,
    String? originalTranscript,
    VitalsData? vitals,
    String? encounterStatus,
    String? assessmentStatus,
    int? encounterVersion,
    String? assessmentId,
    Map<String, dynamic>? clinicalData,
    List<VitalHistoryEntry>? vitalHistory,
    String? verifiedAt,
    String? verifiedBy,
  }) {
    return PatientTriage(
      id: id,
      patientId: patientId,
      encounterId: encounterId,
      queueNumber: queueNumber,
      name: name,
      ageYears: ageYears,
      gender: gender,
      ageGroup: ageGroup,
      caseType: caseType,
      arrivalTime: arrivalTime,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      verifiedBy: verifiedBy ?? this.verifiedBy,
      nikVerified: nikVerified,
      isOfflineArchive: isOfflineArchive ?? this.isOfflineArchive,
      priority: priority ?? this.priority,
      objectiveTriggers: objectiveTriggers ?? this.objectiveTriggers,
      chiefComplaint: chiefComplaint ?? this.chiefComplaint,
      painScaleNrs: painScaleNrs ?? this.painScaleNrs,
      handlingStatus: handlingStatus ?? this.handlingStatus,
      isCompleted: isCompleted ?? this.isCompleted,
      manualOverride: manualOverride ?? this.manualOverride,
      overrideReason: overrideReason ?? this.overrideReason,
      satusehatSynced: satusehatSynced ?? this.satusehatSynced,
      sandboxId: sandboxId,
      originalTranscript: originalTranscript ?? this.originalTranscript,
      audioDurationSeconds: audioDurationSeconds,
      bedLabel: bedLabel,
      outcomeSummary: outcomeSummary,
      vitalHistory: vitalHistory ?? this.vitalHistory,
      vitals: vitals ?? this.vitals,
      encounterStatus: encounterStatus ?? this.encounterStatus,
      assessmentStatus: assessmentStatus ?? this.assessmentStatus,
      encounterVersion: encounterVersion ?? this.encounterVersion,
      assessmentId: assessmentId ?? this.assessmentId,
      clinicalData: clinicalData ?? this.clinicalData,
    );
  }
}

int _measurement(dynamic value) {
  if (value is! Map) return 0;
  final raw = value['value'];
  if (raw is num) return raw.round();
  return 0;
}

double _measurementDecimal(dynamic value) {
  if (value is! Map) return 0;
  final raw = value['value'];
  if (raw is num) return raw.toDouble();
  return 0;
}

int _ageFromBirthDate(String? birthDate) {
  final birth = DateTime.tryParse(birthDate ?? '');
  if (birth == null) return 0;
  final now = DateTime.now();
  var age = now.year - birth.year;
  if (now.month < birth.month ||
      (now.month == birth.month && now.day < birth.day)) {
    age--;
  }
  return age < 0 ? 0 : age;
}

String _gender(String? sex) {
  switch (sex) {
    case 'male':
      return 'Laki-laki';
    case 'female':
      return 'Perempuan';
    case 'other':
      return 'Lainnya';
    default:
      return 'Belum diketahui';
  }
}

String _queueNumber(String encounterNumber) {
  final compact = encounterNumber.replaceAll('-', '').toUpperCase();
  if (compact.isEmpty) return '#--------';
  return '#${compact.substring(0, compact.length >= 6 ? 6 : compact.length)}';
}

String _statusLabel(String status) {
  switch (status) {
    case 'draft':
      return 'Draft — belum dimulai';
    case 'in_progress':
      return 'Sedang didokumentasikan';
    case 'ready_for_triage':
      return 'Terverifikasi — siap triase';
    case 'cancelled':
      return 'Dibatalkan';
    default:
      return status;
  }
}

String _relativeTime(String? raw) {
  final parsed = DateTime.tryParse(raw ?? '');
  if (parsed == null) return 'Waktu tidak tersedia';
  final local = parsed.toLocal();
  final difference = DateTime.now().difference(local);
  if (difference.isNegative || difference.inMinutes < 1) return 'Baru saja';
  if (difference.inMinutes < 60) return '${difference.inMinutes} mnt lalu';
  if (difference.inHours < 24) return '${difference.inHours} jam lalu';
  if (difference.inDays < 7) return '${difference.inDays} hari lalu';
  return '${_two(local.day)}/${_two(local.month)} ${_two(local.hour)}:${_two(local.minute)}';
}

String _formatTime(String? raw) {
  final parsed = DateTime.tryParse(raw ?? '');
  if (parsed == null) return 'Belum diverifikasi';
  final local = parsed.toLocal();
  return '${_two(local.day)}/${_two(local.month)} ${_two(local.hour)}:${_two(local.minute)}';
}

String _two(int value) => value.toString().padLeft(2, '0');

List<VitalHistoryEntry> _historyFromAssessment(
  Map<String, dynamic>? assessment,
  VitalsData vitals,
  String complaint,
) {
  if (assessment == null || !vitals.hasAny) return const [];
  final parts = <String>[];
  if (vitals.spo2 > 0) parts.add('SpO2 ${vitals.spo2}%');
  if (vitals.systolicBp > 0) parts.add('TD ${vitals.bpValue}');
  if (vitals.heartRate > 0) parts.add('Nadi ${vitals.heartRate} x/mnt');
  if (vitals.respiratoryRate > 0) parts.add('RR ${vitals.respiratoryRate} x/mnt');
  if (vitals.temperatureC > 0) parts.add('Suhu ${vitals.tempComma}°C');
  return [
    VitalHistoryEntry(
      timeLabel: _formatTime(assessment['created_at'] as String?),
      sourceBadge: 'Assessment tersimpan',
      vitalsLine: parts.join('  •  '),
      note: complaint,
      isLatest: true,
    ),
  ];
}
