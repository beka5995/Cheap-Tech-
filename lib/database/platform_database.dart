import 'package:sqflite/sqflite.dart';

import 'account_store.dart';

Future<AccountStore> openAccounts() async =>
    AccountStore.open('${await getDatabasesPath()}/cheaptech-accounts.db');
