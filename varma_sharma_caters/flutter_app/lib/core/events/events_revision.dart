import 'package:flutter/foundation.dart';

/// Bumped after a save or cancel so that event lists reload.
final eventsRevision = ValueNotifier<int>(0);
