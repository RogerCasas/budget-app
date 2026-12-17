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
