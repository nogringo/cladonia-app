// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Cladonia';

  @override
  String get noAccountTitle => 'No account yet';

  @override
  String get noAccountBody =>
      'On cladonia.net, open Devices in your account and show a pairing code. Scan it with this app, or open its link on this device.';

  @override
  String get scanCode => 'Scan a pairing code';

  @override
  String get pasteLink => 'Paste a pairing link';

  @override
  String get addAccount => 'Add an account';

  @override
  String get accountsTitle => 'Accounts';

  @override
  String get pairingLinkLabel => 'Pairing link';

  @override
  String get notAPairingLink => 'This is not a Cladonia pairing link.';

  @override
  String pairBody(String host) {
    return 'Connect this device to a key on $host?';
  }

  @override
  String pairOtherServer(String host) {
    return 'This link names another server than cladonia.net. Connect only if you trust $host.';
  }

  @override
  String get connect => 'Connect';

  @override
  String get connecting => 'Connecting...';

  @override
  String get cancel => 'Cancel';

  @override
  String get pairErrorExpired =>
      'This code expired or was already used. Show a new one on the website.';

  @override
  String get pairErrorNoAccount => 'This key has no open account on Cladonia.';

  @override
  String get pairErrorTooManyKeys =>
      'This device already has 10 accounts. Remove one first.';

  @override
  String get pairErrorTooManyDevices =>
      'This key already has 10 devices. Remove one on the website first.';

  @override
  String pairErrorOtherServer(String host) {
    return 'This device is connected to $host. Remove its accounts before connecting to another server.';
  }

  @override
  String get pairErrorNetwork =>
      'The server could not be reached. Check the connection and try again.';

  @override
  String pairErrorRefused(String reason) {
    return 'The server refused this device: $reason';
  }

  @override
  String accountMenu(String name) {
    return 'Options for $name';
  }

  @override
  String get removeAccount => 'Remove from this device';

  @override
  String removeAccountQuestion(String name) {
    return 'Remove $name from this device? Its notifications stop here, and its other devices keep theirs.';
  }

  @override
  String get remove => 'Remove';

  @override
  String get removeError =>
      'This account could not be removed. Try again later.';

  @override
  String get scannerTitle => 'Scan a pairing code';

  @override
  String get scannerHint => 'Point the camera at the code cladonia.net shows.';

  @override
  String get close => 'Close';

  @override
  String get turnOnLight => 'Turn on the flashlight';

  @override
  String get turnOffLight => 'Turn off the flashlight';

  @override
  String get cameraNeeded =>
      'Allow Cladonia to use the camera to scan the pairing code. You can also close this screen and paste the link instead.';

  @override
  String get allowCamera => 'Allow camera';

  @override
  String get openSettings => 'Open settings';

  @override
  String get noCamera =>
      'No camera is available. Close this screen and paste the link instead.';

  @override
  String get someone => 'Someone';

  @override
  String notifyReply(String name) {
    return '$name replied';
  }

  @override
  String notifyMention(String name) {
    return '$name mentioned you';
  }

  @override
  String notifyReaction(String name) {
    return '$name reacted';
  }

  @override
  String notifyRepost(String name) {
    return '$name reposted your note';
  }

  @override
  String notifyZap(String name, int sats) {
    final intl.NumberFormat satsNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String satsString = satsNumberFormat.format(sats);

    return '$name zapped $satsString sats';
  }

  @override
  String notifyZapNoAmount(String name) {
    return '$name zapped you';
  }

  @override
  String get notifyDm => 'New private message';

  @override
  String notifyDmFrom(String name) {
    return 'Private message from $name';
  }

  @override
  String notifySummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new notifications',
      one: '1 new notification',
    );
    return '$_temp0';
  }

  @override
  String get notifyTestTitle => 'Test notification';

  @override
  String get notifyTestBody => 'Notifications reach this device.';

  @override
  String get notifyUnknown => 'New notification';

  @override
  String get notificationChannel => 'Nostr notifications';

  @override
  String get sendTest => 'Send a test notification';

  @override
  String get testTooSoon => 'One test per minute. Try again shortly.';

  @override
  String get testFailed =>
      'The test could not be requested. Check the connection.';

  @override
  String get connectionChannel => 'Connection to Cladonia';

  @override
  String get connectionNoticeTitle => 'Waiting for notifications';

  @override
  String get connectionNoticeText =>
      'No UnifiedPush distributor is installed, so Cladonia stays connected.';

  @override
  String get backgroundWarningTitle => 'Notifications may stop';

  @override
  String get backgroundWarningBody =>
      'Without a UnifiedPush distributor, Cladonia keeps its own connection, which Android\'s battery optimization can cut.';

  @override
  String get allowInBackground => 'Allow in background';

  @override
  String get historyEmptyTitle => 'Nothing in the last 7 days';

  @override
  String get historyEmptyBody =>
      'What reaches your accounts on Cladonia shows here.';

  @override
  String get historyFailed =>
      'The notifications could not be loaded. Check the connection.';

  @override
  String get retry => 'Try again';

  @override
  String get showOlder => 'Show older notifications';
}
