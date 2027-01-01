// Web stub: no database file exists here, so there is nothing to keep or
// quarantine.
Future<String> quarantineDatabaseFile() async => '';

Future<void> putDatabaseBack(String name) async {}

Future<String> backupDatabaseBeforeUpgrade(int to) async => '';

Future<List<({String name, DateTime when})>> databaseCopies() async => const [];

Future<bool> useDatabaseCopy(String name) async => false;

Future<bool> hasDatabaseAside() async => false;

Future<void> deleteOwnerFiles() async {}
