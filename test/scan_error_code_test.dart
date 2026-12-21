// The short error code shown when reading a receipt fails (F16).
import 'package:budget_app/ui/transaction_form.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('plugin codes are shown, messages only for the generic "error"', () {
    expect(
      scanErrorCode(
        PlatformException(code: 'TextRecognizerError', message: 'x'),
      ),
      'PlatformException: TextRecognizerError',
    );
    expect(
      scanErrorCode(
        PlatformException(
          code: 'error',
          message:
              'java.lang.IllegalStateException: MlKitContext has not been '
              'initialized /data/user/0/app/cache/img.jpg\nat line 2',
        ),
      ),
      'PlatformException: error: java.lang.IllegalStateException: '
      'MlKitContext has not been initialized …',
    );
    expect(scanErrorCode(StateError('x')), 'StateError');
  });
}
