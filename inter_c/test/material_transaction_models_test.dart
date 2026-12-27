import 'package:flutter_test/flutter_test.dart';
import 'package:inter_c/features/material_issuance/domain/issuance_model.dart';
import 'package:inter_c/features/material_receipts/domain/receipt_model.dart';

void main() {
  test('issuance parses Karagar verification evidence', () {
    final issuance = MaterialIssuance.fromJson({
      '_id': 'issue-1',
      'transactionId': 'ISS-1',
      'jobId': 'job-1',
      'karagarId': 'karagar-1',
      'karagarName': 'Test Karagar',
      'physicalWeightGrams': 12.345,
      'reversed': false,
      'karagarVerified': true,
      'karagarOcrGrams': 12.346,
      'karagarOcrImageUrl': '/uploads/ocr/karagar.jpg',
      'createdAt': '2026-01-01T10:00:00.000Z',
    });

    expect(issuance.karagarVerified, isTrue);
    expect(issuance.karagarOcrGrams, 12.346);
    expect(issuance.karagarOcrImageUrl, '/uploads/ocr/karagar.jpg');
  });

  test('receipt parses scan and Karagar verification evidence', () {
    final receipt = MaterialReceipt.fromJson({
      '_id': 'receipt-1',
      'transactionId': 'REC-1',
      'jobId': 'job-1',
      'karagarId': 'karagar-1',
      'karagarName': 'Test Karagar',
      'receiptType': 'finished',
      'physicalWeightGrams': 0.001,
      'reversed': false,
      'ocrReadingGrams': 0.001,
      'ocrConfidence': 0.99,
      'ocrImageUrl': '/uploads/ocr/receipt.jpg',
      'karagarVerified': true,
      'karagarOcrGrams': 0.001,
      'createdAt': '2026-01-01T10:00:00.000Z',
    });

    expect(receipt.physicalWeightGrams, 0.001);
    expect(receipt.ocrReadingGrams, 0.001);
    expect(receipt.ocrImageUrl, '/uploads/ocr/receipt.jpg');
    expect(receipt.karagarVerified, isTrue);
  });
}
