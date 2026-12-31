import 'dart:async';

import 'package:dostr_bip340/dostr_bip340.dart';
import 'package:dostr_core/dostr_core.dart';
import 'package:dostr_nip46/dostr_nip46.dart';

import 'package:cladonia/accounts/accounts_controller.dart';
import 'package:cladonia/admin/admin_controller.dart';
import 'package:cladonia/app.dart';
import 'package:cladonia/delivery/android_background.dart';
import 'package:cladonia/delivery/channel_controller.dart';
import 'package:cladonia/delivery/delivery_controller.dart';
import 'package:cladonia/delivery/notifier.dart';
import 'package:cladonia/delivery/relay_lists.dart';
import 'package:cladonia/delivery/relay_lists_controller.dart';
import 'package:cladonia/delivery/unified_push.dart';
import 'package:cladonia/desktop/desktop_shell.dart';
import 'package:cladonia/device/device_service.dart';
import 'package:cladonia/device/device_store.dart';
import 'package:cladonia/device/this_device.dart';
import 'package:cladonia/history/history_cache.dart';
import 'package:cladonia/history/history_controller.dart';
import 'package:cladonia/history/history_item.dart';
import 'package:cladonia/history/seen_mark.dart';
import 'package:cladonia/joining/joining_controller.dart';
import 'package:cladonia/login/key_login.dart';
import 'package:cladonia/login/signer_wait.dart';
import 'package:cladonia/login/signers.dart';
import 'package:cladonia/messages/direct_messages.dart';
import 'package:cladonia/messages/moderation.dart';
import 'package:cladonia/opening/clients.dart';
import 'package:cladonia/opening/event_opener.dart';
import 'package:cladonia/profiles/profile.dart';
import 'package:cladonia/profiles/profile_source.dart';
import 'package:cladonia/protocol/models.dart';
import 'package:cladonia/protocol/payload.dart';
import 'package:cladonia/settings/language_setting.dart';
import 'package:cladonia/settings/pictures_setting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_server.dart';
import 'slow_signer.dart';

class FakeProfiles implements ProfileSource {
  final profiles = <String, Profile>{};
  final asked = <Uri>[];

  Uri? _origin;

  ProfileSource at(Uri origin) {
    _origin = origin;
    return this;
  }

  @override
  Future<Map<String, Profile>> fetch(List<String> pubkeys) async {
    asked.add(_origin!);
    return {for (final key in pubkeys) key: ?profiles[key]};
  }
}

/// A login with [privateKey] in hex, as an nsec gives.
SignerLogin keyLogin(String privateKey) {
  final signer = Bip340Signer(privateKey);
  return (
    login: PrivateKeyLogin(pubkey: signer.publicKey, privateKey: privateKey),
    signer: signer,
  );
}

/// Logins without relays or a signer app.
class FakeSigners implements Signers {
  bool signerAppInstalled = false;
  bool nostrConnectOpens = false;

  /// What [signerApp] and [bunker] give: a [SignerLogin], or an exception
  /// they throw.
  Object? next;

  final bunkerUrls = <String>[];
  final invitations = <NostrConnect>[];
  final _accepted = <NostrConnect, Completer<SignerLogin>>{};

  /// A remote signer answers [invitation] with [login].
  void accept(NostrConnect invitation, SignerLogin login) =>
      _accepted[invitation]!.complete(login);

  @override
  NostrSigner of(KeyLogin login) => switch (login) {
    PrivateKeyLogin(:final privateKey) => Bip340Signer(privateKey),
    _ => throw UnsupportedError('only private keys sign in tests'),
  };

  @override
  Future<bool> hasSignerApp() async => signerAppInstalled;

  @override
  Future<bool> opensNostrConnect() async => nostrConnectOpens;

  @override
  Future<SignerLogin> signerApp() async => _next();

  @override
  Future<SignerLogin> bunker(
    String url, {
    void Function(String url)? onApproval,
  }) async {
    bunkerUrls.add(url);
    return _next();
  }

  @override
  NostrConnect nostrConnect() {
    final (:privateKey, :publicKey) = Bip340.generateKeyPair();
    final invitation = NostrConnect(
      relays: [RelayUrl.parse('wss://relay.example')],
      privateKey: privateKey,
      publicKey: publicKey,
    );
    invitations.add(invitation);
    _accepted[invitation] = Completer();
    return invitation;
  }

  @override
  Future<SignerLogin> acceptedNostrConnect(
    NostrConnect invitation, {
    void Function(String url)? onApproval,
  }) => _accepted[invitation]!.future;

  SignerLogin _next() => switch (next) {
    final Exception error => throw error,
    final SignerLogin login => login,
    _ => throw StateError('no login prepared'),
  };
}

/// Reads direct messages as [answer] says, and records what it was given.
class FakeOpener implements MessageOpener {
  Payload? Function(Payload payload) answer = (payload) => payload;
  final opened = <String>[];
  final events = <Map<String, Object?>?>[];

