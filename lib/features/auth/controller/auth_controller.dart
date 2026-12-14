import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/models/user_profile.dart';
import '../../../services/sources/zynk_backend_service.dart';
import '../../../services/sync/cloud_sync_service.dart';
import '../../library/controller/library_controller.dart';
import '../../recap/controller/recap_controller.dart';
import '../data/auth_repository.dart';

class AuthState {
  const AuthState({
    this.user,
    this.isInitialized = false,
    this.isLoading = false,
    this.isWaitingGoogleBrowser = false,
    this.isSyncingLibrary = false,
    this.googleAuthUrl,
    this.errorMessage,
  });

  final UserProfile? user;
  final bool isInitialized;
  final bool isLoading;
  final bool isWaitingGoogleBrowser;
  final bool isSyncingLibrary;
  final String? googleAuthUrl;
  final String? errorMessage;

  bool get isAuthenticated => user != null;

  AuthState copyWith({
    UserProfile? user,
    bool clearUser = false,
    bool? isInitialized,
    bool? isLoading,
    bool? isWaitingGoogleBrowser,
    bool? isSyncingLibrary,
    String? googleAuthUrl,
    bool clearGoogleAuthUrl = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthState(
      user: clearUser ? null : (user ?? this.user),
      isInitialized: isInitialized ?? this.isInitialized,
      isLoading: isLoading ?? this.isLoading,
      isWaitingGoogleBrowser:
          isWaitingGoogleBrowser ?? this.isWaitingGoogleBrowser,
      isSyncingLibrary: isSyncingLibrary ?? this.isSyncingLibrary,
      googleAuthUrl:
          clearGoogleAuthUrl ? null : (googleAuthUrl ?? this.googleAuthUrl),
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
    if (saved != null && saved.canSyncCloud) {
      unawaited(_autoSyncAndRefresh(saved, isFreshLogin: false));
    }
  }

  Future<void> _autoSyncAndRefresh(
    UserProfile profile, {
    required bool isFreshLogin,
  }) async {
    try {
      final changed = await ref
          .read(cloudSyncProvider.notifier)
          .syncOnStart(profile, isFreshLogin: isFreshLogin);
      if (changed) {
        await ref.read(libraryControllerProvider.notifier).refresh();
        ref.invalidate(recapControllerProvider);
      }
    } catch (_) {}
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
      isSyncingLibrary: false,
      clearGoogleAuthUrl: true,
      clearError: true,
    );

    try {
      final start = await _repo.startGoogleOAuth(_baseUrl);
      if (_googleAttemptId != attemptId) return;

      state = state.copyWith(
        isLoading: true,
        isWaitingGoogleBrowser: true,
        googleAuthUrl: start.authUrl,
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
            isWaitingGoogleBrowser: false,
            isSyncingLibrary: true,
            clearGoogleAuthUrl: true,
          );
          await _autoSyncAndRefresh(profile, isFreshLogin: true);
          if (_googleAttemptId != attemptId) return;

          state = state.copyWith(
            user: profile,
            isLoading: false,
            isWaitingGoogleBrowser: false,
            isSyncingLibrary: false,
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
          isSyncingLibrary: false,
          clearGoogleAuthUrl: true,
          errorMessage: 'Tempo limite esgotado aguardando o login no Google.',
        );
      }
    } catch (e) {
      if (_googleAttemptId != attemptId) return;
      state = state.copyWith(
        isLoading: false,
        isWaitingGoogleBrowser: false,
        isSyncingLibrary: false,
        clearGoogleAuthUrl: true,
        errorMessage: _friendlyError(e),
      );
    }
  }

  Future<void> reopenGoogleBrowser() async {
    final url = state.googleAuthUrl;
    if (url == null || url.isEmpty) return;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
  }

  void cancelGoogleSignIn() {
    _googleAttemptId++;
    state = state.copyWith(
      isLoading: false,
      isWaitingGoogleBrowser: false,
      isSyncingLibrary: false,
      clearGoogleAuthUrl: true,
      clearError: true,
    );
  }

  Future<void> updateProfile({
    String? displayName,
    String? photoUrl,
    bool clearPhoto = false,
  }) async {
    final current = state.user;
    if (current == null) return;
    final cleanName = (displayName ?? current.displayName).trim();
    final updated = UserProfile(
      id: current.id,
      displayName: cleanName.isEmpty ? current.displayName : cleanName,
      email: current.email,
      phone: current.phone,
      photoUrl: clearPhoto ? null : (photoUrl ?? current.photoUrl),
      authMethod: current.authMethod,
      createdAt: current.createdAt,
    );
    await _repo.persistUser(updated);
    state = state.copyWith(user: updated, clearError: true);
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
