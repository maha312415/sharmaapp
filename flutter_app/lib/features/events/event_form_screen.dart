import 'package:flutter/material.dart';

import '../../app/routes/routes.dart';
import '../../app/theme/app_theme.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/auth_service.dart';
import '../../core/events/event_form.dart';
import '../../core/events/event_service.dart';
import '../../core/events/events_revision.dart';
import '../../core/widgets/load_view.dart';
import '../../core/widgets/widgets.dart';
import 'form_widgets.dart';

class EventFormScreen extends StatelessWidget {
  const EventFormScreen({super.key, required this.auth, this.eventId});

  final AuthService auth;
  final int? eventId;

  @override
  Widget build(BuildContext context) {
    final id = eventId;
    if (id == null) return _Editor(auth: auth, form: EventForm());
    return _Loader(auth: auth, id: id);
  }
}

/// Loads the latest saved event before editing it.
class _Loader extends StatefulWidget {
  const _Loader({required this.auth, required this.id});

  final AuthService auth;
  final int id;

  @override
  State<_Loader> createState() => _LoaderState();
}

class _LoaderState extends State<_Loader> {
  late Future<Map<String, dynamic>> _future = getEvent(widget.auth, widget.id);
  int _version = 0;

  void _reload() => setState(() {
        _version++;
        _future = getEvent(widget.auth, widget.id);
      });

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _future,
        builder: (context, snap) {
          final done = snap.connectionState == ConnectionState.done;
          if (done && snap.hasData) {
            return _Editor(
              key: ValueKey(_version),
              auth: widget.auth,
              form: EventForm.fromJson(snap.data!),
              eventId: widget.id,
              onReload: _reload,
            );
          }
          return Scaffold(
            appBar: AppBar(),
            body: done
                ? ErrorRetry(error: snap.error, onRetry: _reload)
                : const Center(child: CircularProgressIndicator()),
          );
        },
      );
}

class _Editor extends StatefulWidget {
  const _Editor({
    super.key,
    required this.auth,
    required this.form,
    this.eventId,
    this.onReload,
  });

  final AuthService auth;
  final EventForm form;
  final int? eventId;
  final VoidCallback? onReload;

  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final EventForm form = widget.form;
  final _uid = newEventUid();
  final _keys = <String, GlobalKey>{};
  late final Future<List<dynamic>> _catalog = _loadCatalog();
  Map<String, String> _errors = {};

  /// Bumped on a list selection so that only then is the field rebuilt.
  final _picks = List.filled(foodRowCount, 0);
  bool _dirty = false;
  bool _saving = false;

  Future<List<dynamic>> _loadCatalog() async {
    try {
      return (await widget.auth.get('/api/food-catalog'))['items'] as List;
    } on ApiException {
      return const []; // Items can still be typed.
    }
  }

  void _changed(String key, void Function() apply) => setState(() {
        apply();
        _dirty = true;
        _errors.remove(key);
      });

