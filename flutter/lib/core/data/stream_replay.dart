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

  /// Broadcast stream that synchronously replays [current] (or the value
  /// returned by [resolveInitial]) on subscription before forwarding live updates.
  Stream<T> watch({T Function()? resolveInitial}) {
    return Stream<T>.multi((controller) {
      if (_closed || _controller.isClosed) {
        controller.add(resolveInitial != null ? resolveInitial() : _current);
        unawaited(controller.close());
        return;
      }

      controller.add(resolveInitial != null ? resolveInitial() : _current);
      final subscription = _controller.stream.listen(
        controller.add,
        onError: controller.addError,
        onDone: controller.close,
      );
      controller.onCancel = subscription.cancel;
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
