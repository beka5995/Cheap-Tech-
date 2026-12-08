import 'package:flutter_bloc/flutter_bloc.dart';

import '../database/account_store.dart';
import '../services/market.dart';

class AuthState {
  const AuthState({this.account, this.working = false, this.error});
  final LocalAccount? account;
  final bool working;
  final String? error;
}

class AuthCubit extends Cubit<AuthState> {
  AuthCubit(this.accounts, this.preferences, LocalAccount? initial)
    : super(AuthState(account: initial));
  final AccountStore accounts;
  final LocalStore preferences;

  Future<void> authenticate(
    String email,
    String password, {
    required bool register,
  }) async {
    if (state.working) return;
    emit(AuthState(account: state.account, working: true));
    try {
      final user = register
          ? await accounts.register(email, password)
          : await accounts.signIn(email, password);
      if (user == null) {
        throw const FormatException('Email or password is incorrect.');
      }
      await preferences.write('session', {'id': user.id});
      if (!isClosed) emit(AuthState(account: user));
    } on FormatException catch (error) {
      if (!isClosed) emit(AuthState(error: error.message));
    } catch (_) {
      if (!isClosed) {
        emit(
          const AuthState(
            error: 'Could not access the local account database.',
          ),
        );
      }
    }
  }

  Future<void> signOut() async {
    if (state.working) return;
    final account = state.account;
    emit(AuthState(account: account, working: true));
    try {
      await preferences.write('session', {});
      if (!isClosed) emit(const AuthState());
    } catch (_) {
      if (!isClosed) {
        emit(
          AuthState(
            account: account,
            error: 'Could not end the local session.',
          ),
        );
      }
    }
  }
}
