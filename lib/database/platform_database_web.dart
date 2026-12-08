import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

import 'account_store.dart';

Future<AccountStore> openAccounts() =>
    AccountStore.open('cheaptech-accounts.db', factory: databaseFactoryFfiWeb);
