import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_api.dart';
import 'session.dart';
import 'token_store.dart';

sealed class AuthState {
  const AuthState();
}

/// App just started; checking for a saved session.
class AuthRestoring extends AuthState {
  const AuthRestoring();
}

class SignedOut extends AuthState {
  const SignedOut();
}

class SignedIn extends AuthState {
  const SignedIn(this.session);

  final Session session;

  AppUser get user => session.user;
}

class AuthController extends Notifier<AuthState> {
  Completer<String?>? _refreshing;

  AuthApi get _api => ref.read(authApiProvider);
  TokenStore get _store => ref.read(tokenStoreProvider);

  @override
  AuthState build() {
    Future.microtask(_restore);
    return const AuthRestoring();
  }

  String? get accessToken => switch (state) {
        SignedIn(:final session) => session.accessToken,
        _ => null,
      };

  Future<void> _restore() async {
    final saved = await _store.readRefreshToken();
    if (saved == null) {
      state = const SignedOut();
      return;
    }
    try {
      await _signIn(await _api.refresh(saved));
    } on DioException catch (e) {
      // Offline at launch: keep the token and let the user retry later; a 401 means it's dead.
      if (e.response?.statusCode == 401) await _store.clear();
      state = const SignedOut();
    }
  }

  Future<OtpChallenge> requestOtp(String destination) => _api.requestOtp(destination);

  Future<void> verifyOtp(String challengeId, String code) async =>
      _signIn(await _api.verifyOtp(challengeId, code));

  Future<void> staffLogin(String email, String password) async =>
      _signIn(await _api.staffLogin(email.trim(), password));

  Future<void> changePassword(String currentPassword, String newPassword) async {
    final current = state;
    if (current is! SignedIn) return;
    await _signIn(await _api.changePassword(current.session.accessToken, currentPassword, newPassword));
  }

  /// Updates who is signed in without a new session (e.g. after the seeker saves a profile).
  void updateUser(AppUser user) {
    final current = state;
    if (current is! SignedIn) return;
    final s = current.session;
    state = SignedIn(Session(accessToken: s.accessToken, refreshToken: s.refreshToken, user: user));
  }

  /// The server has already ended every session (account deleted): just forget this one.
  Future<void> forgetSession() async {
    state = const SignedOut();
    await _store.clear();
  }

  Future<void> signOut() async {
    final current = state;
    state = const SignedOut();
    await _store.clear();
    if (current is SignedIn) {
      try {
        await _api.logout(current.session.refreshToken);
      } on DioException {
        // Best effort: the token is already gone from this device.
      }
    }
  }

  /// Gets a new access token. Parallel callers share one refresh. Returns null and signs
  /// out if the session can't be renewed.
  Future<String?> refreshAccessToken() {
    final inFlight = _refreshing;
    if (inFlight != null) return inFlight.future;
    final completer = Completer<String?>();
    _refreshing = completer;
    () async {
      try {
        final current = state;
        if (current is! SignedIn) {
          completer.complete(null);
          return;
        }
        final session = await _api.refresh(current.session.refreshToken);
        await _signIn(session);
        completer.complete(session.accessToken);
      } on DioException catch (e) {
        if (e.response?.statusCode == 401) await signOut();
        completer.complete(null);
      } finally {
        _refreshing = null;
      }
    }();
    return completer.future;
  }

  Future<void> _signIn(Session session) async {
    await _store.writeRefreshToken(session.refreshToken);
    state = SignedIn(session);
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);
