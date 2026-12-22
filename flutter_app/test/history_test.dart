import 'package:flutter_test/flutter_test.dart';
import 'package:varma_sharma_caters/features/history/history_query.dart';

void main() {
  test('week starts on Monday, including Sundays and year boundaries', () {
    expect(isoDate(mondayOf(DateTime(2026, 12, 21))), '2026-12-21');
    expect(isoDate(mondayOf(DateTime(2026, 12, 27))), '2026-12-21');
    expect(isoDate(mondayOf(DateTime(2027, 1, 1))), '2026-12-28');
  });

  test('query parameters per period, search, sort and page', () {
    final day = DateTime(2027, 2, 5);
    expect(historyQuery(Period.daily, day)['date'], '2027-02-05');
    final month = historyQuery(Period.monthly, day,
        search: ' ராமு ', oldest: true, page: 2);
    expect(month, {
      'month': '2',
      'year': '2027',
      'search': 'ராமு',
      'sort': 'oldest',
      'page': '2',
      'per_page': '20',
    });
  });
}
