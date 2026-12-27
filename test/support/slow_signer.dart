import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';

/// A signer whose user approves each signature when the test says so.
class SlowSigner extends Bip340Signer {
  SlowSigner(super.privateKey);

  final _pending = StreamController<List<PendingSignerRequest>>.broadcast();
  Completer<void>? _approval;

  /// The kinds it was asked to sign, in order.
  final asked = <int>[];

  @override
  Stream<List<PendingSignerRequest>> get pendingRequestsStream =>
      _pending.stream;

  void approve() => _approval!.complete();

  void refuse() => _approval!.completeError(
    SignerRequestRejectedException(requestId: '${asked.length}'),
  );

  @override
  Future<Nip01Event> sign(Nip01Event event) async {
    final approval = _approval = Completer();
    asked.add(event.kind);
    _pending.add([
      PendingSignRequest(
        id: '${asked.length}',
        createdAt: DateTime.now(),
        signerPubkey: publicKey,
        event: event,
      ),
    ]);
    try {
      await approval.future;
    } finally {
      _pending.add(const []);
    }
    return super.sign(event);
  }

  @override
  Future<void> dispose() async {
    if (_approval case final approval? when !approval.isCompleted) refuse();
  }
}
