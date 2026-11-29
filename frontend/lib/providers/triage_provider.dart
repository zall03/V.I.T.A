import 'package:flutter/material.dart';

import '../core/api/vita_api.dart';
import '../core/utils/uuid.dart';
import '../models/patient_triage.dart';
import '../models/triage_enums.dart';

class TriageProvider extends ChangeNotifier {
  TriageProvider({VitaApi? api})
    : api =
          api ??
          VitaApi(
            baseUrl: const String.fromEnvironment(
              'API_BASE_URL',
              defaultValue: 'http://localhost:8080',
            ),
          );

  final VitaApi api;
  Map<String, dynamic>? identity;
  Map<String, dynamic>? facility;
  bool loading = false;
  String? loadError;
  DateTime? lastSynced;

  static const List<String> shiftOptions = [
    'IGD — Shift Pagi (07:00 - 14:00)',
    'IGD — Shift Siang (14:00 - 21:00)',
    'IGD — Shift Malam (21:00 - 07:00)',
  ];

  String _selectedShift = shiftOptions.first;
  String _nurseId = '';
  String _assignedZone = 'IGD';
  String _phoneAndMic = '';
  bool _profileUpdated = false;
  String _selectedFilter = 'Semua';
  String _historyFilter = 'Semua';

  final List<PatientTriage> _patients = [];

  String get selectedShift => _selectedShift;
  String get nurseId =>
      _nurseId.isNotEmpty ? _nurseId : (identity?['id'] as String? ?? '');
  String get nurseName => identity?['name'] as String? ?? 'Perawat';
  String get nurseFullName => identity?['name'] as String? ?? 'Perawat';
  String get nurseRole {
    final role = identity?['role'] as String?;
    return role == 'nurse' ? 'Perawat Triase' : (role ?? 'Perawat');
  }

  String get nurseEmail => identity?['email'] as String? ?? '';
  String get facilityName => facility?['name'] as String? ?? 'Fasilitas IGD';
  String get assignedZone => _assignedZone;
  String get phoneAndMic => _phoneAndMic;
  bool get profileUpdated => _profileUpdated;
  String get selectedFilter => _selectedFilter;
  String get historyFilter => _historyFilter;

  Future<void> login(String id, String password) async {
    final result = await api.login(id, password);
    if (result['role'] != 'nurse') {
      await api.logout();
      throw const ApiFailure(403, 'nurse_required');
    }
    await adoptIdentity(result);
  }

  Future<void> adoptIdentity(Map<String, dynamic> result) async {
    identity = result;
    _nurseId = result['id'] as String? ?? '';
    await _loadFacility();
    await loadWorklist();
    notifyListeners();
  }

  Future<void> _loadFacility() async {
    try {
      facility = await api.facility();
    } catch (_) {
      facility = null;
    }
  }

