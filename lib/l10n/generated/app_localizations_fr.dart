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
      'Sur cladonia.net, ouvrez Appareils dans votre compte et affichez un code d\'appairage. Scannez-le avec cette application, ou ouvrez son lien sur cet appareil.';

  @override
  String get scanCode => 'Scanner un code d\'appairage';

  @override
  String get pasteLink => 'Coller un lien d\'appairage';

  @override
  String get addAccount => 'Ajouter un compte';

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
}
