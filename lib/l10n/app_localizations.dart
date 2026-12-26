import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ca.dart';
import 'app_localizations_en.dart';
import 'app_localizations_es.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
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
    Locale('ca'),
    Locale('en'),
    Locale('es'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Budget'**
  String get appTitle;

  /// No description provided for @previousMonth.
  ///
  /// In en, this message translates to:
  /// **'Previous month'**
  String get previousMonth;

  /// No description provided for @nextMonth.
  ///
  /// In en, this message translates to:
  /// **'Next month'**
  String get nextMonth;

  /// No description provided for @settings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settings;

  /// No description provided for @add.
  ///
  /// In en, this message translates to:
  /// **'Add'**
  String get add;

  /// No description provided for @income.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get income;

  /// No description provided for @expenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses'**
  String get expenses;

  /// No description provided for @balance.
  ///
  /// In en, this message translates to:
  /// **'Balance'**
  String get balance;

  /// No description provided for @overBudgetBy.
  ///
  /// In en, this message translates to:
  /// **'⚠ {category}: over budget by {amount}'**
  String overBudgetBy(String category, String amount);

  /// No description provided for @budgetUsedShort.
  ///
  /// In en, this message translates to:
  /// **'{category}: {percent} % of budget used'**
  String budgetUsedShort(String category, int percent);

  /// No description provided for @noEntriesThisMonth.
  ///
  /// In en, this message translates to:
  /// **'No entries this month yet.'**
  String get noEntriesThisMonth;

  /// No description provided for @openError.
  ///
  /// In en, this message translates to:
  /// **'Could not open your data safely.'**
  String get openError;

  /// Shown at start-up when the database exists but its key could not be read.
  ///
  /// In en, this message translates to:
  /// **'Your data is still on this device, but the key that unlocks it could not be read. Nothing has been changed. Restart the phone and open the app again. If this keeps happening, reinstall the app and restore your latest backup.'**
  String get openKeyMissing;

  /// No description provided for @addedRecurring.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{Added 1 recurring entry} other{Added {count} recurring entries}}'**
  String addedRecurring(int count);

  /// No description provided for @tabEntries.
  ///
  /// In en, this message translates to:
  /// **'Entries'**
  String get tabEntries;

  /// No description provided for @tabBudgets.
  ///
  /// In en, this message translates to:
  /// **'Budgets'**
  String get tabBudgets;

  /// No description provided for @tabCharts.
  ///
  /// In en, this message translates to:
  /// **'Charts'**
  String get tabCharts;

  /// No description provided for @tabRecurring.
  ///
  /// In en, this message translates to:
  /// **'Recurring'**
  String get tabRecurring;

  /// No description provided for @pickCategory.
  ///
  /// In en, this message translates to:
  /// **'Pick a category'**
  String get pickCategory;

  /// No description provided for @budgetOverSnack.
  ///
  /// In en, this message translates to:
  /// **'{category}: over budget ({percent} %, {spent} of {limit})'**
  String budgetOverSnack(
    String category,
    int percent,
    String spent,
    String limit,
  );

  /// No description provided for @budgetUsedSnack.
  ///
  /// In en, this message translates to:
  /// **'{category}: {percent} % of the monthly budget used'**
  String budgetUsedSnack(String category, int percent);

  /// No description provided for @takePhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo'**
  String get takePhoto;

  /// No description provided for @choosePhoto.
  ///
  /// In en, this message translates to:
  /// **'Choose a photo'**
  String get choosePhoto;

  /// No description provided for @scanCheck.
  ///
  /// In en, this message translates to:
  /// **'Check the values, pick a category and save.'**
  String get scanCheck;

  /// No description provided for @scanUnreadable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read this receipt. Enter it by hand.'**
  String get scanUnreadable;

  /// No description provided for @scanFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t read the photo. Try again.'**
  String get scanFailed;

  /// No description provided for @scanFailedCode.
  ///
  /// In en, this message translates to:
  /// **'{message} ({code})'**
  String scanFailedCode(String message, String code);

  /// No description provided for @deleteEntryQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this entry?'**
  String get deleteEntryQuestion;

  /// No description provided for @editEntry.
  ///
  /// In en, this message translates to:
  /// **'Edit entry'**
  String get editEntry;

  /// No description provided for @newEntry.
  ///
  /// In en, this message translates to:
  /// **'New entry'**
  String get newEntry;

  /// No description provided for @scanReceipt.
  ///
  /// In en, this message translates to:
  /// **'Scan receipt'**
  String get scanReceipt;

  /// No description provided for @delete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get delete;

  /// No description provided for @category.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get category;

  /// No description provided for @noteOptional.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get noteOptional;

  /// No description provided for @save.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get save;

  /// No description provided for @amount.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get amount;

  /// No description provided for @amountInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount between 0,01 and 1.000.000 €'**
  String get amountInvalid;

  /// No description provided for @expense.
  ///
  /// In en, this message translates to:
  /// **'Expense'**
  String get expense;

  /// No description provided for @incomeOne.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get incomeOne;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @budgetsTitle.
  ///
  /// In en, this message translates to:
  /// **'Budgets · {month}'**
  String budgetsTitle(String month);

  /// No description provided for @allBudgets.
  ///
  /// In en, this message translates to:
  /// **'All budgets'**
  String get allBudgets;

  /// No description provided for @spentOfLimit.
  ///
  /// In en, this message translates to:
  /// **'{spent}\nof {limit}'**
  String spentOfLimit(String spent, String limit);

  /// No description provided for @budgetsIntro.
  ///
  /// In en, this message translates to:
  /// **'Tap a category to give it a monthly limit. You\'ll get a warning at 80 % and when you go over.'**
  String get budgetsIntro;

  /// No description provided for @categoryBudgetTitle.
  ///
  /// In en, this message translates to:
  /// **'{category} monthly budget'**
  String categoryBudgetTitle(String category);

  /// No description provided for @limit.
  ///
  /// In en, this message translates to:
  /// **'Limit'**
  String get limit;

  /// No description provided for @remove.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get remove;

  /// No description provided for @noBudgetSpent.
  ///
  /// In en, this message translates to:
  /// **'No budget · {amount} spent'**
  String noBudgetSpent(String amount);

  /// No description provided for @everyWeek.
  ///
  /// In en, this message translates to:
  /// **'Every week'**
  String get everyWeek;

  /// No description provided for @everyMonth.
  ///
  /// In en, this message translates to:
  /// **'Every month'**
  String get everyMonth;

  /// No description provided for @everyYear.
  ///
  /// In en, this message translates to:
  /// **'Every year'**
  String get everyYear;

  /// No description provided for @recurringIntro.
  ///
  /// In en, this message translates to:
  /// **'Add bills and income that repeat, like rent or your salary. They are added to your entries automatically on their date.'**
  String get recurringIntro;

  /// No description provided for @frequencyNext.
  ///
  /// In en, this message translates to:
  /// **'{frequency} · next {date}'**
  String frequencyNext(String frequency, String date);

  /// No description provided for @stopRecurringQuestion.
  ///
  /// In en, this message translates to:
  /// **'Stop this recurring entry? Entries already added stay.'**
  String get stopRecurringQuestion;

  /// No description provided for @editRecurring.
  ///
  /// In en, this message translates to:
  /// **'Edit recurring'**
  String get editRecurring;

  /// No description provided for @newRecurring.
  ///
  /// In en, this message translates to:
  /// **'New recurring'**
  String get newRecurring;

  /// No description provided for @repeats.
  ///
  /// In en, this message translates to:
  /// **'Repeats'**
  String get repeats;

  /// No description provided for @scheduleFixed.
  ///
  /// In en, this message translates to:
  /// **'Fixed once entries were added'**
  String get scheduleFixed;

  /// No description provided for @recurringName.
  ///
  /// In en, this message translates to:
  /// **'Name (e.g. Rent, Netflix)'**
  String get recurringName;

  /// No description provided for @spendingByCategory.
  ///
  /// In en, this message translates to:
  /// **'Spending by category'**
  String get spendingByCategory;

  /// No description provided for @incomeVsExpenses.
  ///
  /// In en, this message translates to:
  /// **'Income vs expenses'**
  String get incomeVsExpenses;

  /// No description provided for @monthsShort.
  ///
  /// In en, this message translates to:
  /// **'{count} m'**
  String monthsShort(int count);

  /// No description provided for @noExpensesThisMonth.
  ///
  /// In en, this message translates to:
  /// **'No expenses this month.'**
  String get noExpensesThisMonth;

  /// No description provided for @spent.
  ///
  /// In en, this message translates to:
  /// **'Spent'**
  String get spent;

  /// No description provided for @monthlyAverage.
  ///
  /// In en, this message translates to:
  /// **'Monthly average over {count} months'**
  String monthlyAverage(int count);

  /// No description provided for @avgIncome.
  ///
  /// In en, this message translates to:
  /// **'Income: {amount}'**
  String avgIncome(String amount);

  /// No description provided for @avgExpenses.
  ///
  /// In en, this message translates to:
  /// **'Expenses: {amount}'**
  String avgExpenses(String amount);

  /// No description provided for @avgSaved.
  ///
  /// In en, this message translates to:
  /// **'Saved: {amount}'**
  String avgSaved(String amount);

  /// No description provided for @avgSavedRate.
  ///
  /// In en, this message translates to:
  /// **'Saved: {amount} ({percent} % of income)'**
  String avgSavedRate(String amount, int percent);

  /// No description provided for @otherCategories.
  ///
  /// In en, this message translates to:
  /// **'Other categories'**
  String get otherCategories;

  /// No description provided for @lockEnableFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not turn on the lock. Set up a fingerprint, face or PIN sign-in on this device first. (Not available on Linux.)'**
  String get lockEnableFailed;

  /// No description provided for @backupSaved.
  ///
  /// In en, this message translates to:
  /// **'Backup saved.'**
  String get backupSaved;

  /// No description provided for @backupFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not create the backup.'**
  String get backupFailed;

  /// No description provided for @replaceAllQuestion.
  ///
  /// In en, this message translates to:
  /// **'Replace all data?'**
  String get replaceAllQuestion;

  /// No description provided for @replaceAllBody.
  ///
  /// In en, this message translates to:
  /// **'Everything currently in the app will be replaced by the backup. This cannot be undone.'**
  String get replaceAllBody;

  /// No description provided for @replace.
  ///
  /// In en, this message translates to:
  /// **'Replace'**
  String get replace;

  /// No description provided for @restored.
  ///
  /// In en, this message translates to:
  /// **'Restored {entries} entries and {categories} categories.'**
  String restored(int entries, int categories);

  /// No description provided for @restoreFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not restore this backup.'**
  String get restoreFailed;

  /// No description provided for @security.
  ///
  /// In en, this message translates to:
  /// **'Security'**
  String get security;

  /// No description provided for @appLock.
  ///
  /// In en, this message translates to:
  /// **'App lock'**
  String get appLock;

  /// No description provided for @appLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Ask for your fingerprint or device PIN when opening the app and after 1 minute in the background'**
  String get appLockSubtitle;

  /// No description provided for @backupSection.
  ///
  /// In en, this message translates to:
  /// **'Backup'**
  String get backupSection;

  /// No description provided for @createBackup.
  ///
  /// In en, this message translates to:
  /// **'Create encrypted backup'**
  String get createBackup;

  /// No description provided for @createBackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Protected by a password. Save it anywhere, e.g. Google Drive or your computer.'**
  String get createBackupSubtitle;

  /// No description provided for @restoreBackup.
  ///
  /// In en, this message translates to:
  /// **'Restore from backup'**
  String get restoreBackup;

  /// No description provided for @restoreBackupSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Replaces all data in the app'**
  String get restoreBackupSubtitle;

  /// No description provided for @backupPassword.
  ///
  /// In en, this message translates to:
  /// **'Backup password'**
  String get backupPassword;

  /// No description provided for @enterBackupPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter backup password'**
  String get enterBackupPassword;

  /// No description provided for @backupPasswordHint.
  ///
  /// In en, this message translates to:
  /// **'Use at least {min} characters and keep it in your password manager. Without it the backup can never be opened, not even by us.'**
  String backupPasswordHint(int min);

  /// No description provided for @password.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get password;

  /// No description provided for @passwordMin.
  ///
  /// In en, this message translates to:
  /// **'At least {min} characters'**
  String passwordMin(int min);

  /// No description provided for @enterPassword.
  ///
  /// In en, this message translates to:
  /// **'Enter the password'**
  String get enterPassword;

  /// No description provided for @repeatPassword.
  ///
  /// In en, this message translates to:
  /// **'Repeat password'**
  String get repeatPassword;

  /// No description provided for @passwordsMismatch.
  ///
  /// In en, this message translates to:
  /// **'The passwords do not match'**
  String get passwordsMismatch;

  /// No description provided for @ok.
  ///
  /// In en, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @appLocked.
  ///
  /// In en, this message translates to:
  /// **'Budget is locked'**
  String get appLocked;

  /// No description provided for @unlock.
  ///
  /// In en, this message translates to:
  /// **'Unlock'**
  String get unlock;

  /// No description provided for @unlockReason.
  ///
  /// In en, this message translates to:
  /// **'Unlock Budget'**
  String get unlockReason;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'Device language'**
  String get languageSystem;

  /// No description provided for @errNotBackup.
  ///
  /// In en, this message translates to:
  /// **'This is not a Budget backup file.'**
  String get errNotBackup;

  /// No description provided for @errNewerVersion.
  ///
  /// In en, this message translates to:
  /// **'This backup was made by a newer version of the app.'**
  String get errNewerVersion;

  /// No description provided for @errDifferentVersion.
  ///
  /// In en, this message translates to:
  /// **'This backup was made by a different version of the app.'**
  String get errDifferentVersion;

  /// No description provided for @errDamaged.
  ///
  /// In en, this message translates to:
  /// **'This backup file is damaged.'**
  String get errDamaged;

  /// No description provided for @errWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password, or the backup file is damaged.'**
  String get errWrongPassword;

  /// No description provided for @errTooBig.
  ///
  /// In en, this message translates to:
  /// **'This file is too big to be a backup.'**
  String get errTooBig;

  /// No description provided for @errInvalidContents.
  ///
  /// In en, this message translates to:
  /// **'The backup contents are not valid.'**
  String get errInvalidContents;

  /// No description provided for @catGroceries.
  ///
  /// In en, this message translates to:
  /// **'Groceries'**
  String get catGroceries;

  /// No description provided for @catEatingOut.
  ///
  /// In en, this message translates to:
  /// **'Eating out'**
  String get catEatingOut;

  /// No description provided for @catHousing.
  ///
  /// In en, this message translates to:
  /// **'Housing'**
  String get catHousing;

  /// No description provided for @catBills.
  ///
  /// In en, this message translates to:
  /// **'Bills & utilities'**
  String get catBills;

  /// No description provided for @catTransport.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get catTransport;

  /// No description provided for @catHealth.
  ///
  /// In en, this message translates to:
  /// **'Health'**
  String get catHealth;

  /// No description provided for @catShopping.
  ///
  /// In en, this message translates to:
  /// **'Shopping'**
  String get catShopping;

  /// No description provided for @catLeisure.
  ///
  /// In en, this message translates to:
  /// **'Leisure'**
  String get catLeisure;

  /// No description provided for @catEducation.
  ///
  /// In en, this message translates to:
  /// **'Education'**
  String get catEducation;

  /// No description provided for @catInvestment.
  ///
  /// In en, this message translates to:
  /// **'Investment'**
  String get catInvestment;

  /// No description provided for @catShared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get catShared;

  /// No description provided for @backToTop.
  ///
  /// In en, this message translates to:
  /// **'Back to top'**
  String get backToTop;

  /// No description provided for @amountPreview.
  ///
  /// In en, this message translates to:
  /// **'{percent} % of this month\'s income ({income})'**
  String amountPreview(String percent, String income);

  /// No description provided for @catSport.
  ///
  /// In en, this message translates to:
  /// **'Sport'**
  String get catSport;

  /// No description provided for @categoriesTile.
  ///
  /// In en, this message translates to:
  /// **'Categories'**
  String get categoriesTile;

  /// No description provided for @categoriesTileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Choose which categories to show'**
  String get categoriesTileSubtitle;

  /// No description provided for @categoriesIntro.
  ///
  /// In en, this message translates to:
  /// **'Tap a category to rename it or change its icon. Turned-off categories are hidden when you add entries, recurring items or budgets. Past entries keep theirs.'**
  String get categoriesIntro;

  /// No description provided for @categoryLastOne.
  ///
  /// In en, this message translates to:
  /// **'Keep at least one category on for each kind.'**
  String get categoryLastOne;

  /// No description provided for @sortBy.
  ///
  /// In en, this message translates to:
  /// **'Sort by'**
  String get sortBy;

  /// No description provided for @sortNextFirst.
  ///
  /// In en, this message translates to:
  /// **'Next date: soonest first'**
  String get sortNextFirst;

  /// No description provided for @sortNextLast.
  ///
  /// In en, this message translates to:
  /// **'Next date: latest first'**
  String get sortNextLast;

  /// No description provided for @sortAmountHigh.
  ///
  /// In en, this message translates to:
  /// **'Amount: highest first'**
  String get sortAmountHigh;

  /// No description provided for @sortAmountLow.
  ///
  /// In en, this message translates to:
  /// **'Amount: lowest first'**
  String get sortAmountLow;

  /// No description provided for @sortName.
  ///
  /// In en, this message translates to:
  /// **'Name (A–Z)'**
  String get sortName;

  /// No description provided for @catOther.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get catOther;

  /// No description provided for @catSalary.
  ///
  /// In en, this message translates to:
  /// **'Salary'**
  String get catSalary;

  /// No description provided for @catOtherIncome.
  ///
  /// In en, this message translates to:
  /// **'Other income'**
  String get catOtherIncome;

  /// No description provided for @about.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get about;

  /// No description provided for @licenses.
  ///
  /// In en, this message translates to:
  /// **'Open-source licenses'**
  String get licenses;

  /// No description provided for @licensesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Free and open source, under the Apache 2.0 license.'**
  String get licensesSubtitle;

  /// No description provided for @dateLabel.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get dateLabel;

  /// No description provided for @firstDateLabel.
  ///
  /// In en, this message translates to:
  /// **'First date'**
  String get firstDateLabel;

  /// No description provided for @syncTitle.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get syncTitle;

  /// No description provided for @syncTile.
  ///
  /// In en, this message translates to:
  /// **'Sync with your devices'**
  String get syncTile;

  /// No description provided for @syncTileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Phone and computers on the same Wi-Fi, encrypted'**
  String get syncTileSubtitle;

  /// No description provided for @syncListening.
  ///
  /// In en, this message translates to:
  /// **'Keep this screen open while your other devices sync. This computer is at {address}.'**
  String syncListening(String address);

  /// No description provided for @syncNoAddress.
  ///
  /// In en, this message translates to:
  /// **'This computer is not connected to a home network.'**
  String get syncNoAddress;

  /// No description provided for @syncPortBusy.
  ///
  /// In en, this message translates to:
  /// **'Could not wait for devices on port {port}. Is the app open twice?'**
  String syncPortBusy(int port);

  /// No description provided for @syncPairPhone.
  ///
  /// In en, this message translates to:
  /// **'Pair a phone'**
  String get syncPairPhone;

  /// No description provided for @syncPairPhoneSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Shows a QR code for 2 minutes'**
  String get syncPairPhoneSubtitle;

  /// No description provided for @syncPairComputer.
  ///
  /// In en, this message translates to:
  /// **'Pair with a computer'**
  String get syncPairComputer;

  /// No description provided for @syncPairComputerPhone.
  ///
  /// In en, this message translates to:
  /// **'Take a photo of its QR code, or type its address'**
  String get syncPairComputerPhone;

  /// No description provided for @syncPairComputerTyped.
  ///
  /// In en, this message translates to:
  /// **'Type the address the other computer shows'**
  String get syncPairComputerTyped;

  /// No description provided for @syncQrTitle.
  ///
  /// In en, this message translates to:
  /// **'Take a photo of this code with your phone'**
  String get syncQrTitle;

  /// No description provided for @syncQrHelp.
  ///
  /// In en, this message translates to:
  /// **'On the phone: Settings › Sync › Pair with a computer. Or type this address there: {address}'**
  String syncQrHelp(String address);

  /// No description provided for @syncExpiresIn.
  ///
  /// In en, this message translates to:
  /// **'The code works for {seconds} more seconds'**
  String syncExpiresIn(int seconds);

  /// No description provided for @syncExpired.
  ///
  /// In en, this message translates to:
  /// **'The code expired.'**
  String get syncExpired;

  /// No description provided for @syncNewCode.
  ///
  /// In en, this message translates to:
  /// **'New code'**
  String get syncNewCode;

  /// No description provided for @syncConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Pair with {name}?'**
  String syncConfirmTitle(String name);

  /// No description provided for @syncConfirmBody.
  ///
  /// In en, this message translates to:
  /// **'Only accept if {name} shows this same code:'**
  String syncConfirmBody(String name);

  /// No description provided for @syncAccept.
  ///
  /// In en, this message translates to:
  /// **'Pair'**
  String get syncAccept;

  /// No description provided for @syncPhoto.
  ///
  /// In en, this message translates to:
  /// **'Take a photo of the QR code'**
  String get syncPhoto;

  /// No description provided for @syncTypeAddress.
  ///
  /// In en, this message translates to:
  /// **'Type the address'**
  String get syncTypeAddress;

  /// No description provided for @syncAddressLabel.
  ///
  /// In en, this message translates to:
  /// **'Computer\'s address'**
  String get syncAddressLabel;

  /// No description provided for @syncPortLabel.
  ///
  /// In en, this message translates to:
  /// **'Port'**
  String get syncPortLabel;

  /// No description provided for @syncAddressInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a home network address, like 192.168.1.23'**
  String get syncAddressInvalid;

  /// No description provided for @syncPortInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a number from 1 to 65535'**
  String get syncPortInvalid;

  /// No description provided for @syncConnect.
  ///
  /// In en, this message translates to:
  /// **'Connect'**
  String get syncConnect;

  /// No description provided for @syncCompareTitle.
  ///
  /// In en, this message translates to:
  /// **'Compare the codes'**
  String get syncCompareTitle;

  /// No description provided for @syncCompareBody.
  ///
  /// In en, this message translates to:
  /// **'Does the other computer show this code?'**
  String get syncCompareBody;

  /// No description provided for @syncCodesMatch.
  ///
  /// In en, this message translates to:
  /// **'Yes, they match'**
  String get syncCodesMatch;

  /// No description provided for @syncCodesDiffer.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get syncCodesDiffer;

  /// No description provided for @syncWaiting.
  ///
  /// In en, this message translates to:
  /// **'Accept the pairing on the computer…'**
  String get syncWaiting;

  /// No description provided for @syncPaired.
  ///
  /// In en, this message translates to:
  /// **'Paired with {name}'**
  String syncPaired(String name);

  /// No description provided for @syncPairFailed.
  ///
  /// In en, this message translates to:
  /// **'Pairing failed. Show a new code on the computer and try again.'**
  String get syncPairFailed;

  /// No description provided for @syncQrNotFound.
  ///
  /// In en, this message translates to:
  /// **'No pairing code found in the photo. Try again a little closer.'**
  String get syncQrNotFound;

  /// No description provided for @syncDevices.
  ///
  /// In en, this message translates to:
  /// **'Paired devices'**
  String get syncDevices;

  /// No description provided for @syncNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No paired devices yet.'**
  String get syncNoDevices;

  /// No description provided for @syncNow.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get syncNow;

  /// No description provided for @syncAt.
  ///
  /// In en, this message translates to:
  /// **'At {address}'**
  String syncAt(String address);

  /// No description provided for @syncConnectsHere.
  ///
  /// In en, this message translates to:
  /// **'Connects to this computer'**
  String get syncConnectsHere;

  /// No description provided for @syncForget.
  ///
  /// In en, this message translates to:
  /// **'Forget'**
  String get syncForget;

  /// No description provided for @syncForgetTitle.
  ///
  /// In en, this message translates to:
  /// **'Forget {name}?'**
  String syncForgetTitle(String name);

  /// No description provided for @syncForgetBody.
  ///
  /// In en, this message translates to:
  /// **'The two devices will stop syncing. The data already on each one stays there.\n\n{name} will still list this device until you forget it there too.'**
  String syncForgetBody(String name);

  /// No description provided for @syncUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach {name}. Open the app on it (with automatic sync on) or its Sync screen, and check that both are on the same Wi-Fi.'**
  String syncUnreachable(String name);

  /// No description provided for @syncFailed.
  ///
  /// In en, this message translates to:
  /// **'Sync failed. Try again, or pair the devices again.'**
  String get syncFailed;

  /// No description provided for @syncDone.
  ///
  /// In en, this message translates to:
  /// **'Synced with {name}: {sent} sent, {received} received'**
  String syncDone(String name, int sent, int received);

  /// No description provided for @syncReceived.
  ///
  /// In en, this message translates to:
  /// **'{name} synced: {count} changes received'**
  String syncReceived(String name, int count);

  /// No description provided for @dayRuleLabel.
  ///
  /// In en, this message translates to:
  /// **'Which day'**
  String get dayRuleLabel;

  /// No description provided for @dayRuleSame.
  ///
  /// In en, this message translates to:
  /// **'Same day number as the first date'**
  String get dayRuleSame;

  /// No description provided for @dayRuleFirstDay.
  ///
  /// In en, this message translates to:
  /// **'1st of the month'**
  String get dayRuleFirstDay;

  /// No description provided for @dayRuleMidMonth.
  ///
  /// In en, this message translates to:
  /// **'15th of the month'**
  String get dayRuleMidMonth;

  /// No description provided for @dayRuleLastDay.
  ///
  /// In en, this message translates to:
  /// **'Last day of the month'**
  String get dayRuleLastDay;

  /// No description provided for @dayRuleFirstWorkingDay.
  ///
  /// In en, this message translates to:
  /// **'First working day of the month (Mon–Fri)'**
  String get dayRuleFirstWorkingDay;

  /// No description provided for @dayRuleLastWorkingDay.
  ///
  /// In en, this message translates to:
  /// **'Last working day of the month (Mon–Fri)'**
  String get dayRuleLastWorkingDay;

  /// No description provided for @dayRuleFirstWeekday.
  ///
  /// In en, this message translates to:
  /// **'First {weekday} of the month'**
  String dayRuleFirstWeekday(String weekday);

  /// No description provided for @dayRuleSecondWeekday.
  ///
  /// In en, this message translates to:
  /// **'Second {weekday} of the month'**
  String dayRuleSecondWeekday(String weekday);

  /// No description provided for @dayRuleThirdWeekday.
  ///
  /// In en, this message translates to:
  /// **'Third {weekday} of the month'**
  String dayRuleThirdWeekday(String weekday);

  /// No description provided for @dayRuleFourthWeekday.
  ///
  /// In en, this message translates to:
  /// **'Fourth {weekday} of the month'**
  String dayRuleFourthWeekday(String weekday);

  /// No description provided for @dayRuleLastWeekday.
  ///
  /// In en, this message translates to:
  /// **'Last {weekday} of the month'**
  String dayRuleLastWeekday(String weekday);

  /// No description provided for @ruleWeekdayLabel.
  ///
  /// In en, this message translates to:
  /// **'Day of the week'**
  String get ruleWeekdayLabel;

  /// No description provided for @startingFromLabel.
  ///
  /// In en, this message translates to:
  /// **'Starting from'**
  String get startingFromLabel;

  /// No description provided for @firstEntryOn.
  ///
  /// In en, this message translates to:
  /// **'First entry: {date}'**
  String firstEntryOn(String date);

  /// No description provided for @frequencyWithRule.
  ///
  /// In en, this message translates to:
  /// **'{frequency} ({rule})'**
  String frequencyWithRule(String frequency, String rule);

  /// No description provided for @budgetAmountMode.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get budgetAmountMode;

  /// No description provided for @budgetPercentMode.
  ///
  /// In en, this message translates to:
  /// **'% of income'**
  String get budgetPercentMode;

  /// No description provided for @percentLabel.
  ///
  /// In en, this message translates to:
  /// **'Percentage of the month\'s income'**
  String get percentLabel;

  /// No description provided for @percentInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a percentage from 0.01 to 100'**
  String get percentInvalid;

  /// No description provided for @percentPreview.
  ///
  /// In en, this message translates to:
  /// **'{amount} this month, from {income} of income'**
  String percentPreview(String amount, String income);

  /// No description provided for @percentHelp.
  ///
  /// In en, this message translates to:
  /// **'All income of the month, including recurring income still to come.'**
  String get percentHelp;

  /// No description provided for @budgetNoIncomeYet.
  ///
  /// In en, this message translates to:
  /// **'No income this month yet'**
  String get budgetNoIncomeYet;

  /// No description provided for @categoryWithPercent.
  ///
  /// In en, this message translates to:
  /// **'{name} · {percent} %'**
  String categoryWithPercent(String name, String percent);

  /// No description provided for @updatesSection.
  ///
  /// In en, this message translates to:
  /// **'Updates'**
  String get updatesSection;

  /// No description provided for @searchUpdates.
  ///
  /// In en, this message translates to:
  /// **'Search for updates'**
  String get searchUpdates;

  /// No description provided for @thisVersion.
  ///
  /// In en, this message translates to:
  /// **'This version: {version}'**
  String thisVersion(String version);

  /// No description provided for @devBuild.
  ///
  /// In en, this message translates to:
  /// **'development build'**
  String get devBuild;

  /// No description provided for @autoUpdates.
  ///
  /// In en, this message translates to:
  /// **'Check for updates automatically'**
  String get autoUpdates;

  /// No description provided for @autoUpdatesSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Once a day, when you open the app. It only contacts GitHub, and sends nothing about you.'**
  String get autoUpdatesSubtitle;

  /// No description provided for @updateAvailable.
  ///
  /// In en, this message translates to:
  /// **'Version {version} is available'**
  String updateAvailable(String version);

  /// No description provided for @updateAvailableBody.
  ///
  /// In en, this message translates to:
  /// **'Your browser will open the download page. Install the file for your device over the current app: your data stays.'**
  String get updateAvailableBody;

  /// No description provided for @updateDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get updateDownload;

  /// No description provided for @upToDate.
  ///
  /// In en, this message translates to:
  /// **'You have the latest version ({version}).'**
  String upToDate(String version);

  /// No description provided for @noRelease.
  ///
  /// In en, this message translates to:
  /// **'No release found. While the repository is private, the app can\'t see its releases.'**
  String get noRelease;

  /// No description provided for @checkFailed.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t check for updates. Check your internet connection and try again.'**
  String get checkFailed;

  /// No description provided for @syncAutoTitle.
  ///
  /// In en, this message translates to:
  /// **'Automatic sync'**
  String get syncAutoTitle;

  /// No description provided for @syncAutoPhone.
  ///
  /// In en, this message translates to:
  /// **'While the app is open: syncs when you open it, a few seconds after each change, and every 15 minutes. The computer\'s app must be open too.'**
  String get syncAutoPhone;

  /// No description provided for @syncAutoComputer.
  ///
  /// In en, this message translates to:
  /// **'While the app is open, even minimised, your phone can sync with this computer without opening this screen'**
  String get syncAutoComputer;

  /// No description provided for @syncAllSubtitle.
  ///
  /// In en, this message translates to:
  /// **'With every paired computer, now'**
  String get syncAllSubtitle;

  /// No description provided for @syncAllNone.
  ///
  /// In en, this message translates to:
  /// **'No paired computer yet. Pair one in Sync with your devices.'**
  String get syncAllNone;

  /// No description provided for @syncAllDone.
  ///
  /// In en, this message translates to:
  /// **'Synced: {count} changes received'**
  String syncAllDone(int count);

  /// No description provided for @sortCustom.
  ///
  /// In en, this message translates to:
  /// **'My order'**
  String get sortCustom;

  /// No description provided for @dragToReorder.
  ///
  /// In en, this message translates to:
  /// **'Drag ≡ to put them in your own order.'**
  String get dragToReorder;

  /// No description provided for @categoryNew.
  ///
  /// In en, this message translates to:
  /// **'New category'**
  String get categoryNew;

  /// No description provided for @categoryEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit category'**
  String get categoryEdit;

  /// No description provided for @categoryName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get categoryName;

  /// No description provided for @categoryNameEmpty.
  ///
  /// In en, this message translates to:
  /// **'Enter a name'**
  String get categoryNameEmpty;

  /// No description provided for @categoryIcon.
  ///
  /// In en, this message translates to:
  /// **'Icon'**
  String get categoryIcon;

  /// No description provided for @categoryColor.
  ///
  /// In en, this message translates to:
  /// **'Colour'**
  String get categoryColor;

  /// No description provided for @syncWaitingCode.
  ///
  /// In en, this message translates to:
  /// **'On the computer, check that it shows this same code, then press Pair:'**
  String get syncWaitingCode;

  /// No description provided for @syncForgotten.
  ///
  /// In en, this message translates to:
  /// **'Forgot {name}. Remember to forget this device on {name} too.'**
  String syncForgotten(String name);

  /// No description provided for @appearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearance;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'Device'**
  String get themeSystem;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @accentGreen.
  ///
  /// In en, this message translates to:
  /// **'Green'**
  String get accentGreen;

  /// No description provided for @accentTeal.
  ///
  /// In en, this message translates to:
  /// **'Teal'**
  String get accentTeal;

  /// No description provided for @accentBlue.
  ///
  /// In en, this message translates to:
  /// **'Blue'**
  String get accentBlue;

  /// No description provided for @accentIndigo.
  ///
  /// In en, this message translates to:
  /// **'Indigo'**
  String get accentIndigo;

  /// No description provided for @accentPurple.
  ///
  /// In en, this message translates to:
  /// **'Purple'**
  String get accentPurple;

  /// No description provided for @accentOrange.
  ///
  /// In en, this message translates to:
  /// **'Orange'**
  String get accentOrange;

  /// No description provided for @tabShared.
  ///
  /// In en, this message translates to:
  /// **'Shared'**
  String get tabShared;

  /// No description provided for @sharedWith.
  ///
  /// In en, this message translates to:
  /// **'Shared with {name}'**
  String sharedWith(String name);

  /// No description provided for @paidByLabel.
  ///
  /// In en, this message translates to:
  /// **'Paid by'**
  String get paidByLabel;

  /// No description provided for @paidByMe.
  ///
  /// In en, this message translates to:
  /// **'Me'**
  String get paidByMe;

  /// No description provided for @splitLabel.
  ///
  /// In en, this message translates to:
  /// **'Split'**
  String get splitLabel;

  /// No description provided for @splitHalf.
  ///
  /// In en, this message translates to:
  /// **'Half each'**
  String get splitHalf;

  /// No description provided for @splitForName.
  ///
  /// In en, this message translates to:
  /// **'All for {name}'**
  String splitForName(String name);

  /// No description provided for @splitForMe.
  ///
  /// In en, this message translates to:
  /// **'All for me'**
  String get splitForMe;

  /// No description provided for @splitCustom.
  ///
  /// In en, this message translates to:
  /// **'Custom'**
  String get splitCustom;

  /// No description provided for @payerPartLabel.
  ///
  /// In en, this message translates to:
  /// **'Payer\'s part (%)'**
  String get payerPartLabel;

  /// No description provided for @sharePercentInvalid.
  ///
  /// In en, this message translates to:
  /// **'Enter a % from 0 to 100'**
  String get sharePercentInvalid;

  /// No description provided for @owesYou.
  ///
  /// In en, this message translates to:
  /// **'{name} owes you {amount}'**
  String owesYou(String name, String amount);

  /// No description provided for @youOwe.
  ///
  /// In en, this message translates to:
  /// **'You owe {name} {amount}'**
  String youOwe(String name, String amount);

  /// No description provided for @allSquare.
  ///
  /// In en, this message translates to:
  /// **'All square'**
  String get allSquare;

  /// No description provided for @settleUp.
  ///
  /// In en, this message translates to:
  /// **'Settle up'**
  String get settleUp;

  /// No description provided for @settleYouPay.
  ///
  /// In en, this message translates to:
  /// **'Record that you paid {name} {amount}?'**
  String settleYouPay(String name, String amount);

  /// No description provided for @settleTheyPay.
  ///
  /// In en, this message translates to:
  /// **'Record that {name} paid you {amount}?'**
  String settleTheyPay(String name, String amount);

  /// No description provided for @paidByYou.
  ///
  /// In en, this message translates to:
  /// **'Paid by you'**
  String get paidByYou;

  /// No description provided for @paidByName.
  ///
  /// In en, this message translates to:
  /// **'Paid by {name}'**
  String paidByName(String name);

  /// No description provided for @yourPart.
  ///
  /// In en, this message translates to:
  /// **'Your part: {amount}'**
  String yourPart(String amount);

  /// No description provided for @noSharedYet.
  ///
  /// In en, this message translates to:
  /// **'No shared expenses yet. Switch on \"Shared\" when you add an expense.'**
  String get noSharedYet;

  /// No description provided for @noPartnerYet.
  ///
  /// In en, this message translates to:
  /// **'Pair with the person you share expenses with: a partner, a flatmate, a friend… Only the expenses you share travel between your phones; the rest stays private.'**
  String get noPartnerYet;

  /// No description provided for @sharedCategoryLocked.
  ///
  /// In en, this message translates to:
  /// **'Shared expenses use this category, so it stays on'**
  String get sharedCategoryLocked;

  /// No description provided for @deleteSharedQuestion.
  ///
  /// In en, this message translates to:
  /// **'Delete this shared expense on both phones?'**
  String get deleteSharedQuestion;

  /// No description provided for @editShared.
  ///
  /// In en, this message translates to:
  /// **'Edit shared expense'**
  String get editShared;

  /// No description provided for @pairPartner.
  ///
  /// In en, this message translates to:
  /// **'Pair with someone'**
  String get pairPartner;

  /// No description provided for @partnerYourName.
  ///
  /// In en, this message translates to:
  /// **'Your name (the other person will see it)'**
  String get partnerYourName;

  /// No description provided for @partnerShowCode.
  ///
  /// In en, this message translates to:
  /// **'Show my code'**
  String get partnerShowCode;

  /// No description provided for @partnerLetPhoto.
  ///
  /// In en, this message translates to:
  /// **'Let the other person take a photo of this code with the app.'**
  String get partnerLetPhoto;

  /// No description provided for @partnerTakePhoto.
  ///
  /// In en, this message translates to:
  /// **'Photograph their code'**
  String get partnerTakePhoto;

  /// No description provided for @partnerCompare.
  ///
  /// In en, this message translates to:
  /// **'Check that {name}\'s phone shows the same code: {code}'**
  String partnerCompare(String name, String code);

  /// No description provided for @partnerCodesMatch.
  ///
  /// In en, this message translates to:
  /// **'Codes match'**
  String get partnerCodesMatch;

  /// No description provided for @partnerPaired.
  ///
  /// In en, this message translates to:
  /// **'Paired with {name}'**
  String partnerPaired(String name);

  /// No description provided for @partnerPhoneOnly.
  ///
  /// In en, this message translates to:
  /// **'Pairing for shared expenses works from the phone. Your laptop then gets the shared expenses through sync.'**
  String get partnerPhoneOnly;

  /// No description provided for @partnerNoCode.
  ///
  /// In en, this message translates to:
  /// **'No pairing code found in the photo'**
  String get partnerNoCode;

  /// No description provided for @partnerSelf.
  ///
  /// In en, this message translates to:
  /// **'That\'s your own code'**
  String get partnerSelf;

  /// No description provided for @partnerLinkElsewhere.
  ///
  /// In en, this message translates to:
  /// **'Sending and importing updates works on the phone that was paired.'**
  String get partnerLinkElsewhere;

  /// No description provided for @sendUpdate.
  ///
  /// In en, this message translates to:
  /// **'Send update'**
  String get sendUpdate;

  /// No description provided for @importUpdate.
  ///
  /// In en, this message translates to:
  /// **'Import update'**
  String get importUpdate;

  /// No description provided for @updateImported.
  ///
  /// In en, this message translates to:
  /// **'Update imported ({count} changes)'**
  String updateImported(int count);

  /// No description provided for @updateUnreadable.
  ///
  /// In en, this message translates to:
  /// **'This file isn\'t an update from the person you share with, or it is damaged'**
  String get updateUnreadable;

  /// No description provided for @updateNewer.
  ///
  /// In en, this message translates to:
  /// **'This update comes from a newer version of the app. Update the app first.'**
  String get updateNewer;

  /// No description provided for @updateInvalid.
  ///
  /// In en, this message translates to:
  /// **'This update contains data that isn\'t valid; nothing was changed'**
  String get updateInvalid;

  /// No description provided for @updateTooBig.
  ///
  /// In en, this message translates to:
  /// **'This file is too big to be an update'**
  String get updateTooBig;

  /// No description provided for @updateSaved.
  ///
  /// In en, this message translates to:
  /// **'Update saved'**
  String get updateSaved;

  /// No description provided for @unpairPartner.
  ///
  /// In en, this message translates to:
  /// **'Unpair'**
  String get unpairPartner;

  /// No description provided for @unpairQuestion.
  ///
  /// In en, this message translates to:
  /// **'Unpair from {name}? The shared expenses stay as history; you can pair again later.'**
  String unpairQuestion(String name);

  /// No description provided for @meetTitle.
  ///
  /// In en, this message translates to:
  /// **'Exchange in person'**
  String get meetTitle;

  /// No description provided for @meetIntro.
  ///
  /// In en, this message translates to:
  /// **'When you\'re together, exchange updates directly, without files. Both phones need to be on the same Wi-Fi, or one phone\'s hotspot is on and the other is connected to it. One phone shows its code and the other photographs it.'**
  String get meetIntro;

  /// No description provided for @meetWaiting.
  ///
  /// In en, this message translates to:
  /// **'Keep this screen open. On {name}\'s phone: Shared › Exchange in person › Photograph their code.'**
  String meetWaiting(String name);

  /// No description provided for @meetNoNetwork.
  ///
  /// In en, this message translates to:
  /// **'This phone isn\'t on a Wi-Fi or hotspot. Connect both phones to the same Wi-Fi, or turn on this phone\'s hotspot and connect the other one to it.'**
  String get meetNoNetwork;

  /// No description provided for @meetNoCode.
  ///
  /// In en, this message translates to:
  /// **'No exchange code found in the photo'**
  String get meetNoCode;

  /// No description provided for @meetDone.
  ///
  /// In en, this message translates to:
  /// **'Up to date with {name}.'**
  String meetDone(String name);

  /// No description provided for @meetReceived.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{Nothing new arrived.} =1{1 change arrived.} other{{count} changes arrived.}}'**
  String meetReceived(int count);

  /// No description provided for @meetUnreachable.
  ///
  /// In en, this message translates to:
  /// **'Couldn\'t reach the other phone. Check that both are on the same Wi-Fi or hotspot and that its code is still on screen.'**
  String get meetUnreachable;

  /// No description provided for @meetWrongPhone.
  ///
  /// In en, this message translates to:
  /// **'That code is from a phone you aren\'t paired with.'**
  String get meetWrongPhone;

  /// No description provided for @meetInterrupted.
  ///
  /// In en, this message translates to:
  /// **'The connection broke before the exchange finished. Try again.'**
  String get meetInterrupted;

  /// No description provided for @meetClose.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get meetClose;

  /// No description provided for @updateInstall.
  ///
  /// In en, this message translates to:
  /// **'Update'**
  String get updateInstall;

  /// No description provided for @updateInstallBody.
  ///
  /// In en, this message translates to:
  /// **'The app downloads the new version and checks it, then Android asks you to install it. Your data stays.'**
  String get updateInstallBody;

  /// No description provided for @updateDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading and checking the update…'**
  String get updateDownloading;

  /// No description provided for @updateHandingOver.
  ///
  /// In en, this message translates to:
  /// **'Handing the update to Android…'**
  String get updateHandingOver;

  /// No description provided for @updateConfirmOnAndroid.
  ///
  /// In en, this message translates to:
  /// **'Android will now ask you to confirm the update. Budget closes while it installs: open it again when Android says it\'s done. Your data stays.'**
  String get updateConfirmOnAndroid;

  /// No description provided for @updateInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing the update… Budget may close or restart by itself while Android replaces it.'**
  String get updateInstalling;

  /// No description provided for @updateAllowInstall.
  ///
  /// In en, this message translates to:
  /// **'First allow Budget to install updates: switch on \"Allow from this source\" on the page that just opened, come back, and tap Update again.'**
  String get updateAllowInstall;

  /// No description provided for @updateInstallFailed.
  ///
  /// In en, this message translates to:
  /// **'The update couldn\'t be downloaded or didn\'t pass the check. You can download it in the browser instead.'**
  String get updateInstallFailed;

  /// No description provided for @sharedSavedHint.
  ///
  /// In en, this message translates to:
  /// **'Saved. {name} sees it after you exchange updates (Shared tab).'**
  String sharedSavedHint(String name);

  /// No description provided for @exchangeExplain.
  ///
  /// In en, this message translates to:
  /// **'Shared expenses stay on this phone until you exchange them with {name}. Together on the same Wi-Fi, exchange in person; otherwise send a file with any app.'**
  String exchangeExplain(String name);

  /// No description provided for @sendAsFile.
  ///
  /// In en, this message translates to:
  /// **'Send as a file'**
  String get sendAsFile;

  /// No description provided for @importFile.
  ///
  /// In en, this message translates to:
  /// **'Open a file from {name}'**
  String importFile(String name);

  /// No description provided for @updateHide.
  ///
  /// In en, this message translates to:
  /// **'Hide'**
  String get updateHide;

  /// No description provided for @updateCancelled.
  ///
  /// In en, this message translates to:
  /// **'Update cancelled. You can try again whenever you like.'**
  String get updateCancelled;

  /// No description provided for @updateBlocked.
  ///
  /// In en, this message translates to:
  /// **'Android didn\'t allow the update. A protection setting such as Samsung\'s Auto Blocker may be on: switch it off for a moment and tap Update again, or download it in the browser.'**
  String get updateBlocked;

  /// No description provided for @updateNoSpace.
  ///
  /// In en, this message translates to:
  /// **'Not enough free space on the phone for the update. Free some space and tap Update again.'**
  String get updateNoSpace;

  /// No description provided for @updateFailedAndroid.
  ///
  /// In en, this message translates to:
  /// **'Android couldn\'t install the update. Tap Update again, or download it in the browser.'**
  String get updateFailedAndroid;

  /// No description provided for @openedFileNotPaired.
  ///
  /// In en, this message translates to:
  /// **'This is an update file from a partner, but this phone isn\'t paired with anyone yet. Pair in the Shared tab first.'**
  String get openedFileNotPaired;

  /// No description provided for @updateNotifChannel.
  ///
  /// In en, this message translates to:
  /// **'App updates'**
  String get updateNotifChannel;

  /// No description provided for @updateNotifTitle.
  ///
  /// In en, this message translates to:
  /// **'Updating Budget to {version}'**
  String updateNotifTitle(String version);

  /// No description provided for @updateNotifDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading…'**
  String get updateNotifDownloading;

  /// No description provided for @updateNotifConfirm.
  ///
  /// In en, this message translates to:
  /// **'Confirm the update on screen'**
  String get updateNotifConfirm;

  /// No description provided for @updateNotifInstalling.
  ///
  /// In en, this message translates to:
  /// **'Installing… this goes away when it\'s done'**
  String get updateNotifInstalling;

  /// No description provided for @updateNotifFailed.
  ///
  /// In en, this message translates to:
  /// **'Budget wasn\'t updated'**
  String get updateNotifFailed;

  /// No description provided for @updateNotifSeeWhy.
  ///
  /// In en, this message translates to:
  /// **'Open Budget to see why.'**
  String get updateNotifSeeWhy;

  /// No description provided for @meetSearching.
  ///
  /// In en, this message translates to:
  /// **'Looking for {name}\'s phone… Open \"Exchange in person\" on it too, on the same Wi-Fi. This takes a few seconds.'**
  String meetSearching(String name);

  /// No description provided for @meetOrQr.
  ///
  /// In en, this message translates to:
  /// **'Not finding each other (another network, a hotspot)? Use a QR code:'**
  String get meetOrQr;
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
      <String>['ca', 'en', 'es'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ca':
      return AppLocalizationsCa();
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
