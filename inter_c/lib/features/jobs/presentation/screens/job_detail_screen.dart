import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:dio/dio.dart';
import '../../data/jobs_provider.dart';
import '../../domain/job_model.dart';
import '../../../material_issuance/data/issuance_provider.dart';
import '../../../material_issuance/domain/issuance_model.dart';
import '../../../material_receipts/data/receipts_provider.dart';
import '../../../material_receipts/domain/receipt_model.dart';
import '../../../../core/network/dio_client.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../shared/widgets/gc_states.dart';
import '../../../../shared/widgets/gc_ui.dart';
import '../../../../features/auth/domain/auth_provider.dart';
import '../../../../shared/widgets/scale_camera_screen.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Verification helpers — if your model fields are named differently,
// change ONLY these two functions.
// ─────────────────────────────────────────────────────────────────────────────
bool _issuanceVerified(MaterialIssuance i) =>
    i.verificationStatus != 'Rejected' &&
    i.verificationStatus != 'Reverification' &&
    (i.verificationStatus == 'Verified' || i.karagarVerified);
bool _receiptVerified(MaterialReceipt r) => r.karagarVerified;

bool _issuanceNeedsVerification(MaterialIssuance i) =>
    !i.reversed && !_issuanceVerified(i);
bool _receiptNeedsVerification(MaterialReceipt r) =>
    !r.reversed && !_receiptVerified(r);

const Color _verifiedRowColor = Color(0xFFE6F4EA); // light green
const Color _unverifiedRowColor = Color(0xFFFDE8E8); // light red

enum _TxKind { issuance, receipt }

// ─────────────────────────────────────────────────────────────────────────────
// Shared verification flow (scan → upload → refresh)
// ─────────────────────────────────────────────────────────────────────────────
Future<void> _verifyTransaction(
  BuildContext context,
  WidgetRef ref, {
  required String jobId,
  required String recordId,
  required _TxKind kind,
}) async {
  // Step 1: open camera
  final result = await Navigator.of(context).push<OcrResult>(
    MaterialPageRoute(builder: (_) => const ScaleCameraScreen()),
  );
  if (result == null || !context.mounted) return;

  // Step 2: send to backend for verification
  try {
    final dio = ref.read(dioProvider);
    final path = kind == _TxKind.issuance
        ? '/jobs/$jobId/issuances/$recordId/verify-ocr'
        : '/material-receipts/$recordId/verify-ocr';

    final response = await dio.post(
      path,
      data: FormData.fromMap({
        'karagarOcrGrams': result.valueGrams,
        'karagarOcrImage': await MultipartFile.fromFile(
          result.imagePath,
          filename: 'karagar-scale-capture.jpg',
        ),
      }),
    );

    final responseData = response.data is Map ? response.data['data'] : null;
    if (kind == _TxKind.issuance &&
        responseData is Map &&
        responseData['ocrMatch'] == false) {
      if (context.mounted) {
        await _showOcrMismatchDialog(
          context,
          {
            'data': {
              'managerIssuedWeight': responseData['managerIssuedWeight'],
              'ocrDetectedWeight': responseData['ocrDetectedWeight'],
              'diff': responseData['difference'],
              'tolerance': responseData['tolerance'] ?? 0.5,
            },
          },
          'The scale reading does not match the manager’s issued weight.',
        );
      }
      return;
    }

    if (kind == _TxKind.issuance &&
        responseData is Map &&
        responseData['ocrMatch'] == true) {
      await dio.patch(
        '/jobs/$jobId/issuances/$recordId/verification',
        data: {'status': 'Verified'},
      );
    }

    // Step 3: refresh lists so the row turns green
    if (!context.mounted) return;
    if (kind == _TxKind.issuance) {
      ref.invalidate(myIssuancesProvider(jobId));
      ref.invalidate(issuancesProvider(jobId));
    } else {
      ref.invalidate(myReceiptsProvider(jobId));
      ref.invalidate(receiptsProvider(jobId));
    }
    ref.invalidate(jobProvider(jobId));
    gcSnack(context, 'Transaction verified');
  } on DioException catch (e) {
    if (!context.mounted) return;
    final body = e.response?.data;
    final msg =
        (body is Map ? body['message'] : null) ?? mapDioError(e).message;
    if (e.response?.statusCode == 409) {
      await _showOcrMismatchDialog(context, body, msg.toString());
    } else {
      gcSnack(context, msg.toString(), error: true);
    }
  }
}

