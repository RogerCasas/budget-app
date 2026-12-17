// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appTitle => 'Presupuesto';

  @override
  String get previousMonth => 'Mes anterior';

  @override
  String get nextMonth => 'Mes siguiente';

  @override
  String get settings => 'Ajustes';

  @override
  String get add => 'Añadir';

  @override
  String get income => 'Ingresos';

  @override
  String get expenses => 'Gastos';

  @override
  String get balance => 'Balance';

  @override
  String overBudgetBy(String category, String amount) {
    return '⚠ $category: $amount por encima del presupuesto';
  }

  @override
  String budgetUsedShort(String category, int percent) {
    return '$category: $percent % del presupuesto usado';
  }

  @override
  String get noEntriesThisMonth => 'Aún no hay movimientos este mes.';

  @override
  String get openError => 'No se han podido abrir tus datos de forma segura.';

  @override
  String addedRecurring(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Se han añadido $count movimientos periódicos',
      one: 'Se ha añadido 1 movimiento periódico',
    );
    return '$_temp0';
  }

  @override
  String get tabEntries => 'Movimientos';

  @override
  String get tabBudgets => 'Presupuestos';

  @override
  String get tabCharts => 'Gráficos';

  @override
  String get tabRecurring => 'Periódicos';

  @override
  String get pickCategory => 'Elige una categoría';

  @override
  String budgetOverSnack(
    String category,
    int percent,
    String spent,
    String limit,
  ) {
    return '$category: presupuesto superado ($percent %, $spent de $limit)';
  }

  @override
  String budgetUsedSnack(String category, int percent) {
    return '$category: $percent % del presupuesto mensual usado';
  }

  @override
  String get takePhoto => 'Hacer una foto';

  @override
  String get choosePhoto => 'Elegir una foto';

  @override
  String get scanCheck => 'Revisa los valores, elige una categoría y guarda.';

  @override
  String get scanUnreadable =>
      'No se ha podido leer este tique. Introdúcelo a mano.';

  @override
  String get scanFailed => 'No se ha podido leer la foto. Vuelve a intentarlo.';

  @override
  String get deleteEntryQuestion => '¿Eliminar este movimiento?';

  @override
  String get editEntry => 'Editar movimiento';

  @override
  String get newEntry => 'Nuevo movimiento';

  @override
  String get scanReceipt => 'Escanear tique';

  @override
  String get delete => 'Eliminar';

  @override
  String get category => 'Categoría';

  @override
  String get noteOptional => 'Nota (opcional)';

  @override
  String get save => 'Guardar';

  @override
  String get amount => 'Importe';

  @override
  String get amountInvalid => 'Introduce un importe entre 0,01 y 1.000.000 €';

  @override
  String get expense => 'Gasto';

  @override
  String get incomeOne => 'Ingreso';

  @override
  String get cancel => 'Cancelar';

  @override
  String budgetsTitle(String month) {
    return 'Presupuestos · $month';
  }

  @override
  String get allBudgets => 'Todos los presupuestos';

  @override
  String spentOfLimit(String spent, String limit) {
    return '$spent\nde $limit';
  }

  @override
  String get budgetsIntro =>
      'Toca una categoría para ponerle un límite mensual. Recibirás un aviso al 80 % y si lo superas.';

  @override
  String categoryBudgetTitle(String category) {
    return 'Presupuesto mensual: $category';
  }

  @override
  String get limit => 'Límite';

  @override
  String get remove => 'Quitar';

  @override
  String noBudgetSpent(String amount) {
    return 'Sin presupuesto · $amount gastado';
  }

  @override
  String get everyWeek => 'Cada semana';

  @override
  String get everyMonth => 'Cada mes';

  @override
  String get everyYear => 'Cada año';

  @override
  String get recurringIntro =>
      'Añade gastos e ingresos que se repiten, como el alquiler o tu nómina. Se añaden a tus movimientos automáticamente en su fecha.';

  @override
  String frequencyNext(String frequency, String date) {
    return '$frequency · próximo $date';
  }

  @override
  String get stopRecurringQuestion =>
      '¿Detener este movimiento periódico? Los ya añadidos se mantienen.';

  @override
  String get editRecurring => 'Editar periódico';

  @override
  String get newRecurring => 'Nuevo periódico';

  @override
  String get repeats => 'Se repite';

  @override
  String get scheduleFixed => 'Fija una vez añadidos movimientos';

  @override
  String get recurringName => 'Nombre (p. ej. Alquiler, Netflix)';

  @override
  String get spendingByCategory => 'Gasto por categoría';

  @override
  String get incomeVsExpenses => 'Ingresos vs. gastos';

  @override
  String monthsShort(int count) {
    return '$count m';
  }

  @override
  String get noExpensesThisMonth => 'No hay gastos este mes.';

  @override
  String get spent => 'Gastado';

  @override
  String monthlyAverage(int count) {
    return 'Media mensual de $count meses';
  }

  @override
  String avgIncome(String amount) {
    return 'Ingresos: $amount';
  }

  @override
  String avgExpenses(String amount) {
    return 'Gastos: $amount';
  }

  @override
  String avgSaved(String amount) {
    return 'Ahorrado: $amount';
  }

  @override
  String avgSavedRate(String amount, int percent) {
    return 'Ahorrado: $amount ($percent % de los ingresos)';
  }

  @override
  String get otherCategories => 'Otras categorías';

  @override
  String get lockEnableFailed =>
      'No se ha podido activar el bloqueo. Configura primero la huella, la cara o un PIN en este dispositivo. (No disponible en Linux.)';

  @override
  String get backupSaved => 'Copia guardada.';

  @override
  String get backupFailed => 'No se ha podido crear la copia.';

  @override
  String get replaceAllQuestion => '¿Sustituir todos los datos?';

  @override
  String get replaceAllBody =>
      'Todo lo que hay ahora en la app se sustituirá por la copia. No se puede deshacer.';

  @override
  String get replace => 'Sustituir';

  @override
  String restored(int entries, int categories) {
    return 'Restaurados $entries movimientos y $categories categorías.';
  }

  @override
  String get restoreFailed => 'No se ha podido restaurar esta copia.';

  @override
  String get security => 'Seguridad';

  @override
  String get appLock => 'Bloqueo de la app';

  @override
  String get appLockSubtitle =>
      'Pedir huella o PIN del dispositivo al abrir la app y tras 1 minuto en segundo plano';

  @override
  String get backupSection => 'Copia de seguridad';

  @override
  String get createBackup => 'Crear copia cifrada';

  @override
  String get createBackupSubtitle =>
      'Protegida con contraseña. Guárdala donde quieras, p. ej. Google Drive o tu ordenador.';

  @override
  String get restoreBackup => 'Restaurar una copia';

  @override
  String get restoreBackupSubtitle => 'Sustituye todos los datos de la app';

  @override
  String get backupPassword => 'Contraseña de la copia';

  @override
  String get enterBackupPassword => 'Introduce la contraseña de la copia';

  @override
  String backupPasswordHint(int min) {
    return 'Usa al menos $min caracteres y guárdala en tu gestor de contraseñas. Sin ella la copia no se podrá abrir nunca, ni siquiera nosotros.';
  }

  @override
  String get password => 'Contraseña';

  @override
  String passwordMin(int min) {
    return 'Al menos $min caracteres';
  }

  @override
  String get enterPassword => 'Introduce la contraseña';

  @override
  String get repeatPassword => 'Repite la contraseña';

  @override
  String get passwordsMismatch => 'Las contraseñas no coinciden';

  @override
  String get ok => 'Aceptar';

  @override
  String get appLocked => 'Presupuesto está bloqueado';

  @override
  String get unlock => 'Desbloquear';

  @override
  String get unlockReason => 'Desbloquea Presupuesto';

  @override
  String get language => 'Idioma';

  @override
  String get languageSystem => 'Idioma del dispositivo';

  @override
  String get errNotBackup => 'Este archivo no es una copia de Presupuesto.';

  @override
  String get errNewerVersion =>
      'Esta copia se hizo con una versión más nueva de la app.';

  @override
  String get errDifferentVersion =>
      'Esta copia se hizo con otra versión de la app.';

  @override
  String get errDamaged => 'El archivo de copia está dañado.';

  @override
  String get errWrongPassword =>
      'Contraseña incorrecta o archivo de copia dañado.';

  @override
  String get errTooBig => 'El archivo es demasiado grande para ser una copia.';

  @override
  String get errInvalidContents => 'El contenido de la copia no es válido.';

  @override
  String get catGroceries => 'Supermercado';

  @override
  String get catEatingOut => 'Restaurantes';

  @override
  String get catHousing => 'Vivienda';

  @override
  String get catBills => 'Facturas y suministros';

  @override
  String get catTransport => 'Transporte';

  @override
  String get catHealth => 'Salud';

  @override
  String get catShopping => 'Compras';

  @override
  String get catLeisure => 'Ocio';

  @override
  String get catEducation => 'Formación';

  @override
  String get catOther => 'Otros';

  @override
  String get catSalary => 'Nómina';

  @override
  String get catOtherIncome => 'Otros ingresos';

  @override
  String get about => 'Acerca de';

  @override
  String get licenses => 'Licencias de código abierto';

  @override
  String get licensesSubtitle =>
      'Gratuita y de código abierto, con licencia Apache 2.0.';

  @override
  String get dateLabel => 'Fecha';

  @override
  String get firstDateLabel => 'Primera fecha';
}
