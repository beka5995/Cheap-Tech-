import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

const passwordIterations = 600000;
const _algorithm = 'pbkdf2-hmac-sha256';

class LocalAccount {
  const LocalAccount(this.id, this.email);
  final int id;
  final String email;
}

class PersonalNote {
  const PersonalNote(this.id, this.model, this.text);
  final int id;
  final String model, text;
}

class AccountStore {
  const AccountStore(this.database);
  final Database database;

  static Future<AccountStore> open(
    String path, {
    DatabaseFactory? factory,
  }) async {
    final db = await (factory ?? databaseFactory).openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, _) async {
          await db.execute(
            'CREATE TABLE accounts ('
            'id INTEGER PRIMARY KEY, email TEXT UNIQUE NOT NULL, '
            'password_hash TEXT NOT NULL, password_salt TEXT NOT NULL, '
            'algorithm TEXT NOT NULL, iterations INTEGER NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE notes ('
            'id INTEGER PRIMARY KEY, owner_id INTEGER NOT NULL REFERENCES accounts(id), '
            'model TEXT NOT NULL, note TEXT NOT NULL)',
          );
        },
      ),
    );
    return AccountStore(db);
  }

  Future<LocalAccount> register(String email, String password) async {
    final normalized = email.trim().toLowerCase();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(normalized) ||
        normalized.length > 254) {
      throw const FormatException('Enter a valid email address.');
    }
    if (password.length < 8 || password.length > 128) {
      throw const FormatException('Use 8–128 characters for your password.');
    }
    final random = Random.secure();
    final salt = List<int>.generate(16, (_) => random.nextInt(256));
    final hash = await _derive(password, salt, passwordIterations);
    try {
      final id = await database.insert('accounts', {
        'email': normalized,
        'password_hash': base64Encode(hash),
        'password_salt': base64Encode(salt),
        'algorithm': _algorithm,
        'iterations': passwordIterations,
      });
      return LocalAccount(id, normalized);
    } on DatabaseException catch (error) {
      if (error.isUniqueConstraintError()) {
        throw const FormatException(
          'That email is already registered on this device.',
        );
      }
      rethrow;
    }
  }

  Future<LocalAccount?> signIn(String email, String password) async {
    if (password.length > 128) return null;
    final rows = await database.query(
      'accounts',
      where: 'email = ?',
      whereArgs: [email.trim().toLowerCase()],
      limit: 1,
    );
    final row = rows.firstOrNull;
    if (row == null || row['algorithm'] != _algorithm) return null;
    final iterations = row['iterations'] as int;
    if (iterations != passwordIterations) return null;
    final salt = base64Decode(row['password_salt'] as String);
    final expected = base64Decode(row['password_hash'] as String);
    final given = await _derive(password, salt, iterations);
    if (!_matches(given, expected)) return null;
    return LocalAccount(row['id'] as int, row['email'] as String);
  }

  Future<LocalAccount?> restore(int id) async {
    final rows = await database.query(
      'accounts',
      columns: ['id', 'email'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    final row = rows.firstOrNull;
    return row == null
        ? null
        : LocalAccount(row['id'] as int, row['email'] as String);
  }

  Future<List<PersonalNote>> notes(int owner) async {
    final rows = await database.query(
      'notes',
      where: 'owner_id = ?',
      whereArgs: [owner],
      orderBy: 'id DESC',
    );
    return [
      for (final row in rows)
        PersonalNote(
          row['id'] as int,
          row['model'] as String,
          row['note'] as String,
        ),
    ];
  }

  Future<void> createNote(int owner, String model, String note) => database
      .insert('notes', {'owner_id': owner, 'model': model, 'note': note});

  Future<void> removeNote(int owner, int note) => database.delete(
    'notes',
    where: 'owner_id = ? AND id = ?',
    whereArgs: [owner, note],
  );
}

Future<List<int>> _derive(String input, List<int> salt, int iterations) =>
    kIsWeb
    ? _hash(input, salt, iterations)
    : Isolate.run(() => _hash(input, salt, iterations));

Future<List<int>> _hash(String input, List<int> salt, int iterations) async {
  final algorithm = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: iterations,
    bits: 256,
  );
  final derived = await algorithm.deriveKey(
    secretKey: SecretKey(utf8.encode(input)),
    nonce: salt,
  );
  return derived.extractBytes();
}

bool _matches(List<int> given, List<int> expected) {
  if (given.length != expected.length) return false;
  var difference = 0;
  for (var i = 0; i < given.length; i++) {
    difference |= given[i] ^ expected[i];
  }
  return difference == 0;
}
