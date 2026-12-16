import 'package:expense/app_paths.dart';
import 'package:flutter_test/flutter_test.dart';

// The documents folder MainActivity hands over at launch is used as is, so the
// cold start never waits for path_provider (see lib/app_paths.dart).
void main() {
  test('the launch argument names the documents folder', () async {
    readLaunchArgs(['--other', '$kDocsArgPrefix/data/user/0/app/app_flutter']);
    final dir = await appDocumentsDir();
    expect(dir.path, '/data/user/0/app/app_flutter');
    // Looked up once per process.
    expect(identical(await appDocumentsDir(), dir), isTrue);
  });
}
