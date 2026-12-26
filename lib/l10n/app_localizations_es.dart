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
  String get openKeyMissing =>
      'Tus datos siguen en este dispositivo, pero no se ha podido leer la clave que los desbloquea. No se ha cambiado nada. Reinicia el teléfono y vuelve a abrir la app. Si sigue pasando, reinstala la app y restaura tu última copia de seguridad.';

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
  String scanFailedCode(String message, String code) {
    return '$message ($code)';
  }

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
  String get catInvestment => 'Inversión';

  @override
  String get catShared => 'Compartido';

  @override
  String get backToTop => 'Volver arriba';

  @override
  String amountPreview(String percent, String income) {
    return '$percent % de los ingresos de este mes ($income)';
  }

  @override
  String get catSport => 'Deporte';

  @override
  String get categoriesTile => 'Categorías';

  @override
  String get categoriesTileSubtitle => 'Elige qué categorías mostrar';

  @override
  String get categoriesIntro =>
      'Toca una categoría para cambiarle el nombre o el icono. Las categorías desactivadas no aparecen al añadir movimientos, periódicos o presupuestos. Los movimientos anteriores las conservan.';

  @override
  String get categoryLastOne =>
      'Deja al menos una categoría activa de cada tipo.';

  @override
  String get sortBy => 'Ordenar por';

  @override
  String get sortNextFirst => 'Próxima fecha: más cercana primero';

  @override
  String get sortNextLast => 'Próxima fecha: más lejana primero';

  @override
  String get sortAmountHigh => 'Importe: de mayor a menor';

  @override
  String get sortAmountLow => 'Importe: de menor a mayor';

  @override
  String get sortName => 'Nombre (A–Z)';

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

  @override
  String get syncTitle => 'Sincronización';

  @override
  String get syncTile => 'Sincronizar con tus dispositivos';

  @override
  String get syncTileSubtitle =>
      'Móvil y ordenadores en la misma wifi, cifrado';

  @override
  String syncListening(String address) {
    return 'Deja esta pantalla abierta mientras tus otros dispositivos sincronizan. Este ordenador está en $address.';
  }

  @override
  String get syncNoAddress =>
      'Este ordenador no está conectado a una red doméstica.';

  @override
  String syncPortBusy(int port) {
    return 'No se pueden esperar dispositivos en el puerto $port. ¿Tienes la app abierta dos veces?';
  }

  @override
  String get syncPairPhone => 'Vincular un móvil';

  @override
  String get syncPairPhoneSubtitle => 'Muestra un código QR durante 2 minutos';

  @override
  String get syncPairComputer => 'Vincular con un ordenador';

  @override
  String get syncPairComputerPhone =>
      'Haz una foto de su código QR o escribe su dirección';

  @override
  String get syncPairComputerTyped =>
      'Escribe la dirección que muestra el otro ordenador';

  @override
  String get syncQrTitle => 'Haz una foto de este código con el móvil';

  @override
  String syncQrHelp(String address) {
    return 'En el móvil: Ajustes › Sincronización › Vincular con un ordenador. O escribe allí esta dirección: $address';
  }

  @override
  String syncExpiresIn(int seconds) {
    return 'El código funciona $seconds segundos más';
  }

  @override
  String get syncExpired => 'El código ha caducado.';

  @override
  String get syncNewCode => 'Nuevo código';

  @override
  String syncConfirmTitle(String name) {
    return '¿Vincular con $name?';
  }

  @override
  String syncConfirmBody(String name) {
    return 'Acepta solo si $name muestra este mismo código:';
  }

  @override
  String get syncAccept => 'Vincular';

  @override
  String get syncPhoto => 'Hacer una foto del código QR';

  @override
  String get syncTypeAddress => 'Escribir la dirección';

  @override
  String get syncAddressLabel => 'Dirección del ordenador';

  @override
  String get syncPortLabel => 'Puerto';

  @override
  String get syncAddressInvalid =>
      'Escribe una dirección de la red doméstica, como 192.168.1.23';

  @override
  String get syncPortInvalid => 'Escribe un número del 1 al 65535';

  @override
  String get syncConnect => 'Conectar';

  @override
  String get syncCompareTitle => 'Compara los códigos';

  @override
  String get syncCompareBody => '¿El otro ordenador muestra este código?';

  @override
  String get syncCodesMatch => 'Sí, coinciden';

  @override
  String get syncCodesDiffer => 'No';

  @override
  String get syncWaiting => 'Acepta la vinculación en el ordenador…';

  @override
  String syncPaired(String name) {
    return 'Vinculado con $name';
  }

  @override
  String get syncPairFailed =>
      'La vinculación ha fallado. Muestra un código nuevo en el ordenador y vuelve a intentarlo.';

  @override
  String get syncQrNotFound =>
      'No se ha encontrado ningún código en la foto. Prueba un poco más cerca.';

  @override
  String get syncDevices => 'Dispositivos vinculados';

  @override
  String get syncNoDevices => 'Aún no hay dispositivos vinculados.';

  @override
  String get syncNow => 'Sincronizar ahora';

  @override
  String syncAt(String address) {
    return 'En $address';
  }

  @override
  String get syncConnectsHere => 'Se conecta a este ordenador';

  @override
  String get syncForget => 'Olvidar';

  @override
  String syncForgetTitle(String name) {
    return '¿Olvidar $name?';
  }

  @override
  String syncForgetBody(String name) {
    return 'Los dos dispositivos dejarán de sincronizar. Los datos que ya tiene cada uno se quedan.\n\n$name seguirá mostrando este dispositivo hasta que también lo olvides allí.';
  }

  @override
  String syncUnreachable(String name) {
    return 'No se ha podido conectar con $name. Abre en él la app (con la sincronización automática activada) o su pantalla de sincronización, y comprueba que ambos estáis en la misma wifi.';
  }

  @override
  String get syncFailed =>
      'La sincronización ha fallado. Vuelve a intentarlo o vincula de nuevo los dispositivos.';

  @override
  String syncDone(String name, int sent, int received) {
    return 'Sincronizado con $name: $sent enviados, $received recibidos';
  }

  @override
  String syncReceived(String name, int count) {
    return '$name ha sincronizado: $count cambios recibidos';
  }

  @override
  String get dayRuleLabel => 'Qué día';

  @override
  String get dayRuleSame => 'El mismo día que la primera fecha';

  @override
  String get dayRuleFirstDay => 'Día 1 del mes';

  @override
  String get dayRuleMidMonth => 'Día 15 del mes';

  @override
  String get dayRuleLastDay => 'Último día del mes';

  @override
  String get dayRuleFirstWorkingDay =>
      'Primer día laborable del mes (lun.–vie.)';

  @override
  String get dayRuleLastWorkingDay =>
      'Último día laborable del mes (lun.–vie.)';

  @override
  String dayRuleFirstWeekday(String weekday) {
    return 'Primer $weekday del mes';
  }

  @override
  String dayRuleSecondWeekday(String weekday) {
    return 'Segundo $weekday del mes';
  }

  @override
  String dayRuleThirdWeekday(String weekday) {
    return 'Tercer $weekday del mes';
  }

  @override
  String dayRuleFourthWeekday(String weekday) {
    return 'Cuarto $weekday del mes';
  }

  @override
  String dayRuleLastWeekday(String weekday) {
    return 'Último $weekday del mes';
  }

  @override
  String get ruleWeekdayLabel => 'Día de la semana';

  @override
  String get startingFromLabel => 'A partir de';

  @override
  String firstEntryOn(String date) {
    return 'Primer movimiento: $date';
  }

  @override
  String frequencyWithRule(String frequency, String rule) {
    return '$frequency ($rule)';
  }

  @override
  String get budgetAmountMode => 'Importe';

  @override
  String get budgetPercentMode => '% de ingresos';

  @override
  String get percentLabel => 'Porcentaje de los ingresos del mes';

  @override
  String get percentInvalid => 'Escribe un porcentaje del 0,01 al 100';

  @override
  String percentPreview(String amount, String income) {
    return '$amount este mes, de $income de ingresos';
  }

  @override
  String get percentHelp =>
      'Todos los ingresos del mes, incluidos los periódicos que aún han de llegar.';

  @override
  String get budgetNoIncomeYet => 'Aún no hay ingresos este mes';

  @override
  String categoryWithPercent(String name, String percent) {
    return '$name · $percent %';
  }

  @override
  String get updatesSection => 'Actualizaciones';

  @override
  String get searchUpdates => 'Buscar actualizaciones';

  @override
  String thisVersion(String version) {
    return 'Esta versión: $version';
  }

  @override
  String get devBuild => 'versión de desarrollo';

  @override
  String get autoUpdates => 'Buscar actualizaciones automáticamente';

  @override
  String get autoUpdatesSubtitle =>
      'Una vez al día, al abrir la app. Solo contacta con GitHub y no envía nada sobre ti.';

  @override
  String updateAvailable(String version) {
    return 'La versión $version está disponible';
  }

  @override
  String get updateAvailableBody =>
      'El navegador abrirá la página de descarga. Instala el archivo de tu dispositivo encima de la app actual: tus datos se mantienen.';

  @override
  String get updateDownload => 'Descargar';

  @override
  String upToDate(String version) {
    return 'Tienes la última versión ($version).';
  }

  @override
  String get noRelease =>
      'No se ha encontrado ninguna versión publicada. Mientras el repositorio sea privado, la app no puede verlas.';

  @override
  String get checkFailed =>
      'No se han podido buscar actualizaciones. Comprueba la conexión a internet y vuelve a intentarlo.';

  @override
  String get syncAutoTitle => 'Sincronización automática';

  @override
  String get syncAutoPhone =>
      'Con la app abierta: sincroniza al abrirla, unos segundos después de cada cambio y cada 15 minutos. La app del ordenador también debe estar abierta.';

  @override
  String get syncAutoComputer =>
      'Con la app abierta, aunque esté minimizada, tu móvil puede sincronizar con este ordenador sin abrir esta pantalla';

  @override
  String get syncAllSubtitle => 'Con todos los ordenadores emparejados, ahora';

  @override
  String get syncAllNone =>
      'Aún no hay ningún ordenador emparejado. Empareja uno en Sincronizar con tus dispositivos.';

  @override
  String syncAllDone(int count) {
    return 'Sincronizado: $count cambios recibidos';
  }

  @override
  String get sortCustom => 'Mi orden';

  @override
  String get dragToReorder => 'Arrastra ≡ para ponerlos en tu propio orden.';

  @override
  String get categoryNew => 'Nueva categoría';

  @override
  String get categoryEdit => 'Editar categoría';

  @override
  String get categoryName => 'Nombre';

  @override
  String get categoryNameEmpty => 'Escribe un nombre';

  @override
  String get categoryIcon => 'Icono';

  @override
  String get categoryColor => 'Color';

  @override
  String get syncWaitingCode =>
      'En el ordenador, comprueba que muestra este mismo código y pulsa Vincular:';

  @override
  String syncForgotten(String name) {
    return 'Has olvidado $name. Recuerda olvidar también este dispositivo en $name.';
  }

  @override
  String get appearance => 'Apariencia';

  @override
  String get themeSystem => 'Dispositivo';

  @override
  String get themeLight => 'Claro';

  @override
  String get themeDark => 'Oscuro';

  @override
  String get accentGreen => 'Verde';

  @override
  String get accentTeal => 'Turquesa';

  @override
  String get accentBlue => 'Azul';

  @override
  String get accentIndigo => 'Índigo';

  @override
  String get accentPurple => 'Morado';

  @override
  String get accentOrange => 'Naranja';

  @override
  String get tabShared => 'Compartido';

  @override
  String sharedWith(String name) {
    return 'Compartido con $name';
  }

  @override
  String get paidByLabel => 'Pagado por';

  @override
  String get paidByMe => 'Yo';

  @override
  String get splitLabel => 'Reparto';

  @override
  String get splitHalf => 'A medias';

  @override
  String splitForName(String name) {
    return 'Todo para $name';
  }

  @override
  String get splitForMe => 'Todo para mí';

  @override
  String get splitCustom => 'Personalizado';

  @override
  String get payerPartLabel => 'Parte de quien paga (%)';

  @override
  String get sharePercentInvalid => 'Escribe un % de 0 a 100';

  @override
  String owesYou(String name, String amount) {
    return '$name te debe $amount';
  }

  @override
  String youOwe(String name, String amount) {
    return 'Debes $amount a $name';
  }

  @override
  String get allSquare => 'Estáis en paz';

  @override
  String get settleUp => 'Saldar cuentas';

  @override
  String settleYouPay(String name, String amount) {
    return '¿Registrar que has pagado $amount a $name?';
  }

  @override
  String settleTheyPay(String name, String amount) {
    return '¿Registrar que $name te ha pagado $amount?';
  }

  @override
  String get paidByYou => 'Pagado por ti';

  @override
  String paidByName(String name) {
    return 'Pagado por $name';
  }

  @override
  String yourPart(String amount) {
    return 'Tu parte: $amount';
  }

  @override
  String get noSharedYet =>
      'Aún no hay gastos compartidos. Activa «Compartido» al añadir un gasto.';

  @override
  String get noPartnerYet =>
      'Vincúlate con la persona con quien compartes gastos: tu pareja, alguien con quien vives, un amigo… Solo viajan entre vuestros móviles los gastos que compartís; el resto sigue siendo privado.';

  @override
  String get sharedCategoryLocked =>
      'Los gastos compartidos usan esta categoría, así que siempre está activa';

  @override
  String get deleteSharedQuestion =>
      '¿Borrar este gasto compartido en los dos móviles?';

  @override
  String get editShared => 'Editar gasto compartido';

  @override
  String get pairPartner => 'Vincular con alguien';

  @override
  String get partnerYourName => 'Tu nombre (lo verá la otra persona)';

  @override
  String get partnerShowCode => 'Mostrar mi código';

  @override
  String get partnerLetPhoto =>
      'Deja que la otra persona haga una foto de este código con la app.';

  @override
  String get partnerTakePhoto => 'Fotografiar su código';

  @override
  String partnerCompare(String name, String code) {
    return 'Comprueba que el móvil de $name muestra el mismo código: $code';
  }

  @override
  String get partnerCodesMatch => 'Los códigos coinciden';

  @override
  String partnerPaired(String name) {
    return 'Vinculado con $name';
  }

  @override
  String get partnerPhoneOnly =>
      'La vinculación para gastos compartidos se hace desde el móvil. Después tu portátil recibe los gastos compartidos al sincronizar.';

  @override
  String get partnerNoCode =>
      'No se ha encontrado ningún código de vinculación en la foto';

  @override
  String get partnerSelf => 'Ese es tu propio código';

  @override
  String get partnerLinkElsewhere =>
      'Enviar e importar actualizaciones se hace desde el móvil vinculado.';

  @override
  String get sendUpdate => 'Enviar actualización';

  @override
  String get importUpdate => 'Importar actualización';

  @override
  String updateImported(int count) {
    return 'Actualización importada ($count cambios)';
  }

  @override
  String get updateUnreadable =>
      'Este archivo no es una actualización de la persona con quien compartes, o está dañado';

  @override
  String get updateNewer =>
      'Esta actualización viene de una versión más nueva de la app. Actualiza la app primero.';

  @override
  String get updateInvalid =>
      'Esta actualización contiene datos no válidos; no se ha cambiado nada';

  @override
  String get updateTooBig =>
      'Este archivo es demasiado grande para ser una actualización';

  @override
  String get updateSaved => 'Actualización guardada';

  @override
  String get unpairPartner => 'Desvincular';

  @override
  String unpairQuestion(String name) {
    return '¿Desvincular de $name? Los gastos compartidos se quedan como historial; podéis volver a vincularos.';
  }

  @override
  String get meetTitle => 'Intercambiar en persona';

  @override
  String get meetIntro =>
      'Cuando estéis juntos, intercambiad las actualizaciones directamente, sin archivos. Los dos móviles tienen que estar en la misma wifi, o uno con el punto de acceso activado y el otro conectado a él. Un móvil muestra su código y el otro lo fotografía.';

  @override
  String meetWaiting(String name) {
    return 'Deja esta pantalla abierta. En el móvil de $name: Compartido › Intercambiar en persona › Fotografiar su código.';
  }

  @override
  String get meetNoNetwork =>
      'Este móvil no está en ninguna wifi ni punto de acceso. Conecta los dos móviles a la misma wifi, o activa el punto de acceso de este móvil y conecta el otro.';

  @override
  String get meetNoCode =>
      'No se ha encontrado ningún código de intercambio en la foto';

  @override
  String meetDone(String name) {
    return 'Al día con $name.';
  }

  @override
  String meetReceived(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Han llegado $count cambios.',
      one: 'Ha llegado 1 cambio.',
      zero: 'No ha llegado nada nuevo.',
    );
    return '$_temp0';
  }

  @override
  String get meetUnreachable =>
      'No se ha podido conectar con el otro móvil. Comprueba que los dos estén en la misma wifi o punto de acceso y que su código siga en pantalla.';

  @override
  String get meetWrongPhone =>
      'Ese código es de un móvil con el que no estás vinculado.';

  @override
  String get meetInterrupted =>
      'La conexión se ha cortado antes de terminar el intercambio. Vuelve a intentarlo.';

  @override
  String get meetClose => 'Hecho';

  @override
  String get updateInstall => 'Actualizar';

  @override
  String get updateInstallBody =>
      'La app descarga la nueva versión y la comprueba; después Android te pide que la instales. Tus datos se mantienen.';

  @override
  String get updateDownloading => 'Descargando y comprobando la actualización…';

  @override
  String get updateHandingOver => 'Entregando la actualización a Android…';

  @override
  String get updateConfirmOnAndroid =>
      'Ahora Android te pedirá que confirmes la actualización. Budget se cierra mientras se instala: vuelve a abrirla cuando Android diga que ha terminado. Tus datos se mantienen.';

  @override
  String get updateInstalling =>
      'Instalando la actualización… Budget puede cerrarse o reiniciarse sola mientras Android la sustituye.';

  @override
  String get updateAllowInstall =>
      'Primero permite que Budget instale actualizaciones: activa «Permitir de esta fuente» en la página que se acaba de abrir, vuelve y toca Actualizar otra vez.';

  @override
  String get updateInstallFailed =>
      'No se ha podido descargar la actualización o no ha pasado la comprobación. Puedes descargarla en el navegador.';

  @override
  String sharedSavedHint(String name) {
    return 'Guardado. $name lo verá cuando intercambiéis actualizaciones (pestaña Compartido).';
  }

  @override
  String exchangeExplain(String name) {
    return 'Los gastos compartidos se quedan en este móvil hasta que los intercambies con $name. Si estáis juntos en la misma wifi, intercambiad en persona; si no, envía un archivo con cualquier app.';
  }

  @override
  String get sendAsFile => 'Enviar como archivo';

  @override
  String importFile(String name) {
    return 'Abrir un archivo de $name';
  }

  @override
  String get updateHide => 'Ocultar';

  @override
  String get updateCancelled =>
      'Actualización cancelada. Puedes volver a intentarlo cuando quieras.';

  @override
  String get updateBlocked =>
      'Android no ha permitido la actualización. Puede que tengas activada una protección como el Bloqueador automático de Samsung: desactívala un momento y vuelve a tocar Actualizar, o descárgala en el navegador.';

  @override
  String get updateNoSpace =>
      'No hay espacio libre suficiente en el móvil para la actualización. Libera espacio y vuelve a tocar Actualizar.';

  @override
  String get updateFailedAndroid =>
      'Android no ha podido instalar la actualización. Vuelve a tocar Actualizar, o descárgala en el navegador.';

  @override
  String get openedFileNotPaired =>
      'Es un archivo de actualización de una pareja, pero este móvil aún no está emparejado con nadie. Empareja primero en la pestaña Compartido.';

  @override
  String get updateNotifChannel => 'Actualizaciones de la app';

  @override
  String updateNotifTitle(String version) {
    return 'Actualizando Budget a la $version';
  }

  @override
  String get updateNotifDownloading => 'Descargando…';

  @override
  String get updateNotifConfirm => 'Confirma la actualización en la pantalla';

  @override
  String get updateNotifInstalling => 'Instalando… desaparecerá al terminar';

  @override
  String get updateNotifFailed => 'Budget no se ha actualizado';

  @override
  String get updateNotifSeeWhy => 'Abre Budget para ver por qué.';

  @override
  String meetSearching(String name) {
    return 'Buscando el móvil de $name… Abre también «Intercambiar en persona» en él, en la misma wifi. Tarda unos segundos.';
  }

  @override
  String get meetOrQr =>
      '¿No os encontráis (otra red, un punto de acceso)? Usad un código QR:';
}
