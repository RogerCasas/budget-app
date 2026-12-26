// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Budget';

  @override
  String get previousMonth => 'Previous month';

  @override
  String get nextMonth => 'Next month';

  @override
  String get settings => 'Settings';

  @override
  String get add => 'Add';

  @override
  String get income => 'Income';

  @override
  String get expenses => 'Expenses';

  @override
  String get balance => 'Balance';

  @override
  String overBudgetBy(String category, String amount) {
    return '⚠ $category: over budget by $amount';
  }

  @override
  String budgetUsedShort(String category, int percent) {
    return '$category: $percent % of budget used';
  }

  @override
  String get noEntriesThisMonth => 'No entries this month yet.';

  @override
  String get openError => 'Could not open your data safely.';

  @override
  String get openKeyMissing =>
      'Your data is still on this device, but the key that unlocks it could not be read. Nothing has been changed. Restart the phone and open the app again. If this keeps happening, reinstall the app and restore your latest backup.';

  @override
  String addedRecurring(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Added $count recurring entries',
      one: 'Added 1 recurring entry',
    );
    return '$_temp0';
  }

  @override
  String get tabEntries => 'Entries';

  @override
  String get tabBudgets => 'Budgets';

  @override
  String get tabCharts => 'Charts';

  @override
  String get tabRecurring => 'Recurring';

  @override
  String get pickCategory => 'Pick a category';

  @override
  String budgetOverSnack(
    String category,
    int percent,
    String spent,
    String limit,
  ) {
    return '$category: over budget ($percent %, $spent of $limit)';
  }

  @override
  String budgetUsedSnack(String category, int percent) {
    return '$category: $percent % of the monthly budget used';
  }

  @override
  String get takePhoto => 'Take a photo';

  @override
  String get choosePhoto => 'Choose a photo';

  @override
  String get scanCheck => 'Check the values, pick a category and save.';

  @override
  String get scanUnreadable => 'Couldn\'t read this receipt. Enter it by hand.';

  @override
  String get scanFailed => 'Couldn\'t read the photo. Try again.';

  @override
  String scanFailedCode(String message, String code) {
    return '$message ($code)';
  }

  @override
  String get deleteEntryQuestion => 'Delete this entry?';

  @override
  String get editEntry => 'Edit entry';

  @override
  String get newEntry => 'New entry';

  @override
  String get scanReceipt => 'Scan receipt';

  @override
  String get delete => 'Delete';

  @override
  String get category => 'Category';

  @override
  String get noteOptional => 'Note (optional)';

  @override
  String get save => 'Save';

  @override
  String get amount => 'Amount';

  @override
  String get amountInvalid => 'Enter an amount between 0,01 and 1.000.000 €';

  @override
  String get expense => 'Expense';

  @override
  String get incomeOne => 'Income';

  @override
  String get cancel => 'Cancel';

  @override
  String budgetsTitle(String month) {
    return 'Budgets · $month';
  }

  @override
  String get allBudgets => 'All budgets';

  @override
  String spentOfLimit(String spent, String limit) {
    return '$spent\nof $limit';
  }

  @override
  String get budgetsIntro =>
      'Tap a category to give it a monthly limit. You\'ll get a warning at 80 % and when you go over.';

  @override
  String categoryBudgetTitle(String category) {
    return '$category monthly budget';
  }

  @override
  String get limit => 'Limit';

  @override
  String get remove => 'Remove';

  @override
  String noBudgetSpent(String amount) {
    return 'No budget · $amount spent';
  }

  @override
  String get everyWeek => 'Every week';

  @override
  String get everyMonth => 'Every month';

  @override
  String get everyYear => 'Every year';

  @override
  String get recurringIntro =>
      'Add bills and income that repeat, like rent or your salary. They are added to your entries automatically on their date.';

  @override
  String frequencyNext(String frequency, String date) {
    return '$frequency · next $date';
  }

  @override
  String get stopRecurringQuestion =>
      'Stop this recurring entry? Entries already added stay.';

  @override
  String get editRecurring => 'Edit recurring';

  @override
  String get newRecurring => 'New recurring';

  @override
  String get repeats => 'Repeats';

  @override
  String get scheduleFixed => 'Fixed once entries were added';

  @override
  String get recurringName => 'Name (e.g. Rent, Netflix)';

  @override
  String get spendingByCategory => 'Spending by category';

  @override
  String get incomeVsExpenses => 'Income vs expenses';

  @override
  String monthsShort(int count) {
    return '$count m';
  }

  @override
  String get noExpensesThisMonth => 'No expenses this month.';

  @override
  String get spent => 'Spent';

  @override
  String monthlyAverage(int count) {
    return 'Monthly average over $count months';
  }

  @override
  String avgIncome(String amount) {
    return 'Income: $amount';
  }

  @override
  String avgExpenses(String amount) {
    return 'Expenses: $amount';
  }

  @override
  String avgSaved(String amount) {
    return 'Saved: $amount';
  }

  @override
  String avgSavedRate(String amount, int percent) {
    return 'Saved: $amount ($percent % of income)';
  }

  @override
  String get otherCategories => 'Other categories';

  @override
  String get lockEnableFailed =>
      'Could not turn on the lock. Set up a fingerprint, face or PIN sign-in on this device first. (Not available on Linux.)';

  @override
  String get backupSaved => 'Backup saved.';

  @override
  String get backupFailed => 'Could not create the backup.';

  @override
  String get replaceAllQuestion => 'Replace all data?';

  @override
  String get replaceAllBody =>
      'Everything currently in the app will be replaced by the backup. This cannot be undone.';

  @override
  String get replace => 'Replace';

  @override
  String restored(int entries, int categories) {
    return 'Restored $entries entries and $categories categories.';
  }

  @override
  String get restoreFailed => 'Could not restore this backup.';

  @override
  String get security => 'Security';

  @override
  String get appLock => 'App lock';

  @override
  String get appLockSubtitle =>
      'Ask for your fingerprint or device PIN when opening the app and after 1 minute in the background';

  @override
  String get backupSection => 'Backup';

  @override
  String get createBackup => 'Create encrypted backup';

  @override
  String get createBackupSubtitle =>
      'Protected by a password. Save it anywhere, e.g. Google Drive or your computer.';

  @override
  String get restoreBackup => 'Restore from backup';

  @override
  String get restoreBackupSubtitle => 'Replaces all data in the app';

  @override
  String get backupPassword => 'Backup password';

  @override
  String get enterBackupPassword => 'Enter backup password';

  @override
  String backupPasswordHint(int min) {
    return 'Use at least $min characters and keep it in your password manager. Without it the backup can never be opened, not even by us.';
  }

  @override
  String get password => 'Password';

  @override
  String passwordMin(int min) {
    return 'At least $min characters';
  }

  @override
  String get enterPassword => 'Enter the password';

  @override
  String get repeatPassword => 'Repeat password';

  @override
  String get passwordsMismatch => 'The passwords do not match';

  @override
  String get ok => 'OK';

  @override
  String get appLocked => 'Budget is locked';

  @override
  String get unlock => 'Unlock';

  @override
  String get unlockReason => 'Unlock Budget';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'Device language';

  @override
  String get errNotBackup => 'This is not a Budget backup file.';

  @override
  String get errNewerVersion =>
      'This backup was made by a newer version of the app.';

  @override
  String get errDifferentVersion =>
      'This backup was made by a different version of the app.';

  @override
  String get errDamaged => 'This backup file is damaged.';

  @override
  String get errWrongPassword =>
      'Wrong password, or the backup file is damaged.';

  @override
  String get errTooBig => 'This file is too big to be a backup.';

  @override
  String get errInvalidContents => 'The backup contents are not valid.';

  @override
  String get catGroceries => 'Groceries';

  @override
  String get catEatingOut => 'Eating out';

  @override
  String get catHousing => 'Housing';

  @override
  String get catBills => 'Bills & utilities';

  @override
  String get catTransport => 'Transport';

  @override
  String get catHealth => 'Health';

  @override
  String get catShopping => 'Shopping';

  @override
  String get catLeisure => 'Leisure';

  @override
  String get catEducation => 'Education';

  @override
  String get catInvestment => 'Investment';

  @override
  String get catShared => 'Shared';

  @override
  String get backToTop => 'Back to top';

  @override
  String amountPreview(String percent, String income) {
    return '$percent % of this month\'s income ($income)';
  }

  @override
  String get catSport => 'Sport';

  @override
  String get categoriesTile => 'Categories';

  @override
  String get categoriesTileSubtitle => 'Choose which categories to show';

  @override
  String get categoriesIntro =>
      'Tap a category to rename it or change its icon. Turned-off categories are hidden when you add entries, recurring items or budgets. Past entries keep theirs.';

  @override
  String get categoryLastOne => 'Keep at least one category on for each kind.';

  @override
  String get sortBy => 'Sort by';

  @override
  String get sortNextFirst => 'Next date: soonest first';

  @override
  String get sortNextLast => 'Next date: latest first';

  @override
  String get sortAmountHigh => 'Amount: highest first';

  @override
  String get sortAmountLow => 'Amount: lowest first';

  @override
  String get sortName => 'Name (A–Z)';

  @override
  String get catOther => 'Other';

  @override
  String get catSalary => 'Salary';

  @override
  String get catOtherIncome => 'Other income';

  @override
  String get about => 'About';

  @override
  String get licenses => 'Open-source licenses';

  @override
  String get licensesSubtitle =>
      'Free and open source, under the Apache 2.0 license.';

  @override
  String get dateLabel => 'Date';

  @override
  String get firstDateLabel => 'First date';

  @override
  String get syncTitle => 'Sync';

  @override
  String get syncTile => 'Sync with your devices';

  @override
  String get syncTileSubtitle =>
      'Phone and computers on the same Wi-Fi, encrypted';

  @override
  String syncListening(String address) {
    return 'Keep this screen open while your other devices sync. This computer is at $address.';
  }

  @override
  String get syncNoAddress =>
      'This computer is not connected to a home network.';

  @override
  String syncPortBusy(int port) {
    return 'Could not wait for devices on port $port. Is the app open twice?';
  }

  @override
  String get syncPairPhone => 'Pair a phone';

  @override
  String get syncPairPhoneSubtitle => 'Shows a QR code for 2 minutes';

  @override
  String get syncPairComputer => 'Pair with a computer';

  @override
  String get syncPairComputerPhone =>
      'Take a photo of its QR code, or type its address';

  @override
  String get syncPairComputerTyped =>
      'Type the address the other computer shows';

  @override
  String get syncQrTitle => 'Take a photo of this code with your phone';

  @override
  String syncQrHelp(String address) {
    return 'On the phone: Settings › Sync › Pair with a computer. Or type this address there: $address';
  }

  @override
  String syncExpiresIn(int seconds) {
    return 'The code works for $seconds more seconds';
  }

  @override
  String get syncExpired => 'The code expired.';

  @override
  String get syncNewCode => 'New code';

  @override
  String syncConfirmTitle(String name) {
    return 'Pair with $name?';
  }

  @override
  String syncConfirmBody(String name) {
    return 'Only accept if $name shows this same code:';
  }

  @override
  String get syncAccept => 'Pair';

  @override
  String get syncPhoto => 'Take a photo of the QR code';

  @override
  String get syncTypeAddress => 'Type the address';

  @override
  String get syncAddressLabel => 'Computer\'s address';

  @override
  String get syncPortLabel => 'Port';

  @override
  String get syncAddressInvalid =>
      'Enter a home network address, like 192.168.1.23';

  @override
  String get syncPortInvalid => 'Enter a number from 1 to 65535';

  @override
  String get syncConnect => 'Connect';

  @override
  String get syncCompareTitle => 'Compare the codes';

  @override
  String get syncCompareBody => 'Does the other computer show this code?';

  @override
  String get syncCodesMatch => 'Yes, they match';

  @override
  String get syncCodesDiffer => 'No';

  @override
  String get syncWaiting => 'Accept the pairing on the computer…';

  @override
  String syncPaired(String name) {
    return 'Paired with $name';
  }

  @override
  String get syncPairFailed =>
      'Pairing failed. Show a new code on the computer and try again.';

  @override
  String get syncQrNotFound =>
      'No pairing code found in the photo. Try again a little closer.';

  @override
  String get syncDevices => 'Paired devices';

  @override
  String get syncNoDevices => 'No paired devices yet.';

  @override
  String get syncNow => 'Sync now';

  @override
  String syncAt(String address) {
    return 'At $address';
  }

  @override
  String get syncConnectsHere => 'Connects to this computer';

  @override
  String get syncForget => 'Forget';

  @override
  String syncForgetTitle(String name) {
    return 'Forget $name?';
  }

  @override
  String syncForgetBody(String name) {
    return 'The two devices will stop syncing. The data already on each one stays there.\n\n$name will still list this device until you forget it there too.';
  }

  @override
  String syncUnreachable(String name) {
    return 'Couldn\'t reach $name. Open the app on it (with automatic sync on) or its Sync screen, and check that both are on the same Wi-Fi.';
  }

  @override
  String get syncFailed => 'Sync failed. Try again, or pair the devices again.';

  @override
  String syncDone(String name, int sent, int received) {
    return 'Synced with $name: $sent sent, $received received';
  }

  @override
  String syncReceived(String name, int count) {
    return '$name synced: $count changes received';
  }

  @override
  String get dayRuleLabel => 'Which day';

  @override
  String get dayRuleSame => 'Same day number as the first date';

  @override
  String get dayRuleFirstDay => '1st of the month';

  @override
  String get dayRuleMidMonth => '15th of the month';

  @override
  String get dayRuleLastDay => 'Last day of the month';

  @override
  String get dayRuleFirstWorkingDay =>
      'First working day of the month (Mon–Fri)';

  @override
  String get dayRuleLastWorkingDay => 'Last working day of the month (Mon–Fri)';

  @override
  String dayRuleFirstWeekday(String weekday) {
    return 'First $weekday of the month';
  }

  @override
  String dayRuleSecondWeekday(String weekday) {
    return 'Second $weekday of the month';
  }

  @override
  String dayRuleThirdWeekday(String weekday) {
    return 'Third $weekday of the month';
  }

  @override
  String dayRuleFourthWeekday(String weekday) {
    return 'Fourth $weekday of the month';
  }

  @override
  String dayRuleLastWeekday(String weekday) {
    return 'Last $weekday of the month';
  }

  @override
  String get ruleWeekdayLabel => 'Day of the week';

  @override
  String get startingFromLabel => 'Starting from';

  @override
  String firstEntryOn(String date) {
    return 'First entry: $date';
  }

  @override
  String frequencyWithRule(String frequency, String rule) {
    return '$frequency ($rule)';
  }

  @override
  String get budgetAmountMode => 'Amount';

  @override
  String get budgetPercentMode => '% of income';

  @override
  String get percentLabel => 'Percentage of the month\'s income';

  @override
  String get percentInvalid => 'Enter a percentage from 0.01 to 100';

  @override
  String percentPreview(String amount, String income) {
    return '$amount this month, from $income of income';
  }

  @override
  String get percentHelp =>
      'All income of the month, including recurring income still to come.';

  @override
  String get budgetNoIncomeYet => 'No income this month yet';

  @override
  String categoryWithPercent(String name, String percent) {
    return '$name · $percent %';
  }

  @override
  String get updatesSection => 'Updates';

  @override
  String get searchUpdates => 'Search for updates';

  @override
  String thisVersion(String version) {
    return 'This version: $version';
  }

  @override
  String get devBuild => 'development build';

  @override
  String get autoUpdates => 'Check for updates automatically';

  @override
  String get autoUpdatesSubtitle =>
      'Once a day, when you open the app. It only contacts GitHub, and sends nothing about you.';

  @override
  String updateAvailable(String version) {
    return 'Version $version is available';
  }

  @override
  String get updateAvailableBody =>
      'Your browser will open the download page. Install the file for your device over the current app: your data stays.';

  @override
  String get updateDownload => 'Download';

  @override
  String upToDate(String version) {
    return 'You have the latest version ($version).';
  }

  @override
  String get noRelease =>
      'No release found. While the repository is private, the app can\'t see its releases.';

  @override
  String get checkFailed =>
      'Couldn\'t check for updates. Check your internet connection and try again.';

  @override
  String get syncAutoTitle => 'Automatic sync';

  @override
  String get syncAutoPhone =>
      'While the app is open: syncs when you open it, a few seconds after each change, and every 15 minutes. The computer\'s app must be open too.';

  @override
  String get syncAutoComputer =>
      'While the app is open, even minimised, your phone can sync with this computer without opening this screen';

  @override
  String get syncAllSubtitle => 'With every paired computer, now';

  @override
  String get syncAllNone =>
      'No paired computer yet. Pair one in Sync with your devices.';

  @override
  String syncAllDone(int count) {
    return 'Synced: $count changes received';
  }

  @override
  String get sortCustom => 'My order';

  @override
  String get dragToReorder => 'Drag ≡ to put them in your own order.';

  @override
  String get categoryNew => 'New category';

  @override
  String get categoryEdit => 'Edit category';

  @override
  String get categoryName => 'Name';

  @override
  String get categoryNameEmpty => 'Enter a name';

  @override
  String get categoryIcon => 'Icon';

  @override
  String get categoryColor => 'Colour';

  @override
  String get syncWaitingCode =>
      'On the computer, check that it shows this same code, then press Pair:';

  @override
  String syncForgotten(String name) {
    return 'Forgot $name. Remember to forget this device on $name too.';
  }

  @override
  String get appearance => 'Appearance';

  @override
  String get themeSystem => 'Device';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get accentGreen => 'Green';

  @override
  String get accentTeal => 'Teal';

  @override
  String get accentBlue => 'Blue';

  @override
  String get accentIndigo => 'Indigo';

  @override
  String get accentPurple => 'Purple';

  @override
  String get accentOrange => 'Orange';

  @override
  String get tabShared => 'Shared';

  @override
  String sharedWith(String name) {
    return 'Shared with $name';
  }

  @override
  String get paidByLabel => 'Paid by';

  @override
  String get paidByMe => 'Me';

  @override
  String get splitLabel => 'Split';

  @override
  String get splitHalf => 'Half each';

  @override
  String splitForName(String name) {
    return 'All for $name';
  }

  @override
  String get splitForMe => 'All for me';

  @override
  String get splitCustom => 'Custom';

  @override
  String get payerPartLabel => 'Payer\'s part (%)';

  @override
  String get sharePercentInvalid => 'Enter a % from 0 to 100';

  @override
  String owesYou(String name, String amount) {
    return '$name owes you $amount';
  }

  @override
  String youOwe(String name, String amount) {
    return 'You owe $name $amount';
  }

  @override
  String get allSquare => 'All square';

  @override
  String get settleUp => 'Settle up';

  @override
  String settleYouPay(String name, String amount) {
    return 'Record that you paid $name $amount?';
  }

  @override
  String settleTheyPay(String name, String amount) {
    return 'Record that $name paid you $amount?';
  }

  @override
  String get paidByYou => 'Paid by you';

  @override
  String paidByName(String name) {
    return 'Paid by $name';
  }

  @override
  String yourPart(String amount) {
    return 'Your part: $amount';
  }

  @override
  String get noSharedYet =>
      'No shared expenses yet. Switch on \"Shared\" when you add an expense.';

  @override
  String get noPartnerYet =>
      'Pair with the person you share expenses with: a partner, a flatmate, a friend… Only the expenses you share travel between your phones; the rest stays private.';

  @override
  String get sharedCategoryLocked =>
      'Shared expenses use this category, so it stays on';

  @override
  String get deleteSharedQuestion =>
      'Delete this shared expense on both phones?';

  @override
  String get editShared => 'Edit shared expense';

  @override
  String get pairPartner => 'Pair with someone';

  @override
  String get partnerYourName => 'Your name (the other person will see it)';

  @override
  String get partnerShowCode => 'Show my code';

  @override
  String get partnerLetPhoto =>
      'Let the other person take a photo of this code with the app.';

  @override
  String get partnerTakePhoto => 'Photograph their code';

  @override
  String partnerCompare(String name, String code) {
    return 'Check that $name\'s phone shows the same code: $code';
  }

  @override
  String get partnerCodesMatch => 'Codes match';

  @override
  String partnerPaired(String name) {
    return 'Paired with $name';
  }

  @override
  String get partnerPhoneOnly =>
      'Pairing for shared expenses works from the phone. Your laptop then gets the shared expenses through sync.';

  @override
  String get partnerNoCode => 'No pairing code found in the photo';

  @override
  String get partnerSelf => 'That\'s your own code';

  @override
  String get partnerLinkElsewhere =>
      'Sending and importing updates works on the phone that was paired.';

  @override
  String get sendUpdate => 'Send update';

  @override
  String get importUpdate => 'Import update';

  @override
  String updateImported(int count) {
    return 'Update imported ($count changes)';
  }

  @override
  String get updateUnreadable =>
      'This file isn\'t an update from the person you share with, or it is damaged';

  @override
  String get updateNewer =>
      'This update comes from a newer version of the app. Update the app first.';

  @override
  String get updateInvalid =>
      'This update contains data that isn\'t valid; nothing was changed';

  @override
  String get updateTooBig => 'This file is too big to be an update';

  @override
  String get updateSaved => 'Update saved';

  @override
  String get unpairPartner => 'Unpair';

  @override
  String unpairQuestion(String name) {
    return 'Unpair from $name? The shared expenses stay as history; you can pair again later.';
  }

  @override
  String get meetTitle => 'Exchange in person';

  @override
  String get meetIntro =>
      'When you\'re together, exchange updates directly, without files. Both phones need to be on the same Wi-Fi, or one phone\'s hotspot is on and the other is connected to it. One phone shows its code and the other photographs it.';

  @override
  String meetWaiting(String name) {
    return 'Keep this screen open. On $name\'s phone: Shared › Exchange in person › Photograph their code.';
  }

  @override
  String get meetNoNetwork =>
      'This phone isn\'t on a Wi-Fi or hotspot. Connect both phones to the same Wi-Fi, or turn on this phone\'s hotspot and connect the other one to it.';

  @override
  String get meetNoCode => 'No exchange code found in the photo';

  @override
  String meetDone(String name) {
    return 'Up to date with $name.';
  }

  @override
  String meetReceived(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count changes arrived.',
      one: '1 change arrived.',
      zero: 'Nothing new arrived.',
    );
    return '$_temp0';
  }

  @override
  String get meetUnreachable =>
      'Couldn\'t reach the other phone. Check that both are on the same Wi-Fi or hotspot and that its code is still on screen.';

  @override
  String get meetWrongPhone =>
      'That code is from a phone you aren\'t paired with.';

  @override
  String get meetInterrupted =>
      'The connection broke before the exchange finished. Try again.';

  @override
  String get meetClose => 'Done';

  @override
  String get updateInstall => 'Update';

  @override
  String get updateInstallBody =>
      'The app downloads the new version and checks it, then Android asks you to install it. Your data stays.';

  @override
  String get updateDownloading => 'Downloading and checking the update…';

  @override
  String get updateHandingOver => 'Handing the update to Android…';

  @override
  String get updateConfirmOnAndroid =>
      'Android will now ask you to confirm the update. Budget closes while it installs: open it again when Android says it\'s done. Your data stays.';

  @override
  String get updateInstalling =>
      'Installing the update… Budget may close or restart by itself while Android replaces it.';

  @override
  String get updateAllowInstall =>
      'First allow Budget to install updates: switch on \"Allow from this source\" on the page that just opened, come back, and tap Update again.';

  @override
  String get updateInstallFailed =>
      'The update couldn\'t be downloaded or didn\'t pass the check. You can download it in the browser instead.';

  @override
  String sharedSavedHint(String name) {
    return 'Saved. $name sees it after you exchange updates (Shared tab).';
  }

  @override
  String exchangeExplain(String name) {
    return 'Shared expenses stay on this phone until you exchange them with $name. Together on the same Wi-Fi, exchange in person; otherwise send a file with any app.';
  }

  @override
  String get sendAsFile => 'Send as a file';

  @override
  String importFile(String name) {
    return 'Open a file from $name';
  }

  @override
  String get updateHide => 'Hide';

  @override
  String get updateCancelled =>
      'Update cancelled. You can try again whenever you like.';

  @override
  String get updateBlocked =>
      'Android didn\'t allow the update. A protection setting such as Samsung\'s Auto Blocker may be on: switch it off for a moment and tap Update again, or download it in the browser.';

  @override
  String get updateNoSpace =>
      'Not enough free space on the phone for the update. Free some space and tap Update again.';

  @override
  String get updateFailedAndroid =>
      'Android couldn\'t install the update. Tap Update again, or download it in the browser.';

  @override
  String get openedFileNotPaired =>
      'This is an update file from a partner, but this phone isn\'t paired with anyone yet. Pair in the Shared tab first.';

  @override
  String get updateNotifChannel => 'App updates';

  @override
  String updateNotifTitle(String version) {
    return 'Updating Budget to $version';
  }

  @override
  String get updateNotifDownloading => 'Downloading…';

  @override
  String get updateNotifConfirm => 'Confirm the update on screen';

  @override
  String get updateNotifInstalling =>
      'Installing… this goes away when it\'s done';

  @override
  String get updateNotifFailed => 'Budget wasn\'t updated';

  @override
  String get updateNotifSeeWhy => 'Open Budget to see why.';

  @override
  String meetSearching(String name) {
    return 'Looking for $name\'s phone… Open \"Exchange in person\" on it too, on the same Wi-Fi. This takes a few seconds.';
  }

  @override
  String get meetOrQr =>
      'Not finding each other (another network, a hotspot)? Use a QR code:';
}
