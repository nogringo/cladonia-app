import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../device/device_store.dart';
import '../profiles/profile.dart';
import '../protocol/models.dart';
import '../protocol/payload.dart';
import 'clients.dart';
import 'event_ref.dart';

/// Where this device opens notifications (app.md, section 4.3).
sealed class OpenChoice {
  const OpenChoice();

  static OpenChoice? fromJson(Map<String, Object?> json) => switch (json) {
    {'kind': 'system'} => const SystemChoice(),
    {'kind': 'client', 'id': String id} => ClientChoice(id),
    {'kind': 'custom', 'event': String event} => CustomChoice(
      event: event,
      article: json['article'] as String?,
      messages: json['messages'] as String?,
    ),
    _ => null,
  };

  Map<String, Object?> toJson();
}

/// The app the system opens `nostr:` links with.
final class SystemChoice extends OpenChoice {
  const SystemChoice();

  @override
  Map<String, Object?> toJson() => {'kind': 'system'};

  @override
  bool operator ==(Object other) => other is SystemChoice;

  @override
  int get hashCode => (SystemChoice).hashCode;
}

final class ClientChoice extends OpenChoice {
  const ClientChoice(this.id);

  final String id;

  @override
  Map<String, Object?> toJson() => {'kind': 'client', 'id': id};

  @override
  bool operator ==(Object other) => other is ClientChoice && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// Link formats the user typed.
final class CustomChoice extends OpenChoice {
  const CustomChoice({required this.event, this.article, this.messages});

  /// Holds one of [eventPlaceholders].
  final String event;

  /// Holds `{naddr}`.
  final String? article;
  final String? messages;

  @override
  Map<String, Object?> toJson() => {
    'kind': 'custom',
    'event': event,
    'article': ?article,
    'messages': ?messages,
  };

  @override
  bool operator ==(Object other) =>
      other is CustomChoice &&
      other.event == event &&
      other.article == article &&
      other.messages == messages;

  @override
  int get hashCode => Object.hash(event, article, messages);
}

/// The app the system opens `nostr:` links with.
abstract interface class NostrApp {
  /// Null when there is none, or when the system does not say.
  Future<String?> name();

  /// On Android without a default app, lets the user pick among those that
  /// open `nostr:` links. False when none does.
  Future<bool> open();
}

class PlatformNostrApp implements NostrApp {
  /// [channel] is `cladonia/desktop` on a Mac, `cladonia/background` on
  /// Android.
  PlatformNostrApp(String channel) : _channel = MethodChannel(channel);

  final MethodChannel _channel;

  @override
  Future<String?> name() => _channel.invokeMethod<String>('nostrApp');

  @override
  Future<bool> open() async =>
      await _channel.invokeMethod<bool>('openNostrApp') ?? false;
}

/// Apps that claim no link, opened by their id.
abstract interface class InstalledApps {
  /// Opens the first of [ids] that is installed: Android package names or
  /// macOS bundle ids. False when none is.
  Future<bool> open(List<String> ids);
}

class PlatformApps implements InstalledApps {
  /// [channel] is `cladonia/desktop` on a Mac, `cladonia/background` on
  /// Android.
  PlatformApps(String channel) : _channel = MethodChannel(channel);

  final MethodChannel _channel;

  @override
  Future<bool> open(List<String> ids) async =>
      await _channel.invokeMethod<bool>('openApp', ids) ?? false;
}

typedef Launch = Future<bool> Function(Uri uri);

Future<bool> _launchExternally(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on PlatformException {
    // No app claims the scheme.
    return false;
  }
}

/// Opens an event, or a client's private messages, where this device chose.
/// The choice stays on the device: other devices of a key have other clients.
class EventOpener extends ChangeNotifier {
  EventOpener({
    required this._store,
    required this.clients,
    required this.platform,
    this.nostrApp,
    this.apps,
    this.site,
    this._launch = _launchExternally,
  });

  static const viewerId = 'njump';

  /// Plays a live whatever the service that streams it.
  static const liveViewer = 'https://zap.stream/$addressPlaceholder';

  /// Nmail, the Nostr Mail client, in its Zapstore, FOSS and standard builds.
  /// AndroidManifest.xml's `<queries>` lists them too.
  static const mailApps = [
    'app.nostrmail.client',
    'org.nostrmail.app.foss',
    'org.nostrmail.app',
  ];
  static final mailWeb = Uri.parse('https://app.nostrmail.org');

  final DeviceStore _store;
  final Launch _launch;

  /// Those of `assets/clients.json` that have links on [platform].
  final List<KnownClient> clients;
  final DevicePlatform platform;
  final NostrApp? nostrApp;
  final InstalledApps? apps;

  /// The website of the server this device is paired with, if it is.
  final Uri? Function()? site;

  OpenChoice? _stored;
  String? _systemApp;

  /// Android leaves the choice to the system, which remembers it.
  bool get choosable => platform != DevicePlatform.android;

  /// The name of the app the system opens `nostr:` links with, on a computer.
  String? get systemApp => _systemApp;

  /// The system's app when there is one, then the web viewer.
  OpenChoice get choice {
    if (!choosable) return const SystemChoice();
    return switch (_stored) {
      final ClientChoice stored when _client(stored.id) == null => _default,
      final stored? => stored,
      null => _default,
    };
  }

  OpenChoice get _default =>
      _systemApp == null ? const ClientChoice(viewerId) : const SystemChoice();

  Future<void> load() async {
    _stored = switch (await _store.openChoice()) {
      final json? => OpenChoice.fromJson(json),
      null => null,
    };
    await refreshSystemApp();
  }