  @override
  Future<Payload?> open(Payload payload, {Map<String, Object?>? event}) async {
    opened.add(payload.id ?? '');
    events.add(event);
    return answer(payload);
  }
}

Future<void> _signed(SlowSigner? signer, SignerWait? wait) async {
  if (signer == null) return;
  wait?.follow(signer);
  try {
    await patiently(
      signer.sign(
        Nip01Event(pubkey: signer.publicKey, kind: 5, tags: [], content: ''),
      ),
      wait: wait,
      limit: const Duration(seconds: 10),
    );
  } on Exception {
    throw const PublishException(PublishFailure.signer);
  }
}

/// The lists of each key that lack the server, none unless a test sets them.
class FakeRelayLists implements RelayLists {
  final drafts = <String, List<ListDraft>>{};
  final published = <ListDraft>[];

  /// Thrown by the next publications, while set.
  PublishException? failure;

  /// Asked before each publication, while set.
  SlowSigner? signer;

  @override
  Future<List<ListDraft>> missing(Uri origin, String pubkey) async =>
      drafts[pubkey] ?? const [];

  @override
  Future<Nip01Event> publish(
    Uri origin,
    KeyLogin login,
    ListDraft draft, {
    List<RelayUrl> writeRelays = const [],
    SignerWait? wait,
  }) async {
    await _signed(signer, wait);
    if (failure case final failure?) throw failure;
    published.add(draft);
    return draft.list;
  }
}

class FakeModeration implements Moderation {
  final deleted = <Payload>[];
  final removed = <Payload>[];
  final restored = <Payload>[];
  final reported = <Payload>[];

  /// Thrown by the next actions, while set.
  Exception? failure;

  /// Asked before each deletion and report, while set.
  SlowSigner? signer;

  @override
  Future<void> delete(Payload payload, {SignerWait? wait}) async {
    await _signed(signer, wait);
    if (failure case final failure?) throw failure;
    deleted.add(payload);
  }

  @override
  Future<void> remove(Payload payload) async {
    if (failure case final failure?) throw failure;
    removed.add(payload);
  }

  @override
  Future<void> restore(Payload payload) async {
    if (failure case final failure?) throw failure;
    restored.add(payload);
  }

  @override
  Future<void> reportSpam(Payload payload, {SignerWait? wait}) async {
    await _signed(signer, wait);
    if (failure case final failure?) throw failure;
    reported.add(payload);
  }
}

class FakeNotifier implements Notifier {
  final shown = <ShownNotification>[];
  int permissionRequests = 0;

  @override
  Future<void> requestPermission() async => permissionRequests++;

  @override
  Future<void> show(ShownNotification notification) async {
    shown.add(notification);
    screen.add(notification.id);
  }

  /// The ids still on the screen: the user has not dismissed them.
  final screen = <int>{};

  @override
  Future<Set<int>> onScreen() async => {...screen};

  int clears = 0;

  @override
  Future<void> clear() async {
    clears++;
    screen.clear();
  }

  final cancelled = <int>[];

  @override
  Future<void> cancel(Set<int> ids) async {
    cancelled.addAll(ids);
    screen.removeAll(ids);
  }

  int relabels = 0;

  @override
  Future<void> relabel() async => relabels++;
}

class MemoryHistoryCache implements HistoryCache {
  List<HistoryItem> items = [];

  @override
  Future<List<HistoryItem>> load() async => items;

  @override
  Future<void> save(List<HistoryItem> items) async => this.items = items;

  @override
  Future<void> clear() async => items = [];
}

class FakeDistributor implements Distributor {
  /// Package names, as [installed] returns them.
  List<String> packages = [];

  /// What [choose] answers.
  bool available = false;

  /// What [current] answers.
  String? inUse;
  int registrations = 0;
  int unregistrations = 0;

  late void Function(String endpoint) endpoint;
  late void Function(Uint8List message) message;
  late void Function(DistributorFailure failure) lost;

  @override
  Future<void> listen({
    required void Function(String endpoint) onEndpoint,
    required void Function(Uint8List message) onMessage,
    required void Function(DistributorFailure failure) onLost,
  }) async {
    endpoint = onEndpoint;
    message = onMessage;
    lost = onLost;
  }

  @override
  Future<List<String>> installed() async => packages;

  @override
  Future<String?> current() async => inUse;

  @override
  Future<bool> choose() async => available;

  @override
  Future<void> register() async => registrations++;

  @override
  Future<void> unregister() async => unregistrations++;
}

class FakeBackground implements AndroidBackground {
  bool running = false;
  int starts = 0;
  bool optimized = true;
  int allowRequests = 0;

  @override
  Future<void> startConnection() async {
    starts++;
    running = true;
  }

  @override
  Future<void> stopConnection() async => running = false;

  @override
  Future<bool> batteryOptimized() async => optimized;

  @override
  Future<void> allowInBackground() async => allowRequests++;

  /// The names [appName] knows, by package.
  final appNames = <String, String>{};

  @override
  Future<String?> appName(String package) async => appNames[package];
}

