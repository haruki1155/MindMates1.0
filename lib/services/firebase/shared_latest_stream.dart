import 'dart:async';

/// One upstream subscription shared by every listener, replaying the latest
/// value to late listeners. Keeps the upstream open for [idleGrace] after the
/// last listener leaves, so moving between screens does not re-download.
class SharedLatestStream<T> {
  SharedLatestStream(
    this._source, {
    this.idleGrace = const Duration(minutes: 5),
  });

  final Stream<T> Function() _source;
  final Duration idleGrace;
  final _listeners = <StreamController<T>>{};
  StreamSubscription<T>? _upstream;
  Timer? _idleTimer;
  T? _latest;
  bool _hasLatest = false;

  Stream<T> get stream {
    late final StreamController<T> controller;
    controller = StreamController<T>(
      onListen: () {
        _idleTimer?.cancel();
        _listeners.add(controller);
        if (_hasLatest) controller.add(_latest as T);
        if (_upstream != null) return;
        final Stream<T> source;
        try {
          source = _source();
        } catch (error, stackTrace) {
          // Surface synchronous setup failures as stream errors.
          controller.addError(error, stackTrace);
          return;
        }
        _upstream = source.listen(
          (value) {
            _latest = value;
            _hasLatest = true;
            for (final l in _listeners.toList()) {
              l.add(value);
            }
          },
          onError: (Object error, StackTrace stackTrace) {
            // Errors are not cached: the next listener retries from scratch.
            _reset();
            for (final l in _listeners.toList()) {
              l.addError(error, stackTrace);
            }
          },
          onDone: _reset,
        );
      },
      onCancel: () {
        _listeners.remove(controller);
        if (_listeners.isEmpty) {
          _idleTimer?.cancel();
          _idleTimer = Timer(idleGrace, _reset);
        }
      },
    );
    return controller.stream;
  }

  void _reset() {
    _idleTimer?.cancel();
    _upstream?.cancel();
    _upstream = null;
    _latest = null;
    _hasLatest = false;
  }

  /// Drops the upstream and cached value and closes every listener.
  void dispose() {
    _reset();
    for (final l in _listeners.toList()) {
      l.close();
    }
    _listeners.clear();
  }
}
