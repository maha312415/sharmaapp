import 'auth_service.dart';

class EventSummary {
  EventSummary.fromJson(Map<String, dynamic> j)
      : id = j['id'] as int,
        code = '${j['event_code']}',
        customer = '${j['customer_name']}',
        location = '${j['event_location']}',
        date = '${j['event_date']}',
        time = '${j['event_time']}';

  final int id;
  final String code, customer, location, date, time;
}

class DashboardData {
  const DashboardData({
    required this.total,
    required this.upcomingTotal,
    required this.today,
    required this.week,
    required this.month,
    required this.upcoming,
    required this.recent,
  });

  final int total, upcomingTotal, today, week, month;
  final List<EventSummary> upcoming, recent;
}

Future<DashboardData> loadDashboard(AuthService auth) async {
  const one = {'per_page': '1'};
  // The server decides what "today" is (India time).
  final daily = await auth.get('/api/history/daily', one);
  final today = daily['period']['from'] as String;
  final yesterday = DateTime.parse('${today}T00:00:00Z')
      .subtract(const Duration(days: 1))
      .toIso8601String()
      .substring(0, 10);

  final r = await Future.wait([
    auth.get('/api/events', one),
    auth.get('/api/history/weekly', one),
    auth.get('/api/history/monthly', one),
    auth.get('/api/events', {
      'date_from': today,
      'sort': 'oldest',
      'per_page': '5',
    }),
    auth.get('/api/events', {
      'date_to': yesterday,
      'sort': 'newest',
      'per_page': '5',
    }),
  ]);
  List<EventSummary> events(Map<String, dynamic> m) => [
        for (final e in m['events'] as List)
          EventSummary.fromJson(e as Map<String, dynamic>),
      ];
  return DashboardData(
    total: r[0]['pagination']['total'] as int,
    today: daily['period']['event_count'] as int,
    week: r[1]['period']['event_count'] as int,
    month: r[2]['period']['event_count'] as int,
    upcomingTotal: r[3]['pagination']['total'] as int,
    upcoming: events(r[3]),
    recent: events(r[4]),
  );
}
