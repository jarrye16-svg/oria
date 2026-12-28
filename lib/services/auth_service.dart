import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../core/legal.dart';
import 'supabase_service.dart';
import 'push_notification_service.dart';

const accountDeletionPhrase = 'EXCLUIR MINHA CONTA';

class AuthService {
  Future<void> deleteOwnAccount(String confirmation) async {
    await withTimeout(supabase.rpc('delete_own_account', params: {
      'p_confirmation': confirmation,
    }));
    await supabase.auth.signOut(scope: SignOutScope.local);
  }

  /// ID do cliente OAuth "Aplicativo da Web" do Google Cloud.
  /// No app instalado, é passado no build com --dart-define=GOOGLE_WEB_CLIENT_ID=...
  static const String _googleWebClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static bool _googleReady = false;

  User? get currentUser => supabase.auth.currentUser;
  Session? get currentSession => supabase.auth.currentSession;
  Stream<AuthState> get authStateChanges => supabase.auth.onAuthStateChange;

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    final response = await supabase.auth.signInWithPassword(
      email: email.trim().toLowerCase(),
      password: password,
    );

    if (response.session == null || response.user == null) {
      throw const AuthException(
        'Login não retornou sessão. Verifique confirmação de e-mail e credenciais.',
      );
    }

    return response;
  }

  Future<AuthResponse> signUp({
    required String name,
    required String email,
    required String password,
  }) async {
    final response = await supabase.auth.signUp(
      email: email.trim().toLowerCase(),
      password: password,
      // O cadastro só é enviado depois do aceite na tela (LegalConsentField).
      data: {
        'full_name': name.trim(),
        'legal_version': legalVersion,
        'legal_accepted_at': DateTime.now().toUtc().toIso8601String(),
      },
    );

    if (response.user == null) {
      throw const AuthException('Cadastro não retornou usuário.');
    }

    return response;
  }

  Future<void> resetPassword({
    required String email,
    required String redirectTo,
  }) async {
    await supabase.auth.resetPasswordForEmail(
      email.trim().toLowerCase(),
      redirectTo: redirectTo,
    );
  }

  Future<void> verifyRecoveryCode({
    required String email,
    required String code,
  }) async {
    await supabase.auth.verifyOTP(
      type: OtpType.recovery,
      email: email.trim().toLowerCase(),
      token: code.trim(),
    );
  }

  Future<AuthResponse> verifySignUpCode({
    required String email,
    required String code,
  }) async {
    final response = await supabase.auth.verifyOTP(
      type: OtpType.signup,
      email: email.trim().toLowerCase(),
      token: code.trim(),
    );
    if (response.session == null || response.user == null) {
      throw const AuthException('O código não criou uma sessão válida.');
    }
    return response;
  }

  Future<void> resendSignUpCode({required String email}) async {
    await supabase.auth.resend(
      type: OtpType.signup,
      email: email.trim().toLowerCase(),
    );
  }

  Future<void> updatePassword(String password) async {
    await supabase.auth.updateUser(UserAttributes(password: password));
  }

  Future<void> updateProfile({
    required String name,
    String? password,
    String? currentPassword,
  }) async {
    final user = currentUser;
    if (user == null)
      throw const AuthException('Entre novamente para editar sua conta.');
    if (password != null &&
        (currentPassword == null || currentPassword.isEmpty)) {
      throw const AuthException('Informe a senha atual.');
    }
    await supabase.auth.updateUser(
      UserAttributes(
        data: {...?user.userMetadata, 'full_name': name.trim()},
        password: password,
        currentPassword: password == null ? null : currentPassword,
      ),
    );
  }

  /// Entra com a conta Google.
  ///
  /// Na web, redireciona para o Google e volta para a mesma página (mantendo
  /// links de convite); retorna `false` porque a sessão chega depois do retorno.
  /// No app instalado, abre o seletor de contas do aparelho e retorna `true`
  /// quando a sessão já foi criada.
  Future<bool> signInWithGoogle() async {
    if (kIsWeb) {
      await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: Uri.base.removeFragment().toString(),
      );
      return false;
    }

    if (_googleWebClientId.isEmpty) {
      throw const AuthException(
        'Login com Google ainda não está configurado nesta versão do app.',
      );
    }

    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(serverClientId: _googleWebClientId);
      _googleReady = true;
    }

    final account = await google.authenticate();
    final idToken = account.authentication.idToken;
    if (idToken == null) {
      throw const AuthException(
        'O Google não retornou a identificação da conta. Tente de novo.',
      );
    }

    final response = await supabase.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
    if (response.session == null) {
      throw const AuthException('Login com Google não retornou sessão.');
    }
    return true;
  }

  Future<void> signOut() async {
    try {
      await PushNotificationService().disableForThisDevice();
    } catch (_) {
      // AuthGate reapplies local suppression after sign-out.
    }
    if (!kIsWeb && _googleReady) {
      try {
        await GoogleSignIn.instance.signOut();
      } catch (_) {
        // Sair do Supabase é o que importa; o Google pode já estar desconectado.
      }
    }
    await supabase.auth.signOut();
  }
}
