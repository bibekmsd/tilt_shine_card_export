import 'dart:async';

import 'card_recorder.dart';

/// A recording started by an extension method such as
/// `controller.recordGif()`. Await it like any [Future], or keep it to
/// [cancel] the recording.
///
/// ```dart
/// final recording = controller.recordGif(motion: CardMotion.spin());
/// // ...
/// recording.cancel();
/// try {
///   final gif = await recording;
/// } on CardRecordingCancelled {
///   // Cancelled; the card is back where it was.
/// }
/// ```
class CardRecording<T> implements Future<T> {
  CardRecording._(this._recorder, this._future);

  final CardRecorder _recorder;
  final Future<T> _future;
  bool _cancelled = false;

  /// Whether [cancel] stopped this recording. If so, it completes with
  /// [CardRecordingCancelled].
  bool get isCancelled => _cancelled;

  /// Stops the recording while it is capturing or encoding. The card returns
  /// to where it was, and this future completes with
  /// [CardRecordingCancelled].
  ///
  /// Does nothing once the recording is done, including while a share sheet
  /// opened by `shareGif` is showing.
  void cancel() {
    if (_cancelled || !_recorder.isRecording) return;
    _cancelled = true;
    _recorder.cancel();
  }

  @override
  Stream<T> asStream() => _future.asStream();

  @override
  Future<T> catchError(Function onError, {bool Function(Object error)? test}) =>
      _future.catchError(onError, test: test);

  @override
  Future<R> then<R>(
    FutureOr<R> Function(T value) onValue, {
    Function? onError,
  }) => _future.then(onValue, onError: onError);

  @override
  Future<T> timeout(Duration timeLimit, {FutureOr<T> Function()? onTimeout}) =>
      _future.timeout(timeLimit, onTimeout: onTimeout);

  @override
  Future<T> whenComplete(FutureOr<void> Function() action) =>
      _future.whenComplete(action);
}

/// Runs [body], which records with [recorder], as a cancellable
/// [CardRecording]. [body] must start recording before its first `await`,
/// which the `CardRecorder` methods do. Not exported.
CardRecording<T> startCardRecording<T>(
  CardRecorder recorder,
  Future<T> Function() body,
) => CardRecording._(recorder, body());
