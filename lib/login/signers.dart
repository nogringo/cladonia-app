import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_nip19/dostr_nip19.dart';
import 'package:dostr_nip46/dostr_nip46.dart';
import 'package:dostr_nip49/dostr_nip49.dart';
import 'package:dostr_nip55/dostr_nip55.dart';
import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../protocol/nip98.dart';
import 'key_login.dart';

/// Relays for `nostrconnect://`, the website's (spec 8.1).
const nostrConnectRelays = [
  'wss://promenade.fiatjaf.com',
  'wss://relay.ditto.pub',
  'wss://relay.primal.net',
];

/// The app signs its logins, decrypts direct messages, deletes or reports
/// what reaches its keys on a relay that asks it to authenticate (NIP-42),
/// and adds the server to its keys' relay lists.
const _permissions = [
  'sign_event:$httpAuthKind',
  'nip44_decrypt',
  'nip04_decrypt',
  'sign_event:$_deletionKind',
  'sign_event:$_reportKind',
  'sign_event:$_relayAuthKind',
  'sign_event:$_relayListKind',
  'sign_event:$_dmRelayListKind',
];

const _deletionKind = 5;
const _reportKind = 1984;
const _relayAuthKind = 22242;
const _relayListKind = 10002;
const _dmRelayListKind = 10050;

const _metadata = Nip46ClientMetadata(
  name: 'Cladonia',
  url: 'https://cladonia.net',
  image: 'https://cladonia.net/icon.png',
  perms: _permissions,
);

/// A login, and the signer it gives until the app keeps it.
typedef SignerLogin = ({KeyLogin login, NostrSigner signer});

/// What [Signers.parseKey] found.
sealed class PastedKey {}

class PastedNsec extends PastedKey {
  PastedNsec(this.login);

  final SignerLogin login;
}

/// Needs its password: [Signers.decrypt].
class PastedNcryptsec extends PastedKey {
  PastedNcryptsec(this.ncryptsec);

  final Ncryptsec ncryptsec;
}

/// Makes the signers of the app's logins, on the relays of [RelayManager].
class Signers {
  Signers(RelayManager relays)
    : _reqs = RelayReqs(
        relayManager: relays,
        eventVerifier: const Bip340EventVerifier(),
      ),
      _publishes = RelayPublishes(relayManager: relays);

  final RelayReqs _reqs;
  final RelayPublishes _publishes;
  late final _bunkers = Bunkers(
    relayReqs: _reqs,
    relayPublishes: _publishes,
    signerFactory: const Bip340SignerFactory(),
  );

  NostrSigner of(KeyLogin login) => switch (login) {
    PrivateKeyLogin(:final privateKey) => Bip340Signer(privateKey),
    RemoteSignerLogin(:final pubkey, :final connection) => Nip46Signer(
      connection: connection,
      publicKey: pubkey,
      relayReqs: _reqs,
      relayPublishes: _publishes,
      verifier: const Bip340EventVerifier(),
      signerFactory: const Bip340SignerFactory(),
    ),
    SignerAppLogin(:final pubkey, :final package) => Nip55Signer(
      publicKey: pubkey,
      signerApp: Nip55SignerApp(package: package),
      verifier: const Bip340EventVerifier(),
    ),
  };

  /// An nsec or an ncryptsec, null for anything else.
  static PastedKey? parseKey(String text) {
    final trimmed = text.trim();
    if (Nsec.tryDecode(trimmed) case Nsec(:final privateKey)) {
      return PastedNsec(_privateKey(privateKey));
    }
    if (Ncryptsec.tryDecode(trimmed) case final ncryptsec?) {
      return PastedNcryptsec(ncryptsec);
    }
    return null;
  }

  /// Throws a [Nip49WrongPasswordException] for a wrong [password].
  static Future<SignerLogin> decrypt(
    Ncryptsec ncryptsec,
    String password,
  ) async => _privateKey(await ncryptsec.decrypt(password));

  static SignerLogin _privateKey(String privateKey) {
    final signer = Bip340Signer(privateKey);
    return (
      login: PrivateKeyLogin(pubkey: signer.publicKey, privateKey: privateKey),
      signer: signer,
    );
  }

  /// Connects to the remote signer of a `bunker://` [url]. Throws an
  /// [ArgumentError] when [url] is not one.
  Future<SignerLogin> bunker(
    String url, {
    void Function(String url)? onApproval,
  }) async {
    final connection = await _bunkers.connectWithBunkerUrl(
      url.trim(),
      authCallback: onApproval,
      clientMetadata: _metadata,
    );
    return _remote(connection, onApproval);
  }

  /// A `nostrconnect://` invitation for a remote signer to accept.
  NostrConnect nostrConnect() => _bunkers.createNostrConnect(
    relays: [for (final relay in nostrConnectRelays) RelayUrl.parse(relay)],
    clientMetadata: _metadata,
  );

  Future<SignerLogin> acceptedNostrConnect(
    NostrConnect invitation, {
    void Function(String url)? onApproval,
  }) async =>
      _remote(await _bunkers.connectWithNostrConnect(invitation), onApproval);

  Future<SignerLogin> _remote(
    BunkerConnection connection,
    void Function(String url)? onApproval,
  ) async {
    final signer = await _bunkers.createSigner(
      connection,
      authCallback: onApproval,
      verifier: const Bip340EventVerifier(),
    );
    return (
      login: RemoteSignerLogin(
        pubkey: signer.publicKey,
        connection: connection,
      ),
      signer: signer,
    );
  }

  /// Whether an app here opens `nostrconnect://` links, such as Peridot on
  /// desktop. Android is not asked: it would need a `<queries>` entry.
  Future<bool> opensNostrConnect() async => switch (defaultTargetPlatform) {
    TargetPlatform.android => true,
    TargetPlatform.macOS ||
    TargetPlatform.windows ||
    TargetPlatform.linux => canLaunchUrl(Uri.parse('nostrconnect://')),
    _ => false,
  };

  /// Whether a NIP-55 signer app is installed: only on Android.
  Future<bool> hasSignerApp() async {
    try {
      return await const Nip55SignerApp().isAppInstalled();
    } on Exception {
      return false;
    }
  }

  Future<SignerLogin> signerApp() async {
    final answer = await const Nip55SignerApp().login(
      // Granted here, a decryption is answered without opening the app.
      permissions: const [
        Nip55Permission(type: 'sign_event', kind: httpAuthKind),
        Nip55Permission(type: 'nip44_decrypt'),
        Nip55Permission(type: 'nip04_decrypt'),
        Nip55Permission(type: 'sign_event', kind: _deletionKind),
        Nip55Permission(type: 'sign_event', kind: _reportKind),
        Nip55Permission(type: 'sign_event', kind: _relayAuthKind),
        Nip55Permission(type: 'sign_event', kind: _relayListKind),
        Nip55Permission(type: 'sign_event', kind: _dmRelayListKind),
      ],
    );
    final login = SignerAppLogin(
      pubkey: answer.pubkey,
      package: answer.package,
    );
    return (login: login, signer: of(login));
  }
}
