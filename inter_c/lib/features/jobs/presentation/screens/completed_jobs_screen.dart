import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../data/jobs_provider.dart';
import '../widgets/karagar_job_card.dart';
import '../../../../shared/widgets/gc_states.dart';
import '../../../../shared/widgets/gc_ui.dart';

enum _DoneFilter { all, completed, cancelled }

class CompletedJobsScreen extends ConsumerStatefulWidget {
  const CompletedJobsScreen({super.key});

  @override
  ConsumerState<CompletedJobsScreen> createState() =>
      _CompletedJobsScreenState();
}

class _CompletedJobsScreenState extends ConsumerState<CompletedJobsScreen> {
  _DoneFilter _filter = _DoneFilter.all;

  @override
  Widget build(BuildContext context) {
    final jobsAsync = ref.watch(myJobsProvider);

    return GcScaffold(
      isAdmin: false,
      header: const GcPageHeader(
        title: 'Completed Work',
        showBell: false,
      ),
      body: jobsAsync.when(
        loading: () =>
            const GcLoadingIndicator(message: 'Loading completed work...'),
        error: (e, _) => GcErrorState(
          message: e.toString(),
          onRetry: () => ref.invalidate(myJobsProvider),
        ),
        data: (jobs) {
          final completed =
              jobs.where((j) => j.status.name == 'completed').toList();
          final cancelled =
              jobs.where((j) => j.status.name == 'cancelled').toList();

          final visible = switch (_filter) {
            _DoneFilter.all => [...completed, ...cancelled],
            _DoneFilter.completed => completed,
            _DoneFilter.cancelled => cancelled,
          }
            ..sort((a, b) => b.dueDate.compareTo(a.dueDate));

          return RefreshIndicator(
            color: GcUi.green,
            onRefresh: () async => ref.invalidate(myJobsProvider),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                _SummaryBanner(
                  completed: completed.length,
                  cancelled: cancelled.length,
                ),
                const SizedBox(height: 16),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(children: [
                    _chip('All', completed.length + cancelled.length,
                        _DoneFilter.all),
                    const SizedBox(width: 8),
                    _chip('Completed', completed.length,
                        _DoneFilter.completed),
                    const SizedBox(width: 8),
                    _chip('Cancelled', cancelled.length,
                        _DoneFilter.cancelled),
                  ]),
                ),
                const SizedBox(height: 16),
                if (visible.isEmpty)
                  const _EmptyDone()
                else
                  ...visible.map((j) => KaragarJobCard(job: j)),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _chip(String label, int count, _DoneFilter value) {
    final selected = _filter == value;
    return ChoiceChip(
      label: Text('$label ($count)'),
      selected: selected,
      onSelected: (_) => setState(() => _filter = value),
      showCheckmark: false,
      selectedColor: GcUi.greenDark,
      backgroundColor: Colors.white,
      side: BorderSide(color: selected ? GcUi.greenDark : GcUi.border),
      shape: const StadiumBorder(),
      labelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: selected ? Colors.white : GcUi.ink,
      ),
    );
  }
}

class _SummaryBanner extends StatelessWidget {
  final int completed;
  final int cancelled;
  const _SummaryBanner({required this.completed, required this.cancelled});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF0E6B43), Color(0xFF083D28)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: GcUi.greenDark.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.1),
              border: Border.all(color: GcUi.gold, width: 1.5),
            ),
            child:
                const Icon(Icons.task_alt_rounded, color: GcUi.gold, size: 30),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Finished Jobs',
                    style: TextStyle(fontSize: 13, color: Colors.white70)),
                const SizedBox(height: 2),
                Text(
                  '$completed completed',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                if (cancelled > 0)
                  Text('$cancelled cancelled',
                      style: const TextStyle(
                          fontSize: 12, color: Colors.white70)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyDone extends StatelessWidget {
  const _EmptyDone();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 24),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      decoration: GcUi.card(radius: 22, color: GcUi.ivory),
      child: const Column(
        children: [
          Icon(Icons.inventory_2_outlined, size: 38, color: GcUi.hint),
          SizedBox(height: 10),
          Text('Nothing here yet',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: GcUi.ink)),
          SizedBox(height: 4),
          Text('Finished jobs will appear on this page.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: GcUi.muted)),
        ],
      ),
    );
  }
}