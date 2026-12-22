import 'dart:async';

import 'package:flutter/foundation.dart';

import 'learner_settings.dart';

/// Where the settings come from and go: the backend's `/v1/me`
/// (`LearnerApi`), or a test's stand-in. Each answer is the learner as the
/// backend has them now.
abstract interface class SettingsSource {
  Future<LearnerSettings> readSettings();

  /// Sends [patch] (`Setting.patch`); throws if it wasn't saved.
  Future<LearnerSettings> saveSetting(Map<String, Object?> patch);
}

/// A [SettingsSource] that also keeps the settings on the device
/// (`LearnerApi` with its copy): what it has shows at once, and the read
/// follows behind it.
abstract interface class KeptSettings {
  /// The settings as the device has them; null if it has none (yet).
  LearnerSettings? get keptSettings;
}

/// One learner's settings for the settings page: read when the page shows,
/// and each change shown at once and saved behind it.
///
/// Changes are saved one after another, in the order they were made, so
/// the backend ends with the last one. (A source that keeps them on the
/// device has them all at once, and does the same from there: whoever takes
/// their yes to OpenAI back is not called again, however slow the backend.)
/// One that isn't saved goes back to what the backend has, unless the learner
/// has changed that setting again since (the newer change decides), and
/// [unsaved] says so for [unsavedShows].
///
/// Kept for the app run for the signed-in learner only ([ownerId]), as the
/// notebook's store is: a sign-in or a sign-out drops it. It never closes
/// its source, which the gate shares.
class SettingsStore extends ChangeNotifier {
  SettingsStore(
    this._source, {
    required this.ownerId,
    this.unsavedShows = const Duration(seconds: 6),
  });

  final SettingsSource _source;

  /// Whose settings these are (a user id).
  final String ownerId;

  /// How long the quiet line about a change that wasn't saved stays.
  final Duration unsavedShows;

  LearnerSettings? _shown, _saved;
  bool _readFailed = false;
  Future<void>? _reading;
  bool _unsaved = false;
  Timer? _unsavedTimer;
  bool _disposed = false;

  /// Each setting's newest change, counted, so an older save's answer never
  /// overrides it.
  final _latest = <Setting, int>{};

  /// Changes made, and saves not yet answered.
  int _changes = 0, _pending = 0;
  Future<void> _queue = Future.value();

  /// What the page shows: the backend's, with the changes on their way.
  /// Null until the first read.
  LearnerSettings? get settings => _shown;

  /// The first read is on its way, or will be.
  bool get loading => _shown == null && !_readFailed;

  /// The first read failed: nothing to show yet.
  bool get readFailed => _shown == null && _readFailed;

  /// A change wasn't saved, and went back: the page says so, quietly.
  bool get unsaved => _unsaved;

  /// Changes still on their way to the backend.
  bool get saving => _pending > 0;

  /// The page shows: reads the settings, or reads them again behind what's
  /// shown (the level may have changed since). A read that comes back while
  /// a change is on its way keeps the change.
  Future<void> show() => _reading ??= _read().whenComplete(() {
    _reading = null;
  });

  /// "Nochmal versuchen".
  Future<void> retry() {
    if (_readFailed) {
      _readFailed = false;
      _notify();
    }
    return show();
  }

  Future<void> _read() async {
    if (_source case final KeptSettings source when _shown == null) {
      if (source.keptSettings case final kept?) {
        _shown = _saved = kept;
        _readFailed = false;
        _notify();
      }
    }
    final changes = _changes;
    try {
      final read = await _source.readSettings();
      if (_disposed) return;
      if (_shown == null || (_changes == changes && _pending == 0)) {
        _shown = _saved = read;
      } else {
        // Changes were made meanwhile: only what they can't have changed.
        _shown = _shown!.withAutomaticOf(read);
        _saved = _saved!.withAutomaticOf(read);
      }
      _readFailed = false;
    } catch (e) {
      debugPrint('SettingsStore: reading failed: $e');
      if (_disposed) return;
      _readFailed = true;
    }
    _notify();
  }

  /// [setting] becomes [value]: shown at once and saved after the changes
  /// before it. False if it already was (or nothing is read yet).
  bool change(Setting setting, Object? value) {
    final shown = _shown;
    if (shown == null || _disposed) return false;
    if (LearnerSettings.sameValue(shown[setting], value)) return false;
    final mine = (_latest[setting] ?? 0) + 1;
    _latest[setting] = mine;
    _changes++;
    _pending++;
    _shown = shown.withValue(setting, value);
    _hideUnsaved();
    _notify();
    _queue = _keeps
        ? Future.wait([_queue, _save(setting, value, mine)])
        : _queue.then((_) => _save(setting, value, mine));
    return true;
  }

  /// The source has a copy on the device, so changes are kept there, too.
  bool get _keeps => switch (_source) {
    final KeptSettings source => source.keptSettings != null,
    _ => false,
  };

  Future<void> _save(Setting setting, Object? value, int mine) async {
    try {
      final answer = await _source.saveSetting(setting.patch(value));
      if (_disposed) return;
      _saved = _saved!.withValue(setting, value).withAutomaticOf(answer);
      _shown = _shown!.withAutomaticOf(answer);
    } catch (e) {
      debugPrint('SettingsStore: saving ${setting.name} failed: $e');
      if (_disposed) return;
      // Changed again since: the newer change decides.
      if (_latest[setting] == mine) {
        _shown = _shown!.withValue(setting, _saved![setting]);
        _showUnsaved();
      }
    } finally {
      _pending--;
    }
    _notify();
  }

  /// Done when every change made so far has been answered (tests).
  @visibleForTesting
  Future<void> get settled => _queue;

  void _showUnsaved() {
    _unsaved = true;
    _unsavedTimer?.cancel();
    _unsavedTimer = Timer(unsavedShows, () {
      _unsaved = false;
      _notify();
    });
  }

  void _hideUnsaved() {
    _unsavedTimer?.cancel();
    _unsaved = false;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _unsavedTimer?.cancel();
    super.dispose();
  }
}
