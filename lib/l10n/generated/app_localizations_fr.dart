// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get appTitle => 'Cladonia';

  @override
  String get noAccountTitle => 'Aucun compte pour l\'instant';

  @override
  String get noAccountBody =>
      'Connectez-vous avec votre clé Nostr pour recevoir ses notifications sur cet appareil. Vous pouvez aussi l\'appairer depuis Appareils sur cladonia.net.';

  @override
  String get scanCode => 'Scanner un code d\'appairage';

  @override
  String get pasteLink => 'Coller un lien d\'appairage';

  @override
  String get addAccount => 'Ajouter un compte';

  @override
  String get logIn => 'Se connecter';

  @override
  String get loggingIn => 'Connexion...';

  @override
  String get loginSignerApp => 'Application de signature';

  @override
  String get loginSignerAppHelp => 'Amber ou une autre application NIP-55';

  @override
  String get loginRemote => 'Signataire distant';

  @override
  String get loginRemoteHelp => 'NIP-46, avec un code ou une adresse bunker';

  @override
  String get loginKey => 'Clé privée';

  @override
  String get loginKeyLabel => 'nsec ou ncryptsec';

  @override
  String get pairFromWebsite => 'Ou appairer depuis cladonia.net';

  @override
  String get loginPasswordLabel => 'Mot de passe du ncryptsec';

  @override
  String get loginKeyNote =>
      'La clé reste sur cet appareil, dans son stockage sécurisé.';

  @override
  String get loginBadKey => 'Ce n\'est pas une clé nsec ou ncryptsec.';

  @override
  String get loginWrongPassword => 'Mot de passe incorrect pour ce ncryptsec.';

  @override
  String get loginScanHelp =>
      'Scannez ce code avec un signataire NIP-46 comme Amber, ou collez-y le lien.';

  @override
  String get loginCopyLink => 'Copier le lien';

  @override
  String get loginLinkCopied => 'Lien copié';

  @override
  String get loginOpenSigner => 'Ouvrir dans une application de signature';

  @override
  String get loginWaitingSigner => 'En attente de votre signataire...';

  @override
  String get loginCodeExpired => 'Aucun signataire n\'a répondu à ce code.';

  @override
  String get loginNewCode => 'Afficher un nouveau code';

  @override
  String get loginHaveBunker => 'J\'ai une adresse bunker';

  @override
  String get loginBunkerLabel => 'Adresse bunker://';

  @override
  String get loginNotBunker => 'Ce n\'est pas une adresse bunker://.';

  @override
  String get loginApproval =>
      'Votre signataire vous demande d\'approuver cette connexion.';

  @override
  String get loginApprovalLink => 'Ouvrir la page d\'approbation';

  @override
  String get loginSignerRefused => 'Votre signataire a refusé la connexion.';

  @override
  String loginSignerRefusedBecause(String reason) {
    return 'Votre signataire a refusé la connexion : $reason';
  }

  @override
  String loginSignerFailed(String reason) {
    return 'Le signataire n\'a pas signé la connexion : $reason';
  }

  @override
  String get loginReplayed =>
      'Cette connexion a déjà servi. Connectez-vous à nouveau.';

  @override
  String get loginClock =>
      'La connexion est datée trop loin de maintenant. Vérifiez l\'horloge de votre appareil et réessayez.';

  @override
  String get joinTitle => 'Rejoindre Cladonia';

  @override
  String get joinIntro =>
      'Cette clé n\'a pas encore de compte sur Cladonia. Les comptes sont gratuits : un membre peut vous inviter, ou vous pouvez en demander un.';

  @override
  String get joinInvitations => 'Invitations';

  @override
  String joinInvitedBy(String name) {
    return '$name vous invite';
  }

  @override
  String get joinInvitationExplain =>
      'Accepter ouvre votre propre compte, avec son propre espace.';

  @override
  String get joinAccept => 'Accepter';

  @override
  String get joinDecline => 'Refuser';

  @override
  String get joinRequestTitle => 'Demander un accès';

  @override
  String get joinRequestLede =>
      'Dites en quelques mots à l\'opérateur qui vous êtes, ou pourquoi vous voulez un compte. Les demandes sont traitées à la main.';

  @override
  String get joinRequestLabel => 'Votre message';

  @override
  String get joinRequestSend => 'Envoyer la demande';

  @override
  String get joinRequestEmpty => 'Écrivez d\'abord quelques mots.';

  @override
  String joinRequestPending(String date) {
    return 'Votre demande a été envoyée le $date. Elle attend une réponse, et cet appareil sera notifié.';
  }

  @override
  String get joinRequestWithdraw => 'Retirer la demande';

  @override
  String joinRequestRefused(String date, String again) {
    return 'Votre demande du $date a été refusée. Vous pourrez redemander à partir du $again.';
  }

  @override
  String joinError(String reason) {
    return 'Le serveur a refusé : $reason';
  }

  @override
  String get joinLoadFailed => 'L\'état de cette clé n\'a pas pu être chargé.';

  @override
  String joinCardTitle(String name) {
    return '$name n\'est pas encore sur Cladonia';
  }

  @override
  String joinCardInvited(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count invitations vous attendent.',
      one: 'Une invitation vous attend.',
    );
    return '$_temp0';
  }

  @override
  String get joinCardPending => 'Votre demande attend une réponse.';

  @override
  String get joinCardRefused => 'Votre demande a été refusée.';

  @override
  String get joinCardNone =>
      'Demandez un compte, ou attendez l\'invitation d\'un membre.';

  @override
  String get joinCardAction => 'Rejoindre';

  @override
  String get joinCardRequest => 'Demander un compte';

  @override
  String get accountNotMember => 'Pas encore sur Cladonia';

  @override
  String get accountsTitle => 'Comptes';

  @override
  String get pairingLinkLabel => 'Lien d\'appairage';

  @override
  String get notAPairingLink => 'Ce n\'est pas un lien d\'appairage Cladonia.';

  @override
  String pairBody(String host) {
    return 'Connecter cet appareil à une clé sur $host ?';
  }

  @override
  String pairOtherServer(String host) {
    return 'Ce lien désigne un autre serveur que cladonia.net. Ne vous connectez que si vous faites confiance à $host.';
  }

  @override
  String get connect => 'Connecter';

  @override
  String get connecting => 'Connexion...';

  @override
  String get cancel => 'Annuler';

  @override
  String get pairErrorExpired =>
      'Ce code a expiré ou a déjà servi. Affichez-en un nouveau sur le site.';

  @override
  String get pairErrorNoAccount =>
      'Cette clé n\'a pas de compte ouvert sur Cladonia.';

  @override
  String get pairErrorTooManyKeys =>
      'Cet appareil a déjà 10 comptes. Retirez-en un d\'abord.';

  @override
  String get pairErrorTooManyDevices =>
      'Cette clé a déjà 10 appareils. Retirez-en un sur le site d\'abord.';

  @override
  String pairErrorOtherServer(String host) {
    return 'Cet appareil est connecté à $host. Retirez ses comptes avant de le connecter à un autre serveur.';
  }

  @override
  String get pairErrorNetwork =>
      'Le serveur est injoignable. Vérifiez la connexion et réessayez.';

  @override
  String pairErrorRefused(String reason) {
    return 'Le serveur a refusé cet appareil : $reason';
  }

  @override
  String accountMenu(String name) {
    return 'Options pour $name';
  }

  @override
  String get removeAccount => 'Retirer de cet appareil';

  @override
  String removeAccountQuestion(String name) {
    return 'Retirer $name de cet appareil ? Ses notifications s\'arrêtent ici, et ses autres appareils gardent les leurs.';
  }

  @override
  String get remove => 'Retirer';

  @override
  String get removeError =>
      'Ce compte n\'a pas pu être retiré. Réessayez plus tard.';

  @override
  String removeUnreachable(String host, String name) {
    return '$host ne répond pas. Retirer quand même $name de cet appareil ? Le serveur oublie un appareil dont il n\'a plus de nouvelles depuis 30 jours.';
  }

  @override
  String get removeAnyway => 'Retirer quand même';

  @override
  String get scannerTitle => 'Scanner un code d\'appairage';

  @override
  String get scannerHint =>
      'Pointez l\'appareil photo vers le code affiché par cladonia.net.';

  @override
  String get close => 'Fermer';

  @override
  String get turnOnLight => 'Allumer la lampe torche';

  @override
  String get turnOffLight => 'Éteindre la lampe torche';

  @override
  String get cameraNeeded =>
      'Autorisez Cladonia à utiliser l\'appareil photo pour scanner le code d\'appairage. Vous pouvez aussi fermer cet écran et coller le lien.';

  @override
  String get allowCamera => 'Autoriser l\'appareil photo';

  @override
  String get openSettings => 'Ouvrir les paramètres';

  @override
  String get noCamera =>
      'Aucun appareil photo n\'est disponible. Fermez cet écran et collez le lien.';

  @override
  String get someone => 'Quelqu\'un';

  @override
  String notifyReply(String name) {
    return '$name a répondu';
  }

  @override
  String notifyMention(String name) {
    return '$name vous a mentionné';
  }

  @override
  String notifyReaction(String name) {
    return '$name a réagi';
  }

  @override
  String notifyArticle(String name) {
    return '$name a publié un article';
  }

  @override
  String notifyLive(String name) {
    return '$name a lancé un live';
  }

  @override
  String notifyRepost(String name) {
    return '$name a republié votre note';
  }

  @override
  String notifyZap(String name, int sats) {
    final intl.NumberFormat satsNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String satsString = satsNumberFormat.format(sats);

    return '$name a zappé $satsString sats';
  }

  @override
  String notifyZapNoAmount(String name) {
    return '$name vous a zappé';
  }

  @override
  String get notifyDm => 'Nouveau message privé';

  @override
  String notifyDmFrom(String name) {
    return 'Message privé de $name';
  }

  @override
  String notifySummary(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nouvelles notifications',
      one: '1 nouvelle notification',
    );
    return '$_temp0';
  }

  @override
  String get notifyTestTitle => 'Notification de test';

  @override
  String get notifyTestBody => 'Les notifications arrivent sur cet appareil.';

  @override
  String notifyInvitation(String name) {
    return '$name vous invite sur Cladonia';
  }

  @override
  String get notifyInvitationBody => 'Ouvrez l\'application pour l\'accepter.';

  @override
  String get notifyWelcome => 'Bienvenue sur Cladonia';

  @override
  String get notifyWelcomeBody =>
      'Votre compte est ouvert. Les notifications de cette clé arrivent désormais ici.';

  @override
  String get notifyRefusal => 'Votre demande de compte a été refusée';

  @override
  String get notifyRefusalBody =>
      'Ouvrez l\'application pour voir quand vous pourrez redemander.';

  @override
  String notifyRequest(String name) {
    return '$name demande un compte';
  }

  @override
  String get notifyVouchBody =>
      'Vous suivez cette personne : vous pouvez la parrainer avec l\'une de vos invitations.';

  @override
  String get notifyUnknown => 'Nouvelle notification';

  @override
  String get notificationChannel => 'Notifications Nostr';

  @override
  String get sendTest => 'Envoyer une notification de test';

  @override
  String get testTooSoon => 'Un test par minute. Réessayez dans un instant.';

  @override
  String get testFailed =>
      'Le test n\'a pas pu être demandé. Vérifiez la connexion.';

  @override
  String get connectionChannel => 'Connexion à Cladonia';

  @override
  String get connectionNoticeTitle => 'En attente de notifications';

  @override
  String get connectionNoticeText =>
      'Aucun distributeur UnifiedPush n\'est installé, donc Cladonia reste connecté.';

  @override
  String get backgroundWarningTitle => 'Les notifications peuvent s\'arrêter';

  @override
  String get backgroundWarningBody =>
      'Sans distributeur UnifiedPush, Cladonia garde sa propre connexion, que l\'optimisation de la batterie d\'Android peut couper.';

  @override
  String get allowInBackground => 'Autoriser en arrière-plan';

  @override
  String get historyEmptyTitle => 'Rien ces 7 derniers jours';

  @override
  String get historyEmptyBody =>
      'Ce qui arrive à vos comptes sur Cladonia s\'affiche ici.';

  @override
  String get historyFailed =>
      'Les notifications n\'ont pas pu être chargées. Vérifiez la connexion.';

  @override
  String get retry => 'Réessayer';

  @override
  String get showOlder => 'Afficher les notifications plus anciennes';

  @override
  String get openNotificationAction => 'Ouvrir';

  @override
  String get muteAccountAction => 'Masquer le compte';

  @override
  String get muteThreadAction => 'Masquer le fil';

  @override
  String muteAccountFailed(String name) {
    return 'Impossible de masquer $name';
  }

  @override
  String get muteThreadFailed => 'Impossible de masquer ce fil';

  @override
  String get muteErrorNetwork => 'Le serveur est injoignable. Réessayez.';

  @override
  String get muteErrorTooMany =>
      'Ce compte masque déjà 1 000 comptes et fils. Retirez-en dans ses réglages.';

  @override
  String muteAccountMenu(String name) {
    return 'Masquer $name';
  }

  @override
  String get muteThreadMenu => 'Masquer ce fil';

  @override
  String mutedAccount(String name) {
    return 'Les notifications de $name sont masquées';
  }

  @override
  String get mutedThread => 'Les notifications de ce fil sont masquées';

  @override
  String get undo => 'Annuler';

  @override
  String get movedToTrash => 'Mis dans votre corbeille sur Cladonia';

  @override
  String get restoreFailed =>
      'Impossible de le ramener. Réessayez depuis votre corbeille sur le site de Cladonia.';

  @override
  String get restoreErrorFull =>
      'Impossible de le ramener : votre boîte de réception sur Cladonia est pleine.';

  @override
  String get deleteMessageAction => 'Supprimer';

  @override
  String get deleteMessageMenu => 'Supprimer ce message';

  @override
  String get deleteMessageTitle => 'Supprimer ce message ?';

  @override
  String get deleteMessageBody =>
      'Il part dans votre corbeille sur Cladonia, où vous pouvez le restaurer pendant un temps, et quitte définitivement vos autres relais de messages privés : vos applications Nostr ne l\'afficheront plus.';

  @override
  String get deleteMessageConfirm => 'Supprimer';

  @override
  String get deleteMessageFailed => 'Impossible de supprimer le message';

  @override
  String get deleteErrorSigner =>
      'Votre signataire n\'a pas signé la suppression.';

  @override
  String get signerWaiting =>
      'En attente de votre signataire. Approuvez-y la demande.';

  @override
  String get removeAction => 'Retirer';

  @override
  String get reportSpamAction => 'Signaler le spam';

  @override
  String get removeMenu => 'Retirer de la boîte de réception';

  @override
  String get reportSpamMenu => 'Signaler comme spam';

  @override
  String get reportSpamTitle => 'Signaler comme spam ?';

  @override
  String reportSpamBody(String name) {
    return 'Il quitte votre boîte de réception sur Cladonia, les notifications de $name sont masquées, et un signalement public part aux modérateurs de Cladonia et sur vos relais.';
  }

  @override
  String get reportSpamConfirm => 'Signaler';

  @override
  String get removeFailed =>
      'Impossible de le retirer de votre boîte de réception';

  @override
  String get reportSpamFailed => 'Impossible de signaler le spam';

  @override
  String get inboxErrorNoLogin =>
      'Connectez-vous avec ce compte dans Cladonia pour signaler ce qu\'il reçoit.';

  @override
  String get inboxErrorSigner => 'Votre signataire n\'a pas signé la demande.';

  @override
  String get unmute => 'Réafficher';

  @override
  String get unmuteFailed => 'Impossible de réafficher. Vérifiez la connexion.';

  @override
  String get settingsShared =>
      'Ces réglages s\'appliquent à tous les appareils de ce compte.';

  @override
  String get settingsLoadFailed =>
      'Les réglages n\'ont pas pu être chargés. Vérifiez la connexion.';

  @override
  String get settingsSaveFailed =>
      'La modification n\'a pas pu être enregistrée. Vérifiez la connexion.';

  @override
  String get settingsTypes => 'Ce qui vous notifie';

  @override
  String get typeReplies => 'Réponses';

  @override
  String get typeMentions => 'Mentions';

  @override
  String get typeZaps => 'Zaps';

  @override
  String get typeDirectMessages => 'Messages privés';

  @override
  String get typeReactions => 'Réactions';

  @override
  String get typeReposts => 'Republications';

  @override
  String get typeArticles => 'Articles des comptes que vous suivez';

  @override
  String get typeLives => 'Lives des comptes que vous suivez';

  @override
  String get sendersTitle => 'Qui peut vous notifier';

  @override
  String get sendersEveryone => 'Tout le monde';

  @override
  String get sendersTrusted =>
      'Les personnes que vous suivez et celles qu\'elles suivent';

  @override
  String get sendersFollows => 'Les personnes que vous suivez';

  @override
  String get sendersNote =>
      'Un appareil où ce compte est connecté trie aussi ses messages privés, car lui seul voit qui les envoie. Ailleurs, et pour les e-mails, tout le monde passe.';

  @override
  String get crowdedTitle => 'Fils bondés';

  @override
  String crowdedLimit(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Jusqu\'à $countString comptes mentionnés',
      one: 'Jusqu\'à 1 compte mentionné',
    );
    return '$_temp0';
  }

  @override
  String get crowdedLimitNote =>
      'Au-delà, un événement ne vous notifie que s\'il vous répond.';

  @override
  String get crowdedField => 'Comptes mentionnés, au plus';

  @override
  String get crowdedRange => 'De 1 à 10 000';

  @override
  String get save => 'Enregistrer';

  @override
  String get mutesTitle => 'Masqués dans Cladonia';

  @override
  String get mutesEmpty =>
      'Rien de masqué pour l\'instant. Chaque notification propose de masquer son expéditeur ou son fil.';

  @override
  String get mutedThreadTitle => 'Fil';

  @override
  String get mutesPublicList =>
      'La liste de masquage publique de ce compte s\'applique aussi. Modifiez-la dans votre client Nostr.';

  @override
  String get deliveryTitle => 'Réception';

  @override
  String get lastNotification => 'Dernière notification reçue';

  @override
  String get lastNotificationNone => 'Aucune pour l\'instant';

  @override
  String get channelTitle => 'Canal';

  @override
  String get channelUnifiedPush => 'UnifiedPush';

  @override
  String channelUnifiedPushThrough(String name) {
    return 'UnifiedPush, par $name';
  }

  @override
  String get channelConnectionBackground =>
      'Sa propre connexion à Cladonia, gardée par un service en arrière-plan';

  @override
  String get channelConnectionWhileOpen =>
      'Sa propre connexion à Cladonia, tant que l\'application tourne';

  @override
  String get channelNone => 'Pas encore choisi';

  @override
  String get connectionConnected => 'Connecté';

  @override
  String get connectionConnecting => 'Connexion...';

  @override
  String get connectionWaiting => 'Reconnexion sous peu';

  @override
  String get connectionStopped => 'Non connecté';

  @override
  String get distributorGeneric => 'Le distributeur';

  @override
  String distributorFailedUnregistered(String name) {
    return '$name a abandonné l\'enregistrement de Cladonia.';
  }

  @override
  String distributorFailedNetwork(String name) {
    return '$name n\'a pas pu enregistrer Cladonia : il n\'avait pas de réseau.';
  }

  @override
  String distributorFailedAction(String name) {
    return '$name attend quelque chose de vous avant de pouvoir livrer. Ouvrez-le et vérifiez qu\'il est configuré.';
  }

  @override
  String distributorFailedVapid(String name) {
    return '$name demande une clé VAPID, que Cladonia n\'envoie pas. Un autre distributeur peut le remplacer.';
  }

  @override
  String distributorFailedInternal(String name) {
    return '$name n\'a pas pu enregistrer Cladonia.';
  }

  @override
  String distributorFailedNoEndpoint(String name) {
    return '$name n\'a pas répondu. Ouvrez-le et vérifiez qu\'il fonctionne.';
  }

  @override
  String distributorFailedEndpoint(String name) {
    return '$name a donné une adresse à laquelle Cladonia ne peut pas écrire : elle doit être une adresse HTTPS publique.';
  }

  @override
  String get distributorRetry =>
      'Cladonia redemande chaque fois que vous y revenez.';

  @override
  String get testHint =>
      'Une notification de test passe par le même canal que les autres.';

  @override
  String get testSent =>
      'Demandée. Elle devrait arriver dans quelques secondes.';

  @override
  String get testAccepted =>
      'Acceptée par le serveur push. Si rien ne s\'affiche, ouvrez votre distributeur et vérifiez qu\'il fonctionne.';

  @override
  String testRefused(int status) {
    return 'Le serveur push de votre distributeur l\'a refusée (erreur $status) : aucune notification ne passe. Vérifiez les réglages du distributeur, ou essayez-en un autre.';
  }

  @override
  String testGivenUp(int status) {
    return 'Le serveur push de votre distributeur ne l\'a pas prise après plusieurs essais (erreur $status). Réessayez plus tard.';
  }

  @override
  String get testUnanswered =>
      'Le serveur push de votre distributeur n\'a pas répondu. Réessayez plus tard.';

  @override
  String get testAddressLost =>
      'Le serveur push ne connaît plus cet appareil. Fermez Cladonia puis rouvrez l\'app pour obtenir une nouvelle adresse.';

  @override
  String get noDistributorTitle => 'Aucun distributeur UnifiedPush';

  @override
  String get noDistributorBody =>
      'Cladonia garde sa propre connexion, avec une notification permanente. Un distributeur comme ntfy livre les notifications en consommant moins de batterie.';

  @override
  String get findDistributor => 'Trouver un distributeur';

  @override
  String get devicesTitle => 'Appareils';

  @override
  String get thisDevice => 'Cet appareil';

  @override
  String deviceLastActive(String when) {
    return 'Dernière activité : $when';
  }

  @override
  String removeDeviceQuestion(String name) {
    return 'Retirer $name de ce compte ? Il ne reçoit plus ses notifications.';
  }

  @override
  String get removeDeviceError =>
      'L\'appareil n\'a pas pu être retiré. Réessayez plus tard.';

  @override
  String get devicesNote => 'Un appareil inactif depuis 30 jours est retiré.';

  @override
  String get menuOpen => 'Ouvrir Cladonia';

  @override
  String get menuQuit => 'Quitter Cladonia';

  @override
  String get openAtLogin => 'Ouvrir à l\'ouverture de session';

  @override
  String get openAtLoginNote =>
      'Les notifications n\'arrivent que tant que Cladonia tourne. Fermer sa fenêtre le garde dans la barre des menus.';

  @override
  String get openAtLoginNoteTray =>
      'Les notifications n\'arrivent que tant que Cladonia tourne. Fermer sa fenêtre le garde dans la zone de notification.';

  @override
  String unreadLabel(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Cladonia : $count notifications non lues',
      one: 'Cladonia : 1 notification non lue',
      zero: 'Cladonia',
    );
    return '$_temp0';
  }

  @override
  String get openInTitle => 'Ouvrir dans';

  @override
  String get openInNote =>
      'Les notifications s\'ouvrent dans le client choisi ici. Un message privé ouvre la messagerie du client, ou le client lui-même quand elle n\'a pas de lien.';

  @override
  String get openInSystemApp => 'Ouvre les liens nostr: sur cet appareil';

  @override
  String get openInApp => 'Application';

  @override
  String openInAppOrWeb(String host) {
    return 'Application, ou $host';
  }

  @override
  String get openInCustom => 'Lien personnalisé';

  @override
  String get openInCustomNote => 'Votre propre format de lien';

  @override
  String get openInCustomEdit => 'Modifier le lien personnalisé';

  @override
  String get openInCustomEvent => 'Lien vers un événement';

  @override
  String openInCustomFormat(String nevent, String note, String hex) {
    return '$nevent, $note ou $hex y désigne l\'événement.';
  }

  @override
  String get openInCustomArticle => 'Lien vers un article (facultatif)';

  @override
  String openInCustomArticleFormat(String naddr) {
    return '$naddr y désigne l\'article.';
  }

  @override
  String get openInCustomMessages =>
      'Lien vers les messages privés (facultatif)';

  @override
  String get openInCustomNotLink => 'Ce n\'est pas un lien.';

  @override
  String get openInFallback =>
      'Un événement que le client ne peut pas ouvrir s\'ouvre sur njump.me.';

  @override
  String notifyThread(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notifications dans un fil',
    );
    return '$_temp0';
  }

  @override
  String notifyLine(String title, String body) {
    return '$title : $body';
  }

  @override
  String notifyMore(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Et $count de plus',
    );
    return '$_temp0';
  }

  @override
  String notifyDmCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count nouveaux messages privés',
    );
    return '$_temp0';
  }

  @override
  String notifyDmFromCount(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages privés de $name',
    );
    return '$_temp0';
  }

  @override
  String notifyDmReaction(String name) {
    return '$name a réagi à un message privé';
  }

  @override
  String notifyDmReactionCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count réactions à des messages privés',
    );
    return '$_temp0';
  }

  @override
  String notifyMailFrom(String name) {
    return 'E-mail de $name';
  }

  @override
  String notifyMailFromCount(int count, String name) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count e-mails de $name',
      one: '1 e-mail de $name',
    );
    return '$_temp0';
  }

  @override
  String get settingsTitle => 'Réglages';

  @override
  String get picturesTitle => 'Photos de profil';

  @override
  String get picturesNote =>
      'Désactivées, l\'application n\'en charge aucune : les sites qui les hébergent ne voient jamais cet appareil.';

  @override
  String get languageTitle => 'Langue';

  @override
  String get languageSystem => 'Langue du système';

  @override
  String get languageName => 'Français';

  @override
  String get today => 'Aujourd\'hui';

  @override
  String get yesterday => 'Hier';

  @override
  String get newNotification => 'Nouvelle';

  @override
  String get allAccounts => 'Tous les comptes';

  @override
  String namesTwo(String first, String second) {
    return '$first et $second';
  }

  @override
  String namesMore(String first, String second, int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$first, $second et $count autres',
      one: '$first, $second et 1 autre',
    );
    return '$_temp0';
  }

  @override
  String notifyReactionMany(String names) {
    return '$names ont réagi';
  }

  @override
  String notifyRepostMany(String names) {
    return '$names ont republié votre note';
  }

  @override
  String notifyZapMany(String names, int sats) {
    final intl.NumberFormat satsNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String satsString = satsNumberFormat.format(sats);

    return '$names ont zappé $satsString sats';
  }

  @override
  String notifyZapNoAmountMany(String names) {
    return '$names vous ont zappé';
  }

  @override
  String groupShow(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Voir les $count',
    );
    return '$_temp0';
  }

  @override
  String get groupHide => 'Replier';

  @override
  String get adminTitle => 'Demandes d\'accès';

  @override
  String get adminLede =>
      'Les clés sans compte qui en demandent un, des plus anciennes aux plus récentes. Accepter une demande ouvre un compte à sa clé, avec la même offre que tous les comptes.';

  @override
  String get adminNone => 'Aucune demande n\'attend de réponse.';

  @override
  String adminSent(String date) {
    return 'Envoyée le $date';
  }

  @override
  String get adminProfile => 'Voir le profil';

  @override
  String get adminAccept => 'Accepter';

  @override
  String get adminWorking => 'Un instant...';

  @override
  String get adminRefuse => 'Refuser';

  @override
  String get adminRefuseQuestion => 'Refuser cette demande ?';

  @override
  String adminRefuseQuestionDays(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other:
          'Refuser cette demande ? Cette clé pourra en envoyer une nouvelle dans $days jours.',
      one: 'Refuser cette demande ? Cette clé pourra en envoyer une nouvelle dans 1 jour.',
    );
    return '$_temp0';
  }

  @override
  String get adminGone =>
      'Cette demande n\'attend plus de réponse : elle a été retirée, ou traitée ailleurs.';

  @override
  String get adminHistory => 'Historique';

  @override
  String adminAcceptedOn(String date) {
    return 'Acceptée le $date';
  }

  @override
  String adminRefusedOn(String date) {
    return 'Refusée le $date';
  }

  @override
  String adminWithdrawnOn(String date) {
    return 'Retirée par sa clé le $date';
  }

  @override
  String adminSupersededOn(String date) {
    return 'Close le $date : la clé a obtenu un compte autrement';
  }

  @override
  String get adminLoadFailed =>
      'Les demandes d\'accès n\'ont pas pu être chargées.';

  @override
  String adminCardBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count demandes attendent une réponse.',
      one: 'Une demande attend une réponse.',
    );
    return '$_temp0';
  }

  @override
  String get adminCardAction => 'Répondre';

  @override
  String adminWaiting(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count en attente',
      one: '1 en attente',
      zero: 'Aucune en attente',
    );
    return '$_temp0';
  }

  @override
  String listsCardTitle(String name) {
    return 'Cladonia manque dans les listes de relais de $name';
  }

  @override
  String get listsCardBody =>
      'Peu de ce qui est adressé à cette clé arrive sur Cladonia, et cette application ne peut donc pas vous en notifier.';

  @override
  String get listsCardAction => 'Ajouter Cladonia';

  @override
  String get listsDialogTitle => 'Ajouter Cladonia à vos listes de relais';

  @override
  String get listsDialogBody =>
      'Vos listes nommeront ces relais. Votre clé les signe, puis elles sont publiées sur Cladonia, sur les relais où les listes sont cherchées et sur vos relais d\'écriture.';

  @override
  String get listsRelayList => 'Liste de relais (kind 10002)';

  @override
  String get listsDmList => 'Relais de messages privés (kind 10050)';

  @override
  String get listsMarkRead => 'lecture';

  @override
  String get listsMarkWrite => 'écriture';

  @override
  String get listsMarkBoth => 'lecture et écriture';

  @override
  String get listsAdded => 'ajouté';

  @override
  String get listsNoneWarning =>
      'Aucune liste n\'a été trouvée pour votre clé. Si elle en a une qui n\'a pas pu être trouvée, celle-ci la remplace.';

  @override
  String get listsConfirm => 'Signer et publier';

  @override
  String get listsWorking => 'Un instant...';

  @override
  String get listsFailedLogin =>
      'Cette clé n\'est plus connectée sur cet appareil.';

  @override
  String get listsFailedSigner =>
      'Votre signataire a refusé ou n\'a pas répondu.';

  @override
  String get listsFailedRelay =>
      'Aucun relais n\'a pris la liste. Vérifiez la connexion et réessayez.';
}
