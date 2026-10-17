import 'package:flutter_test/flutter_test.dart';
import 'package:mediwise_pc/core/models.dart';

void main() {
  test('bill line total and purchase payload', () {
    const line = BillLine(
      medicineId: null,
      name: 'Demo medicine',
      batch: 'ABC123',
      expiry: '2028-01-31',
      quantity: 3,
      ratePaise: 1250,
      mrpPaise: 2000,
    );

    expect(line.totalPaise, 3750);
    expect(line.toJson(), {
      'medicine_id': null,
      'medicine_name': 'Demo medicine',
      'batch_no': 'ABC123',
      'expiry_date': '2028-01-31',
      'quantity': 3,
      'rate': '12.50',
      'mrp': '20.00',
    });
  });
}