  Future<void> loadWorklist() async {
    if (identity == null || loading) return;
    loading = true;
    loadError = null;
    notifyListeners();
    final items = <PatientTriage>[];
    var failures = 0;
    try {
      final encounters = await api.encounters(limit: 50);
      for (final raw in encounters) {
        try {
          final encounter = Map<String, dynamic>.from(raw as Map);
          final patient = await api.patient(encounter['patient_id'] as String);
          Map<String, dynamic>? assessment;
          try {
            assessment = Map<String, dynamic>.from(
              await api.assessment(encounter['id'] as String) as Map,
            );
          } on ApiFailure catch (error) {
            if (error.status != 404) rethrow;
          }
          items.add(
            PatientTriage.fromBackend(
              patient: patient,
              encounter: encounter,
              assessment: assessment,
            ),
          );
        } catch (_) {
          failures++;
        }
      }
      _patients
        ..clear()
        ..addAll(items);
      lastSynced = DateTime.now();
      if (failures > 0 && items.isEmpty) {
        loadError = 'Sebagian data tidak dapat dimuat. Coba muat ulang.';
      }
    } catch (error) {
      loadError = friendlyError(error);
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() => loadWorklist();

  String friendlyError(Object error) {
    if (error is ApiFailure) {
      switch (error.status) {
        case 401:
          return 'Sesi berakhir. Silakan login ulang.';
        case 403:
          return 'Akun tidak memiliki akses perawat.';
        case 404:
          return 'Data tidak ditemukan di server.';
        case 409:
          return 'Data berubah di server. Muat ulang lalu coba lagi.';
        case 422:
          return 'Data tidak valid. Periksa kembali isian.';
        default:
          return 'Permintaan gagal (${error.status}: ${error.code}).';
      }
    }
    return 'Koneksi ke server gagal. Periksa jaringan lalu coba lagi.';
  }

  void setShift(String shift) {
    _selectedShift = shift;
    notifyListeners();
  }

  void setNurseId(String id) {
    if (id.trim().isNotEmpty) {
      _nurseId = id.trim();
      notifyListeners();
    }
  }

  void updateNurseProfile({String? shift, String? zone, String? phoneAndMic}) {
    if (shift != null) _selectedShift = shift;
    if (zone != null) _assignedZone = zone;
    if (phoneAndMic != null) _phoneAndMic = phoneAndMic;
    _profileUpdated = true;
    notifyListeners();
  }

  void setFilter(String filter) {
    _selectedFilter = filter;
    notifyListeners();
  }

  void setHistoryFilter(String filter) {
    _historyFilter = filter;
    notifyListeners();
  }

  List<PatientTriage> get activePatients =>
      _patients.where((p) => p.isActive).toList();

  List<PatientTriage> get historyPatients =>
      _patients.where((p) => p.isVerified).toList();

  int get totalActiveCount => activePatients.length;
  int get draftCount =>
      activePatients.where((p) => p.encounterStatus == 'draft').length;
  int get inProgressCount =>
      activePatients.where((p) => p.encounterStatus == 'in_progress').length;

  int get historyTotalCount => historyPatients.length;

  List<PatientTriage> get filteredPatients {
    switch (_selectedFilter) {
      case 'Draft':
        return activePatients
            .where((p) => p.encounterStatus == 'draft')
            .toList();
      case 'Berjalan':
        return activePatients
            .where((p) => p.encounterStatus == 'in_progress')
            .toList();
      default:
        return activePatients;
    }
  }

  List<PatientTriage> get filteredHistoryPatients {
    switch (_historyFilter) {
      case 'Terverifikasi':
        return historyPatients.where((p) => p.isVerified).toList();
      default:
        return historyPatients;
    }
  }

  PatientTriage? findById(String id) {
    for (final patient in _patients) {
      if (patient.id == id) return patient;
    }
    return null;
  }

  Future<PatientTriage> startTriage({
    required String? fullName,
    required String sex,
    IITTAgeGroup ageGroup = IITTAgeGroup.adult,
    int? estimatedAgeYears,
  }) async {
    final name = fullName?.trim();
    final defaultAge = ageGroup == IITTAgeGroup.pediatric ? 6 : 30;
    final rawAge = estimatedAgeYears ?? defaultAge;
    final ageYears = rawAge <= 0 ? defaultAge : rawAge.clamp(1, 120);
    final birthYear = DateTime.now().year - ageYears;
    final birthDate = '$birthYear-01-01';
    final patient = await api.createPatient({
      'identity_status': 'temporary',
      'full_name': name == null || name.isEmpty ? null : name,
      'birth_date': birthDate,
      'sex': sex,
    });
    final created = await api.createEncounter(patient['id'] as String);
    final started = await api.startEncounter(
      created['id'] as String,
      created['version'] as int,
    );
    return PatientTriage.fromBackend(
      patient: Map<String, dynamic>.from(patient as Map),
      encounter: Map<String, dynamic>.from(started as Map),
    );
  }

  Future<Map<String, dynamic>> extractTranscript(
    String encounterId,
    String transcript, {
    String source = 'manual_text',
    void Function(String status)? onStatus,
  }) async {
    final saved = await api.submitTranscript(
      encounterId,
      newUuid(),
      transcript,
      source: source,
    );
    final transcriptionId = saved['id'] as String;
    final job = await api.extract(encounterId, newUuid(), transcriptionId);
    final extractionId = job['id'] as String;
    onStatus?.call('Menunggu worker ekstraksi...');
    for (var attempt = 0; attempt < 40; attempt++) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final current = await api.extraction(encounterId, extractionId);
      final status = current['status'] as String? ?? 'pending';
      if (status == 'succeeded') {
        final raw = current['data'];
        final extractionResult = raw is Map
            ? Map<String, dynamic>.from(raw)
            : <String, dynamic>{};
        final clinicalData = extractionResult['data'] is Map
            ? Map<String, dynamic>.from(extractionResult['data'] as Map)
            : extractionResult;
        return {
          'id': extractionId,
          'transcription_id': transcriptionId,
          'data': clinicalData,
          'warnings': extractionResult['warnings'] ?? const <dynamic>[],
          'missing_fields':
              extractionResult['missing_fields'] ?? const <dynamic>[],
          'evidence': extractionResult['evidence'] ?? const <dynamic>[],
          'provider': extractionResult['provider'],
          'model_name': extractionResult['model_name'],
        };
      }
      if (status == 'failed') {
        throw ApiFailure(
          502,
          current['error_code'] as String? ?? 'extraction_failed',
        );
      }
      onStatus?.call('Status ekstraksi: $status');
    }
    throw const ApiFailure(504, 'extraction_timeout');
  }

  Future<void> saveManualTranscript(String encounterId, String transcript, {String source = 'manual_text'}) async {
    await api.submitTranscript(encounterId, newUuid(), transcript, source: source);
  }

  Future<Map<String, dynamic>> saveAndVerify(
    String encounterId,
    Map<String, dynamic> data, {
    String? extractionId,
  }) async {
    Map<String, dynamic>? existing;
    try {
      existing = Map<String, dynamic>.from(
        await api.assessment(encounterId) as Map,
      );
    } on ApiFailure catch (error) {
      if (error.status != 404) rethrow;
    }
    final encounter = await api.encounter(encounterId);
    final version = existing?['encounter_version'] as int? ?? encounter['version'] as int;
    final saved = await api.saveAssessment(
      encounterId,
      version,
      data,
      initial: existing == null,
      sourceExtractionId: extractionId,
    );
    final current = Map<String, dynamic>.from(
      await api.assessment(encounterId) as Map,
    );
    if (current['id'] != saved['id']) {
      throw const ApiFailure(409, 'assessment_changed');
    }
    final verified = await api.verify(
      encounterId,
      saved['id'] as String,
      current['encounter_version'] as int,
    );
    return Map<String, dynamic>.from(verified as Map);
  }

  Future<String> loadTranscript(String encounterId) async {
    final rows = await api.transcripts(encounterId) as List;
    final text = rows.isEmpty
        ? ''
        : (rows.last as Map)['transcript'] as String? ?? '';
    final index = _patients.indexWhere((p) => p.id == encounterId);
    if (index != -1) {
      _patients[index] = _patients[index].copyWith(originalTranscript: text);
      notifyListeners();
    }
    return text;
  }

  Future<void> cancelEncounter(PatientTriage patient, String reason) async {
    await api.cancelEncounter(
      patient.encounterId,
      patient.encounterVersion,
      reason,
    );
    await loadWorklist();
  }

  Future<void> logout() async {
    try {
      await api.logout();
    } finally {
      identity = null;
      facility = null;
      _patients.clear();
      loadError = null;
      lastSynced = null;
      notifyListeners();
    }
  }
}
