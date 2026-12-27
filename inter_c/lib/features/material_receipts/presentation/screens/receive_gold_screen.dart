import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../shared/widgets/scale_camera_screen.dart';
import '../../../jobs/data/jobs_provider.dart';
import '../../../jobs/domain/job_model.dart';
import '../../data/receipts_provider.dart';
import '../../../../shared/widgets/gc_states.dart';
import '../../../../shared/widgets/gc_ui.dart';
import '../../../../shared/widgets/gc_locked_job_card.dart';
import '../../../../features/auth/domain/auth_provider.dart';

class ReceiveGoldScreen extends ConsumerStatefulWidget {
  final String? initialJobId;
  const ReceiveGoldScreen({super.key, this.initialJobId});

  @override
  ConsumerState<ReceiveGoldScreen> createState() => _ReceiveGoldScreenState();
}

class _ReceiveGoldScreenState extends ConsumerState<ReceiveGoldScreen> {
  final _formKey = GlobalKey<FormState>();
  final _weightCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  String? _selectedJobId;
  // Was 'finishedProduct', which matched none of the chips below.
  String _receiptType = 'finished';
  bool _isSubmitting = false;
  double? _ocrGrams;
  double? _ocrConfidence;
  String? _ocrImagePath;
  bool _ocrScanned = false;

  static const _receiptTypes = [
    ('finished', 'Finished Product'),
    ('scrap', 'Scrap / Partial Return'),
    ('wastage', 'Wastage'),
  ];

  @override
  void initState() {
    super.initState();
    _selectedJobId = widget.initialJobId;
  }