  Widget _field(
    String key,
    String label,
    String value,
    void Function(String) set, {
    TextInputType? keyboard,
    Widget? suffix,
    Key? fieldKey,
  }) =>
      KeyedSubtree(
        key: _keys.putIfAbsent(key, GlobalKey.new),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextFormField(
            key: fieldKey ?? Key(key),
            initialValue: value,
            enabled: !_saving,
            keyboardType: keyboard,
            textInputAction: TextInputAction.next,
            onChanged: (v) => _changed(key, () => set(v)),
            decoration: InputDecoration(
              labelText: label,
              errorText: _errors[key],
              suffixIcon: suffix,
            ),
          ),
        ),
      );

  Widget _picker(
    String key,
    String label,
    String shown,
    IconData icon,
    Future<void> Function() pick,
  ) =>
      KeyedSubtree(
        key: _keys.putIfAbsent(key, GlobalKey.new),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            key: Key(key),
            onTap: _saving ? null : pick,
            child: InputDecorator(
              isEmpty: shown.isEmpty,
              decoration: InputDecoration(
                labelText: label,
                errorText: _errors[key],
                prefixIcon: Icon(icon),
              ),
              child: Text(shown),
            ),
          ),
        ),
      );

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(form.date) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked == null) return;
    _changed(
      'event_date',
      () => form.date = picked.toIso8601String().substring(0, 10),
    );
  }

  Future<void> _pickTime() async {
    final p = form.time.split(':');
    final picked = await showTimePicker(
      context: context,
      initialTime: p.length == 2
          ? TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]))
          : TimeOfDay.now(),
      helpText: 'நிகழ்ச்சி நேரம்',
      cancelText: 'ரத்து',
      confirmText: 'சரி',
      // Always a 12-hour clock with AM / PM, whatever the phone is set to.
      builder: (context, child) => Localizations.override(
        context: context,
        locale: const Locale('en'),
        child: MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
          child: child!,
        ),
      ),
    );
    if (picked == null) return;
    String two(int n) => '$n'.padLeft(2, '0');
    _changed(
      'event_time',
      () => form.time = '${two(picked.hour)}:${two(picked.minute)}',
    );
  }

  Future<void> _pickFood(int i) async {
    final items = await _catalog;
    if (!mounted) return;
    final item = await pickFood(context, items);
    if (item == null) return;
    _changed('food.$i.item', () {
      _picks[i]++;
      form.food[i].item = '${item['name']}';
      form.food[i].catalogId = item['id'] as int;
    });
  }

  void _showErrors(Map<String, String> errors) {
    setState(() => _errors = errors);
    _message('சிவப்பில் காட்டப்பட்ட விவரங்களைச் சரிபார்க்கவும்.');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final key in errors.keys) {
        final target = _keys[key]?.currentContext;
        if (target != null) {
          Scrollable.ensureVisible(target, alignment: 0.1);
          return;
        }
      }
    });
  }

  void _message(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final errors = form.validate();
    if (errors.isNotEmpty) return _showErrors(errors);
    setState(() => _saving = true);
    try {
      final saved = await saveEvent(
        widget.auth,
        form,
        id: widget.eventId,
        uid: _uid,
      );
      eventsRevision.value++;
      if (!mounted) return;
      setState(() => _dirty = false);
      _message('நிகழ்வு சேமிக்கப்பட்டது.');
      if (widget.eventId == null) {
        Navigator.pushReplacementNamed(
          context,
          Routes.viewEvent,
          arguments: saved['id'] as int,
        );
      } else {
        Navigator.pop(context);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      if (e.code == 'VERSION_CONFLICT') {
        if (await ask(
          context,
          e.tamilMessage,
          'புதிய விவரங்களை ஏற்றவா? உங்கள் மாற்றங்கள் நீங்கும்.',
        )) {
          widget.onReload?.call();
        }
      } else if (e.fields.isNotEmpty) {
        _showErrors({
          for (final f in e.fields)
            form.localKey(f): 'இந்த விவரத்தைச் சரிபார்க்கவும்.',
        });
      } else if (!e.endsSession) {
        _message(e.tamilMessage);
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_dirty,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final navigator = Navigator.of(context);
          if (await ask(
            context,
            'சேமிக்காத மாற்றங்கள்',
            'மாற்றங்களைக் கைவிட்டு வெளியேறவா?',
          )) {
            navigator.pop();
          }
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text(
              widget.eventId == null ? 'புதிய நிகழ்வு' : 'நிகழ்வைத் திருத்து',
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 800),
                  child: Column(
                    children: [
                      const Logo(fraction: 0.12),
                      Text(
                        'நிகழ்ச்சி தொகுப்பு படிவம்',
                        textAlign: TextAlign.center,
                        style: textStyle(20, weight: 800, color: AppColors.red),
                      ),
                      FormSection('நிகழ்ச்சி விவரம்', [
                        _field(
                          'customer_name',
                          'பெயர்',
                          form.name,
                          (v) => form.name = v,
                        ),
                        _field(
                          'customer_phone',
                          'போன் நம்பர்',
                          form.phone,
                          (v) => form.phone = v,
                          keyboard: TextInputType.phone,
                        ),
                        _field(
                          'event_location',
                          'இடம்',
                          form.location,
                          (v) => form.location = v,
                        ),
                        _picker(
                          'event_date',
                          'தேதி / கிழமை',
                          tamilDate(form.date),
                          Icons.calendar_month,
                          _pickDate,
                        ),
                        _picker(
                          'event_time',
                          'நிகழ்ச்சி நேரம்',
                          time12(form.time),
                          Icons.schedule,
                          _pickTime,
                        ),
                      ]),
                      FormSection('உணவு மற்றும் பணியாளர்கள் விவரம்', [
                        if (form.legacyPersons.isNotEmpty)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '$legacyPersonsLabel (பழைய பதிவு): '
                              '${form.legacyPersons}',
                              style: textStyle(14),
                            ),
                          ),
                        for (final type in dietTypes.entries) ...[
                          CheckboxListTile(
                            key: Key('check.${type.key}'),
                            contentPadding: EdgeInsets.zero,
                            controlAffinity: ListTileControlAffinity.leading,
                            title: Text(
                              type.value,
                              style: textStyle(14, weight: 700),
                            ),
                            value: form.diet[type.key] != null,
                            onChanged: _saving
                                ? null
                                : (on) => _changed(
                                      type.key,
                                      () => form.diet[type.key] =
                                          on == true ? '' : null,
                                    ),
                          ),
                          if (form.diet[type.key] != null)
                            _field(
                              type.key,
                              '${type.value} நபர்கள் எண்ணிக்கை',
                              form.diet[type.key]!,
                              (v) => form.diet[type.key] = v,
                              keyboard: TextInputType.number,
                            ),
                        ],
                        for (final type in staffTypes.entries) ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              type.value,
                              style: textStyle(14, weight: 700),
                            ),
                          ),
                          const SizedBox(height: 6),
                          SideBySide([
                            _field(
                              'staff.${type.key}.value',
                              'எண்ணிக்கை / பெயர்',
                              form.staff[type.key]!.value,
                              (v) => form.staff[type.key]!.value = v,
                            ),
                            _field(
                              'staff.${type.key}.contact',
                              'தொடர்பு எண்',
                              form.staff[type.key]!.contact,
                              (v) => form.staff[type.key]!.contact = v,
                              keyboard: TextInputType.phone,
                            ),
                          ]),
                        ],
                      ]),
                      FormSection('உணவு விவரங்கள்', [
                        for (var i = 0; i < foodRowCount; i++) ...[
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'வரிசை எண் ${i + 1}',
                              style: textStyle(
                                14,
                                weight: 700,
                                color: AppColors.red,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          _field(
                            'food.$i.item',
                            'உணவு பொருட்கள்',
                            form.food[i].item,
                            (v) {
                              form.food[i].item = v;
                              form.food[i].catalogId = null;
                            },
                            // A new key shows the value chosen from the list.
                            fieldKey: _picks[i] == 0
                                ? null
                                : ValueKey('food.$i.picked.${_picks[i]}'),
                            suffix: IconButton(
                              tooltip: 'பட்டியலில் இருந்து தேர்ந்தெடு',
                              icon: const Icon(Icons.restaurant_menu),
                              onPressed: _saving ? null : () => _pickFood(i),
                            ),
                          ),
                          SideBySide([
                            _field(
                              'food.$i.quantity',
                              'அளவு',
                              form.food[i].quantity,
                              (v) => form.food[i].quantity = v,
                            ),
                            _field(
                              'food.$i.notes',
                              'குறிப்பு',
                              form.food[i].notes,
                              (v) => form.food[i].notes = v,
                            ),
                          ]),
                          const Divider(color: AppColors.lightGold),
                        ],
                      ]),
                      const SizedBox(height: 16),
                      PrimaryButton(
                        label: 'சேமி',
                        loadingLabel: 'சேமிக்கப்படுகிறது…',
                        loading: _saving,
                        onPressed: _save,
                      ),
                      TextButton(
                        onPressed:
                            _saving ? null : () => Navigator.maybePop(context),
                        child: const Text('ரத்து'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
