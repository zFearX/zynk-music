import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/user_profile.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../data/auth_repository.dart';

class AuthState {
  const AuthState({
    this.user,
    this.isInitialized = false,
    this.isLoading = false,
    this.isWaitingGoogleBrowser = false,
    this.errorMessage,
  });

  final UserProfile? user;
  final bool isInitialized;
  final bool isLoading;
  final bool isWaitingGoogleBrowser;
  final String? errorMessage;

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    UserProfile? user,
    bool clearUser = false,
    bool? isInitialized,
    bool? isLoading,
    bool? isWaitingGoogleBrowser,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isInitialized: isInitialized ?? this.isInitialized,
      isLoading: isLoading ?? this.isLoading,
      isWaitingGoogleBrowser:
          isWaitingGoogleBrowser ?? this.isWaitingGoogleBrowser,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => ZynkAuthRepository(),
);

class AuthController extends Notifier<AuthState> {
  int _googleAttemptId = 0;

  @override
  AuthState build() {
    _init();
    return const AuthState();
  }

  AuthRepository get _repo => ref.read(authRepositoryProvider);
  String get _baseUrl => ref.read(backendUrlProvider);

  Future<void> _init() async {
    final saved = await _repo.getCurrentUser();
    state = state.copyWith(
      user: saved,
      isInitialized: true,
    );
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  Future<void> signInAsGuest({String? nickname}) async {
    _googleAttemptId++;
    state = state.copyWith(
      isLoading: true,
      isWaitingGoogleBrowser: false,
      clearError: true,
    );
    try {
      final profile = await _repo.signInAsGuest(nickname: nickname);
      state = state.copyWith(
        user: profile,
        isLoading: false,
        isInitialized: true,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyError(e),
      );
    }
  }

  /// Opens the real Google Account login page in the browser and completes
  /// sign-in automatically once the user approves their Gmail account.
  Future<void> signInWithGoogle() async {
    final attemptId = ++_googleAttemptId;
    state = state.copyWith(
      isLoading: true,
      isWaitingGoogleBrowser: false,
      clearError: true,
    );

    try {
      final start = await _repo.startGoogleOAuth(_baseUrl);
      if (_googleAttemptId != attemptId) return;

      state = state.copyWith(
        isLoading: true,
        isWaitingGoogleBrowser: true,
      );

      final deadline = DateTime.now().add(const Duration(minutes: 3));
      while (DateTime.now().isBefore(deadline)) {
        await Future<void>.delayed(const Duration(milliseconds: 1200));
        if (_googleAttemptId != attemptId) return;

        final profile = await _repo.pollGoogleOAuth(
          baseUrl: _baseUrl,
          state: start.state,
        );
        if (_googleAttemptId != attemptId) return;

        if (profile != null) {
          state = state.copyWith(
            user: profile,
            isLoading: false,
            isWaitingGoogleBrowser: false,
            isInitialized: true,
            clearError: true,
          );
          return;
        }
      }

      if (_googleAttemptId == attemptId) {
        state = state.copyWith(
          isLoading: false,
          isWaitingGoogleBrowser: false,
          errorMessage: 'Tempo limite esgotado aguardando o login no Google.',
        );
      }
    } catch (e) {
      if (_googleAttemptId != attemptId) return;
      state = state.copyWith(
        isLoading: false,
        isWaitingGoogleBrowser: false,
        errorMessage: _friendlyError(e),
      );
    }
  }

  void cancelGoogleSignIn() {
    _googleAttemptId++;
    state = state.copyWith(
      isLoading: false,
      isWaitingGoogleBrowser: false,
      clearError: true,
    );
  }

  Future<String> sendPhoneOtp(String phone) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final normalized = await _repo.sendPhoneOtp(
        baseUrl: _baseUrl,
        phoneNumber: phone,
      );
      state = state.copyWith(isLoading: false);
      return normalized;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyError(e),
      );
      rethrow;
    }
  }

  Future<bool> verifyPhoneOtp({
    required String phone,
    required String otpCode,
    String? displayName,
  }) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final profile = await _repo.verifyPhoneOtp(
        baseUrl: _baseUrl,
        phoneNumber: phone,
        otpCode: otpCode,
        displayName: displayName,
      );
      state = state.copyWith(
        user: profile,
        isLoading: false,
        isInitialized: true,
        clearError: true,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _friendlyError(e),
      );
      return false;
    }
  }

  Future<void> signOut() async {
    _googleAttemptId++;
    await _repo.signOut();
    state = state.copyWith(
      clearUser: true,
      isLoading: false,
      isWaitingGoogleBrowser: false,
      clearError: true,
    );
  }

  String _friendlyError(Object e) {
    final msg = e.toString().replaceFirst('Exception: ', '');
    if (msg.contains('SocketException') ||
        msg.contains('Connection refused') ||
        msg.contains('TimeoutException')) {
      return 'Sem conexão com o serviço de login. Verifique sua internet e tente novamente.';
    }
    return msg;
  }
}

final authControllerProvider =
    NotifierProvider<AuthController, AuthState>(AuthController.new);
