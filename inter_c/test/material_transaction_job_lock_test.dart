import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inter_c/core/constants/app_constants.dart';
import 'package:inter_c/features/auth/data/auth_repository.dart';
import 'package:inter_c/features/auth/domain/auth_models.dart';
import 'package:inter_c/features/jobs/data/jobs_provider.dart';
import 'package:inter_c/features/jobs/domain/job_model.dart';
import 'package:inter_c/features/material_issuance/presentation/screens/issue_gold_screen.dart';
import 'package:inter_c/features/material_receipts/presentation/screens/receive_gold_screen.dart';
import 'package:inter_c/shared/widgets/gc_locked_job_card.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('issue from a job opens with that job locked', (tester) async {
    await _pumpTransactionScreen(
      tester,
      const IssueGoldScreen(initialJobId: 'job-123'),
    );

    expect(find.byType(GcLockedJobCard), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('Gold Ring'), findsOneWidget);
    expect(find.text('#1001 · Test Karagar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('receive from a job opens with that job locked', (tester) async {
    await _pumpTransactionScreen(
      tester,
      const ReceiveGoldScreen(initialJobId: 'job-123'),
    );

    expect(find.byType(GcLockedJobCard), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('Gold Ring'), findsOneWidget);
    expect(find.text('#1001 · Test Karagar'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('issue form has no manually editable weight field',
      (tester) async {
    await _pumpTransactionScreen(
      tester,
      const IssueGoldScreen(initialJobId: 'job-123'),
    );

    expect(find.byKey(const ValueKey('confirmed-weight')), findsNothing);
    expect(find.text('Confirmed Weight (grams)'), findsNothing);
    expect(find.text('Scale OCR Verification'), findsOneWidget);
    expect(find.text('Scan Required'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('receive form provides the scale OCR scanner', (tester) async {
    await _pumpTransactionScreen(
      tester,
      const ReceiveGoldScreen(initialJobId: 'job-123'),
    );

    expect(find.text('Scale OCR Verification'), findsOneWidget);
    expect(find.text('Scale not scanned'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpTransactionScreen(WidgetTester tester, Widget screen) async {
  SharedPreferences.setMockInitialValues({
    AppConstants.keyAccessToken: 'test-token',
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
        jobProvider('job-123').overrideWith((ref) async => _job),
      ],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

final _job = Job(
  id: 'job-123',
  jobNumber: '1001',
  title: 'Gold Ring',
  requiredWeightGrams: 10,
  dueDate: DateTime(2026, 12, 1),
  status: JobStatus.inProgress,
  karagarId: 'karagar-1',
  karagarName: 'Test Karagar',
  issuedWeightGrams: 10,
  returnedWeightGrams: 0,
  createdAt: DateTime(2026, 11, 1),
);

class _FakeAuthRepository extends AuthRepository {
  _FakeAuthRepository() : super(Dio());

  @override
  Future<AuthUser> getMe() async => const AuthUser(
        id: 'manager-1',
        name: 'Test Manager',
        username: 'manager',
        role: UserRole.manager,
      );
}
