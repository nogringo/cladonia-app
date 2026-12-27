import 'dart:async';

import 'package:dostr_core/dostr_core.dart';
import 'package:flutter/foundation.dart';

/// An action that needs signatures, for the user in front of it: they see
/// when their signer has something to approve, and can give up.
class SignerWait {
  final _asking = ValueNotifier(false);
  final _cancelled = Completer<void>();

  /// Whether the signer holds a request it has not answered.
  ValueListenable<bool> get asking => _asking;

  bool get isCancelled => _cancelled.isCompleted;

  Future<void> get cancelled => _cancelled.future;

  void cancel() {
    if (!isCancelled) _cancelled.complete();
  }

  /// Follows the requests of [signer] until it is disposed.
  void follow(NostrSigner signer) => signer.pendingRequestsStream.listen(
    (requests) => _asking.value = requests.isNotEmpty,
  );
}

/// The result of [answer], which may need the user to open their signer and
/// approve: awaited until they give up on [wait], and for [limit] without
/// one. [otherwise] stands for it then, a [TimeoutException] by default.
Future<T> patiently<T>(
  Future<T> answer, {
  required SignerWait? wait,
  required Duration limit,
  FutureOr<T> Function()? otherwise,
}) {
  if (wait == null) return answer.timeout(limit, onTimeout: otherwise);
  return Future.any([
    answer,
    wait.cancelled.then(
      (_) => otherwise == null
          ? throw TimeoutException('given up by the user')
          : otherwise(),
    ),
  ]);
}
