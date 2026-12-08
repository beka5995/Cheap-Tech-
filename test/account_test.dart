import 'dart:convert';

import 'package:cheaptech/database/account_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  test(
    'SQLite hashes and salts passwords, restores accounts and isolates notes',
    () async {
      sqfliteFfiInit();
      final store = await AccountStore.open(
        inMemoryDatabasePath,
        factory: databaseFactoryFfi,
      );
      addTearDown(store.database.close);
      const password = 'Tests-only-example-24!';
      final first = await store.register(' First@example.test ', password);
      final second = await store.register('second@example.test', password);

      final rows = await store.database.query('accounts', orderBy: 'id');
      expect(rows.first['email'], 'first@example.test');
      expect(rows.first.keys, isNot(contains('password')));
      expect(jsonEncode(rows), isNot(contains(password)));
      expect(
        base64Decode(rows.first['password_hash'] as String),
        hasLength(32),
      );
      expect(
        base64Decode(rows.first['password_salt'] as String),
        hasLength(16),
      );
      expect(rows.first['iterations'], 600000);
      expect(rows.first['password_hash'], isNot(rows.last['password_hash']));
      expect(
        (await store.signIn('FIRST@example.test', password))?.id,
        first.id,
      );
      expect(await store.signIn(first.email, 'wrong-password'), isNull);
      expect((await store.restore(first.id))?.email, first.email);

      await store.createNote(
        first.id,
        'iPhone 16',
        'Check storage before buying',
      );
      final notes = await store.notes(first.id);
      expect(notes.single.model, 'iPhone 16');
      expect(await store.notes(second.id), isEmpty);
      await store.removeNote(second.id, notes.single.id);
      expect(await store.notes(first.id), hasLength(1));
    },
    timeout: const Timeout(Duration(seconds: 60)),
  );
}