class FakeNostrApp implements NostrApp {
  FakeNostrApp([this.installed]);

  /// The name of the app that claims `nostr:` links.
  String? installed;
  int opened = 0;

  @override
  Future<String?> name() async => installed;

  @override
  Future<bool> open() async {
    if (installed == null) return false;
    opened++;
    return true;
  }
}

/// Records what the app asks the system to open. Links in [refused] find no
/// app.
class FakeLauncher {
  final launched = <Uri>[];
  final refused = <String>{};

  Future<bool> call(Uri uri) async {
    if (refused.contains(uri.scheme) || refused.contains(uri.host)) {
      return false;
    }
    launched.add(uri);
    return true;
  }
}

const testClients = [
  KnownClient(
    id: 'njump',
    name: 'njump',
    links: {
      'web': ClientLinks(
        event: 'https://njump.me/{nevent}',
        article: 'https://njump.me/{naddr}',
      ),
    },
  ),
  KnownClient(
    id: 'web',
    name: 'Web client',
    links: {
      'web': ClientLinks(
        event: 'https://web.example/e/{note}',
        article: 'https://web.example/a/{naddr}',
        live: 'https://web.example/l/{naddr}',
        messages: 'https://web.example/messages',
        home: 'https://web.example/',
      ),
    },
  ),
  KnownClient(
    id: 'native',
    name: 'Native client',
    links: {
      'macos': ClientLinks(event: 'native:nostr:{nevent}', home: 'native:'),
      'web': ClientLinks(
        event: 'https://native.example/{hex}',
        home: 'https://native.example/',
      ),
    },
  ),
  KnownClient(
    id: 'phone',
    name: 'Phone only',
    links: {'android': ClientLinks(event: 'phone:{nevent}')},
  ),
];

/// The whole app on a fake server, with a stream of incoming links. The
/// channel is not started: it has tests of its own.
class AppHarness {
  AppHarness({this.background, this.distributor});

  /// Set for Android.
  final FakeBackground? background;
  final FakeDistributor? distributor;

  final server = FakeServer();
  final secrets = MemoryStore();
  final data = MemoryStore();
  final profiles = FakeProfiles();
  final links = StreamController<Uri>();

  /// The text the app finds in the clipboard.
  String? clipboard;

  late final store = DeviceStore(secrets: secrets, data: data);
  late final device = DeviceService(
    store,
    client: server.client,
    device: const ThisDevice(platform: DevicePlatform.macos, name: 'Mac'),
  );
  late final accounts = AccountsController(
    device: device,
    store: store,
    profileSource: profiles.at,
    signers: signers,
  );

  /// Logins without relays or a signer app.
  final signers = FakeSigners();

  final notifier = FakeNotifier();
  late final delivery = DeliveryController(
    accounts: accounts,
    device: device,
    notifier: notifier,
    l10n: language.texts,
  );
  late final channels = ChannelController(
    accounts: accounts,
    device: device,
    onMessage: delivery.received,
    background: background,
    distributor: distributor,
  );

  final nostrApp = FakeNostrApp();
  final launcher = FakeLauncher();
  late final opener = EventOpener(
    store: store,
    clients: testClients,
    platform: background == null
        ? DevicePlatform.macos
        : DevicePlatform.android,
    nostrApp: nostrApp,
    launch: launcher.call,
  );

  late final pictures = PicturesSetting(device);
  late final language = LanguageSetting(device);

  late final joining = JoiningController(accounts: accounts, device: device);
  late final admin = AdminController(
    accounts: accounts,
    device: device,
    joining: joining,
  );
  final relayLists = FakeRelayLists();
  late final lists = RelayListsController(
    accounts: accounts,
    device: device,
    joining: joining,
    lists: relayLists,
  );
  late final adminTaps = AdminTaps(device);

  final cache = MemoryHistoryCache();
  final moderation = FakeModeration();
  late final history = HistoryController(
    accounts: accounts,
    device: device,
    cache: cache,
  );
  late final seen = SeenMark(device);

  Future<void> start(WidgetTester tester, {LoginItem? loginItem}) async {
    if (!server.handles('GET /api/device/notifications')) {
      server.on(
        'GET /api/device/notifications',
        (_) => json({'notifications': []}),
      );
    }
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' && clipboard != null
          ? {'text': clipboard}
          : null,
    );
    await history.start();
    await seen.load();
    await accounts.load();
    await opener.load();
    await pictures.load();
    await language.load();
    final loginItemSetting = loginItem == null
        ? null
        : LoginItemSetting(loginItem);
    await loginItemSetting?.load();
    await tester.pumpWidget(
      CladoniaApp(
        accounts: accounts,
        delivery: delivery,
        channels: channels,
        history: history,
        seen: seen,
        joining: joining,
        admin: admin,
        lists: lists,
        adminTaps: adminTaps,
        opener: opener,
        moderation: moderation,
        pictures: pictures,
        language: language,
        loginItem: loginItemSetting,
        links: links.stream,
      ),
    );
    await tester.pumpAndSettle();
  }
}