Future<void> _showOcrMismatchDialog(
  BuildContext context,
  dynamic body,
  String fallbackMessage,
) {
  final data = body is Map ? body['data'] : null;
  final managerReading = data is Map
      ? (data['managerOcrGrams'] ??
          data['managerIssuedWeight'] ??
          data['recordedWeightGrams'])
      : null;
  final karagarReading = data is Map
      ? (data['karagarOcrGrams'] ?? data['ocrDetectedWeight'])
      : null;
  final difference = data is Map ? (data['diff'] ?? data['difference']) : null;
  final tolerance = data is Map ? data['tolerance'] ?? 0.5 : null;

  String grams(dynamic value) =>
      value is num ? '${value.toStringAsFixed(3)} g' : 'Unavailable';

  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      icon: const GcIconTile(
          icon: Icons.warning_amber_rounded,
          fg: GcUi.red,
          bg: GcUi.redTint,
          size: 56),
      title: const Text('Weight does not match',
          style: TextStyle(fontWeight: FontWeight.w800, color: GcUi.ink)),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text(
          'The scale reading must match the manager’s reading before this can be verified.',
          textAlign: TextAlign.center,
          style: TextStyle(color: GcUi.muted),
        ),
        const SizedBox(height: 18),
        _mismatchReading('Manager OCR', grams(managerReading)),
        _mismatchReading('Your OCR', grams(karagarReading)),
        const Divider(height: 24, color: GcUi.border),
        _mismatchReading('Difference', grams(difference), valueColor: GcUi.red),
        _mismatchReading('Allowed tolerance', grams(tolerance)),
        const SizedBox(height: 12),
        Text(fallbackMessage,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: GcUi.muted)),
      ]),
      actions: [
        GcPrimaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(ctx).pop(),
        ),
      ],
    ),
  );
}

Widget _mismatchReading(String label, String value, {Color? valueColor}) =>
    Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [
        Text(label, style: const TextStyle(fontSize: 13, color: GcUi.muted)),
        const Spacer(),
        Text(value,
            style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: valueColor ?? GcUi.ink)),
      ]),
    );

// ─────────────────────────────────────────────────────────────────────────────
// Screen
// ─────────────────────────────────────────────────────────────────────────────
class JobDetailScreen extends ConsumerWidget {
  final String jobId;
  const JobDetailScreen({super.key, required this.jobId});

  Widget _shell(Widget body) => GcScaffold(
        isAdmin: false,
        header: const GcPageHeader(title: 'Job Details', showBell: false),
        body: body,
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authUserProvider).valueOrNull;
    final isKaragar = user?.isKaragar == true;
    return ref.watch(jobProvider(jobId)).when(
          loading: () =>
              _shell(const GcLoadingIndicator(message: 'Loading job...')),
          error: (e, _) => _shell(GcErrorState(message: e.toString())),
          data: (job) => _JobDetailView(job: job, isKaragar: isKaragar),
        );
  }
}

class _JobDetailView extends ConsumerStatefulWidget {
  final Job job;
  final bool isKaragar;
  const _JobDetailView({required this.job, required this.isKaragar});

  @override
  ConsumerState<_JobDetailView> createState() => _JobDetailViewState();
}

class _JobDetailViewState extends ConsumerState<_JobDetailView> {
  final _scrollCtrl = ScrollController();
  final _issuedKey = GlobalKey();
  final _receivedKey = GlobalKey();
  bool _promptShown = false;

