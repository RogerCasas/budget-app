// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Catalan Valencian (`ca`).
class AppLocalizationsCa extends AppLocalizations {
  AppLocalizationsCa([String locale = 'ca']) : super(locale);

  @override
  String get appTitle => 'Pressupost';

  @override
  String get previousMonth => 'Mes anterior';

  @override
  String get nextMonth => 'Mes següent';

  @override
  String get settings => 'Configuració';

  @override
  String get add => 'Afegeix';

  @override
  String get income => 'Ingressos';

  @override
  String get expenses => 'Despeses';

  @override
  String get balance => 'Balanç';

  @override
  String overBudgetBy(String category, String amount) {
    return '⚠ $category: $amount per sobre del pressupost';
  }

  @override
  String budgetUsedShort(String category, int percent) {
    return '$category: $percent % del pressupost utilitzat';
  }

  @override
  String get noEntriesThisMonth => 'Encara no hi ha moviments aquest mes.';

  @override
  String get openError =>
      'No s\'han pogut obrir les teves dades de manera segura.';

  @override
  String get openKeyMissing =>
      'Les teves dades continuen en aquest dispositiu, però no s\'ha pogut llegir la clau que les desbloqueja. No s\'ha canviat res. Reinicia el telèfon i torna a obrir l\'app. Si continua passant, reinstal·la l\'app i restaura la teva última còpia de seguretat.';

