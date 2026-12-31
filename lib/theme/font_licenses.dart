import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// The open licences of the bundled fonts and icons, for Settings > Licences. They are
/// read only when that page opens.
void registerFontLicenses() {
  LicenseRegistry.addLicense(() async* {
    for (final (name, file) in const [
      ('Google Sans', 'OFL-GoogleSans.txt'),
      ('Nunito', 'OFL-Nunito.txt'),
      ('Source Serif 4', 'OFL-SourceSerif4.txt'),
      ('MingCute Icon', 'APACHE-MingCute.txt'),
    ]) {
      yield LicenseEntryWithLineBreaks([
        name,
      ], await rootBundle.loadString('assets/fonts/$file'));
    }
  });
}
