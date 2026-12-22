import 'package:flutter_test/flutter_test.dart';
import 'package:varma_sharma_caters/features/pdf/pdf_layout.dart';

void main() {
  test('event PDF has six staff rows and twenty food rows', () {
    final doc = eventDocument({
      'event_code': 'EV-1',
      'customer_name': 'ராமு',
      'food_items': [
        {'row_no': 20, 'item_name': 'இட்லி', 'quantity': '10', 'notes': ''},
      ],
    });
    final tables = doc['tables']! as List<Map<String, Object>>;
    expect(tables[0]['rows']! as List, hasLength(6));
    final food = tables[1]['rows']! as List<List<String>>;
    expect(food, hasLength(20));
    expect(food.last, ['20', 'இட்லி', '10', '']);
  });
}