  @override
  void dispose() {
    _weightCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _scanScale() async {
    final result = await Navigator.of(context).push<OcrResult>(
      MaterialPageRoute(builder: (_) => const ScaleCameraScreen()),
    );
    if (result == null || !mounted) return;
    setState(() {
      _ocrGrams = result.valueGrams;
      _ocrConfidence = result.confidence;
      _ocrImagePath = result.imagePath;
      _ocrScanned = true;
      _weightCtrl.text = result.valueGrams.toStringAsFixed(3);
    });
    gcSnack(
      context,
      'Scale read: ${result.valueGrams.toStringAsFixed(3)} g '
      '(${(result.confidence * 100).toStringAsFixed(0)}% confidence)',
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final jobId = widget.initialJobId ?? _selectedJobId;
    if (jobId == null) {
      gcSnack(context, 'Please select a job', error: true);
      return;
    }
    if (_ocrGrams == null || _ocrImagePath == null) {
      gcSnack(context, 'Scan the scale before recording the receipt',
          error: true);
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      final repo = ref.read(receiptRepositoryProvider);
      await repo.create(
        jobId: jobId,
        receiptType: _receiptType,
        physicalWeightMg:
            (double.parse(_weightCtrl.text.trim()) * 1000).roundToDouble(),
        notes: _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        ocrReadingGrams: _ocrGrams,
        ocrConfidence: _ocrConfidence,
        ocrImagePath: _ocrImagePath,
      );
      if (!mounted) return;
      ref.invalidate(receiptsProvider(jobId));
      ref.invalidate(myReceiptsProvider(jobId));
      ref.invalidate(receiptsProvider(null));
      ref.invalidate(myReceiptsProvider(null));
      ref.invalidate(jobProvider(jobId));
      ref.invalidate(allJobsProvider(null));
      ref.invalidate(myJobsProvider);
      gcSnack(context, 'Receipt recorded successfully');
      context.pop();
    } catch (e) {
      if (!mounted) return;
      gcSnack(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authUserProvider).valueOrNull;
    final isKaragar = user?.isKaragar == true;

    return GcScaffold(
      isAdmin: false,
      header: const GcPageHeader(
        title: 'Receive Gold',
        subtitle: 'Record gold returned from a job',
        showBell: false,
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            GcSectionLabel(widget.initialJobId == null ? 'Select Job' : 'Job'),
            if (widget.initialJobId != null)
              ref.watch(jobProvider(widget.initialJobId!)).when(
                    loading: () => const GcLoadingIndicator(),
                    error: (e, _) => GcErrorState(message: e.toString()),
                    data: (job) => GcLockedJobCard(
                      title: job.title,
                      jobNumber: job.jobNumber,
                      karagarName: job.karagarName,
                    ),
                  )
            else
              (isKaragar
                      ? ref.watch(myJobsProvider)
                      : ref.watch(allJobsProvider(null)))
                  .when(
                loading: () => const GcLoadingIndicator(),
                error: (e, _) => GcErrorState(message: e.toString()),
                data: (jobs) {
                  final active = jobs
                      .where((j) =>
                          j.status == JobStatus.inProgress ||
                          j.status == JobStatus.qualityCheck)
                      .toList();
                  final current = active.any((j) => j.id == _selectedJobId)
                      ? _selectedJobId
                      : null;
                  return DropdownButtonFormField<String>(
                    initialValue: current,
                    isExpanded: true,
                    borderRadius: BorderRadius.circular(16),
                    decoration: GcUi.input(
                        hint: 'Select job', icon: Icons.work_outline_rounded),
                    items: active
                        .map((j) => DropdownMenuItem(
                              value: j.id,
                              child: Text('${j.title} — ${j.karagarName}',
                                  overflow: TextOverflow.ellipsis),
                            ))
                        .toList(),
                    onChanged: (v) => setState(() => _selectedJobId = v),
                  );
                },
              ),
            const SizedBox(height: 20),
            const GcSectionLabel('Receipt Type'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _receiptTypes
                  .map((t) => GcChoiceChip(
                        label: t.$2,
                        selected: _receiptType == t.$1,
                        onTap: () => setState(() => _receiptType = t.$1),
                      ))
                  .toList(),
            ),
            const SizedBox(height: 20),
            const GcSectionLabel('Scale OCR Verification'),
            _ReceiptOcrScanCard(
              ocrGrams: _ocrGrams,
              confidence: _ocrConfidence,
              scanned: _ocrScanned,
              onScan: _scanScale,
            ),
            const SizedBox(height: 20),
            const GcSectionLabel('Physical Weight (grams)'),
            TextFormField(
              controller: _weightCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(
                  fontSize: 20, fontWeight: FontWeight.w800, color: GcUi.ink),
              decoration: GcUi.input(
                hint: 'e.g. 118.200',
                icon: Icons.scale_outlined,
              ).copyWith(suffixText: 'g'),
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'Required';
                final n = double.tryParse(v.trim());
                if (n == null) return 'Invalid number';
                if (n <= 0) return 'Must be greater than zero';
                return null;
              },
            ),
            const SizedBox(height: 20),
            const GcSectionLabel('Notes (optional)'),
            TextFormField(
              controller: _notesCtrl,
              maxLines: 3,
              decoration: GcUi.input(hint: 'Any remarks...'),
            ),
            const SizedBox(height: 32),
            GcPrimaryButton(
              label: 'Record Receipt',
              icon: Icons.arrow_downward_rounded,
              loading: _isSubmitting,
              onPressed: _submit,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReceiptOcrScanCard extends StatelessWidget {
  final double? ocrGrams;
  final double? confidence;
  final bool scanned;
  final VoidCallback onScan;

  const _ReceiptOcrScanCard({
    required this.ocrGrams,
    required this.confidence,
    required this.scanned,
    required this.onScan,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scanned ? GcUi.greenTint : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: scanned ? GcUi.green : GcUi.border,
          width: scanned ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          GcIconTile(
            icon: scanned
                ? Icons.verified_rounded
                : Icons.document_scanner_outlined,
            fg: scanned ? GcUi.green : GcUi.goldDark,
            bg: scanned ? Colors.white : GcUi.goldTint,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: scanned
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${ocrGrams!.toStringAsFixed(3)} g',
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: GcUi.ink,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'OCR accuracy: ${(confidence! * 100).toStringAsFixed(0)}%',
                        style: const TextStyle(
                          fontSize: 12,
                          color: GcUi.muted,
                        ),
                      ),
                    ],
                  )
                : const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Scale not scanned',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: GcUi.ink,
                        ),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'Scan the scale to fill the receipt weight.',
                        style: TextStyle(fontSize: 12, color: GcUi.muted),
                      ),
                    ],
                  ),
          ),
          TextButton.icon(
            onPressed: onScan,
            icon: Icon(
              scanned ? Icons.refresh_rounded : Icons.camera_alt_rounded,
              size: 18,
            ),
            label: Text(scanned ? 'Rescan' : 'Scan'),
            style: TextButton.styleFrom(
              foregroundColor: scanned ? GcUi.green : GcUi.goldDark,
              textStyle: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}
