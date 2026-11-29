import 'package:flutter/material.dart';

import '../../core/constants/app_colors.dart';
import '../../models/patient_triage.dart';
import '../../providers/triage_provider.dart';
import '../../widgets/transcript_accordion.dart';
import '../../widgets/vita_step_app_bar.dart';
import '../../widgets/vital_history_section.dart';
import '../profile/nurse_profile_screen.dart';
import '../satusehat/satusehat_fhir_screen.dart';

class HistoryArchiveDetailScreen extends StatefulWidget {
  final TriageProvider provider;
  final PatientTriage patient;

  const HistoryArchiveDetailScreen({
    super.key,
    required this.provider,
    required this.patient,
  });

  @override
  State<HistoryArchiveDetailScreen> createState() =>
      _HistoryArchiveDetailScreenState();
}

class _HistoryArchiveDetailScreenState
    extends State<HistoryArchiveDetailScreen> {
  late PatientTriage _patient;
  bool _loadingTranscript = false;
  String? _transcriptError;

  @override
  void initState() {
    super.initState();
    _patient = widget.patient;
    _loadTranscript();
  }

  Future<void> _loadTranscript() async {
    if (_patient.encounterId.isEmpty) return;
    setState(() {
      _loadingTranscript = true;
      _transcriptError = null;
    });
    try {
      final text = await widget.provider.loadTranscript(_patient.encounterId);
      if (!mounted) return;
      setState(() {
        _patient = _patient.copyWith(originalTranscript: text);
        _loadingTranscript = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingTranscript = false;
        _transcriptError = widget.provider.friendlyError(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: VitaStepAppBar(
        title: 'Arsip Riwayat ${_patient.queueNumber}',
        centerTitle: true,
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
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryBlue,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            '✓  DOKUMENTASI TERVERIFIKASI',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Diverifikasi ${_patient.verifiedAt}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _patient.displayName,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navyDark,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${_patient.gender} • ${_patient.ageLabel} • ${_patient.ageGroup.shortLabel}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryTint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '${_patient.queueNumber} • ${_patient.encounterStatus}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.navyDark,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Diverifikasi oleh ${_patient.verifiedBy}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const Divider(height: 22, color: AppColors.borderLight),
                        const Text(
                          'Status Dokumentasi',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 13,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryTintSoft,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.primaryBlue,
                              width: 1.4,
                            ),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: const BoxDecoration(
                                  color: AppColors.primaryDeep,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  _patient.handlingStatus,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primaryDeep,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.primaryTintSoft,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.primaryBorder),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '• Keluhan utama: ${_patient.chiefComplaint}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.primaryDeep,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '• Encounter: ${_patient.encounterId}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(
                        Icons.article_outlined,
                        size: 18,
                        color: AppColors.primaryDeep,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'TRANSKRIP ASLI',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.navyDark,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _loadingTranscript ? null : _loadTranscript,
                        icon: const Icon(Icons.refresh_rounded, size: 16),
                        label: const Text('Muat ulang'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  if (_loadingTranscript)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_transcriptError != null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF3F3),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _transcriptError!,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: Color(0xFF7A271A),
                        ),
                      ),
                    )
                  else if (_patient.originalTranscript.trim().isEmpty)
                    const Text(
                      'Tidak ada transkrip tersimpan untuk encounter ini.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    )
                  else
                    TranscriptAccordion(
                      transcript: _patient.originalTranscript,
                    ),
                  const SizedBox(height: 20),
                  VitalHistorySection(patient: _patient),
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
                    height: 46,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryDeep,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SatusehatFhirScreen(
                              provider: widget.provider,
                              patient: _patient,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.cloud_upload_outlined, size: 19),
                      label: const Text(
                        'Kirim ke SATUSEHAT (FHIR R4)',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(
                        Icons.medical_services_outlined,
                        size: 20,
                      ),
                      label: const Text('← Kembali ke Daftar Riwayat IGD'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Arsip terverifikasi. Perubahan memerlukan alur koreksi medis.',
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
}
