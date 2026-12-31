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
      'Log in with your Nostr key to receive its notifications on this device. You can also pair it from Devices on cladonia.net.';

  @override
  String get scanCode => 'Scan a pairing code';

  @override
  String get pasteLink => 'Paste a pairing link';

  @override
  String get addAccount => 'Add an account';

  @override
  String get logIn => 'Log in';

  @override
  String get loggingIn => 'Logging in...';

  @override
  String get loginSignerApp => 'Signer app';

  @override
  String get loginSignerAppHelp => 'Amber or another NIP-55 app';

  @override
  String get loginRemote => 'Remote signer';

  @override
  String get loginRemoteHelp => 'NIP-46, with a code or a bunker address';

  @override
  String get loginKey => 'Private key';

  @override
  String get loginKeyLabel => 'nsec or ncryptsec';

  @override
  String get pairFromWebsite => 'Or pair from cladonia.net';

  @override
  String get loginPasswordLabel => 'Password of the ncryptsec';

  @override
  String get loginKeyNote =>
      'The key stays on this device, in its secure storage.';

  @override
  String get loginBadKey => 'This is not an nsec or an ncryptsec key.';

  @override
  String get loginWrongPassword => 'Wrong password for this ncryptsec.';

  @override
  String get loginScanHelp =>
      'Scan this code with a NIP-46 signer such as Amber, or paste the link into it.';

  @override
  String get loginCopyLink => 'Copy the link';

  @override
  String get loginLinkCopied => 'Link copied';

  @override
  String get loginOpenSigner => 'Open in a signer app';

  @override
  String get loginWaitingSigner => 'Waiting for your signer...';

  @override
  String get loginCodeExpired => 'No signer answered this code.';

  @override
  String get loginNewCode => 'Show a new code';

  @override
  String get loginHaveBunker => 'I have a bunker address';

  @override
  String get loginBunkerLabel => 'bunker:// address';

  @override
  String get loginNotBunker => 'This is not a bunker:// address.';

  @override
  String get loginApproval => 'Your signer asks you to approve this login.';

  @override
  String get loginApprovalLink => 'Open the approval page';

  @override
  String get loginSignerRefused => 'Your signer refused the login.';

  @override
  String loginSignerRefusedBecause(String reason) {
    return 'Your signer refused the login: $reason';
  }

  @override
  String loginSignerFailed(String reason) {
    return 'The signer did not sign the login: $reason';
  }

  @override
  String get loginReplayed => 'This login was already used. Log in again.';

  @override
  String get loginClock =>
      'The login is dated too far from now. Check the clock of your device and try again.';

  @override
  String get joinTitle => 'Join Cladonia';

  @override
  String get joinIntro =>
      'This key has no account on Cladonia yet. Accounts are free: a member can invite you, or you can ask for one.';

  @override
  String get joinInvitations => 'Invitations';

  @override
  String joinInvitedBy(String name) {
    return '$name invites you';
  }

  @override
  String get joinInvitationExplain =>
      'Accepting opens an account of your own, with its own space.';

  @override
  String get joinAccept => 'Accept';

  @override
  String get joinDecline => 'Decline';

  @override
  String get joinRequestTitle => 'Ask for access';

  @override
  String get joinRequestLede =>
      'Tell the operator in a few words who you are, or why you want an account. Requests are answered by hand.';

  @override
  String get joinRequestLabel => 'Your message';

  @override
  String get joinRequestSend => 'Send the request';

  @override
  String get joinRequestEmpty => 'Write a few words first.';

  @override
  String joinRequestPending(String date) {
    return 'Your request was sent on $date. It waits for an answer, and this device will be notified.';
  }

  @override
  String get joinRequestWithdraw => 'Withdraw the request';

  @override
  String joinRequestRefused(String date, String again) {
    return 'Your request of $date was refused. You can ask again from $again.';
  }

  @override
  String joinError(String reason) {
    return 'The server refused: $reason';
  }

  @override
  String get joinLoadFailed => 'The state of this key could not be loaded.';

  @override
  String joinCardTitle(String name) {
    return '$name is not on Cladonia yet';
  }

  @override
  String joinCardInvited(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count invitations are waiting for you.',
      one: 'An invitation is waiting for you.',
    );
    return '$_temp0';
  }

  @override
  String get joinCardPending => 'Your request is waiting for an answer.';

  @override
  String get joinCardRefused => 'Your request was refused.';

  @override
  String get joinCardNone =>
      'Ask for an account, or wait for a member\'s invitation.';

  @override
  String get joinCardAction => 'Join';

  @override
  String get joinCardRequest => 'Ask for an account';

  @override
  String get accountNotMember => 'Not on Cladonia yet';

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
  String removeUnreachable(String host, String name) {
    return '$host cannot be reached. Remove $name from this device anyway? The server forgets a device it has not heard from for 30 days.';
  }

  @override
  String get removeAnyway => 'Remove anyway';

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
  String notifyArticle(String name) {
    return '$name published an article';
  }

  @override
  String notifyLive(String name) {
    return '$name went live';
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
  String notifyInvitation(String name) {
    return '$name invites you to Cladonia';
  }

  @override
  String get notifyInvitationBody => 'Open the app to accept it.';

  @override
  String get notifyWelcome => 'Welcome to Cladonia';

  @override
  String get notifyWelcomeBody =>
      'Your account is open. This key\'s notifications now arrive here.';

  @override
  String get notifyRefusal => 'Your request for an account was refused';

  @override
  String get notifyRefusalBody => 'Open the app to see when you can ask again.';

  @override
  String notifyRequest(String name) {
    return '$name asks for an account';
  }

  @override
  String get notifyVouchBody =>
      'You follow this person: you can sponsor them with one of your invitations.';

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

  @override
  String get openNotificationAction => 'Open';

  @override
  String get muteAccountAction => 'Mute account';

  @override
  String get muteThreadAction => 'Mute thread';

  @override
  String muteAccountFailed(String name) {
    return 'Could not mute $name';
  }

  @override
  String get muteThreadFailed => 'Could not mute this thread';

  @override
  String get muteErrorNetwork => 'The server could not be reached. Try again.';

  @override
  String get muteErrorTooMany =>
      'This account already mutes 1,000 accounts and threads. Unmute some in its settings.';

  @override
  String muteAccountMenu(String name) {
    return 'Mute $name';
  }

  @override
  String get muteThreadMenu => 'Mute this thread';

  @override
  String mutedAccount(String name) {
    return 'Notifications from $name are muted';
  }

  @override
  String get mutedThread => 'Notifications from this thread are muted';

  @override
  String get undo => 'Undo';

  @override
  String get movedToTrash => 'Moved to your trash on Cladonia';

  @override
  String get restoreFailed =>
      'Could not bring it back. Try again from your trash on the Cladonia website.';

  @override
  String get restoreErrorFull =>
      'Could not bring it back: your inbox on Cladonia is full.';

  @override
  String get deleteMessageAction => 'Delete';

  @override
  String get deleteMessageMenu => 'Delete this message';

  @override
  String get deleteMessageTitle => 'Delete this message?';

  @override
  String get deleteMessageBody =>
      'It goes to your trash on Cladonia, where you can restore it for a while, and leaves your other private message relays for good, so your Nostr apps stop showing it.';

  @override
  String get deleteMessageConfirm => 'Delete';

  @override
  String get deleteMessageFailed => 'Could not delete the message';

  @override
  String get deleteErrorSigner => 'Your signer did not sign the deletion.';

  @override
  String get signerWaiting =>
      'Waiting for your signer. Approve the request there.';

  @override
  String get removeAction => 'Remove';

  @override
  String get reportSpamAction => 'Report spam';

  @override
  String get removeMenu => 'Remove from inbox';

  @override
  String get reportSpamMenu => 'Report as spam';

  @override
  String get reportSpamTitle => 'Report as spam?';

  @override
  String reportSpamBody(String name) {
    return 'It leaves your inbox on Cladonia, notifications from $name are muted, and a public report goes to Cladonia\'s moderators and to your relays.';
  }

  @override
  String get reportSpamConfirm => 'Report';

  @override
  String get removeFailed => 'Could not remove it from your inbox';

  @override
  String get reportSpamFailed => 'Could not report the spam';

  @override
  String get inboxErrorNoLogin =>
      'Log in with this account in Cladonia to report what it receives.';

  @override
  String get inboxErrorSigner => 'Your signer did not sign the request.';

  @override
  String get unmute => 'Unmute';

  @override
  String get unmuteFailed => 'Could not unmute. Check the connection.';

  @override
  String get settingsShared =>
      'These settings apply to every device of this account.';

  @override
  String get settingsLoadFailed =>
      'The settings could not be loaded. Check the connection.';

  @override
  String get settingsSaveFailed =>
      'The change could not be saved. Check the connection.';

  @override
  String get settingsTypes => 'What notifies you';

  @override
  String get typeReplies => 'Replies';

  @override
  String get typeMentions => 'Mentions';

  @override
  String get typeZaps => 'Zaps';

  @override
  String get typeDirectMessages => 'Private messages';

  @override
  String get typeReactions => 'Reactions';

  @override
  String get typeReposts => 'Reposts';

  @override
  String get typeArticles => 'Articles from accounts you follow';

  @override
  String get typeLives => 'Lives from accounts you follow';

  @override
  String get sendersTitle => 'Who can notify you';

  @override
  String get sendersEveryone => 'Everyone';

  @override
  String get sendersTrusted => 'People you follow and the people they follow';

  @override
  String get sendersFollows => 'People you follow';

  @override
  String get sendersNote =>
      'A device where this account is logged in also sorts its private messages, since only that device can see who sent them. Elsewhere, and for emails, everyone gets through.';

  @override
  String get crowdedTitle => 'Crowded threads';

  @override
  String crowdedLimit(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Up to $countString tagged accounts',
      one: 'Up to 1 tagged account',
    );
    return '$_temp0';
  }

  @override
  String get crowdedLimitNote =>
      'Beyond that, an event notifies you only when it replies to you.';

  @override
  String get crowdedField => 'Tagged accounts, at most';

  @override
  String get crowdedRange => 'From 1 to 10,000';

  @override
  String get save => 'Save';

  @override
  String get mutesTitle => 'Muted in Cladonia';

  @override
  String get mutesEmpty =>
      'Nothing muted yet. Each notification offers to mute its sender or its thread.';

  @override
  String get mutedThreadTitle => 'Thread';

  @override
  String get mutesPublicList =>
      'The public mute list of this account applies too. Change it in your Nostr client.';

  @override
  String get deliveryTitle => 'Delivery';

  @override
  String get lastNotification => 'Last notification received';

  @override
  String get lastNotificationNone => 'None yet';

  @override
  String get channelTitle => 'Channel';

  @override
  String get channelUnifiedPush => 'UnifiedPush';

  @override
  String channelUnifiedPushThrough(String name) {
    return 'UnifiedPush, through $name';
  }

  @override
  String get channelConnectionBackground =>
      'Its own connection to Cladonia, kept by a background service';

  @override
  String get channelConnectionWhileOpen =>
      'Its own connection to Cladonia, while the app runs';

  @override
  String get channelNone => 'Not chosen yet';

  @override
  String get connectionConnected => 'Connected';

  @override
  String get connectionConnecting => 'Connecting...';

  @override
  String get connectionWaiting => 'Reconnecting shortly';

  @override
  String get connectionStopped => 'Not connected';

  @override
  String get distributorGeneric => 'The distributor';

  @override
  String distributorFailedUnregistered(String name) {
    return '$name dropped Cladonia\'s registration.';
  }

  @override
  String distributorFailedNetwork(String name) {
    return '$name could not register Cladonia: it had no network.';
  }

  @override
  String distributorFailedAction(String name) {
    return '$name needs something from you before it can deliver. Open it and check that it is set up.';
  }

  @override
  String distributorFailedVapid(String name) {
    return '$name asks for a VAPID key, which Cladonia does not send. Another distributor can take its place.';
  }

  @override
  String distributorFailedInternal(String name) {
    return '$name could not register Cladonia.';
  }

  @override
  String distributorFailedNoEndpoint(String name) {
    return '$name did not answer. Open it and check that it runs.';
  }

  @override
  String distributorFailedEndpoint(String name) {
    return '$name gave an address Cladonia cannot post to: it must be a public HTTPS address.';
  }

  @override
  String get distributorRetry =>
      'Cladonia asks again each time you come back to it.';

  @override
  String get testHint =>
      'A test notification goes through the same channel as the others.';

  @override
  String get testSent => 'Asked. It should arrive within seconds.';

  @override
  String get testAccepted =>
      'Accepted by the push server. If nothing shows, open your distributor and check that it runs.';

  @override
  String testRefused(int status) {
    return 'Your distributor\'s push server refused it (error $status), so no notification gets through. Check the distributor\'s settings, or try another one.';
  }

  @override
  String testGivenUp(int status) {
    return 'Your distributor\'s push server did not take it after several tries (error $status). Try again later.';
  }

  @override
  String get testUnanswered =>
      'Your distributor\'s push server did not answer. Try again later.';

  @override
  String get testAddressLost =>
      'The push server no longer knows this device. Close Cladonia and open it again to get a new address.';

  @override
  String get noDistributorTitle => 'No UnifiedPush distributor';

  @override
  String get noDistributorBody =>
      'Cladonia keeps its own connection, with a permanent notification. A distributor such as ntfy delivers notifications for less battery.';

  @override
  String get findDistributor => 'Find a distributor';

  @override
  String get devicesTitle => 'Devices';

  @override
  String get thisDevice => 'This device';

  @override
  String deviceLastActive(String when) {
    return 'Last active: $when';
  }

  @override
  String removeDeviceQuestion(String name) {
    return 'Remove $name from this account? It stops receiving its notifications.';
  }

  @override
  String get removeDeviceError =>
      'The device could not be removed. Try again later.';

  @override
  String get devicesNote => 'A device unseen for 30 days is removed.';

  @override
  String get menuOpen => 'Open Cladonia';

  @override
  String get menuQuit => 'Quit Cladonia';

  @override
  String get openAtLogin => 'Open at login';

  @override
  String get openAtLoginNote =>
      'Notifications arrive only while Cladonia runs. Closing its window keeps it in the menu bar.';

  @override
  String get openAtLoginNoteTray =>
      'Notifications arrive only while Cladonia runs. Closing its window keeps it in the system tray.';

  @override
  String unreadLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cladonia: $count unread notifications',
      one: 'Cladonia: 1 unread notification',
      zero: 'Cladonia',
    );
    return '$_temp0';
  }

  @override
  String get openInTitle => 'Open in';

  @override
  String get openInNote =>
      'Notifications open in the client you choose here. A private message opens the client\'s messages, or the client itself when they have no link.';

  @override
  String get openInSystemApp => 'Opens nostr: links on this device';

  @override
  String get openInApp => 'App';

  @override
  String openInAppOrWeb(String host) {
    return 'App, or $host';
  }

  @override
  String get openInCustom => 'Custom link';

  @override
  String get openInCustomNote => 'Your own link format';

  @override
  String get openInCustomEdit => 'Edit the custom link';

  @override
  String get openInCustomEvent => 'Link to an event';

  @override
  String openInCustomFormat(String nevent, String note, String hex) {
    return '$nevent, $note or $hex stands for the event.';
  }

  @override
  String get openInCustomArticle => 'Link to an article (optional)';

  @override
  String openInCustomArticleFormat(String naddr) {
    return '$naddr stands for the article.';
  }

  @override
  String get openInCustomMessages => 'Link to private messages (optional)';

  @override
  String get openInCustomNotLink => 'This is not a link.';

  @override
  String get openInFallback =>
      'An event the client cannot open opens on njump.me.';

  @override
  String notifyThread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notifications in a thread',
    );
    return '$_temp0';
  }

  @override
  String notifyLine(String title, String body) {
    return '$title: $body';
  }

  @override
  String notifyMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'And $count more',
    );
    return '$_temp0';
  }

  @override
  String notifyDmCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count new private messages',
    );
    return '$_temp0';
  }

  @override
  String notifyDmFromCount(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count private messages from $name',
    );
    return '$_temp0';
  }

  @override
  String notifyDmReaction(String name) {
    return '$name reacted to a private message';
  }

  @override
  String notifyDmReactionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count reactions to private messages',
    );
    return '$_temp0';
  }

  @override
  String notifyMailFrom(String name) {
    return 'Email from $name';
  }

  @override
  String notifyMailFromCount(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count emails from $name',
      one: '1 email from $name',
    );
    return '$_temp0';
  }

  @override
  String get settingsTitle => 'Settings';

  @override
  String get picturesTitle => 'Profile pictures';

  @override
  String get picturesNote =>
      'Off, the app loads none, so the sites that host them never see this device.';

  @override
  String get languageTitle => 'Language';

  @override
  String get languageSystem => 'System language';

  @override
  String get languageName => 'English';

  @override
  String get today => 'Today';

  @override
  String get yesterday => 'Yesterday';

  @override
  String get newNotification => 'New';

  @override
  String get allAccounts => 'All accounts';

  @override
  String namesTwo(String first, String second) {
    return '$first and $second';
  }

  @override
  String namesMore(String first, String second, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$first, $second and $count others',
      one: '$first, $second and 1 other',
    );
    return '$_temp0';
  }

  @override
  String notifyReactionMany(String names) {
    return '$names reacted';
  }

  @override
  String notifyRepostMany(String names) {
    return '$names reposted your note';
  }

  @override
  String notifyZapMany(String names, int sats) {
    final intl.NumberFormat satsNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String satsString = satsNumberFormat.format(sats);

    return '$names zapped $satsString sats';
  }

  @override
  String notifyZapNoAmountMany(String names) {
    return '$names zapped you';
  }

  @override
  String groupShow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Show all $count',
    );
    return '$_temp0';
  }

  @override
  String get groupHide => 'Collapse';

  @override
  String get adminTitle => 'Access requests';

  @override
  String get adminLede =>
      'Keys without an account that ask for one, oldest first. Accepting a request opens an account for its key, with the same plan as every account.';

  @override
  String get adminNone => 'No request is waiting for an answer.';

  @override
  String adminSent(String date) {
    return 'Sent on $date';
  }

  @override
  String get adminProfile => 'See the profile';

  @override
  String get adminAccept => 'Accept';

  @override
  String get adminWorking => 'One moment...';

  @override
  String get adminRefuse => 'Refuse';

  @override
  String get adminRefuseQuestion => 'Refuse this request?';

  @override
  String adminRefuseQuestionDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other:
          'Refuse this request? This key can send a new one after $days days.',
      one: 'Refuse this request? This key can send a new one after 1 day.',
    );
    return '$_temp0';
  }

  @override
  String get adminGone =>
      'This request no longer waits for an answer: it was withdrawn or answered elsewhere.';

  @override
  String get adminHistory => 'History';

  @override
  String adminAcceptedOn(String date) {
    return 'Accepted on $date';
  }

  @override
  String adminRefusedOn(String date) {
    return 'Refused on $date';
  }

  @override
  String adminWithdrawnOn(String date) {
    return 'Withdrawn by its key on $date';
  }

  @override
  String adminSupersededOn(String date) {
    return 'Closed on $date: the key got an account another way';
  }

  @override
  String get adminLoadFailed => 'The access requests could not be loaded.';

  @override
  String adminCardBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count requests wait for an answer.',
      one: 'A request waits for an answer.',
    );
    return '$_temp0';
  }

  @override
  String get adminCardAction => 'Answer';

  @override
  String adminWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count waiting',
      one: '1 waiting',
      zero: 'None waiting',
    );
    return '$_temp0';
  }

  @override
  String listsCardTitle(String name) {
    return 'Cladonia is missing from the relay lists of $name';
  }

  @override
  String get listsCardBody =>
      'Little of what is addressed to this key reaches Cladonia, so this app cannot notify you of it.';

  @override
  String get listsCardAction => 'Add Cladonia';

  @override
  String get listsDialogTitle => 'Add Cladonia to your relay lists';

  @override
  String get listsDialogBody =>
      'Your lists will name these relays. Your key signs them, then they are published on Cladonia, on the relays where lists are looked up, and on your write relays.';

  @override
  String get listsRelayList => 'Relay list (kind 10002)';

  @override
  String get listsDmList => 'Direct message relays (kind 10050)';

  @override
  String get listsMarkRead => 'read';

  @override
  String get listsMarkWrite => 'write';

  @override
  String get listsMarkBoth => 'read and write';

  @override
  String get listsAdded => 'added';

  @override
  String get listsNoneWarning =>
      'No list was found for your key. If it has one that could not be found, this one replaces it.';

  @override
  String get listsConfirm => 'Sign and publish';

  @override
  String get listsWorking => 'One moment...';

  @override
  String get listsFailedLogin =>
      'This key is no longer logged in on this device.';

  @override
  String get listsFailedSigner => 'Your signer refused or did not answer.';

  @override
  String get listsFailedRelay =>
      'No relay took the list. Check the connection and try again.';
}