  /// Also when the app comes back to the front, since an app installed
  /// meanwhile may claim `nostr:` links.
  Future<void> refreshSystemApp() async {
    if (!choosable) return;
    final name = await nostrApp?.name();
    if (name == _systemApp) return;
    _systemApp = name;
    notifyListeners();
  }

  Future<void> choose(OpenChoice choice) async {
    _stored = choice;
    notifyListeners();
    await _store.saveOpenChoice(choice.toJson());
  }

  /// A tap on a notification. False when nothing opened, so that the app
  /// shows itself instead.
  Future<bool> open(Payload payload) => switch (payload.type) {
    PayloadType.dm || PayloadType.dmReaction => openMessages(),
    PayloadType.mail => openMail(),
    PayloadType.request => openAdmin(),
    PayloadType.vouch => openSponsorship(),
    _ => openEvent(payload.link),
  };

  /// The website's administration page, where an operator answers access
  /// requests.
  Future<bool> openAdmin() => _openSite('/account/admin');

  /// The website's sponsorship page, where a member sponsors a key it follows.
  Future<bool> openSponsorship() => _openSite('/account/sponsorship');

  Future<bool> _openSite(String path) async {
    final site = this.site?.call();
    return site != null && await _launch(site.replace(path: path));
  }

  /// A key's profile, in the app that claims `nostr:` links when it is the
  /// choice, and on the web viewer otherwise: client formats name no profile.
  Future<bool> openProfile(String pubkey) async {
    final npub = npubOf(pubkey);
    if (choice is SystemChoice && await _open('nostr:$npub')) return true;
    return _open('https://njump.me/$npub');
  }

  /// Nmail when it is installed, its web app otherwise. Nostr clients do not
  /// read mail.
  Future<bool> openMail() async =>
      await apps?.open(mailApps) == true || await _launch(mailWeb);

  /// Whether [openMessages] has somewhere to go, as far as the app knows.
  bool get opensMessages => switch (choice) {
    SystemChoice() => !choosable || _systemApp != null,
    ClientChoice(:final id) =>
      _client(id)
              ?.on(platform)
              .any((links) => links.messages != null || links.home != null) ??
          false,
    CustomChoice(:final messages) => messages != null,
  };

  /// [link] is a `nostr:` note or nevent, or the naddr of an article or a live.
  /// Falls back to the web viewer.
  Future<bool> openEvent(String? link) async {
    if (link == null) return false;
    if (AddressRef.parse(link) case final address?) {
      return address.isLive ? _openLive(address) : _openArticle(address);
    }
    final event = EventRef.parse(link);
    if (event == null) return false;
    final opened = switch (choice) {
      SystemChoice() => await _open(event.uri),
      ClientChoice(:final id) => await _openFirst([
        for (final links in _client(id)?.on(platform) ?? <ClientLinks>[])
          event.fill(links.event),
      ]),
      CustomChoice(event: final format) => await _open(event.fill(format)),
    };
    if (opened) return true;
    return _openFirst([
      for (final links in _client(viewerId)?.on(platform) ?? <ClientLinks>[])
        event.fill(links.event),
    ]);
  }

  /// In the chosen client when it shows articles, on the web viewer otherwise.
  Future<bool> _openArticle(AddressRef article) async {
    List<String> linksOf(String id) => [
      for (final links in _client(id)?.on(platform) ?? <ClientLinks>[])
        if (links.article case final format?) article.fill(format),
    ];
    final opened = switch (choice) {
      SystemChoice() => await _open(article.uri),
      ClientChoice(:final id) => await _openFirst(linksOf(id)),
      CustomChoice(article: final format) =>
        format != null && await _open(article.fill(format)),
    };
    return opened || await _openFirst(linksOf(viewerId));
  }

  /// In the chosen client when it plays lives, on zap.stream otherwise.
  Future<bool> _openLive(AddressRef live) async {
    final opened = switch (choice) {
      SystemChoice() => await _open(live.uri),
      ClientChoice(:final id) => await _openFirst([
        for (final links in _client(id)?.on(platform) ?? <ClientLinks>[])
          if (links.live case final format?) live.fill(format),
      ]),
      CustomChoice() => false,
    };
    return opened || await _open(live.fill(liveViewer));
  }

  /// The client's messages screen when its links have one, or the client
  /// itself: no link names a conversation, and a gift wrap's id means
  /// nothing to another client.
  Future<bool> openMessages() async => switch (choice) {
    SystemChoice() => await nostrApp?.open() ?? false,
    ClientChoice(:final id) => await _openFirst([
      for (final links in _client(id)?.on(platform) ?? <ClientLinks>[])
        ?links.messages,
      for (final links in _client(id)?.on(platform) ?? <ClientLinks>[])
        ?links.home,
    ]),
    CustomChoice(:final messages) => messages != null && await _open(messages),
  };

  KnownClient? _client(String id) =>
      clients.where((client) => client.id == id).firstOrNull;

  Future<bool> _openFirst(List<String> links) async {
    for (final link in links) {
      if (await _open(link)) return true;
    }
    return false;
  }

  Future<bool> _open(String link) async {
    final uri = Uri.tryParse(link);
    if (uri == null || !uri.hasScheme) return false;
    return _launch(uri);
  }
}

/// The clients with links on [platform], the web viewer first.
List<KnownClient> clientsOn(
  List<KnownClient> clients,
  DevicePlatform platform,
) => [
  ...clients.where((client) => client.id == EventOpener.viewerId),
  ...clients.where(
    (client) =>
        client.id != EventOpener.viewerId && client.on(platform).isNotEmpty,
  ),
];

/// The clients of `assets/clients.json`.
Future<List<KnownClient>> loadClients(AssetBundle bundle) async =>
    parseClients(await bundle.loadString('assets/clients.json'));
