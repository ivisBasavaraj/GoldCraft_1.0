import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:inter_c/features/jobs/data/jobs_provider.dart';
import 'package:inter_c/features/jobs/domain/job_model.dart';
import 'package:inter_c/features/jobs/presentation/screens/job_detail_screen.dart';
import 'package:inter_c/features/jobs/presentation/widgets/karagar_job_card.dart';
import 'package:inter_c/features/material_issuance/data/issuance_provider.dart';
import 'package:inter_c/features/material_receipts/data/receipts_provider.dart';

void main() {
  testWidgets('assigned job card displays its melting range', (tester) async {
    final job = Job.fromJson({
      '_id': 'job-1',
      'jobNumber': '1001',
      'title': 'Gold Ring',
      'requiredWeightGrams': 10,
      'dueDate': '2026-12-30T00:00:00.000Z',
      'status': 'assigned',
      'karagarId': 'karagar-1',
      'karagarName': 'Test Karagar',
      'meltingRange': '850-950°C',
      'issuedWeightGrams': 0,
      'returnedWeightGrams': 0,
      'createdAt': '2026-12-19T00:00:00.000Z',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [KaragarJobCard(job: job)]),
        ),
      ),
    );

    expect(find.text('Melting Range'), findsOneWidget);
    expect(find.text('850-950°C'), findsOneWidget);
  });

  testWidgets('assigned job card hides an empty melting range', (tester) async {
    final job = Job.fromJson({
      '_id': 'job-1',
      'jobNumber': '1001',
      'title': 'Gold Ring',
      'requiredWeightGrams': 10,
      'dueDate': '2026-12-30T00:00:00.000Z',
      'status': 'assigned',
      'karagarId': 'karagar-1',
      'karagarName': 'Test Karagar',
      'meltingRange': '  ',
      'issuedWeightGrams': 0,
      'returnedWeightGrams': 0,
      'createdAt': '2026-12-19T00:00:00.000Z',
    });

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(children: [KaragarJobCard(job: job)]),
        ),
      ),
    );

    expect(find.text('Melting Range'), findsNothing);
  });

  testWidgets('job details place melting range between due date and notes',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final job = Job.fromJson({
      '_id': 'job-1',
      'jobNumber': '1001',
      'title': 'Gold Ring',
      'requiredWeightGrams': 10,
      'dueDate': '2026-12-30T00:00:00.000Z',
      'status': 'assigned',
      'karagarId': 'karagar-1',
      'karagarName': 'Test Karagar',
      'meltingRange': '850-950°C',
      'issuedWeightGrams': 0,
      'returnedWeightGrams': 0,
      'notes': 'Handle carefully',
      'createdAt': '2026-12-19T00:00:00.000Z',
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          jobProvider(job.id).overrideWith((ref) async => job),
          issuancesProvider(job.id).overrideWith((ref) async => []),
          receiptsProvider(job.id).overrideWith((ref) async => []),
        ],
        child: const MaterialApp(
          home: JobDetailScreen(jobId: 'job-1'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final dueDateY = tester.getTopLeft(find.text('Due Date')).dy;
    final meltingRangeY = tester.getTopLeft(find.text('Melting Range')).dy;
    final notesY = tester.getTopLeft(find.text('Notes')).dy;
    expect(find.text('850-950°C'), findsOneWidget);
    expect(dueDateY, lessThan(meltingRangeY));
    expect(meltingRangeY, lessThan(notesY));
  });
}
