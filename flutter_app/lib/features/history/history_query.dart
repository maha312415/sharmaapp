enum Period { daily, weekly, monthly }

String isoDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';
String _two(int n) => '$n'.padLeft(2, '0');

/// Monday of the week containing [d].
DateTime mondayOf(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - DateTime.monday));

/// Query parameters for /api/history/{period}. The server filters on event_date.
Map<String, String> historyQuery(
  Period period,
  DateTime date, {
  String search = '',
  bool oldest = false,
  int page = 1,
}) =>
    {
      if (period == Period.monthly) ...{
        'month': '${date.month}',
        'year': '${date.year}',
      } else
        'date': isoDate(date),
      if (search.trim().isNotEmpty) 'search': search.trim(),
      'sort': oldest ? 'oldest' : 'newest',
      'page': '$page',
      'per_page': '20',
    };
