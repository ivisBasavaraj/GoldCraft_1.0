import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inter_c/features/jobs/domain/job_model.dart';
import 'package:inter_c/features/jobs/presentation/widgets/karagar_job_card.dart';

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
}
