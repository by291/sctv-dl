import 'dart:async';

/// Broadcast stream holder that remembers its latest value and replays it
/// immediately to every new subscriber.
///
/// Replaces duplicated `Stream.multi` replay wrappers across repositories while
/// guarding against post-close emissions and subscriptions.
final class ReplayValueStream<T> {
  final StreamController<T> _controller = StreamController<T>.broadcast();
  T _current;
  bool _closed = false;

  /// Creates a [ReplayValueStream] initialized with [initialValue].
  ReplayValueStream(T initialValue) : _current = initialValue;

  /// Latest value emitted by this stream.
  T get current => _current;

  /// Whether [close] has been invoked.
  bool get isClosed => _closed;

  /// Whether at least one downstream listener is currently subscribed.
  bool get hasListeners => _controller.hasListener;

  /// Broadcast stream that replays [current] (or the value returned by
  /// [resolveInitial]) on the next microtask before forwarding live updates.
  ///
  /// Uses microtask-scheduled `addSync` instead of `MultiStreamController.add`
  /// so delivery never depends on a `Timer.run` tick (critical for deterministic
  /// `FakeAsync` widget tests and zero-frame-delay stream snapshots).
  Stream<T> watch({T Function()? resolveInitial}) {
    return Stream<T>.multi((controller) {
      final initial = resolveInitial != null ? resolveInitial() : _current;
      if (_closed || _controller.isClosed) {
        unawaited(
          Future<void>.microtask(() {
            if (!controller.isClosed) {
              controller.addSync(initial);
              unawaited(controller.close());
            }
          }),
        );
        return;
      }

      final subscription = _controller.stream.listen(
        (event) {
          if (!controller.isClosed) {
            controller.addSync(event);
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          if (!controller.isClosed) {
            controller.addErrorSync(error, stackTrace);
          }
        },
        onDone: () {
          if (!controller.isClosed) {
            controller.closeSync();
          }
        },
      );
      controller.onCancel = () {
        unawaited(subscription.cancel());
      };

      unawaited(
        Future<void>.microtask(() {
          if (!controller.isClosed) {
            controller.addSync(initial);
          }
        }),
      );
    }, isBroadcast: true);
  }

  /// Updates [current] to [next] and broadcasts it when [force] is `true` or
  /// [next] differs from the previous value according to [equals].
  void emit(
    T next, {
    bool Function(T previous, T next)? equals,
    bool force = false,
  }) {
    if (_closed || _controller.isClosed) {
      return;
    }

    final unchanged =
        !force && (equals != null ? equals(_current, next) : _current == next);
    if (unchanged) {
      return;
    }

    _current = next;
    _controller.add(next);
  }

  /// Closes the underlying broadcast controller idempotently.
  Future<void> close() async {
    if (_closed) {
      return;
    }

    _closed = true;
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }
}
