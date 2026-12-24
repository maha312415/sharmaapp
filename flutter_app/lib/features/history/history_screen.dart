import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/routes/routes.dart';
import '../../core/api/auth_service.dart';
import '../../core/events/events_revision.dart';
import '../../core/widgets/load_view.dart';
import '../events/form_widgets.dart';
import '../pdf/pdf_layout.dart';
import '../pdf/pdf_native.dart';
import '../pdf/pdf_screen.dart';
import 'history_query.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen(
      {super.key, required this.auth, this.initial = Period.daily});

  final AuthService auth;
  final Period initial;

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        initialIndex: initial.index,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('நிகழ்வு வரலாறு'),
            bottom: const TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: 'தினசரி வரலாறு'),
                Tab(text: 'வாராந்திர வரலாறு'),
                Tab(text: 'மாதாந்திர வரலாறு'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              for (final p in Period.values) _HistoryTab(auth: auth, period: p),
            ],
          ),
        ),
      );
}

class _HistoryTab extends StatefulWidget {
  const _HistoryTab({required this.auth, required this.period});

  final AuthService auth;
  final Period period;

  @override
  State<_HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<_HistoryTab>
    with AutomaticKeepAliveClientMixin {
  static const _months = [
    'ஜனவரி', 'பிப்ரவரி', 'மார்ச்', 'ஏப்ரல்', 'மே', 'ஜூன்', //
    'ஜூலை', 'ஆகஸ்ட்', 'செப்டம்பர்', 'அக்டோபர்', 'நவம்பர்', 'டிசம்பர்',
  ];

  final _search = TextEditingController();
  DateTime _date = DateTime.now();
  String _term = '';
  bool _oldest = false;
  int _page = 1;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Any new filter starts again from the first page.
  void _filter(VoidCallback change) => setState(() {
        change();
        _page = 1;
      });

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked != null && mounted) _filter(() => _date = picked);
  }

  void _shiftWeek(int weeks) => _filter(
        () => _date = DateTime(_date.year, _date.month, _date.day + 7 * weeks),
      );

  /// Every page of the chosen period, with the current search and sort order.
  Future<Uint8List> _report() async {
    final events = <Map<String, dynamic>>[];
    var page = 1;
    var pages = 1;
    var range = '';
    do {
      final json = await widget.auth.get('/api/history/${widget.period.name}', {
        ...historyQuery(
          widget.period,
          _date,
          search: _term,
          oldest: _oldest,
          page: page,
        ),
        'per_page': '100',
      });
      events.addAll((json['events'] as List).cast<Map<String, dynamic>>());
      pages = (json['pagination'] as Map)['total_pages'] as int;
      final period = json['period'] as Map;
      range = '${period['from']} – ${period['to']}';
    } while (++page <= pages);
    final title = const {
      Period.daily: 'தினசரி அறிக்கை',
      Period.weekly: 'வாராந்திர அறிக்கை',
      Period.monthly: 'மாதாந்திர அறிக்கை',
    }[widget.period]!;
    return buildPdf(reportDocument(
      title,
      _term.trim().isEmpty ? range : '$range • தேடல்: ${_term.trim()}',
      events,
    ));
  }

  Widget _selector() {
    switch (widget.period) {
      case Period.daily:
        return OutlinedButton.icon(
          onPressed: _pick,
          icon: const Icon(Icons.calendar_today),
          label: Text(tamilDate(isoDate(_date))),
        );
      case Period.weekly:
        final m = mondayOf(_date);
        final sunday = DateTime(m.year, m.month, m.day + 6);
        return Row(
          children: [
            IconButton(
              tooltip: 'முந்தைய வாரம்',
              onPressed: () => _shiftWeek(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: OutlinedButton(
                onPressed: _pick,
                child: Text(
                  '${tamilDate(isoDate(m))}\n${tamilDate(isoDate(sunday))}',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
            IconButton(
              tooltip: 'அடுத்த வாரம்',
              onPressed: () => _shiftWeek(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        );
      case Period.monthly:
        return Row(
          children: [
            Expanded(
              child: DropdownButton<int>(
                isExpanded: true,
                value: _date.month,
                items: [
                  for (final (i, name) in _months.indexed)
                    DropdownMenuItem(value: i + 1, child: Text(name)),
                ],
                onChanged: (m) =>
                    _filter(() => _date = DateTime(_date.year, m!)),
              ),
            ),
            const SizedBox(width: 16),
            DropdownButton<int>(
              value: _date.year,
              items: [
                for (var y = 2000; y <= 2100; y++)
                  DropdownMenuItem(value: y, child: Text('$y')),
              ],
              onChanged: (y) =>
                  _filter(() => _date = DateTime(y!, _date.month)),
            ),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final query = historyQuery(
      widget.period,
      _date,
      search: _term,
      oldest: _oldest,
      page: _page,
    );
    return LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          // Scrolls on short screens, e.g. when the keyboard is open.
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: box.maxHeight * 0.6),
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  children: [
                    _selector(),
                    TextButton.icon(
                      onPressed: () {
                        // Use the typed text even if search was not pressed.
                        if (_term != _search.text) {
                          _filter(() => _term = _search.text);
                        }
                        openPdf(
                          context,
                          '${widget.period.name}-${isoDate(_date)}.pdf',
                          _report,
                        );
                      },
                      icon: const Icon(Icons.print),
                      label: const Text('அறிக்கை PDF / அச்சிடு'),
                    ),
                    TextField(
                      controller: _search,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (v) => _filter(() => _term = v),
                      decoration: InputDecoration(
                        labelText: 'பெயர் அல்லது போன் நம்பர் தேடுக',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: IconButton(
                          tooltip: 'அழி',
                          icon: const Icon(Icons.clear),
                          onPressed: () => _filter(() {
                            _search.clear();
                            _term = '';
                          }),
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final (oldest, label) in const [
                          (false, 'புதியவை முதலில்'),
                          (true, 'பழையவை முதலில்'),
                        ])
                          ChoiceChip(
                            label: Text(label),
                            selected: _oldest == oldest,
                            onSelected: (_) => _filter(() => _oldest = oldest),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ValueListenableBuilder<int>(
              valueListenable: eventsRevision,
              builder: (_, revision, __) => LoadView<Map<String, dynamic>>(
                key: ValueKey('$revision $query'),
                load: () => widget.auth
                    .get('/api/history/${widget.period.name}', query),
                builder: _results,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _results(BuildContext context, Map<String, dynamic> json) {
    final events = (json['events'] as List).cast<Map<String, dynamic>>();
    final pages = json['pagination'] as Map<String, dynamic>;
    final totalPages = pages['total_pages'] as int;
    return [
      Text('நிகழ்வுகள் எண்ணிக்கை: ${(json['period'] as Map)['event_count']}'),
      if (_term.trim().isNotEmpty) Text('தேடலில் கிடைத்தவை: ${pages['total']}'),
      if (events.isEmpty)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Text('நிகழ்வுகள் இல்லை.', textAlign: TextAlign.center),
        ),
      for (final e in events)
        Card(
          child: ListTile(
            title: Text('${e['customer_name']}'),
            subtitle: Text(
              'போன்: ${e['customer_phone']}\n'
              '${tamilDate('${e['event_date']}')} • நேரம்: ${time12('${e['event_time']}')}\n'
              'இடம்: ${e['event_location']}\n'
              'உணவு வகைகள்: ${e['food_item_count']}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.pushNamed(
              context,
              Routes.viewEvent,
              arguments: e['id'] as int,
            ),
          ),
        ),
      if (totalPages > 1 || _page > 1)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            TextButton(
              onPressed: _page > 1 ? () => setState(() => _page--) : null,
              child: const Text('முந்தையது'),
            ),
            Text('பக்கம் $_page / $totalPages'),
            TextButton(
              onPressed:
                  _page < totalPages ? () => setState(() => _page++) : null,
              child: const Text('அடுத்தது'),
            ),
          ],
        ),
    ];
  }
}