  Job get job => widget.job;
  bool get isKaragar => widget.isKaragar;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToVerification({required bool issuedPending}) {
    final ctx = (issuedPending ? _issuedKey : _receivedKey).currentContext;
    if (ctx == null) return;
    Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeInOut,
      alignment: 0.05,
    );
  }

  Future<void> _showVerifyPrompt({
    required int issued,
    required int received,
  }) async {
    final total = issued + received;
    final go = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: const GcIconTile(
            icon: Icons.fact_check_outlined,
            fg: GcUi.red,
            bg: GcUi.redTint,
            size: 56),
        title: const Text('Verification required',
            style: TextStyle(fontWeight: FontWeight.w800, color: GcUi.ink)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(
            '$total transaction${total == 1 ? '' : 's'} waiting for your verification.',
            textAlign: TextAlign.center,
            style:
                const TextStyle(fontWeight: FontWeight.w700, color: GcUi.ink),
          ),
          const SizedBox(height: 12),
          if (issued > 0) _mismatchReading('Gold issued', '$issued pending'),
          if (received > 0)
            _mismatchReading('Gold received', '$received pending'),
          const SizedBox(height: 12),
          const Text(
            'Tap “Verify” on each red row and scan the scale to confirm the weight.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: GcUi.muted),
          ),
        ]),
        actionsAlignment: MainAxisAlignment.spaceBetween,
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Later'),
          ),
          GcPrimaryButton(
            label: 'Verify now',
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (go == true && mounted) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToVerification(issuedPending: issued > 0);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final issuancesAsync = isKaragar
        ? ref.watch(myIssuancesProvider(job.id))
        : ref.watch(issuancesProvider(job.id));
    final receiptsAsync = isKaragar
        ? ref.watch(myReceiptsProvider(job.id))
        : ref.watch(receiptsProvider(job.id));

    final issuances = issuancesAsync.valueOrNull;
    final receipts = receiptsAsync.valueOrNull;
    final pendingIssued =
        issuances?.where(_issuanceNeedsVerification).length ?? 0;
    final pendingReceived =
        receipts?.where(_receiptNeedsVerification).length ?? 0;
    final pendingTotal = pendingIssued + pendingReceived;

    final workStarted = job.status == JobStatus.inProgress ||
        job.status == JobStatus.qualityCheck;
    final showAlert = isKaragar && workStarted && pendingTotal > 0;

    // One-time popup after work has started and data is loaded.
    if (showAlert && !_promptShown && issuances != null && receipts != null) {
      _promptShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showVerifyPrompt(issued: pendingIssued, received: pendingReceived);
        }
      });
    }

    void goToPending() =>
        _scrollToVerification(issuedPending: pendingIssued > 0);

    return GcScaffold(
      isAdmin: false,
      header: GcPageHeader(
        title: 'Job Details',
        subtitle: '#${job.jobNumber}',
        showBell: false,
        actions: [
          if (showAlert) ...[
            _VerifyAlertButton(count: pendingTotal, onTap: goToPending),
            const SizedBox(width: 8),
          ],
          if (isKaragar)
            _StatusUpdateButton(
              job: job,
              pendingCount: pendingTotal,
              onVerifyPending: goToPending,
            ),
        ],
      ),
      body: ListView(
        controller: _scrollCtrl,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          // Header card
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: GcUi.heroGradient(false),
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(28),
              boxShadow: [
                BoxShadow(
                  color: GcUi.greenDark.withOpacity(0.25),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(
                    child: Text(job.title,
                        style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: Colors.white)),
                  ),
                  const SizedBox(width: 8),
                  _statusPill(job.status),
                ]),
                const SizedBox(height: 4),
                Text('#${job.jobNumber}',
                    style:
                        const TextStyle(fontSize: 13, color: Colors.white70)),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Details
          _infoCard([
            _infoRow('Karagar', job.karagarName,
                icon: Icons.person_outline_rounded),
            _infoRow('Due Date', DateFormat('d MMM yyyy').format(job.dueDate),
                icon: Icons.calendar_today_outlined),
            if (job.notes != null)
              _infoRow('Notes', job.notes!, icon: Icons.notes_rounded),
            _infoRow(
                'Melting Range',
                job.meltingRange?.trim().isNotEmpty == true
                    ? job.meltingRange!.trim()
                    : 'NA',
                icon: Icons.thermostat_outlined),
          ]),
          const SizedBox(height: 22),

          // Gold tracking
          _sectionTitle('Gold Tracking', Icons.scale_outlined),
          const SizedBox(height: 12),
          _goldTracking(issuancesAsync, receiptsAsync),
          const SizedBox(height: 24),

          // Quick actions — manager only
          if (!isKaragar &&
              job.status != JobStatus.completed &&
              job.status != JobStatus.cancelled) ...[
            _sectionTitle('Actions', Icons.bolt_rounded),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: _ActionButton(
                  label: 'Issue Gold',
                  icon: Icons.arrow_upward_rounded,
                  filled: true,
                  onTap: () =>
                      context.push('/material-issuance/new?jobId=${job.id}'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ActionButton(
                  label: 'Receive Gold',
                  icon: Icons.arrow_downward_rounded,
                  filled: false,
                  onTap: () =>
                      context.push('/material-receipts/new?jobId=${job.id}'),
                ),
              ),
            ]),
            const SizedBox(height: 24),
          ],

          // Issuance history
          KeyedSubtree(
            key: _issuedKey,
            child: _sectionTitle('Gold Issued', Icons.north_east_rounded),
          ),
          const SizedBox(height: 8),
          const _VerificationLegend(),
          const SizedBox(height: 12),
          issuancesAsync.when(
            loading: () => const GcLoadingIndicator(),
            error: (e, _) => GcErrorState(message: e.toString()),
            data: (items) => items.isEmpty
                ? const _EmptyHistory(label: 'No gold issued yet')
                : _TxTable(
                    jobId: job.id,
                    kind: _TxKind.issuance,
                    canVerify: isKaragar,
                    canRequestReverification: !isKaragar,
                    canDeleteIssuance: !isKaragar,
                    showOcrEvidence: true,
                    items: items
                        .map((i) => _TxRow(
                              recordId: i.id,
                              txId: i.transactionId,
                              weightGrams: i.physicalWeightGrams,
                              isDebit: true,
                              dateTime: i.ocrCapturedAt ?? i.createdAt,
                              ocrImageUrl: i.ocrImageUrl,
                              ocrReading: i.managerOcrGrams,
                              ocrCapturedAt: i.ocrCapturedAt,
                              verified: _issuanceVerified(i),
                              verificationStatus: i.verificationStatus,
                              reversed: i.reversed,
                            ))
                        .toList()),
          ),
          const SizedBox(height: 22),

          // Receipt history
          KeyedSubtree(
            key: _receivedKey,
            child: _sectionTitle('Gold Received', Icons.south_west_rounded),
          ),
          const SizedBox(height: 8),
          const _VerificationLegend(),
          const SizedBox(height: 12),
          receiptsAsync.when(
            loading: () => const GcLoadingIndicator(),
            error: (e, _) => GcErrorState(message: e.toString()),
            data: (items) => items.isEmpty
                ? const _EmptyHistory(label: 'No gold received yet')
                : _TxTable(
                    jobId: job.id,
                    kind: _TxKind.receipt,
                    canVerify: isKaragar,
                    canRequestReverification: false,
                    canDeleteIssuance: false,
                    showOcrEvidence: true,
                    items: items
                        .map((i) => _TxRow(
                              recordId: i.id,
                              txId: i.transactionId,
                              weightGrams: i.physicalWeightGrams,
                              isDebit: false,
                              dateTime: i.createdAt,
                              type: i.receiptType,
                              ocrImageUrl: i.ocrImageUrl,
                              ocrReading: i.ocrReadingGrams,
                              ocrCapturedAt: i.ocrCapturedAt,
                              verified: _receiptVerified(i),
                              reversed: i.reversed,
                            ))
                        .toList()),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String t, IconData icon) => Row(children: [
        Icon(icon, size: 20, color: GcUi.green),
        const SizedBox(width: 8),
        Text(t,
            style: const TextStyle(
                fontSize: 17, fontWeight: FontWeight.w800, color: GcUi.ink)),
      ]);

  Widget _goldTracking(
    AsyncValue<List<MaterialIssuance>> issuancesAsync,
    AsyncValue<List<MaterialReceipt>> receiptsAsync,
  ) =>
      issuancesAsync.when(
        loading: () => const GcLoadingIndicator(),
        error: (e, _) => GcErrorState(message: e.toString()),
        data: (issuances) => receiptsAsync.when(
          loading: () => const GcLoadingIndicator(),
          error: (e, _) => GcErrorState(message: e.toString()),
          data: (receipts) {
            final issuedGrams = issuances
                .where((issuance) => !issuance.reversed)
                .fold<double>(0,
                    (total, issuance) => total + issuance.physicalWeightGrams);
            final returnedGrams = receipts
                .where((receipt) => !receipt.reversed)
                .fold<double>(
                    0, (total, receipt) => total + receipt.physicalWeightGrams);
            final outstandingGrams = issuedGrams - returnedGrams;

            return Row(children: [
              _goldStat('Issued', '${issuedGrams.toStringAsFixed(3)} g',
                  GcUi.goldTint, GcUi.goldDark),
              const SizedBox(width: 10),
              _goldStat('Returned', '${returnedGrams.toStringAsFixed(3)} g',
                  GcUi.greenTint, GcUi.green),
              const SizedBox(width: 10),
              _goldStat(
                  'Outstanding',
                  '${outstandingGrams.toStringAsFixed(3)} g',
                  outstandingGrams > 0 ? GcUi.redTint : GcUi.greenTint,
                  outstandingGrams > 0 ? GcUi.red : GcUi.green),
            ]);
          },
        ),
      );

  Widget _infoCard(List<Widget> rows) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: GcUi.card(),
        child: Column(children: rows),
      );

  Widget _infoRow(String label, String value, {IconData? icon}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(children: [
          if (icon != null) ...[
            Icon(icon, size: 17, color: GcUi.green),
            const SizedBox(width: 10),
          ],
          Text(label, style: const TextStyle(fontSize: 13, color: GcUi.muted)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(value,
                textAlign: TextAlign.right,
                style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: GcUi.ink)),
          ),
        ]),
      );

  Widget _goldStat(String label, String value, Color bg, Color fg) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: GcUi.border)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(fontSize: 11, color: fg.withOpacity(0.8))),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(value,
                  style: TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w800, color: fg)),
            ),
          ]),
        ),
      );

  Widget _statusPill(JobStatus status) {
    final (label, fg, bg) = switch (status) {
      JobStatus.assigned => ('ASSIGNED', GcUi.blue, GcUi.blueTint),
      JobStatus.inProgress => ('IN PROGRESS', GcUi.goldDark, GcUi.goldTint),
      JobStatus.qualityCheck => ('QC', GcUi.goldDark, GcUi.goldTint),
      JobStatus.completed => ('DONE', GcUi.green, GcUi.greenTint),
      JobStatus.cancelled => ('CANCELLED', GcUi.red, GcUi.redTint),
    };
    return GcPill(label: label, fg: fg, bg: bg);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Fading alert button (near Start Work / Send to QC)
// ─────────────────────────────────────────────────────────────────────────────
class _VerifyAlertButton extends StatefulWidget {
  final int count;
  final VoidCallback onTap;
  const _VerifyAlertButton({required this.count, required this.onTap});

  @override
  State<_VerifyAlertButton> createState() => _VerifyAlertButtonState();
}

class _VerifyAlertButtonState extends State<_VerifyAlertButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  late final Animation<double> _opacity = Tween<double>(begin: 0.35, end: 1.0)
      .animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Verification pending',
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: widget.onTap,
        child: FadeTransition(
          opacity: _opacity,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: GcUi.redTint,
                    shape: BoxShape.circle,
                    border: Border.all(color: GcUi.red, width: 1.4),
                  ),
                  child: const Icon(Icons.notification_important_rounded,
                      size: 22, color: GcUi.red),
                ),
                Positioned(
                  right: 0,
                  top: 0,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: GcUi.red,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${widget.count}',
                      style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VerificationLegend extends StatelessWidget {
  const _VerificationLegend();

  @override
  Widget build(BuildContext context) {
    Widget dot(Color c, String label) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: c,
              borderRadius: BorderRadius.circular(3),
              border: Border.all(color: GcUi.border),
            ),
          ),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 11, color: GcUi.muted)),
        ]);

    return Row(children: [
      dot(_verifiedRowColor, 'Verified'),
      const SizedBox(width: 16),
      dot(_unverifiedRowColor, 'Not verified'),
    ]);
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool filled;
  final VoidCallback onTap;
  const _ActionButton({
    required this.label,
    required this.icon,
    required this.filled,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 52,
      child: ElevatedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          shape: const StadiumBorder(),
          backgroundColor: filled ? GcUi.greenDark : Colors.white,
          foregroundColor: filled ? Colors.white : GcUi.goldDark,
          side: BorderSide(
              color: filled ? GcUi.greenDark : GcUi.gold, width: 1.4),
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Start Work (assigned only) / Send to QC (in progress only)
// ─────────────────────────────────────────────────────────────────────────────
class _StatusUpdateButton extends ConsumerWidget {
  final Job job;
  final int pendingCount;
  final VoidCallback onVerifyPending;
  const _StatusUpdateButton({
    required this.job,
    required this.pendingCount,
    required this.onVerifyPending,
  });

  static const _nextStatus = {
    'assigned': ('inProgress', 'Start Work'),
    'inProgress': ('qualityCheck', 'Send to QC'),
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Start Work disappears once the job has started.
    final next = _nextStatus[job.status.name];
    if (next == null) return const SizedBox.shrink();

    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: GcUi.greenDark,
        foregroundColor: Colors.white,
        elevation: 0,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        minimumSize: const Size(0, 40),
        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
      ),
      onPressed: () async {
        if (job.status == JobStatus.assigned) {
          // Starting a job requires OCR verification
          await _startWithOcr(context, ref);
          return;
        }

        // Send to QC only after every transaction is verified
        if (pendingCount > 0) {
          gcSnack(
            context,
            'Verify all $pendingCount pending transaction${pendingCount == 1 ? '' : 's'} before sending to QC',
            error: true,
          );
          onVerifyPending();
          return;
        }
        await _updateStatus(context, ref, next.$1, next.$2);
      },
      child: Text(next.$2),
    );
  }

  Future<void> _startWithOcr(BuildContext context, WidgetRef ref) async {
    // An explicit manual approval of the latest issued transaction is an
    // equally valid route; do not force a camera scan after it.
    final issuances = await ref.read(myIssuancesProvider(job.id).future);
    MaterialIssuance? latest;
    for (final issuance in issuances) {
      if (!issuance.reversed &&
          (latest == null || issuance.createdAt.isAfter(latest.createdAt))) {
        latest = issuance;
      }
    }
    if (latest != null && _issuanceVerified(latest)) {
      if (context.mounted) {
        await _updateStatus(context, ref, 'inProgress', 'Start Work');
      }
      return;
    }
    // Step 1: open camera
    final result = await Navigator.of(context).push<OcrResult>(
      MaterialPageRoute(builder: (_) => const ScaleCameraScreen()),
    );
    if (result == null || !context.mounted) return;

    // Step 2: send to backend for verification
    try {
      final dio = ref.read(dioProvider);
      await dio.post(
        '/jobs/${job.id}/verify-ocr',
        data: FormData.fromMap({
          'karagarOcrGrams': result.valueGrams,
          'karagarOcrImage': await MultipartFile.fromFile(
            result.imagePath,
            filename: 'karagar-scale-capture.jpg',
          ),
        }),
      );

      // Step 3: verification passed — update status
      if (context.mounted) {
        await _updateStatus(context, ref, 'inProgress', 'Start Work');
      }
    } on DioException catch (e) {
      if (!context.mounted) return;
      final body = e.response?.data;
      final msg =
          (body is Map ? body['message'] : null) ?? mapDioError(e).message;
      if (e.response?.statusCode == 409) {
        await _showOcrMismatchDialog(context, body, msg.toString());
      } else {
        gcSnack(context, msg.toString(), error: true);
      }
    }
  }

  Future<void> _updateStatus(
      BuildContext context, WidgetRef ref, String status, String label) async {
    try {
      final dio = ref.read(dioProvider);
      await dio.post('/jobs/${job.id}/status', data: {'status': status});
      if (!context.mounted) return;

      gcSnack(context, 'Status updated to $label');
      ref.invalidate(myJobsProvider);
      ref.invalidate(allJobsProvider);
      ref.invalidate(issuancesProvider(job.id));
      ref.invalidate(myIssuancesProvider(job.id));
      ref.invalidate(receiptsProvider(job.id));
      ref.invalidate(myReceiptsProvider(job.id));

      if (status == 'qualityCheck') {
        // Work handed over — go back to the list.
        context.pop();
      } else {
        // Work started — stay here, refresh the job so the Start Work button
        // disappears and the verification flow takes over.
        ref.invalidate(jobProvider(job.id));
      }
    } on DioException catch (e) {
      if (context.mounted) {
        gcSnack(context, mapDioError(e).message, error: true);
      }
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Transaction table
// ─────────────────────────────────────────────────────────────────────────────
class _TxRow {
  final String recordId;
  final String txId;
  final double weightGrams;
  final bool isDebit;
  final DateTime dateTime;
  final bool verified;
  final bool reversed;
  final String? type;
  final String? ocrImageUrl;
  final double? ocrReading;
  final DateTime? ocrCapturedAt;
  final String verificationStatus;
  const _TxRow({
    required this.recordId,
    required this.txId,
    required this.weightGrams,
    required this.isDebit,
    required this.dateTime,
    required this.verified,
    required this.reversed,
    this.type,
    this.ocrImageUrl,
    this.ocrReading,
    this.ocrCapturedAt,
    this.verificationStatus = 'Pending',
  });
}

class _TxTable extends ConsumerWidget {
  final String jobId;
  final _TxKind kind;
  final bool canVerify;
  final bool canRequestReverification;
  final bool canDeleteIssuance;
  final List<_TxRow> items;
  final bool showOcrEvidence;
  const _TxTable({
    required this.jobId,
    required this.kind,
    required this.canVerify,
    required this.canRequestReverification,
    required this.canDeleteIssuance,
    required this.items,
    this.showOcrEvidence = false,
  });

  Widget _verificationCell(BuildContext context, WidgetRef ref, _TxRow r) {
    if (r.reversed) {
      return const GcPill(label: 'REVERSED', fg: GcUi.muted, bg: GcUi.ivory);
    }
    if (r.verificationStatus == 'Reverification' && !canVerify) {
      return const GcPill(
        label: 'REVERIFICATION',
        fg: GcUi.goldDark,
        bg: GcUi.goldTint,
      );
    }
    if (r.verificationStatus == 'Rejected') {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        const GcPill(label: 'REJECTED', fg: GcUi.red, bg: GcUi.redTint),
        if (canRequestReverification) ...[
          const SizedBox(width: 4),
          TextButton(
            onPressed: () => _requestReverification(context, ref, r),
            style: TextButton.styleFrom(
              minimumSize: Size.zero,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Reverify'),
          ),
        ],
      ]);
    }
    if (r.verified) {
      return const GcPill(
          label: 'VERIFIED', fg: GcUi.green, bg: GcUi.greenTint);
    }
    if (!canVerify) {
      return const GcPill(label: 'PENDING', fg: GcUi.red, bg: GcUi.redTint);
    }
    return SizedBox(
      height: 32,
      child: ElevatedButton.icon(
        onPressed: () => _verifyTransaction(
          context,
          ref,
          jobId: jobId,
          recordId: r.recordId,
          kind: kind,
        ),
        icon: const Icon(Icons.document_scanner_outlined, size: 15),
        label: const Text('Verify'),
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: GcUi.red,
          foregroundColor: Colors.white,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  Widget _manualVerificationCell(
      BuildContext context, WidgetRef ref, _TxRow r) {
    if (r.reversed) return const Text('—');
    if (r.verificationStatus == 'Verified') {
      return const GcPill(
          label: 'VERIFIED', fg: GcUi.green, bg: GcUi.greenTint);
    }
    if (r.verificationStatus == 'Rejected') {
      return const GcPill(label: 'REJECTED', fg: GcUi.red, bg: GcUi.redTint);
    }
    return Center(
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: 'Verify',
          onPressed: () => _setManualVerification(context, ref, r, 'Verified'),
          icon: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: GcUi.green, width: 2),
            ),
            child: const Icon(Icons.check, size: 18),
          ),
          color: GcUi.green,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        ),
        IconButton(
          tooltip: 'Reject',
          onPressed: () => _setManualVerification(context, ref, r, 'Rejected'),
          icon: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: GcUi.red, width: 2),
            ),
            child: const Icon(Icons.close, size: 18),
          ),
          color: GcUi.red,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints.tightFor(width: 36, height: 36),
        ),
      ]),
    );
  }

  Future<void> _requestReverification(
      BuildContext context, WidgetRef ref, _TxRow row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Request re-verification?'),
        content: Text(
          'Return transaction ${row.txId} to the Karagar for another verification attempt?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Reverify'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    try {
      await ref
          .read(issuanceRepositoryProvider)
          .requestReverification(row.recordId);
      ref.invalidate(issuancesProvider(jobId));
      ref.invalidate(myIssuancesProvider(jobId));
      if (context.mounted) {
        gcSnack(context, 'Re-verification requested for the Karagar');
      }
    } catch (e) {
      if (context.mounted) gcSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _deleteIssuance(
      BuildContext context, WidgetRef ref, _TxRow row) async {
    final formKey = GlobalKey<FormState>();
    var deletionReason = '';
    String? reason;
    reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete issued gold?'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Delete transaction ${row.txId} '
                  '(${row.weightGrams.toStringAsFixed(3)} g)? '
                  'This action cannot be undone.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  autofocus: true,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Reason for deletion',
                    hintText: 'e.g. Issued against the wrong job',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (value) => deletionReason = value,
                  validator: (value) => value == null || value.trim().isEmpty
                      ? 'Deletion reason is required'
                      : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(dialogContext, deletionReason.trim());
              }
            },
            style: TextButton.styleFrom(foregroundColor: GcUi.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (reason == null || !context.mounted) return;

    try {
      await ref
          .read(issuanceRepositoryProvider)
          .deleteIssuance(row.recordId, reason: reason);
      ref.invalidate(issuancesProvider(jobId));
      ref.invalidate(myIssuancesProvider(jobId));
      ref.invalidate(jobProvider(jobId));
      if (context.mounted) gcSnack(context, 'Issued gold deleted');
    } catch (e) {
      if (context.mounted) gcSnack(context, e.toString(), error: true);
    }
  }

  Future<void> _setManualVerification(
      BuildContext context, WidgetRef ref, _TxRow row, String status) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('$status issued gold?'),
        content: Text(
            'Mark ${row.weightGrams.toStringAsFixed(3)} g as $status without OCR verification?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel')),
          TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(status)),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(issuanceRepositoryProvider).setManualVerification(
            jobId: jobId,
            issuanceId: row.recordId,
            status: status,
          );
      ref.invalidate(myIssuancesProvider(jobId));
      ref.invalidate(issuancesProvider(jobId));
      ref.invalidate(jobProvider(jobId));
      if (context.mounted) gcSnack(context, 'Issued gold marked $status');
    } catch (e) {
      if (context.mounted) gcSnack(context, e.toString(), error: true);
    }
  }

  Color _rowColor(_TxRow r) {
    if (r.reversed) return Colors.white;
w    return r.verified ? _verifiedRowColor : _unverifiedRowColor;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dateFmt = DateFormat('d MMM yyyy');
    final timeFmt = DateFormat('h:mm a');
    final hasOcrEvidence =
        showOcrEvidence || items.any((r) => r.ocrImageUrl != null);
    final hasType = items.any((r) => r.type != null);
    final hasManualVerification = kind == _TxKind.issuance && canVerify;

    return Container(
      decoration: GcUi.card(radius: 18),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingRowColor: WidgetStateProperty.all(GcUi.ivory),
            dataRowColor: WidgetStateProperty.all(Colors.white),
            dividerThickness: 1,
            columnSpacing: 16,
            dataRowMinHeight: 52,
            dataRowMaxHeight: 60,
            headingTextStyle: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: GcUi.muted,
              letterSpacing: 0.4,
            ),
            dataTextStyle: const TextStyle(fontSize: 12, color: GcUi.ink),
            border: const TableBorder(
              horizontalInside: BorderSide(color: GcUi.border),
            ),
            columns: [
              const DataColumn(label: Text('TX ID')),
              const DataColumn(label: Text('WEIGHT'), numeric: true),
              if (hasType) const DataColumn(label: Text('TYPE')),
              if (hasOcrEvidence) const DataColumn(label: Text('OCR EVIDENCE')),
              const DataColumn(label: Text('VERIFICATION')),
              if (hasManualVerification)
                const DataColumn(label: Text('MANUAL VERIFICATION')),
              const DataColumn(label: Text('DATE')),
              const DataColumn(label: Text('TIME')),
              if (kind == _TxKind.issuance && canDeleteIssuance)
                const DataColumn(label: Text('DELETE')),
            ],
            rows: items.map((r) {
              final color = r.isDebit ? GcUi.goldDark : GcUi.green;
              return DataRow(
                color: WidgetStateProperty.all(_rowColor(r)),
                cells: [
                  DataCell(Text(r.txId,
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: color))),
                  DataCell(Text(
                    '${r.weightGrams.toStringAsFixed(3)} g',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  )),
                  if (hasType)
                    DataCell(Text(r.type ?? '—',
                        style:
                            const TextStyle(fontSize: 11, color: GcUi.muted))),
                  if (hasOcrEvidence)
                    DataCell(r.ocrImageUrl == null
                        ? const Center(
                            child: Text(
                              '-',
                              style: TextStyle(fontSize: 11, color: GcUi.hint),
                            ),
                          )
                        : _OcrEvidenceCell(
                            imageUrl: r.ocrImageUrl!,
                            reading: r.ocrReading,
                            capturedAt: r.ocrCapturedAt ?? r.dateTime,
                          )),
                  DataCell(_verificationCell(context, ref, r)),
                  if (hasManualVerification)
                    DataCell(_manualVerificationCell(context, ref, r)),
                  DataCell(Text(dateFmt.format(r.dateTime),
                      style: const TextStyle(fontSize: 11, color: GcUi.muted))),
                  DataCell(Text(timeFmt.format(r.dateTime),
                      style: const TextStyle(fontSize: 11, color: GcUi.hint))),
                  if (kind == _TxKind.issuance && canDeleteIssuance)
                    DataCell(
                      IconButton(
                        tooltip: 'Delete issued gold',
                        onPressed: () => _deleteIssuance(context, ref, r),
                        icon: const Icon(Icons.delete_outline_rounded,
                            color: GcUi.red, size: 20),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}

class _OcrEvidenceCell extends StatelessWidget {
  final String imageUrl;
  final double? reading;
  final DateTime capturedAt;
  const _OcrEvidenceCell({
    required this.imageUrl,
    required this.reading,
    required this.capturedAt,
  });

  String get _absoluteImageUrl {
    final imageUri = Uri.parse(imageUrl);
    if (imageUri.hasScheme) return imageUri.toString();

    final baseUrl = AppConstants.apiBaseUrl.endsWith('/')
        ? AppConstants.apiBaseUrl
        : '${AppConstants.apiBaseUrl}/';
    final relativePath = imageUrl.replaceFirst(RegExp(r'^/+'), '');
    return Uri.parse(baseUrl).resolve(relativePath).toString();
  }

  @override
  Widget build(BuildContext context) {
    final capturedLabel =
        DateFormat('d MMM yyyy, h:mm:ss a').format(capturedAt);
    return InkWell(
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => Dialog(
          backgroundColor: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              AspectRatio(
                aspectRatio: 4 / 3,
                child: Image.network(_absoluteImageUrl,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Center(
                        child: Text('Evidence image unavailable'))),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      reading == null
                          ? 'Scale capture'
                          : 'Live scale: ${reading!.toStringAsFixed(3)} g',
                      style: const TextStyle(
                          fontWeight: FontWeight.w800, color: GcUi.ink),
                    ),
                    const SizedBox(height: 4),
                    Text('Captured: $capturedLabel',
                        style:
                            const TextStyle(fontSize: 12, color: GcUi.muted)),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
      child: SizedBox(
        width: 132,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.network(_absoluteImageUrl,
                width: 38,
                height: 38,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => const SizedBox(
                    width: 38,
                    height: 38,
                    child: Icon(Icons.broken_image_outlined, size: 18))),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              reading == null
                  ? DateFormat('h:mm:ss a').format(capturedAt)
                  : '${reading!.toStringAsFixed(3)} g\n${DateFormat('h:mm:ss a').format(capturedAt)}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
            ),
          ),
        ]),
      ),
    );
  }
}

class _EmptyHistory extends StatelessWidget {
  final String label;
  const _EmptyHistory({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: GcUi.card(radius: 18, color: GcUi.ivory),
      child:
          Text(label, style: const TextStyle(fontSize: 13, color: GcUi.muted)),
    );
  }
}
