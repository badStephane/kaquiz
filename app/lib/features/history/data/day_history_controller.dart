import 'package:flutter/foundation.dart';

import '../../../core/api/api_exception.dart';
import '../models/day_history.dart';
import 'place_names.dart';

enum DayStatus {
  loading,
  ready,

  /// The friend does not share their day.
  notShared,

  /// The friend is no longer a friend (404).
  gone,
  offline,
  failed,
}

/// One friend's day, loaded once when the screen opens and again on
/// [retry] or a pull to refresh. Each stop without a name from the server
/// is named by [PlaceNamer], one after the other as the answers come.
class DayHistoryController extends ChangeNotifier {
  DayHistoryController({required this._fetch, required this._places});

  final Future<DayHistory> Function() _fetch;
  final PlaceNamer _places;

  DayStatus _status = DayStatus.loading;
  List<DayStop> _stops = const [];
  Map<DayStop, String?> _names = const {};
  bool _isDisposed = false;
  int _generation = 0;

  DayStatus get status => _status;

  /// Newest first.
  List<DayStop> get stops => _stops;

  /// The stop's name; null while it is being looked up or when it has none
  /// ([isNamed] tells them apart).
  String? nameOf(DayStop stop) => stop.place.isNotEmpty ? stop.place : _names[stop];

  bool isNamed(DayStop stop) => stop.place.isNotEmpty || _names.containsKey(stop);

  /// Loads the day; a failure after a first success keeps the stops shown.
  Future<void> load() async {
    final generation = ++_generation;
    try {
      final day = await _fetch();
      if (generation != _generation) return;
      _stops = day.stops;
      _status = day.isShared ? DayStatus.ready : DayStatus.notShared;
      _notify();
      _nameStops(day.stops, generation);
    } on ApiException catch (e) {
      if (generation != _generation) return;
      if (_status == DayStatus.ready && e.statusCode != 404) return;
      _status = switch (e.statusCode) {
        404 => DayStatus.gone,
        null => DayStatus.offline,
        _ => DayStatus.failed,
      };
      _notify();
    }
  }

  /// Shows the spinner again, then loads.
  Future<void> retry() {
    _status = DayStatus.loading;
    _notify();
    return load();
  }

  Future<void> _nameStops(List<DayStop> stops, int generation) async {
    for (final stop in stops) {
      if (isNamed(stop)) continue;
      final name = await _places.nameOf(stop.latitude, stop.longitude);
      if (generation != _generation || _isDisposed) return;
      _names = {..._names, stop: name};
      _notify();
    }
  }

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