  @override
  String addedRecurring(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'S\'han afegit $count moviments periòdics',
      one: 'S\'ha afegit 1 moviment periòdic',
    );
    return '$_temp0';
  }

  @override
  String get tabEntries => 'Moviments';

  @override
  String get tabBudgets => 'Pressupostos';

  @override
  String get tabCharts => 'Gràfics';

  @override
  String get tabRecurring => 'Periòdics';

  @override
  String get pickCategory => 'Tria una categoria';

  @override
  String budgetOverSnack(
    String category,
    int percent,
    String spent,
    String limit,
  ) {
    return '$category: pressupost superat ($percent %, $spent de $limit)';
  }

  @override
  String budgetUsedSnack(String category, int percent) {
    return '$category: $percent % del pressupost mensual utilitzat';
  }

  @override
  String get takePhoto => 'Fes una foto';

  @override
  String get choosePhoto => 'Tria una foto';

  @override
  String get scanCheck => 'Revisa els valors, tria una categoria i desa.';

  @override
  String get scanUnreadable =>
      'No s\'ha pogut llegir aquest tiquet. Introdueix-lo a mà.';

  @override
  String get scanFailed => 'No s\'ha pogut llegir la foto. Torna-ho a provar.';

  @override
  String scanFailedCode(String message, String code) {
    return '$message ($code)';
  }

  @override
  String get deleteEntryQuestion => 'Vols eliminar aquest moviment?';

  @override
  String get editEntry => 'Edita el moviment';

  @override
  String get newEntry => 'Nou moviment';

  @override
  String get scanReceipt => 'Escaneja el tiquet';

  @override
  String get delete => 'Elimina';

  @override
  String get category => 'Categoria';

  @override
  String get noteOptional => 'Nota (opcional)';

  @override
  String get save => 'Desa';

  @override
  String get amount => 'Import';

  @override
  String get amountInvalid => 'Introdueix un import entre 0,01 i 1.000.000 €';

  @override
  String get expense => 'Despesa';

  @override
  String get incomeOne => 'Ingrés';

  @override
  String get cancel => 'Cancel·la';

  @override
  String budgetsTitle(String month) {
    return 'Pressupostos · $month';
  }

  @override
  String get allBudgets => 'Tots els pressupostos';

  @override
  String spentOfLimit(String spent, String limit) {
    return '$spent\nde $limit';
  }

  @override
  String get budgetsIntro =>
      'Toca una categoria per posar-li un límit mensual. Rebràs un avís al 80 % i si el superes.';

  @override
  String categoryBudgetTitle(String category) {
    return 'Pressupost mensual: $category';
  }

  @override
  String get limit => 'Límit';

  @override
  String get remove => 'Treu';

  @override
  String noBudgetSpent(String amount) {
    return 'Sense pressupost · $amount gastat';
  }

  @override
  String get everyWeek => 'Cada setmana';

  @override
  String get everyMonth => 'Cada mes';

  @override
  String get everyYear => 'Cada any';

  @override
  String get recurringIntro =>
      'Afegeix despeses i ingressos que es repeteixen, com el lloguer o la nòmina. S\'afegeixen als teus moviments automàticament en la seva data.';

  @override
  String frequencyNext(String frequency, String date) {
    return '$frequency · proper $date';
  }

  @override
  String get stopRecurringQuestion =>
      'Vols aturar aquest moviment periòdic? Els que ja s\'han afegit es mantenen.';

  @override
  String get editRecurring => 'Edita el periòdic';

  @override
  String get newRecurring => 'Nou periòdic';

  @override
  String get repeats => 'Es repeteix';

  @override
  String get scheduleFixed => 'Fixa un cop afegits moviments';

  @override
  String get recurringName => 'Nom (p. ex. Lloguer, Netflix)';

  @override
  String get spendingByCategory => 'Despesa per categoria';

  @override
  String get incomeVsExpenses => 'Ingressos vs. despeses';

  @override
  String monthsShort(int count) {
    return '$count m';
  }

  @override
  String get noExpensesThisMonth => 'No hi ha despeses aquest mes.';

  @override
  String get spent => 'Gastat';

  @override
  String monthlyAverage(int count) {
    return 'Mitjana mensual de $count mesos';
  }

  @override
  String avgIncome(String amount) {
    return 'Ingressos: $amount';
  }

  @override
  String avgExpenses(String amount) {
    return 'Despeses: $amount';
  }

  @override
  String avgSaved(String amount) {
    return 'Estalviat: $amount';
  }

  @override
  String avgSavedRate(String amount, int percent) {
    return 'Estalviat: $amount ($percent % dels ingressos)';
  }

  @override
  String get otherCategories => 'Altres categories';

  @override
  String get lockEnableFailed =>
      'No s\'ha pogut activar el bloqueig. Configura primer l\'empremta, la cara o un PIN en aquest dispositiu. (No disponible a Linux.)';

  @override
  String get backupSaved => 'Còpia desada.';

  @override
  String get backupFailed => 'No s\'ha pogut crear la còpia.';

  @override
  String get replaceAllQuestion => 'Vols substituir totes les dades?';

  @override
  String get replaceAllBody =>
      'Tot el que hi ha ara a l\'app se substituirà per la còpia. No es pot desfer.';

  @override
  String get replace => 'Substitueix';

  @override
  String restored(int entries, int categories) {
    return 'S\'han restaurat $entries moviments i $categories categories.';
  }

  @override
  String get restoreFailed => 'No s\'ha pogut restaurar aquesta còpia.';

  @override
  String get security => 'Seguretat';

  @override
  String get appLock => 'Bloqueig de l\'app';

  @override
  String get appLockSubtitle =>
      'Demana l\'empremta o el PIN del dispositiu en obrir l\'app i després d\'1 minut en segon pla';

  @override
  String get backupSection => 'Còpia de seguretat';

  @override
  String get createBackup => 'Crea una còpia xifrada';

  @override
  String get createBackupSubtitle =>
      'Protegida amb contrasenya. Desa-la on vulguis, p. ex. Google Drive o el teu ordinador.';

  @override
  String get restoreBackup => 'Restaura una còpia';

  @override
  String get restoreBackupSubtitle => 'Substitueix totes les dades de l\'app';

  @override
  String get backupPassword => 'Contrasenya de la còpia';

  @override
  String get enterBackupPassword => 'Introdueix la contrasenya de la còpia';

  @override
  String backupPasswordHint(int min) {
    return 'Fes servir almenys $min caràcters i desa-la al teu gestor de contrasenyes. Sense ella la còpia no es podrà obrir mai, ni tan sols nosaltres.';
  }

  @override
  String get password => 'Contrasenya';

  @override
  String passwordMin(int min) {
    return 'Almenys $min caràcters';
  }

  @override
  String get enterPassword => 'Introdueix la contrasenya';

  @override
  String get repeatPassword => 'Repeteix la contrasenya';

  @override
  String get passwordsMismatch => 'Les contrasenyes no coincideixen';

  @override
  String get ok => 'D\'acord';

  @override
  String get appLocked => 'Pressupost està bloquejat';

  @override
  String get unlock => 'Desbloqueja';

  @override
  String get unlockReason => 'Desbloqueja Pressupost';

  @override
  String get language => 'Idioma';

  @override
  String get languageSystem => 'Idioma del dispositiu';

  @override
  String get errNotBackup => 'Aquest fitxer no és una còpia de Pressupost.';

  @override
  String get errNewerVersion =>
      'Aquesta còpia es va fer amb una versió més nova de l\'app.';

  @override
  String get errDifferentVersion =>
      'Aquesta còpia es va fer amb una altra versió de l\'app.';

  @override
  String get errDamaged => 'El fitxer de còpia està malmès.';

  @override
  String get errWrongPassword =>
      'Contrasenya incorrecta o fitxer de còpia malmès.';

  @override
  String get errTooBig => 'El fitxer és massa gran per ser una còpia.';

  @override
  String get errInvalidContents => 'El contingut de la còpia no és vàlid.';

  @override
  String get catGroceries => 'Supermercat';

  @override
  String get catEatingOut => 'Restaurants';

  @override
  String get catHousing => 'Habitatge';

  @override
  String get catBills => 'Factures i subministraments';

  @override
  String get catTransport => 'Transport';

  @override
  String get catHealth => 'Salut';

  @override
  String get catShopping => 'Compres';

  @override
  String get catLeisure => 'Oci';

  @override
  String get catEducation => 'Formació';

  @override
  String get catInvestment => 'Inversió';

  @override
  String get catShared => 'Compartit';

  @override
  String get backToTop => 'Torna a dalt';

  @override
  String amountPreview(String percent, String income) {
    return '$percent % dels ingressos d\'aquest mes ($income)';
  }

  @override
  String get catSport => 'Esport';

  @override
  String get categoriesTile => 'Categories';

  @override
  String get categoriesTileSubtitle => 'Tria quines categories es mostren';

  @override
  String get categoriesIntro =>
      'Toca una categoria per canviar-ne el nom o la icona. Les categories desactivades no surten en afegir moviments, periòdics o pressupostos. Els moviments anteriors les conserven.';

  @override
  String get categoryLastOne =>
      'Deixa almenys una categoria activa de cada tipus.';

  @override
  String get sortBy => 'Ordena per';

  @override
  String get sortNextFirst => 'Propera data: la més propera primer';

  @override
  String get sortNextLast => 'Propera data: la més llunyana primer';

  @override
  String get sortAmountHigh => 'Import: de més gran a més petit';

  @override
  String get sortAmountLow => 'Import: de més petit a més gran';

  @override
  String get sortName => 'Nom (A–Z)';

  @override
  String get catOther => 'Altres';

  @override
  String get catSalary => 'Nòmina';

  @override
  String get catOtherIncome => 'Altres ingressos';

  @override
  String get about => 'Quant a';

  @override
  String get licenses => 'Llicències de codi obert';

  @override
  String get licensesSubtitle =>
      'Gratuïta i de codi obert, amb llicència Apache 2.0.';

  @override
  String get dateLabel => 'Data';

  @override
  String get firstDateLabel => 'Primera data';

  @override
  String get syncTitle => 'Sincronització';

  @override
  String get syncTile => 'Sincronitza amb els teus dispositius';

  @override
  String get syncTileSubtitle => 'Mòbil i ordinadors a la mateixa wifi, xifrat';

  @override
  String syncListening(String address) {
    return 'Deixa aquesta pantalla oberta mentre els altres dispositius sincronitzen. Aquest ordinador és a $address.';
  }

  @override
  String get syncNoAddress =>
      'Aquest ordinador no està connectat a una xarxa domèstica.';

  @override
  String syncPortBusy(int port) {
    return 'No es poden esperar dispositius al port $port. Tens l\'app oberta dues vegades?';
  }

  @override
  String get syncPairPhone => 'Vincula un mòbil';

  @override
  String get syncPairPhoneSubtitle => 'Mostra un codi QR durant 2 minuts';

  @override
  String get syncPairComputer => 'Vincula amb un ordinador';

  @override
  String get syncPairComputerPhone =>
      'Fes una foto del seu codi QR o escriu la seva adreça';

  @override
  String get syncPairComputerTyped =>
      'Escriu l\'adreça que mostra l\'altre ordinador';

  @override
  String get syncQrTitle => 'Fes una foto d\'aquest codi amb el mòbil';

  @override
  String syncQrHelp(String address) {
    return 'Al mòbil: Configuració › Sincronització › Vincula amb un ordinador. O escriu-hi aquesta adreça: $address';
  }

  @override
  String syncExpiresIn(int seconds) {
    return 'El codi funciona $seconds segons més';
  }

  @override
  String get syncExpired => 'El codi ha caducat.';

  @override
  String get syncNewCode => 'Codi nou';

  @override
  String syncConfirmTitle(String name) {
    return 'Vincular amb $name?';
  }

  @override
  String syncConfirmBody(String name) {
    return 'Accepta només si $name mostra aquest mateix codi:';
  }

  @override
  String get syncAccept => 'Vincula';

  @override
  String get syncPhoto => 'Fes una foto del codi QR';

  @override
  String get syncTypeAddress => 'Escriu l\'adreça';

  @override
  String get syncAddressLabel => 'Adreça de l\'ordinador';

  @override
  String get syncPortLabel => 'Port';

  @override
  String get syncAddressInvalid =>
      'Escriu una adreça de la xarxa domèstica, com ara 192.168.1.23';

  @override
  String get syncPortInvalid => 'Escriu un número de l\'1 al 65535';

  @override
  String get syncConnect => 'Connecta';

  @override
  String get syncCompareTitle => 'Compara els codis';

  @override
  String get syncCompareBody => 'L\'altre ordinador mostra aquest codi?';

  @override
  String get syncCodesMatch => 'Sí, coincideixen';

  @override
  String get syncCodesDiffer => 'No';

  @override
  String get syncWaiting => 'Accepta la vinculació a l\'ordinador…';

  @override
  String syncPaired(String name) {
    return 'Vinculat amb $name';
  }

  @override
  String get syncPairFailed =>
      'La vinculació ha fallat. Mostra un codi nou a l\'ordinador i torna-ho a provar.';

  @override
  String get syncQrNotFound =>
      'No s\'ha trobat cap codi a la foto. Prova-ho una mica més a prop.';

  @override
  String get syncDevices => 'Dispositius vinculats';

  @override
  String get syncNoDevices => 'Encara no hi ha dispositius vinculats.';

  @override
  String get syncNow => 'Sincronitza ara';

  @override
  String syncAt(String address) {
    return 'A $address';
  }

  @override
  String get syncConnectsHere => 'Es connecta a aquest ordinador';

  @override
  String get syncForget => 'Oblida';

  @override
  String syncForgetTitle(String name) {
    return 'Vols oblidar $name?';
  }

  @override
  String syncForgetBody(String name) {
    return 'Els dos dispositius deixaran de sincronitzar. Les dades que ja té cadascun s\'hi queden.\n\n$name continuarà mostrant aquest dispositiu fins que també l\'oblidis allà.';
  }

  @override
  String syncUnreachable(String name) {
    return 'No s\'ha pogut connectar amb $name. Obre-hi l\'app (amb la sincronització automàtica activada) o la seva pantalla de sincronització, i comprova que tots dos són a la mateixa wifi.';
  }

  @override
  String get syncFailed =>
      'La sincronització ha fallat. Torna-ho a provar o torna a vincular els dispositius.';

  @override
  String syncDone(String name, int sent, int received) {
    return 'Sincronitzat amb $name: $sent enviats, $received rebuts';
  }

  @override
  String syncReceived(String name, int count) {
    return '$name ha sincronitzat: $count canvis rebuts';
  }

  @override
  String get dayRuleLabel => 'Quin dia';

  @override
  String get dayRuleSame => 'El mateix dia que la primera data';

  @override
  String get dayRuleFirstDay => 'Dia 1 del mes';

  @override
  String get dayRuleMidMonth => 'Dia 15 del mes';

  @override
  String get dayRuleLastDay => 'Últim dia del mes';

  @override
  String get dayRuleFirstWorkingDay => 'Primer dia laborable del mes (dl.–dv.)';

  @override
  String get dayRuleLastWorkingDay => 'Últim dia laborable del mes (dl.–dv.)';

  @override
  String dayRuleFirstWeekday(String weekday) {
    return 'Primer $weekday del mes';
  }

  @override
  String dayRuleSecondWeekday(String weekday) {
    return 'Segon $weekday del mes';
  }

  @override
  String dayRuleThirdWeekday(String weekday) {
    return 'Tercer $weekday del mes';
  }

  @override
  String dayRuleFourthWeekday(String weekday) {
    return 'Quart $weekday del mes';
  }

  @override
  String dayRuleLastWeekday(String weekday) {
    return 'Últim $weekday del mes';
  }

  @override
  String get ruleWeekdayLabel => 'Dia de la setmana';

  @override
  String get startingFromLabel => 'A partir de';

  @override
  String firstEntryOn(String date) {
    return 'Primer moviment: $date';
  }

  @override
  String frequencyWithRule(String frequency, String rule) {
    return '$frequency ($rule)';
  }

  @override
  String get budgetAmountMode => 'Import';

  @override
  String get budgetPercentMode => '% d\'ingressos';

  @override
  String get percentLabel => 'Percentatge dels ingressos del mes';

  @override
  String get percentInvalid => 'Escriu un percentatge del 0,01 al 100';

  @override
  String percentPreview(String amount, String income) {
    return '$amount aquest mes, de $income d\'ingressos';
  }

  @override
  String get percentHelp =>
      'Tots els ingressos del mes, inclosos els periòdics que encara han d\'arribar.';

  @override
  String get budgetNoIncomeYet => 'Encara no hi ha ingressos aquest mes';

  @override
  String categoryWithPercent(String name, String percent) {
    return '$name · $percent %';
  }

  @override
  String get updatesSection => 'Actualitzacions';

  @override
  String get searchUpdates => 'Cerca actualitzacions';

  @override
  String thisVersion(String version) {
    return 'Aquesta versió: $version';
  }

  @override
  String get devBuild => 'versió de desenvolupament';

  @override
  String get autoUpdates => 'Cerca actualitzacions automàticament';

  @override
  String get autoUpdatesSubtitle =>
      'Un cop al dia, en obrir l\'app. Només contacta amb GitHub i no envia res sobre tu.';

  @override
  String updateAvailable(String version) {
    return 'La versió $version està disponible';
  }

  @override
  String get updateAvailableBody =>
      'El navegador obrirà la pàgina de baixada. Instal·la el fitxer del teu dispositiu sobre l\'app actual: les teves dades es mantenen.';

  @override
  String get updateDownload => 'Baixa';

  @override
  String upToDate(String version) {
    return 'Tens l\'última versió ($version).';
  }

  @override
  String get noRelease =>
      'No s\'ha trobat cap versió publicada. Mentre el repositori sigui privat, l\'app no les pot veure.';

  @override
  String get checkFailed =>
      'No s\'han pogut cercar actualitzacions. Comprova la connexió a internet i torna-ho a provar.';

  @override
  String get syncAutoTitle => 'Sincronització automàtica';

  @override
  String get syncAutoPhone =>
      'Amb l\'app oberta: sincronitza en obrir-la, uns segons després de cada canvi i cada 15 minuts. L\'app de l\'ordinador també ha d\'estar oberta.';

  @override
  String get syncAutoComputer =>
      'Amb l\'app oberta, encara que estigui minimitzada, el mòbil pot sincronitzar amb aquest ordinador sense obrir aquesta pantalla';

  @override
  String get syncAllSubtitle => 'Amb tots els ordinadors aparellats, ara';

  @override
  String get syncAllNone =>
      'Encara no hi ha cap ordinador aparellat. Aparella\'n un a Sincronitza amb els teus dispositius.';

  @override
  String syncAllDone(int count) {
    return 'Sincronitzat: $count canvis rebuts';
  }

  @override
  String get sortCustom => 'El meu ordre';

  @override
  String get dragToReorder => 'Arrossega ≡ per posar-los en el teu ordre.';

  @override
  String get categoryNew => 'Categoria nova';

  @override
  String get categoryEdit => 'Edita la categoria';

  @override
  String get categoryName => 'Nom';

  @override
  String get categoryNameEmpty => 'Escriu un nom';

  @override
  String get categoryIcon => 'Icona';

  @override
  String get categoryColor => 'Color';

  @override
  String get syncWaitingCode =>
      'A l\'ordinador, comprova que mostra aquest mateix codi i prem Vincula:';

  @override
  String syncForgotten(String name) {
    return 'Has oblidat $name. Recorda oblidar també aquest dispositiu a $name.';
  }

  @override
  String get appearance => 'Aparença';

  @override
  String get themeSystem => 'Dispositiu';

  @override
  String get themeLight => 'Clar';

  @override
  String get themeDark => 'Fosc';

  @override
  String get accentGreen => 'Verd';

  @override
  String get accentTeal => 'Turquesa';

  @override
  String get accentBlue => 'Blau';

  @override
  String get accentIndigo => 'Índigo';

  @override
  String get accentPurple => 'Lila';

  @override
  String get accentOrange => 'Taronja';

  @override
  String get tabShared => 'Compartit';

  @override
  String sharedWith(String name) {
    return 'Compartit amb $name';
  }

  @override
  String get paidByLabel => 'Pagat per';

  @override
  String get paidByMe => 'Jo';

  @override
  String get splitLabel => 'Repartiment';

  @override
  String get splitHalf => 'A mitges';

  @override
  String splitForName(String name) {
    return 'Tot per a $name';
  }

  @override
  String get splitForMe => 'Tot per a mi';

  @override
  String get splitCustom => 'Personalitzat';

  @override
  String get payerPartLabel => 'Part de qui paga (%)';

  @override
  String get sharePercentInvalid => 'Escriu un % de 0 a 100';

  @override
  String owesYou(String name, String amount) {
    return '$name et deu $amount';
  }

  @override
  String youOwe(String name, String amount) {
    return 'Deus $amount a $name';
  }

  @override
  String get allSquare => 'Esteu en paus';

  @override
  String get settleUp => 'Saldar comptes';

  @override
  String settleYouPay(String name, String amount) {
    return 'Vols registrar que has pagat $amount a $name?';
  }

  @override
  String settleTheyPay(String name, String amount) {
    return 'Vols registrar que $name t\'ha pagat $amount?';
  }

  @override
  String get paidByYou => 'Pagat per tu';

  @override
  String paidByName(String name) {
    return 'Pagat per $name';
  }

  @override
  String yourPart(String amount) {
    return 'La teva part: $amount';
  }

  @override
  String get noSharedYet =>
      'Encara no hi ha despeses compartides. Activa «Compartit» quan afegeixis una despesa.';

  @override
  String get noPartnerYet =>
      'Vincula\'t amb la persona amb qui comparteixes despeses: la teva parella, algú amb qui convius, un amic… Només viatgen entre els vostres mòbils les despeses que compartiu; la resta continua sent privada.';

  @override
  String get sharedCategoryLocked =>
      'Les despeses compartides fan servir aquesta categoria, així que sempre està activa';

  @override
  String get deleteSharedQuestion =>
      'Vols esborrar aquesta despesa compartida als dos mòbils?';

  @override
  String get editShared => 'Editar despesa compartida';

  @override
  String get pairPartner => 'Vincula amb algú';

  @override
  String get partnerYourName => 'El teu nom (el veurà l\'altra persona)';

  @override
  String get partnerShowCode => 'Mostra el meu codi';

  @override
  String get partnerLetPhoto =>
      'Deixa que l\'altra persona faci una foto d\'aquest codi amb l\'app.';

  @override
  String get partnerTakePhoto => 'Fotografia el seu codi';

  @override
  String partnerCompare(String name, String code) {
    return 'Comprova que el mòbil de $name mostra el mateix codi: $code';
  }

  @override
  String get partnerCodesMatch => 'Els codis coincideixen';

  @override
  String partnerPaired(String name) {
    return 'Vinculat amb $name';
  }

  @override
  String get partnerPhoneOnly =>
      'La vinculació per a despeses compartides es fa des del mòbil. Després el portàtil rep les despeses compartides en sincronitzar.';

  @override
  String get partnerNoCode =>
      'No s\'ha trobat cap codi de vinculació a la foto';

  @override
  String get partnerSelf => 'Aquest és el teu propi codi';

  @override
  String get partnerLinkElsewhere =>
      'Enviar i importar actualitzacions es fa des del mòbil vinculat.';

  @override
  String get sendUpdate => 'Envia l\'actualització';

  @override
  String get importUpdate => 'Importa l\'actualització';

  @override
  String updateImported(int count) {
    return 'Actualització importada ($count canvis)';
  }

  @override
  String get updateUnreadable =>
      'Aquest fitxer no és una actualització de la persona amb qui comparteixes, o està malmès';

  @override
  String get updateNewer =>
      'Aquesta actualització ve d\'una versió més nova de l\'app. Actualitza l\'app primer.';

  @override
  String get updateInvalid =>
      'Aquesta actualització conté dades no vàlides; no s\'ha canviat res';

  @override
  String get updateTooBig =>
      'Aquest fitxer és massa gran per ser una actualització';

  @override
  String get updateSaved => 'Actualització desada';

  @override
  String get unpairPartner => 'Desvincula';

  @override
  String unpairQuestion(String name) {
    return 'Vols desvincular-te de $name? Les despeses compartides es queden com a historial; us podeu tornar a vincular.';
  }

  @override
  String get meetTitle => 'Intercanvia en persona';

  @override
  String get meetIntro =>
      'Quan sigueu junts, intercanvieu les actualitzacions directament, sense fitxers. Els dos mòbils han d\'estar a la mateixa wifi, o un amb el punt d\'accés activat i l\'altre connectat a ell. Un mòbil mostra el seu codi i l\'altre el fotografia.';

  @override
  String meetWaiting(String name) {
    return 'Deixa aquesta pantalla oberta. Al mòbil de $name: Compartit › Intercanvia en persona › Fotografia el seu codi.';
  }

  @override
  String get meetNoNetwork =>
      'Aquest mòbil no és a cap wifi ni punt d\'accés. Connecta els dos mòbils a la mateixa wifi, o activa el punt d\'accés d\'aquest mòbil i connecta-hi l\'altre.';

  @override
  String get meetNoCode => 'No s\'ha trobat cap codi d\'intercanvi a la foto';

  @override
  String meetDone(String name) {
    return 'Al dia amb $name.';
  }

  @override
  String meetReceived(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Han arribat $count canvis.',
      one: 'Ha arribat 1 canvi.',
      zero: 'No ha arribat res de nou.',
    );
    return '$_temp0';
  }

  @override
  String get meetUnreachable =>
      'No s\'ha pogut connectar amb l\'altre mòbil. Comprova que tots dos siguin a la mateixa wifi o punt d\'accés i que el seu codi encara sigui a la pantalla.';

  @override
  String get meetWrongPhone =>
      'Aquest codi és d\'un mòbil amb el qual no estàs vinculat.';

  @override
  String get meetInterrupted =>
      'La connexió s\'ha tallat abans d\'acabar l\'intercanvi. Torna-ho a provar.';

  @override
  String get meetClose => 'Fet';

  @override
  String get updateInstall => 'Actualitza';

  @override
  String get updateInstallBody =>
      'L\'app baixa la versió nova i la comprova; després Android et demana que la instal·lis. Les teves dades es mantenen.';

  @override
  String get updateDownloading =>
      'S\'està baixant i comprovant l\'actualització…';

  @override
  String get updateHandingOver =>
      'S\'està lliurant l\'actualització a Android…';

  @override
  String get updateConfirmOnAndroid =>
      'Ara Android et demanarà que confirmis l\'actualització. Budget es tanca mentre s\'instal·la: torna-la a obrir quan Android digui que ha acabat. Les teves dades es mantenen.';

  @override
  String get updateInstalling =>
      'S\'està instal·lant l\'actualització… Budget es pot tancar o reiniciar sola mentre Android la substitueix.';

  @override
  String get updateAllowInstall =>
      'Primer permet que Budget instal·li actualitzacions: activa «Permet d\'aquesta font» a la pàgina que s\'acaba d\'obrir, torna i toca Actualitza de nou.';

  @override
  String get updateInstallFailed =>
      'No s\'ha pogut baixar l\'actualització o no ha passat la comprovació. Pots baixar-la al navegador.';

  @override
  String sharedSavedHint(String name) {
    return 'Desat. $name ho veurà quan intercanvieu actualitzacions (pestanya Compartit).';
  }

  @override
  String exchangeExplain(String name) {
    return 'Les despeses compartides es queden en aquest mòbil fins que les intercanviïs amb $name. Si sou junts a la mateixa wifi, intercanvieu en persona; si no, envia un fitxer amb qualsevol app.';
  }

  @override
  String get sendAsFile => 'Envia com a fitxer';

  @override
  String importFile(String name) {
    return 'Obre un fitxer de $name';
  }

  @override
  String get updateHide => 'Amaga';

  @override
  String get updateCancelled =>
      'Actualització cancel·lada. Pots tornar-ho a provar quan vulguis.';

  @override
  String get updateBlocked =>
      'Android no ha permès l\'actualització. Potser tens activada una protecció com el Bloquejador automàtic de Samsung: desactiva-la un moment i torna a tocar Actualitza, o baixa-la al navegador.';

  @override
  String get updateNoSpace =>
      'No hi ha prou espai lliure al mòbil per a l\'actualització. Allibera espai i torna a tocar Actualitza.';

  @override
  String get updateFailedAndroid =>
      'Android no ha pogut instal·lar l\'actualització. Torna a tocar Actualitza, o baixa-la al navegador.';

  @override
  String get openedFileNotPaired =>
      'És un fitxer d\'actualització d\'una parella, però aquest mòbil encara no està emparellat amb ningú. Emparella primer a la pestanya Compartit.';

  @override
  String get updateNotifChannel => 'Actualitzacions de l\'app';

  @override
  String updateNotifTitle(String version) {
    return 'Actualitzant Budget a la $version';
  }

  @override
  String get updateNotifDownloading => 'Baixant…';

  @override
  String get updateNotifConfirm => 'Confirma l\'actualització a la pantalla';

  @override
  String get updateNotifInstalling => 'Instal·lant… desapareixerà quan acabi';

  @override
  String get updateNotifFailed => 'Budget no s\'ha actualitzat';

  @override
  String get updateNotifSeeWhy => 'Obre Budget per veure per què.';

  @override
  String meetSearching(String name) {
    return 'Buscant el mòbil de $name… Obre també «Intercanvia en persona» en aquell, a la mateixa wifi. Triga uns segons.';
  }

  @override
  String get meetOrQr =>
      'No us trobeu (una altra xarxa, un punt d\'accés)? Feu servir un codi QR:';
}
