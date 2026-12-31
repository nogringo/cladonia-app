import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegates.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        ...GlobalMaterialLocalizations.delegates,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// Name of the app, in the window title, the task switcher and the home screen's app bar. Not translated.
  ///
  /// In en, this message translates to:
  /// **'Cladonia'**
  String get appTitle;

  /// Heading of the home screen while no Nostr key is paired with this device.
  ///
  /// In en, this message translates to:
  /// **'No account yet'**
  String get noAccountTitle;

  /// Explains how to add a first key. 'Devices' is the name of the page on cladonia.net, as the website shows it in this language.
  ///
  /// In en, this message translates to:
  /// **'Log in with your Nostr key to receive its notifications on this device. You can also pair it from Devices on cladonia.net.'**
  String get noAccountBody;

  /// Button that opens the camera to read the QR code the website shows (Android).
  ///
  /// In en, this message translates to:
  /// **'Scan a pairing code'**
  String get scanCode;

  /// Button that opens a field to paste the pairing link copied from the website.
  ///
  /// In en, this message translates to:
  /// **'Paste a pairing link'**
  String get pasteLink;

  /// Title of the pairing dialog, and label of the button that adds another key to this device.
  ///
  /// In en, this message translates to:
  /// **'Add an account'**
  String get addAccount;

  /// Button that opens the ways to log in with a Nostr key, on the home screen without an account, and that confirms a private key.
  ///
  /// In en, this message translates to:
  /// **'Log in'**
  String get logIn;

  /// Shown while the app opens a session with the key and pairs it.
  ///
  /// In en, this message translates to:
  /// **'Logging in...'**
  String get loggingIn;

  /// Way to log in through a NIP-55 signer app installed on the phone (Android).
  ///
  /// In en, this message translates to:
  /// **'Signer app'**
  String get loginSignerApp;

  /// Under the signer app choice.
  ///
  /// In en, this message translates to:
  /// **'Amber or another NIP-55 app'**
  String get loginSignerAppHelp;

  /// Way to log in through a NIP-46 remote signer, and title of its dialog.
  ///
  /// In en, this message translates to:
  /// **'Remote signer'**
  String get loginRemote;

  /// Under the remote signer choice.
  ///
  /// In en, this message translates to:
  /// **'NIP-46, with a code or a bunker address'**
  String get loginRemoteHelp;

  /// Way to log in by pasting an nsec or an ncryptsec, and title of its dialog.
  ///
  /// In en, this message translates to:
  /// **'Private key'**
  String get loginKey;

  /// Label of the private key field, and text under its choice.
  ///
  /// In en, this message translates to:
  /// **'nsec or ncryptsec'**
  String get loginKeyLabel;

  /// Heading of the choices that pair with a code shown on the website, below the ways to log in.
  ///
  /// In en, this message translates to:
  /// **'Or pair from cladonia.net'**
  String get pairFromWebsite;

  /// Label of the password field, shown once an ncryptsec is pasted.
  ///
  /// In en, this message translates to:
  /// **'Password of the ncryptsec'**
  String get loginPasswordLabel;

  /// Under the private key field.
  ///
  /// In en, this message translates to:
  /// **'The key stays on this device, in its secure storage.'**
  String get loginKeyNote;

  /// Error under the private key field.
  ///
  /// In en, this message translates to:
  /// **'This is not an nsec or an ncryptsec key.'**
  String get loginBadKey;

  /// Error under the password field.
  ///
  /// In en, this message translates to:
  /// **'Wrong password for this ncryptsec.'**
  String get loginWrongPassword;

  /// Under the nostrconnect QR code of the remote signer dialog.
  ///
  /// In en, this message translates to:
  /// **'Scan this code with a NIP-46 signer such as Amber, or paste the link into it.'**
  String get loginScanHelp;

  /// Button that copies the nostrconnect link.
  ///
  /// In en, this message translates to:
  /// **'Copy the link'**
  String get loginCopyLink;

  /// The copy button once the link is in the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get loginLinkCopied;

  /// Button that hands the nostrconnect link to a signer app on this device, such as Amber on Android or Peridot on desktop.
  ///
  /// In en, this message translates to:
  /// **'Open in a signer app'**
  String get loginOpenSigner;

  /// Shown while the nostrconnect code waits for a remote signer.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your signer...'**
  String get loginWaitingSigner;

  /// Shown when the nostrconnect code timed out.
  ///
  /// In en, this message translates to:
  /// **'No signer answered this code.'**
  String get loginCodeExpired;

  /// Button that replaces a nostrconnect code that timed out or was used.
  ///
  /// In en, this message translates to:
  /// **'Show a new code'**
  String get loginNewCode;

  /// Button below the nostrconnect code that shows the bunker field.
  ///
  /// In en, this message translates to:
  /// **'I have a bunker address'**
  String get loginHaveBunker;

  /// Label of the bunker field.
  ///
  /// In en, this message translates to:
  /// **'bunker:// address'**
  String get loginBunkerLabel;

  /// Error under the bunker field.
  ///
  /// In en, this message translates to:
  /// **'This is not a bunker:// address.'**
  String get loginNotBunker;

  /// Shown when the remote signer sends an approval page.
  ///
  /// In en, this message translates to:
  /// **'Your signer asks you to approve this login.'**
  String get loginApproval;

  /// Button that opens the remote signer's approval page.
  ///
  /// In en, this message translates to:
  /// **'Open the approval page'**
  String get loginApprovalLink;

  /// Error when the signer said no.
  ///
  /// In en, this message translates to:
  /// **'Your signer refused the login.'**
  String get loginSignerRefused;

  /// Error when the signer said no and gave its reason, in its own words, often English.
  ///
  /// In en, this message translates to:
  /// **'Your signer refused the login: {reason}'**
  String loginSignerRefusedBecause(String reason);

  /// Error when the signer gave no usable answer. The reason is in English.
  ///
  /// In en, this message translates to:
  /// **'The signer did not sign the login: {reason}'**
  String loginSignerFailed(String reason);

  /// Error when the server saw the login event before.
  ///
  /// In en, this message translates to:
  /// **'This login was already used. Log in again.'**
  String get loginReplayed;

  /// Error when the server refused the login's date.
  ///
  /// In en, this message translates to:
  /// **'The login is dated too far from now. Check the clock of your device and try again.'**
  String get loginClock;

  /// Title of the screen where a key without an account accepts an invitation or asks for one.
  ///
  /// In en, this message translates to:
  /// **'Join Cladonia'**
  String get joinTitle;

  /// Top of the joining screen.
  ///
  /// In en, this message translates to:
  /// **'This key has no account on Cladonia yet. Accounts are free: a member can invite you, or you can ask for one.'**
  String get joinIntro;

  /// Heading of the invitations the key received.
  ///
  /// In en, this message translates to:
  /// **'Invitations'**
  String get joinInvitations;

  /// One invitation, from the member named.
  ///
  /// In en, this message translates to:
  /// **'{name} invites you'**
  String joinInvitedBy(String name);

  /// Under the invitations, as on the website.
  ///
  /// In en, this message translates to:
  /// **'Accepting opens an account of your own, with its own space.'**
  String get joinInvitationExplain;

  /// Button that accepts an invitation.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get joinAccept;

  /// Button that declines an invitation.
  ///
  /// In en, this message translates to:
  /// **'Decline'**
  String get joinDecline;

  /// Heading of the access request, as on the website.
  ///
  /// In en, this message translates to:
  /// **'Ask for access'**
  String get joinRequestTitle;

  /// Above the request field, as on the website.
  ///
  /// In en, this message translates to:
  /// **'Tell the operator in a few words who you are, or why you want an account. Requests are answered by hand.'**
  String get joinRequestLede;

  /// Label of the request field.
  ///
  /// In en, this message translates to:
  /// **'Your message'**
  String get joinRequestLabel;

  /// Button that sends the access request.
  ///
  /// In en, this message translates to:
  /// **'Send the request'**
  String get joinRequestSend;

  /// Error under an empty request field.
  ///
  /// In en, this message translates to:
  /// **'Write a few words first.'**
  String get joinRequestEmpty;

  /// State of a request waiting for the operator.
  ///
  /// In en, this message translates to:
  /// **'Your request was sent on {date}. It waits for an answer, and this device will be notified.'**
  String joinRequestPending(String date);

  /// Button that withdraws a pending request.
  ///
  /// In en, this message translates to:
  /// **'Withdraw the request'**
  String get joinRequestWithdraw;

  /// State of a refused request, as on the website.
  ///
  /// In en, this message translates to:
  /// **'Your request of {date} was refused. You can ask again from {again}.'**
  String joinRequestRefused(String date, String again);

  /// Error of a joining action. The reason is in English.
  ///
  /// In en, this message translates to:
  /// **'The server refused: {reason}'**
  String joinError(String reason);

  /// When the joining screen cannot reach the server.
  ///
  /// In en, this message translates to:
  /// **'The state of this key could not be loaded.'**
  String get joinLoadFailed;

  /// Heading of the home card of a key without an account.
  ///
  /// In en, this message translates to:
  /// **'{name} is not on Cladonia yet'**
  String joinCardTitle(String name);

  /// Home card of a key that received invitations.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{An invitation is waiting for you.} other{{count} invitations are waiting for you.}}'**
  String joinCardInvited(int count);

  /// Home card of a key whose request is pending.
  ///
  /// In en, this message translates to:
  /// **'Your request is waiting for an answer.'**
  String get joinCardPending;

  /// Home card of a key whose request was refused.
  ///
  /// In en, this message translates to:
  /// **'Your request was refused.'**
  String get joinCardRefused;

  /// Home card of a key with no invitation and no request.
  ///
  /// In en, this message translates to:
  /// **'Ask for an account, or wait for a member\'s invitation.'**
  String get joinCardNone;

  /// Button of the home card, which opens the joining screen.
  ///
  /// In en, this message translates to:
  /// **'Join'**
  String get joinCardAction;

  /// Button of the home card of a key with no invitation and no request, which opens the joining screen.
  ///
  /// In en, this message translates to:
  /// **'Ask for an account'**
  String get joinCardRequest;

  /// Under a key without an account in the list of accounts.
  ///
  /// In en, this message translates to:
  /// **'Not on Cladonia yet'**
  String get accountNotMember;

  /// Heading of the list of keys paired with this device.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get accountsTitle;

  /// Label of the field where the user pastes the pairing link.
  ///
  /// In en, this message translates to:
  /// **'Pairing link'**
  String get pairingLinkLabel;

  /// Shown when a pasted text, a scanned QR code or an opened link is not a pairing link.
  ///
  /// In en, this message translates to:
  /// **'This is not a Cladonia pairing link.'**
  String get notAPairingLink;

  /// Question of the pairing dialog. {host} is the server named by the link, such as cladonia.net.
  ///
  /// In en, this message translates to:
  /// **'Connect this device to a key on {host}?'**
  String pairBody(String host);

  /// Warning in the pairing dialog when the link names a server other than cladonia.net.
  ///
  /// In en, this message translates to:
  /// **'This link names another server than cladonia.net. Connect only if you trust {host}.'**
  String pairOtherServer(String host);

  /// Button that pairs this device with the key of the code.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get connect;

  /// The connect button while pairing is under way.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get connecting;

  /// Button that closes a dialog without doing anything.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// Pairing error: the server does not know the code any more (codes last 10 minutes and work once).
  ///
  /// In en, this message translates to:
  /// **'This code expired or was already used. Show a new one on the website.'**
  String get pairErrorExpired;

  /// Pairing error: only keys with an open account get notifications.
  ///
  /// In en, this message translates to:
  /// **'This key has no open account on Cladonia.'**
  String get pairErrorNoAccount;

  /// Pairing error: a device holds at most 10 keys.
  ///
  /// In en, this message translates to:
  /// **'This device already has 10 accounts. Remove one first.'**
  String get pairErrorTooManyKeys;

  /// Pairing error: a key has at most 10 devices.
  ///
  /// In en, this message translates to:
  /// **'This key already has 10 devices. Remove one on the website first.'**
  String get pairErrorTooManyDevices;

  /// Pairing error: the device already has keys on another server.
  ///
  /// In en, this message translates to:
  /// **'This device is connected to {host}. Remove its accounts before connecting to another server.'**
  String pairErrorOtherServer(String host);

  /// Pairing error: no answer from the server.
  ///
  /// In en, this message translates to:
  /// **'The server could not be reached. Check the connection and try again.'**
  String get pairErrorNetwork;

  /// Pairing error for any other refusal. {reason} is the server's reason, in English.
  ///
  /// In en, this message translates to:
  /// **'The server refused this device: {reason}'**
  String pairErrorRefused(String reason);

  /// Accessible name of the menu button next to an account.
  ///
  /// In en, this message translates to:
  /// **'Options for {name}'**
  String accountMenu(String name);

  /// Menu item that unpairs a key from this device.
  ///
  /// In en, this message translates to:
  /// **'Remove from this device'**
  String get removeAccount;

  /// Confirmation before unpairing a key from this device.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from this device? Its notifications stop here, and its other devices keep theirs.'**
  String removeAccountQuestion(String name);

  /// Button that confirms the removal.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// Error when the server could not be reached to unpair a key.
  ///
  /// In en, this message translates to:
  /// **'This account could not be removed. Try again later.'**
  String get removeError;

  /// Asked when the server cannot be reached while removing the last account, which then leaves the server without telling it.
  ///
  /// In en, this message translates to:
  /// **'{host} cannot be reached. Remove {name} from this device anyway? The server forgets a device it has not heard from for 30 days.'**
  String removeUnreachable(String host, String name);

  /// Button that removes the last account while the server cannot be reached.
  ///
  /// In en, this message translates to:
  /// **'Remove anyway'**
  String get removeAnyway;

  /// Title of the camera screen (Android).
  ///
  /// In en, this message translates to:
  /// **'Scan a pairing code'**
  String get scannerTitle;

  /// Hint at the bottom of the camera screen.
  ///
  /// In en, this message translates to:
  /// **'Point the camera at the code cladonia.net shows.'**
  String get scannerHint;

  /// Button that closes the camera screen.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// Accessible name of the flashlight button while it is off.
  ///
  /// In en, this message translates to:
  /// **'Turn on the flashlight'**
  String get turnOnLight;

  /// Accessible name of the flashlight button while it is on.
  ///
  /// In en, this message translates to:
  /// **'Turn off the flashlight'**
  String get turnOffLight;

  /// Shown on the camera screen when the camera permission was refused.
  ///
  /// In en, this message translates to:
  /// **'Allow Cladonia to use the camera to scan the pairing code. You can also close this screen and paste the link instead.'**
  String get cameraNeeded;

  /// Button that asks for the camera permission again.
  ///
  /// In en, this message translates to:
  /// **'Allow camera'**
  String get allowCamera;

  /// Button that opens the app's system settings, once Android stopped asking for the permission.
  ///
  /// In en, this message translates to:
  /// **'Open settings'**
  String get openSettings;

  /// Shown on the camera screen when the device has no camera.
  ///
  /// In en, this message translates to:
  /// **'No camera is available. Close this screen and paste the link instead.'**
  String get noCamera;

  /// Stands for an author whose key is unknown.
  ///
  /// In en, this message translates to:
  /// **'Someone'**
  String get someone;

  /// Notification title: a reply to one of the account's notes. {name} is the author's profile name or short npub.
  ///
  /// In en, this message translates to:
  /// **'{name} replied'**
  String notifyReply(String name);

  /// Notification title: a note that tags the account.
  ///
  /// In en, this message translates to:
  /// **'{name} mentioned you'**
  String notifyMention(String name);

  /// Notification title: a reaction (kind 7); the reaction itself, such as an emoji, shows below.
  ///
  /// In en, this message translates to:
  /// **'{name} reacted'**
  String notifyReaction(String name);

  /// Notification title: an article (long-form text) that an account the user follows just published. The body shows the article's title and summary.
  ///
  /// In en, this message translates to:
  /// **'{name} published an article'**
  String notifyArticle(String name);

  /// Notification title: an account the user follows just started a live stream. The body shows the title and the summary of the live.
  ///
  /// In en, this message translates to:
  /// **'{name} went live'**
  String notifyLive(String name);

  /// Notification title: a repost of one of the account's notes.
  ///
  /// In en, this message translates to:
  /// **'{name} reposted your note'**
  String notifyRepost(String name);

  /// Notification title: a zap, with its amount in sats. The zap message shows below.
  ///
  /// In en, this message translates to:
  /// **'{name} zapped {sats} sats'**
  String notifyZap(String name, int sats);

  /// Notification title: a zap whose amount is unknown.
  ///
  /// In en, this message translates to:
  /// **'{name} zapped you'**
  String notifyZapNoAmount(String name);

  /// Notification title: a direct message whose sender is hidden (NIP-17). Nothing else shows.
  ///
  /// In en, this message translates to:
  /// **'New private message'**
  String get notifyDm;

  /// Notification title: a kind 4 direct message, whose sender is public. Its content never shows.
  ///
  /// In en, this message translates to:
  /// **'Private message from {name}'**
  String notifyDmFrom(String name);

  /// Notification title: the notifications held back during a burst, summed up.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 new notification} other{{count} new notifications}}'**
  String notifySummary(int count);

  /// Title of the test notification the user asked for.
  ///
  /// In en, this message translates to:
  /// **'Test notification'**
  String get notifyTestTitle;

  /// Body of the test notification.
  ///
  /// In en, this message translates to:
  /// **'Notifications reach this device.'**
  String get notifyTestBody;

  /// Notification title: a member invited the account, which has none yet.
  ///
  /// In en, this message translates to:
  /// **'{name} invites you to Cladonia'**
  String notifyInvitation(String name);

  /// Notification text under the invitation title.
  ///
  /// In en, this message translates to:
  /// **'Open the app to accept it.'**
  String get notifyInvitationBody;

  /// Notification title, and heading of the joining screen, once the key's account opened.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Cladonia'**
  String get notifyWelcome;

  /// Under the welcome title.
  ///
  /// In en, this message translates to:
  /// **'Your account is open. This key\'s notifications now arrive here.'**
  String get notifyWelcomeBody;

  /// Notification title: the operator refused the key's access request.
  ///
  /// In en, this message translates to:
  /// **'Your request for an account was refused'**
  String get notifyRefusal;

  /// Notification text under the refusal title.
  ///
  /// In en, this message translates to:
  /// **'Open the app to see when you can ask again.'**
  String get notifyRefusalBody;

  /// Notification title, for an operator of the server or a member: a key without an account sent an access request. The request's message shows under it, or notifyVouchBody for a member who follows the key.
  ///
  /// In en, this message translates to:
  /// **'{name} asks for an account'**
  String notifyRequest(String name);

  /// Notification text under notifyRequest, for a member who follows the key that asks for an account.
  ///
  /// In en, this message translates to:
  /// **'You follow this person: you can sponsor them with one of your invitations.'**
  String get notifyVouchBody;

  /// Notification title for a type this version of the app does not know.
  ///
  /// In en, this message translates to:
  /// **'New notification'**
  String get notifyUnknown;

  /// Name of the Android notification channel, shown in the system settings.
  ///
  /// In en, this message translates to:
  /// **'Nostr notifications'**
  String get notificationChannel;

  /// Menu item that asks the server for a test notification.
  ///
  /// In en, this message translates to:
  /// **'Send a test notification'**
  String get sendTest;

  /// Error: the server allows one test notification per minute.
  ///
  /// In en, this message translates to:
  /// **'One test per minute. Try again shortly.'**
  String get testTooSoon;

  /// Error: the request for a test notification failed.
  ///
  /// In en, this message translates to:
  /// **'The test could not be requested. Check the connection.'**
  String get testFailed;

  /// Name of the Android notification channel of the permanent notification shown while the app keeps its own connection, in the system settings.
  ///
  /// In en, this message translates to:
  /// **'Connection to Cladonia'**
  String get connectionChannel;

  /// Title of the permanent Android notification shown while the app keeps its own connection to the notification service.
  ///
  /// In en, this message translates to:
  /// **'Waiting for notifications'**
  String get connectionNoticeTitle;

  /// Body of the permanent Android notification. UnifiedPush is a name, not translated; a distributor is an app such as ntfy that receives push messages for other apps.
  ///
  /// In en, this message translates to:
  /// **'No UnifiedPush distributor is installed, so Cladonia stays connected.'**
  String get connectionNoticeText;

  /// Heading of the warning on the home screen (Android) when the app keeps its own connection and battery optimization is on.
  ///
  /// In en, this message translates to:
  /// **'Notifications may stop'**
  String get backgroundWarningTitle;

  /// Explains the warning: the connection can be stopped by Android to save battery.
  ///
  /// In en, this message translates to:
  /// **'Without a UnifiedPush distributor, Cladonia keeps its own connection, which Android\'s battery optimization can cut.'**
  String get backgroundWarningBody;

  /// Button of the warning: opens the system dialog that lets the app run in the background.
  ///
  /// In en, this message translates to:
  /// **'Allow in background'**
  String get allowInBackground;

  /// Heading of the home screen when no notification reached the paired keys in the last 7 days.
  ///
  /// In en, this message translates to:
  /// **'Nothing in the last 7 days'**
  String get historyEmptyTitle;

  /// Below the empty heading: where notifications will appear.
  ///
  /// In en, this message translates to:
  /// **'What reaches your accounts on Cladonia shows here.'**
  String get historyEmptyBody;

  /// Shown instead of the list when the server could not be reached and the device kept nothing.
  ///
  /// In en, this message translates to:
  /// **'The notifications could not be loaded. Check the connection.'**
  String get historyFailed;

  /// Button that loads the notifications again.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// Button at the end of the list that loads the next page of the last 7 days.
  ///
  /// In en, this message translates to:
  /// **'Show older notifications'**
  String get showOlder;

  /// On Linux, the name of what a click on a notification does: open its event. Some desktops show it as a button.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openNotificationAction;

  /// Action of a notification: stops the notifications from its sender, for the accounts it concerns. Kept short: Android shows it as a button.
  ///
  /// In en, this message translates to:
  /// **'Mute account'**
  String get muteAccountAction;

  /// Action of a notification: stops the notifications from its thread. Kept short: Android shows it as a button.
  ///
  /// In en, this message translates to:
  /// **'Mute thread'**
  String get muteThreadAction;

  /// Title of the notification that replaces one whose mute action failed. {name} is the sender's profile name or short npub.
  ///
  /// In en, this message translates to:
  /// **'Could not mute {name}'**
  String muteAccountFailed(String name);

  /// Title of the notification that replaces one whose thread mute action failed.
  ///
  /// In en, this message translates to:
  /// **'Could not mute this thread'**
  String get muteThreadFailed;

  /// Why a mute failed: no answer from the server.
  ///
  /// In en, this message translates to:
  /// **'The server could not be reached. Try again.'**
  String get muteErrorNetwork;

  /// Why a mute failed: the server keeps at most 1,000 mutes per key.
  ///
  /// In en, this message translates to:
  /// **'This account already mutes 1,000 accounts and threads. Unmute some in its settings.'**
  String get muteErrorTooMany;

  /// Menu item on a notification in the list: stops the notifications from its sender.
  ///
  /// In en, this message translates to:
  /// **'Mute {name}'**
  String muteAccountMenu(String name);

  /// Menu item on a notification in the list: stops the notifications from its thread.
  ///
  /// In en, this message translates to:
  /// **'Mute this thread'**
  String get muteThreadMenu;

  /// Confirmation after muting a sender from the list, with an undo button.
  ///
  /// In en, this message translates to:
  /// **'Notifications from {name} are muted'**
  String mutedAccount(String name);

  /// Confirmation after muting a thread from the list, with an undo button.
  ///
  /// In en, this message translates to:
  /// **'Notifications from this thread are muted'**
  String get mutedThread;

  /// Button that cancels the mute, the removal or the deletion just made.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get undo;

  /// Confirmation after removing an event or deleting a private message from the list, with an undo button. The trash is on the server, where the website lists it.
  ///
  /// In en, this message translates to:
  /// **'Moved to your trash on Cladonia'**
  String get movedToTrash;

  /// Error when the undo after a removal or a deletion failed.
  ///
  /// In en, this message translates to:
  /// **'Could not bring it back. Try again from your trash on the Cladonia website.'**
  String get restoreFailed;

  /// Error when the undo after a removal failed because the account's inbox quota is full.
  ///
  /// In en, this message translates to:
  /// **'Could not bring it back: your inbox on Cladonia is full.'**
  String get restoreErrorFull;

  /// Action of a notification for a private message: moves it to the account's trash on the server and deletes it from the account's other private message relays. Kept short: Android shows it as a button.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteMessageAction;

  /// Menu item on a private message in the list.
  ///
  /// In en, this message translates to:
  /// **'Delete this message'**
  String get deleteMessageMenu;

  /// Title of the dialog that confirms deleting a private message.
  ///
  /// In en, this message translates to:
  /// **'Delete this message?'**
  String get deleteMessageTitle;

  /// Body of the dialog that confirms deleting a private message.
  ///
  /// In en, this message translates to:
  /// **'It goes to your trash on Cladonia, where you can restore it for a while, and leaves your other private message relays for good, so your Nostr apps stop showing it.'**
  String get deleteMessageBody;

  /// Button of the dialog that deletes the private message.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get deleteMessageConfirm;

  /// Title of the notification that replaces one whose delete action failed, and message shown in the app.
  ///
  /// In en, this message translates to:
  /// **'Could not delete the message'**
  String get deleteMessageFailed;

  /// Why a deletion failed: the signer (signer app, remote signer) refused or did not answer.
  ///
  /// In en, this message translates to:
  /// **'Your signer did not sign the deletion.'**
  String get deleteErrorSigner;

  /// In a dialog, while a signer app or a remote signer has not answered a signature request (deletion, spam report, relay lists). The dialog's Cancel button gives up.
  ///
  /// In en, this message translates to:
  /// **'Waiting for your signer. Approve the request there.'**
  String get signerWaiting;

  /// Action that moves an event (reply, mention, reaction, repost, zap, NIP-04 private message) out of the account's inbox on the server, into its trash. Kept short: Android shows it as a button.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get removeAction;

  /// Action of a notification for an event (reply, mention, reaction, repost, NIP-04 private message): takes it out of the account's inbox, mutes its author and reports it as spam. Kept short: Android shows it as a button.
  ///
  /// In en, this message translates to:
  /// **'Report spam'**
  String get reportSpamAction;

  /// Menu item on an event in the list (reply, mention, reaction, repost, zap, NIP-04 private message): moves it out of the account's inbox on the server, into its trash, without a confirmation.
  ///
  /// In en, this message translates to:
  /// **'Remove from inbox'**
  String get removeMenu;

  /// Menu item on an event in the list (reply, mention, reaction, repost, NIP-04 private message): takes it out of the inbox, mutes its author and reports it as spam.
  ///
  /// In en, this message translates to:
  /// **'Report as spam'**
  String get reportSpamMenu;

  /// Title of the dialog that confirms reporting an event as spam.
  ///
  /// In en, this message translates to:
  /// **'Report as spam?'**
  String get reportSpamTitle;

  /// Body of the dialog that confirms reporting an event as spam.
  ///
  /// In en, this message translates to:
  /// **'It leaves your inbox on Cladonia, notifications from {name} are muted, and a public report goes to Cladonia\'s moderators and to your relays.'**
  String reportSpamBody(String name);

  /// Button of the dialog that reports the event as spam.
  ///
  /// In en, this message translates to:
  /// **'Report'**
  String get reportSpamConfirm;

  /// Title of the notification that replaces one whose remove action failed.
  ///
  /// In en, this message translates to:
  /// **'Could not remove it from your inbox'**
  String get removeFailed;

  /// Title of the notification that replaces one whose report spam action failed.
  ///
  /// In en, this message translates to:
  /// **'Could not report the spam'**
  String get reportSpamFailed;

  /// Why reporting failed: the account is no longer logged in on this device, so nothing can sign the report.
  ///
  /// In en, this message translates to:
  /// **'Log in with this account in Cladonia to report what it receives.'**
  String get inboxErrorNoLogin;

  /// Why reporting failed: the signer (signer app, remote signer) refused or did not answer.
  ///
  /// In en, this message translates to:
  /// **'Your signer did not sign the request.'**
  String get inboxErrorSigner;

  /// Button next to a muted account or thread, in the account's settings.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get unmute;

  /// Error when the server could not be reached to remove a mute.
  ///
  /// In en, this message translates to:
  /// **'Could not unmute. Check the connection.'**
  String get unmuteFailed;

  /// Top of an account's settings: the server keeps them for the key, not for this device.
  ///
  /// In en, this message translates to:
  /// **'These settings apply to every device of this account.'**
  String get settingsShared;

  /// Shown instead of an account's settings when the server could not be reached.
  ///
  /// In en, this message translates to:
  /// **'The settings could not be loaded. Check the connection.'**
  String get settingsLoadFailed;

  /// Error when a changed setting could not reach the server; the previous value shows again.
  ///
  /// In en, this message translates to:
  /// **'The change could not be saved. Check the connection.'**
  String get settingsSaveFailed;

  /// Heading of the switches that turn each type of notification on or off.
  ///
  /// In en, this message translates to:
  /// **'What notifies you'**
  String get settingsTypes;

  /// Switch: replies to the account's notes.
  ///
  /// In en, this message translates to:
  /// **'Replies'**
  String get typeReplies;

  /// Switch: notes that tag the account.
  ///
  /// In en, this message translates to:
  /// **'Mentions'**
  String get typeMentions;

  /// Switch: zaps (Lightning tips) to the account.
  ///
  /// In en, this message translates to:
  /// **'Zaps'**
  String get typeZaps;

  /// Switch: direct messages to the account.
  ///
  /// In en, this message translates to:
  /// **'Private messages'**
  String get typeDirectMessages;

  /// Switch: reactions (kind 7), such as likes and emojis.
  ///
  /// In en, this message translates to:
  /// **'Reactions'**
  String get typeReactions;

  /// Switch: reposts of the account's notes.
  ///
  /// In en, this message translates to:
  /// **'Reposts'**
  String get typeReposts;

  /// Switch: a notification when an account the user follows publishes an article (long-form text).
  ///
  /// In en, this message translates to:
  /// **'Articles from accounts you follow'**
  String get typeArticles;

  /// Switch: a notification when an account the user follows starts a live stream.
  ///
  /// In en, this message translates to:
  /// **'Lives from accounts you follow'**
  String get typeLives;

  /// Heading of the choice between everyone, the web of trust and the follows.
  ///
  /// In en, this message translates to:
  /// **'Who can notify you'**
  String get sendersTitle;

  /// Choice: every sender can notify the account.
  ///
  /// In en, this message translates to:
  /// **'Everyone'**
  String get sendersEveryone;

  /// Choice, the default: the account's web of trust.
  ///
  /// In en, this message translates to:
  /// **'People you follow and the people they follow'**
  String get sendersTrusted;

  /// Choice: only the keys the account follows.
  ///
  /// In en, this message translates to:
  /// **'People you follow'**
  String get sendersFollows;

  /// Below the choice of senders: gift wraps pass whatever the choice, since their sender is hidden, and the Private messages switch (typeDirectMessages) is the way to stop them.
  ///
  /// In en, this message translates to:
  /// **'A device where this account is logged in also sorts its private messages, since only that device can see who sent them. Elsewhere, and for emails, everyone gets through.'**
  String get sendersNote;

  /// Heading of the limit on tagged accounts, and title of the dialog that changes it.
  ///
  /// In en, this message translates to:
  /// **'Crowded threads'**
  String get crowdedTitle;

  /// The limit on tagged accounts (p tags) in an event that notifies.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Up to 1 tagged account} other{Up to {count} tagged accounts}}'**
  String crowdedLimit(int count);

  /// Below the limit: what happens to an event that tags more accounts.
  ///
  /// In en, this message translates to:
  /// **'Beyond that, an event notifies you only when it replies to you.'**
  String get crowdedLimitNote;

  /// Label of the number field in the dialog that changes the limit.
  ///
  /// In en, this message translates to:
  /// **'Tagged accounts, at most'**
  String get crowdedField;

  /// Helper of the number field, and its error when the number is out of range.
  ///
  /// In en, this message translates to:
  /// **'From 1 to 10,000'**
  String get crowdedRange;

  /// Button that confirms the dialog.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// Heading of the accounts and threads muted from Cladonia's notifications, on any device of the account, as opposed to the public mute list of the Nostr client.
  ///
  /// In en, this message translates to:
  /// **'Muted in Cladonia'**
  String get mutesTitle;

  /// Shown when no account or thread was muted from the app.
  ///
  /// In en, this message translates to:
  /// **'Nothing muted yet. Each notification offers to mute its sender or its thread.'**
  String get mutesEmpty;

  /// Title of a muted thread in the list; its note id shows below.
  ///
  /// In en, this message translates to:
  /// **'Thread'**
  String get mutedThreadTitle;

  /// Below the mutes: the key's own mute list (kind 10000) is applied as well, but the app cannot change it.
  ///
  /// In en, this message translates to:
  /// **'The public mute list of this account applies too. Change it in your Nostr client.'**
  String get mutesPublicList;

  /// Title of the screen that shows whether notifications reach this device, and of the settings row that opens it.
  ///
  /// In en, this message translates to:
  /// **'Delivery'**
  String get deliveryTitle;

  /// Label of the time this device last received a notification.
  ///
  /// In en, this message translates to:
  /// **'Last notification received'**
  String get lastNotification;

  /// Shown when this device never received a notification.
  ///
  /// In en, this message translates to:
  /// **'None yet'**
  String get lastNotificationNone;

  /// Label of how this device receives its notifications.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get channelTitle;

  /// The channel in use: a UnifiedPush distributor whose name is unknown. A name, not translated.
  ///
  /// In en, this message translates to:
  /// **'UnifiedPush'**
  String get channelUnifiedPush;

  /// The channel in use: the UnifiedPush distributor {name}, an app such as ntfy.
  ///
  /// In en, this message translates to:
  /// **'UnifiedPush, through {name}'**
  String channelUnifiedPushThrough(String name);

  /// The channel in use on Android without a distributor.
  ///
  /// In en, this message translates to:
  /// **'Its own connection to Cladonia, kept by a background service'**
  String get channelConnectionBackground;

  /// The channel in use on a computer.
  ///
  /// In en, this message translates to:
  /// **'Its own connection to Cladonia, while the app runs'**
  String get channelConnectionWhileOpen;

  /// Shown while the app has not chosen its channel yet.
  ///
  /// In en, this message translates to:
  /// **'Not chosen yet'**
  String get channelNone;

  /// State of the connection to the notification service.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get connectionConnected;

  /// State of the connection while it opens.
  ///
  /// In en, this message translates to:
  /// **'Connecting...'**
  String get connectionConnecting;

  /// State of the connection after a drop, before the next try.
  ///
  /// In en, this message translates to:
  /// **'Reconnecting shortly'**
  String get connectionWaiting;

  /// State of the connection when it is closed.
  ///
  /// In en, this message translates to:
  /// **'Not connected'**
  String get connectionStopped;

  /// Stands for the name of the UnifiedPush distributor when it is unknown. Starts a sentence.
  ///
  /// In en, this message translates to:
  /// **'The distributor'**
  String get distributorGeneric;

  /// Shown on Android under the channel, when the app keeps its own connection because the distributor {name}, an app such as ntfy, removed the registration it had.
  ///
  /// In en, this message translates to:
  /// **'{name} dropped Cladonia\'s registration.'**
  String distributorFailedUnregistered(String name);

  /// Shown on Android under the channel, when the app keeps its own connection because the distributor {name}, an app such as ntfy, had no network when asked.
  ///
  /// In en, this message translates to:
  /// **'{name} could not register Cladonia: it had no network.'**
  String distributorFailedNetwork(String name);

  /// Shown on Android under the channel, when the app keeps its own connection because the distributor {name}, an app such as ntfy, waits for the user, for instance to log in to its push server.
  ///
  /// In en, this message translates to:
  /// **'{name} needs something from you before it can deliver. Open it and check that it is set up.'**
  String distributorFailedAction(String name);

  /// Shown on Android under the channel, when the app keeps its own connection because the distributor {name}, an app such as ntfy, requires a VAPID key. VAPID is a name, not translated.
  ///
  /// In en, this message translates to:
  /// **'{name} asks for a VAPID key, which Cladonia does not send. Another distributor can take its place.'**
  String distributorFailedVapid(String name);

  /// Shown on Android under the channel, when the app keeps its own connection because the distributor {name}, an app such as ntfy, failed without a reason.
  ///
  /// In en, this message translates to:
  /// **'{name} could not register Cladonia.'**
  String distributorFailedInternal(String name);

  /// Shown on Android under the channel, when the app keeps its own connection because the distributor {name}, an app such as ntfy, gave no address within 30 seconds.
  ///
  /// In en, this message translates to:
  /// **'{name} did not answer. Open it and check that it runs.'**
  String distributorFailedNoEndpoint(String name);

  /// Shown on Android under the channel, when the app keeps its own connection because the distributor {name}, an app such as ntfy, gave an address the server refuses.
  ///
  /// In en, this message translates to:
  /// **'{name} gave an address Cladonia cannot post to: it must be a public HTTPS address.'**
  String distributorFailedEndpoint(String name);

  /// Follows the reason a distributor failed: the app registers again whenever it returns to the screen.
  ///
  /// In en, this message translates to:
  /// **'Cladonia asks again each time you come back to it.'**
  String get distributorRetry;

  /// Above the button that asks the server for a test notification.
  ///
  /// In en, this message translates to:
  /// **'A test notification goes through the same channel as the others.'**
  String get testHint;

  /// Below the test button, once the server accepted the request.
  ///
  /// In en, this message translates to:
  /// **'Asked. It should arrive within seconds.'**
  String get testSent;

  /// Below the test button on Android, once the push server of the UnifiedPush distributor (an app such as ntfy) took the test notification.
  ///
  /// In en, this message translates to:
  /// **'Accepted by the push server. If nothing shows, open your distributor and check that it runs.'**
  String get testAccepted;

  /// Error below the test button on Android: the push server of the UnifiedPush distributor (an app such as ntfy) refused the test notification. {status} is an HTTP status.
  ///
  /// In en, this message translates to:
  /// **'Your distributor\'s push server refused it (error {status}), so no notification gets through. Check the distributor\'s settings, or try another one.'**
  String testRefused(int status);

  /// Error below the test button on Android: the push server of the UnifiedPush distributor (an app such as ntfy) kept failing. {status} is an HTTP status.
  ///
  /// In en, this message translates to:
  /// **'Your distributor\'s push server did not take it after several tries (error {status}). Try again later.'**
  String testGivenUp(int status);

  /// Error below the test button on Android: the push server of the UnifiedPush distributor (an app such as ntfy) could not be reached.
  ///
  /// In en, this message translates to:
  /// **'Your distributor\'s push server did not answer. Try again later.'**
  String get testUnanswered;

  /// Error below the test button on Android: the address the UnifiedPush distributor gave no longer exists on its push server.
  ///
  /// In en, this message translates to:
  /// **'The push server no longer knows this device. Close Cladonia and open it again to get a new address.'**
  String get testAddressLost;

  /// Heading of the note shown on Android when no distributor app is installed. UnifiedPush is a name, not translated.
  ///
  /// In en, this message translates to:
  /// **'No UnifiedPush distributor'**
  String get noDistributorTitle;

  /// Explains why installing a distributor helps.
  ///
  /// In en, this message translates to:
  /// **'Cladonia keeps its own connection, with a permanent notification. A distributor such as ntfy delivers notifications for less battery.'**
  String get noDistributorBody;

  /// Button that opens the list of UnifiedPush distributors on unifiedpush.org.
  ///
  /// In en, this message translates to:
  /// **'Find a distributor'**
  String get findDistributor;

  /// Heading of the devices paired with an account.
  ///
  /// In en, this message translates to:
  /// **'Devices'**
  String get devicesTitle;

  /// Below the device the app runs on, in the list of an account's devices.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get thisDevice;

  /// Below another device: when it last reached Cladonia. {when} is a time, a day and time, or a date.
  ///
  /// In en, this message translates to:
  /// **'Last active: {when}'**
  String deviceLastActive(String when);

  /// Confirmation before unpairing another device from an account.
  ///
  /// In en, this message translates to:
  /// **'Remove {name} from this account? It stops receiving its notifications.'**
  String removeDeviceQuestion(String name);

  /// Error when the server could not be reached to unpair a device.
  ///
  /// In en, this message translates to:
  /// **'The device could not be removed. Try again later.'**
  String get removeDeviceError;

  /// Below the list of devices: why one may disappear on its own.
  ///
  /// In en, this message translates to:
  /// **'A device unseen for 30 days is removed.'**
  String get devicesNote;

  /// Item of the menu of the icon in the menu bar (macOS) or the system tray (Windows, Linux): shows the app's window.
  ///
  /// In en, this message translates to:
  /// **'Open Cladonia'**
  String get menuOpen;

  /// Item of the menu of the icon in the menu bar (macOS) or the system tray (Windows, Linux): ends the app, and its notifications.
  ///
  /// In en, this message translates to:
  /// **'Quit Cladonia'**
  String get menuQuit;

  /// Switch, and item of the menu of the icon in the menu bar or the system tray: the system opens the app when the user logs in, without its window.
  ///
  /// In en, this message translates to:
  /// **'Open at login'**
  String get openAtLogin;

  /// Below the switch: why opening at login matters on a Mac.
  ///
  /// In en, this message translates to:
  /// **'Notifications arrive only while Cladonia runs. Closing its window keeps it in the menu bar.'**
  String get openAtLoginNote;

  /// Below the switch, on Windows and Linux: why opening at login matters on a computer.
  ///
  /// In en, this message translates to:
  /// **'Notifications arrive only while Cladonia runs. Closing its window keeps it in the system tray.'**
  String get openAtLoginNoteTray;

  /// Tooltip and screen reader label of the icon in the menu bar (macOS) or the system tray (Windows, Linux), with the number of notifications that arrived while the window was not in front.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Cladonia} =1{Cladonia: 1 unread notification} other{Cladonia: {count} unread notifications}}'**
  String unreadLabel(int count);

  /// Title of the screen, and tooltip of its button on the home screen (computers): the client where notifications open.
  ///
  /// In en, this message translates to:
  /// **'Open in'**
  String get openInTitle;

  /// At the top of the Open in screen.
  ///
  /// In en, this message translates to:
  /// **'Notifications open in the client you choose here. A private message opens the client\'s messages, or the client itself when they have no link.'**
  String get openInNote;

  /// Below the name of the app the system opens nostr: links with.
  ///
  /// In en, this message translates to:
  /// **'Opens nostr: links on this device'**
  String get openInSystemApp;

  /// Below a client's name: it opens in its own app on this device.
  ///
  /// In en, this message translates to:
  /// **'App'**
  String get openInApp;

  /// Below a client's name: its own app on this device, or its website when the app is missing.
  ///
  /// In en, this message translates to:
  /// **'App, or {host}'**
  String openInAppOrWeb(String host);

  /// Option, and title of its dialog: links in a format the user types.
  ///
  /// In en, this message translates to:
  /// **'Custom link'**
  String get openInCustom;

  /// Below the custom option, before a format is set.
  ///
  /// In en, this message translates to:
  /// **'Your own link format'**
  String get openInCustomNote;

  /// Tooltip of the button that edits the custom link formats.
  ///
  /// In en, this message translates to:
  /// **'Edit the custom link'**
  String get openInCustomEdit;

  /// Field of the custom link dialog: the format of a link to one event.
  ///
  /// In en, this message translates to:
  /// **'Link to an event'**
  String get openInCustomEvent;

  /// Help below the event link field, and its error when the format holds none of them. The placeholders are the literal codes {nevent}, {note} and {hex}.
  ///
  /// In en, this message translates to:
  /// **'{nevent}, {note} or {hex} stands for the event.'**
  String openInCustomFormat(String nevent, String note, String hex);

  /// Field of the custom link dialog: the format of a link to one article (long-form text).
  ///
  /// In en, this message translates to:
  /// **'Link to an article (optional)'**
  String get openInCustomArticle;

  /// Help below the article link field, and its error when the format does not hold it. The placeholder is the literal code {naddr}.
  ///
  /// In en, this message translates to:
  /// **'{naddr} stands for the article.'**
  String openInCustomArticleFormat(String naddr);

  /// Field of the custom link dialog: where a private message notification opens.
  ///
  /// In en, this message translates to:
  /// **'Link to private messages (optional)'**
  String get openInCustomMessages;

  /// Error below the private messages link field.
  ///
  /// In en, this message translates to:
  /// **'This is not a link.'**
  String get openInCustomNotLink;

  /// At the bottom of the Open in screen: the web viewer used when the chosen client fails.
  ///
  /// In en, this message translates to:
  /// **'An event the client cannot open opens on njump.me.'**
  String get openInFallback;

  /// Notification title: several events of one thread, or about one note, gathered in one notification with a line each.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} notifications in a thread}}'**
  String notifyThread(int count);

  /// One line of a thread's notification: what happened, then the start of the event.
  ///
  /// In en, this message translates to:
  /// **'{title}: {body}'**
  String notifyLine(String title, String body);

  /// Last line of a thread's notification: the events it gathers beyond the lines shown.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{And {count} more}}'**
  String notifyMore(int count);

  /// Notification title: several direct messages whose sender is hidden (NIP-17), gathered in one notification.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} new private messages}}'**
  String notifyDmCount(int count);

  /// Notification title: several kind 4 direct messages from one sender, gathered in one notification.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} private messages from {name}}}'**
  String notifyDmFromCount(int count, String name);

  /// Notification title: a reaction (kind 7) sent in a private conversation (NIP-17), which this device decrypted. The reaction itself, such as an emoji, shows below. In a group it may be someone else's message, hence 'a' and not 'your'.
  ///
  /// In en, this message translates to:
  /// **'{name} reacted to a private message'**
  String notifyDmReaction(String name);

  /// Notification title: several reactions in one private conversation, gathered in one notification with a line each.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{{count} reactions to private messages}}'**
  String notifyDmReactionCount(int count);

  /// Notification title: an email (Nostr Mail) this device decrypted. The body shows its subject and the start of its text. The name is the sender's Nostr name, or the From name or address of mail from outside Nostr.
  ///
  /// In en, this message translates to:
  /// **'Email from {name}'**
  String notifyMailFrom(String name);

  /// Notification title: several emails from one sender, gathered in one notification that lists their subjects.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 email from {name}} other{{count} emails from {name}}}'**
  String notifyMailFromCount(int count, String name);

  /// Title of this device's settings screen, and tooltip of its button on the home screen.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Switch on the settings screen: whether the app loads profile pictures, in notifications and in its lists.
  ///
  /// In en, this message translates to:
  /// **'Profile pictures'**
  String get picturesTitle;

  /// Below the profile pictures switch: why one would turn it off.
  ///
  /// In en, this message translates to:
  /// **'Off, the app loads none, so the sites that host them never see this device.'**
  String get picturesNote;

  /// Row on the settings screen, and title of its dialog: the language the app shows, its notifications included.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get languageTitle;

  /// Choice in the language dialog, the default: the app follows the device's language.
  ///
  /// In en, this message translates to:
  /// **'System language'**
  String get languageSystem;

  /// The name of this file's language, written in that language, as the language dialog lists it. Not a translation of 'English'.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageName;

  /// Heading of the home list above the notifications of today.
  ///
  /// In en, this message translates to:
  /// **'Today'**
  String get today;

  /// Heading of the home list above the notifications of yesterday. Older days show their weekday and date.
  ///
  /// In en, this message translates to:
  /// **'Yesterday'**
  String get yesterday;

  /// Read by screen readers for the dot that marks a notification that arrived since the user last left the app.
  ///
  /// In en, this message translates to:
  /// **'New'**
  String get newNotification;

  /// First chip above the home list, with two accounts or more: shows the notifications of every account. Each other chip shows one account's.
  ///
  /// In en, this message translates to:
  /// **'All accounts'**
  String get allAccounts;

  /// Two people who did the same thing, in the title of a row that gathers their reactions, reposts or zaps on one note.
  ///
  /// In en, this message translates to:
  /// **'{first} and {second}'**
  String namesTwo(String first, String second);

  /// Three people or more who did the same thing, in the title of a row that gathers their reactions, reposts or zaps on one note: the two latest by name, and how many others.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{{first}, {second} and 1 other} other{{first}, {second} and {count} others}}'**
  String namesMore(String first, String second, int count);

  /// Row of the home list: several people reacted to one note. The names come from namesTwo or namesMore, so the verb is plural.
  ///
  /// In en, this message translates to:
  /// **'{names} reacted'**
  String notifyReactionMany(String names);

  /// Row of the home list: several people reposted one note. The names come from namesTwo or namesMore, so the verb is plural.
  ///
  /// In en, this message translates to:
  /// **'{names} reposted your note'**
  String notifyRepostMany(String names);

  /// Row of the home list: several people zapped one note, with the total in sats. The names come from namesTwo or namesMore, so the verb is plural.
  ///
  /// In en, this message translates to:
  /// **'{names} zapped {sats} sats'**
  String notifyZapMany(String names, int sats);

  /// Row of the home list: several people zapped one note, with no amount known. The names come from namesTwo or namesMore, so the verb is plural.
  ///
  /// In en, this message translates to:
  /// **'{names} zapped you'**
  String notifyZapNoAmountMany(String names);

  /// Read by screen readers on a row that gathers several reactions, reposts or zaps: a tap lists each of them below it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, other{Show all {count}}}'**
  String groupShow(int count);

  /// Read by screen readers on a row whose reactions, reposts or zaps are listed below it: a tap hides them again.
  ///
  /// In en, this message translates to:
  /// **'Collapse'**
  String get groupHide;

  /// Title of the screen where an operator of the server answers access requests, of its home card and of its entry in Settings. Shown only to the operator.
  ///
  /// In en, this message translates to:
  /// **'Access requests'**
  String get adminTitle;

  /// Under the title of the access requests screen, as on the website's administration page.
  ///
  /// In en, this message translates to:
  /// **'Keys without an account that ask for one, oldest first. Accepting a request opens an account for its key, with the same plan as every account.'**
  String get adminLede;

  /// Access requests screen, when no request waits.
  ///
  /// In en, this message translates to:
  /// **'No request is waiting for an answer.'**
  String get adminNone;

  /// Under the name of a key that asks for an account.
  ///
  /// In en, this message translates to:
  /// **'Sent on {date}'**
  String adminSent(String date);

  /// Tooltip of the button that opens the profile of a key that asks for an account.
  ///
  /// In en, this message translates to:
  /// **'See the profile'**
  String get adminProfile;

  /// Button that accepts an access request: the key gets an account.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get adminAccept;

  /// Text of the accept button while the server opens the account.
  ///
  /// In en, this message translates to:
  /// **'One moment...'**
  String get adminWorking;

  /// Button that refuses an access request, and the confirming button of its question.
  ///
  /// In en, this message translates to:
  /// **'Refuse'**
  String get adminRefuse;

  /// Asked before refusing an access request, when the delay before a new request is unknown.
  ///
  /// In en, this message translates to:
  /// **'Refuse this request?'**
  String get adminRefuseQuestion;

  /// Asked before refusing an access request, as on the website.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{Refuse this request? This key can send a new one after 1 day.} other{Refuse this request? This key can send a new one after {days} days.}}'**
  String adminRefuseQuestionDays(int days);

  /// Error when the operator answers a request that another operator, the website or its key ended first.
  ///
  /// In en, this message translates to:
  /// **'This request no longer waits for an answer: it was withdrawn or answered elsewhere.'**
  String get adminGone;

  /// Heading of the requests already answered, under the waiting ones.
  ///
  /// In en, this message translates to:
  /// **'History'**
  String get adminHistory;

  /// Outcome of an answered request.
  ///
  /// In en, this message translates to:
  /// **'Accepted on {date}'**
  String adminAcceptedOn(String date);

  /// Outcome of an answered request.
  ///
  /// In en, this message translates to:
  /// **'Refused on {date}'**
  String adminRefusedOn(String date);

  /// Outcome of a request its key withdrew.
  ///
  /// In en, this message translates to:
  /// **'Withdrawn by its key on {date}'**
  String adminWithdrawnOn(String date);

  /// Outcome of a request whose key accepted an invitation or got an account from the operator.
  ///
  /// In en, this message translates to:
  /// **'Closed on {date}: the key got an account another way'**
  String adminSupersededOn(String date);

  /// When the access requests screen cannot get the list from the server.
  ///
  /// In en, this message translates to:
  /// **'The access requests could not be loaded.'**
  String get adminLoadFailed;

  /// Home card of the server's operator while access requests wait.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{A request waits for an answer.} other{{count} requests wait for an answer.}}'**
  String adminCardBody(int count);

  /// Button of the operator's home card: opens the access requests.
  ///
  /// In en, this message translates to:
  /// **'Answer'**
  String get adminCardAction;

  /// Under the access requests entry in Settings: how many requests wait for an answer.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{None waiting} =1{1 waiting} other{{count} waiting}}'**
  String adminWaiting(int count);

  /// Title of the home card of a key whose published relay lists do not name Cladonia.
  ///
  /// In en, this message translates to:
  /// **'Cladonia is missing from the relay lists of {name}'**
  String listsCardTitle(String name);

  /// Body of the home card of a key whose relay lists do not name Cladonia.
  ///
  /// In en, this message translates to:
  /// **'Little of what is addressed to this key reaches Cladonia, so this app cannot notify you of it.'**
  String get listsCardBody;

  /// Button of the relay lists card: opens the dialog that shows the lists to publish.
  ///
  /// In en, this message translates to:
  /// **'Add Cladonia'**
  String get listsCardAction;

  /// Title of the dialog that shows the relay lists to publish.
  ///
  /// In en, this message translates to:
  /// **'Add Cladonia to your relay lists'**
  String get listsDialogTitle;

  /// Top of the relay lists dialog, above the lists.
  ///
  /// In en, this message translates to:
  /// **'Your lists will name these relays. Your key signs them, then they are published on Cladonia, on the relays where lists are looked up, and on your write relays.'**
  String get listsDialogBody;

  /// Heading of the NIP-65 relay list in the relay lists dialog, as on the website.
  ///
  /// In en, this message translates to:
  /// **'Relay list (kind 10002)'**
  String get listsRelayList;

  /// Heading of the NIP-17 relay list in the relay lists dialog, as on the website.
  ///
  /// In en, this message translates to:
  /// **'Direct message relays (kind 10050)'**
  String get listsDmList;

  /// Under a relay of a kind 10002: others write to the key there.
  ///
  /// In en, this message translates to:
  /// **'read'**
  String get listsMarkRead;

  /// Under a relay of a kind 10002: the key writes there.
  ///
  /// In en, this message translates to:
  /// **'write'**
  String get listsMarkWrite;

  /// Under a relay of a kind 10002 with no marker.
  ///
  /// In en, this message translates to:
  /// **'read and write'**
  String get listsMarkBoth;

  /// Under a relay the dialog adds to a list.
  ///
  /// In en, this message translates to:
  /// **'added'**
  String get listsAdded;

  /// Under a list the dialog creates, since no relay holds one.
  ///
  /// In en, this message translates to:
  /// **'No list was found for your key. If it has one that could not be found, this one replaces it.'**
  String get listsNoneWarning;

  /// Button of the relay lists dialog.
  ///
  /// In en, this message translates to:
  /// **'Sign and publish'**
  String get listsConfirm;

  /// Button of the relay lists dialog while the lists are signed and published.
  ///
  /// In en, this message translates to:
  /// **'One moment...'**
  String get listsWorking;

  /// Error of the relay lists dialog: the login is gone.
  ///
  /// In en, this message translates to:
  /// **'This key is no longer logged in on this device.'**
  String get listsFailedLogin;

  /// Error of the relay lists dialog: no signature.
  ///
  /// In en, this message translates to:
  /// **'Your signer refused or did not answer.'**
  String get listsFailedSigner;

  /// Error of the relay lists dialog: nothing was published.
  ///
  /// In en, this message translates to:
  /// **'No relay took the list. Check the connection and try again.'**
  String get listsFailedRelay;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
