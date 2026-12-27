import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app/theme.dart';
import '../core/input_validation.dart';
import '../services/auth_service.dart';
import '../widgets/app_logo.dart';
import '../widgets/google_sign_in_button.dart';
import '../widgets/legal_links.dart';
import '../widgets/parlavinci_signature.dart';
import '../core/app_links.dart';

class LoginScreen extends StatefulWidget {
  final Future<void> Function() onLoggedIn;
  final bool inviteMode;

  const LoginScreen({
    super.key,
    required this.onLoggedIn,
    this.inviteMode = false,
  });

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _auth = AuthService();
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _recoveryCodeController = TextEditingController();

  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  bool _creating = false;
  bool _acceptedLegal = false;
  bool _loading = false;
  bool _obscurePassword = true;
  bool _successMessage = false;
  bool _recoveryCodeSent = false;
  bool _signupCodeSent = false;
  String? _message;

  bool get _verificationCodeSent => _recoveryCodeSent || _signupCodeSent;

  @override
  void initState() {
    super.initState();

    // Em convite, comecamos em Entrar.
    // Se o e-mail ja existir no Supabase, tentar "Criar acesso" gera confusao.
    // Quem nunca usou o Ovinci ainda pode tocar em "Criar novo acesso".
    if (widget.inviteMode) {
      _creating = false;
    }

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );

    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.04),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));

    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _recoveryCodeController.dispose();
    super.dispose();
  }

  String _passwordResetRedirectUrl() {
    final base = appBaseUri();
    var path = base.path;

    if (path.isEmpty) path = '/';

    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: path,
      queryParameters: const {'reset': '1'},
    ).toString();
  }

  Future<void> _signInWithGoogle() async {
    if (_loading) return;
    if (_creating && !_acceptedLegal) {
      setState(() {
        _successMessage = false;
        _message = LegalConsentField.requiredMessage;
      });
      return;
    }

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _message = null;
      _successMessage = false;
    });

    try {
      final signedIn = await _auth.signInWithGoogle();
      if (signedIn) await widget.onLoggedIn();
    } on GoogleSignInException catch (error) {
      if (!mounted) return;
      if (error.code != GoogleSignInExceptionCode.canceled) {
        setState(() {
          _successMessage = false;
          _message = 'Não foi possível entrar com o Google. Tente de novo.';
        });
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _successMessage = false;
        _message = _friendlyError(error);
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (_signupCodeSent) {
      await _verifySignUpCode();
      return;
    }
    if (!_formKey.currentState!.validate()) return;

    FocusScope.of(context).unfocus();

    setState(() {
      _loading = true;
      _message = null;
      _successMessage = false;
    });

    try {
      if (_creating) {
        final response = await _auth.signUp(
          name: _nameController.text,
          email: _emailController.text,
          password: _passwordController.text,
        );

        if (response.session != null) {
          await _auth.signOut();
          if (!mounted) return;
          setState(() {
            _message =
                'A confirmação por código ainda não está ativada para o cadastro. Tente novamente mais tarde.';
            _successMessage = false;
          });
          return;
        }

        if (!mounted) return;
        setState(() {
          _successMessage = true;
          _signupCodeSent = true;
          _message =
              'Enviamos um código de confirmação. Confira sua caixa de entrada e o spam.';
        });
      } else {
        await _auth.signIn(
          email: _emailController.text,
          password: _passwordController.text,
        );

        await widget.onLoggedIn();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _successMessage = false;
        _message = _friendlyError(error);

        if (_creating && _isAlreadyRegistered(error)) {
          _creating = false;
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifySignUpCode() async {
    if (_loading) return;
    final email = _emailController.text.trim();
    final code = _recoveryCodeController.text.trim();
    if (!validEmail(email) || code.length < 6) {
      setState(() {
        _successMessage = false;
        _message = 'Informe o e-mail do cadastro e o código de seis dígitos.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
      _successMessage = false;
    });
    try {
      await _auth.verifySignUpCode(email: email, code: code);
      await widget.onLoggedIn();
    } catch (error) {
      if (!mounted) return;
      final raw = error.toString().toLowerCase();
      setState(() {
        _message = raw.contains('expired') || raw.contains('invalid')
            ? 'Código inválido ou expirado. Solicite outro e use o mais recente.'
            : 'Não consegui confirmar o e-mail. Confira o código e tente novamente.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resendSignUpCode() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _message = null;
      _successMessage = false;
    });
    try {
      await _auth.resendSignUpCode(email: _emailController.text);
      if (!mounted) return;
      setState(() {
        _successMessage = true;
        _message = 'Se o cadastro estiver pendente, enviamos um novo código.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _message = _friendlyError(error);
        _successMessage = false;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Pede o e-mail numa janela própria quando o campo da tela está vazio ou
  /// inválido, em vez de só mostrar um erro.
  Future<String?> _askRecoveryEmail() async {
    final controller =
        TextEditingController(text: _emailController.text.trim());
    final formKey = GlobalKey<FormState>();
    final email = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Recuperar senha'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Informe o e-mail da sua conta. Enviaremos um código para criar uma nova senha.',
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                textInputAction: TextInputAction.send,
                decoration: const InputDecoration(
                  labelText: 'E-mail',
                  prefixIcon: Icon(Icons.mail_outline_rounded),
                ),
                validator: (value) => validEmail((value ?? '').trim())
                    ? null
                    : 'Informe um e-mail válido.',
                onFieldSubmitted: (_) {
                  if (formKey.currentState!.validate()) {
                    Navigator.of(context).pop(controller.text.trim());
                  }
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(context).pop(controller.text.trim());
              }
            },
            child: const Text('Enviar código'),
          ),
        ],
      ),
    );
    // A janela ainda usa o controller durante a animação de saída.
    Future<void>.delayed(const Duration(milliseconds: 500), controller.dispose);
    return email;
  }

  Future<void> _resetPassword() async {
    if (_loading) return;
    var email = _emailController.text.trim();

    if (!validEmail(email)) {
      final typed = await _askRecoveryEmail();
      if (typed == null || !mounted) return;
      email = typed;
      _emailController.text = typed;
    }

    setState(() {
      _loading = true;
      _message = null;
      _successMessage = false;
    });

    try {
      await _auth.resetPassword(
        email: email,
        redirectTo: _passwordResetRedirectUrl(),
      );
      if (!mounted) return;
      setState(() {
        _successMessage = true;
        _recoveryCodeSent = true;
        _message =
            'Se o e-mail estiver cadastrado, enviamos um código de recuperação. Confira sua caixa de entrada e o spam.';
      });
    } catch (error) {
      if (!mounted) return;
      final raw = error.toString().toLowerCase();
      setState(() {
        _successMessage = false;
        _message = raw.contains('over_email_send_rate_limit') ||
                raw.contains('over_request_rate_limit') ||
                raw.contains('rate limit') ||
                raw.contains('security purposes')
            ? 'O Supabase limita pedidos seguidos. Aguarde 1 minuto e solicite outro código.'
            : raw.contains('redirect') || raw.contains('url not allowed')
                ? 'O endereço de retorno da recuperação não está autorizado no Supabase.'
                : raw.contains('network') ||
                        raw.contains('failed to fetch') ||
                        raw.contains('xmlhttprequest')
                    ? 'Sem conexão com o serviço de recuperação. Confira a internet e tente novamente.'
                    : 'Não consegui enviar o código agora. Aguarde um minuto e tente novamente.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _verifyRecoveryCode() async {
    if (_loading) return;
    final email = _emailController.text.trim();
    final code = _recoveryCodeController.text.trim();
    if (!validEmail(email)) {
      setState(() {
        _successMessage = false;
        _message = 'Informe o mesmo e-mail para o qual enviamos o código.';
      });
      return;
    }
    if (code.length < 6) {
      setState(() {
        _successMessage = false;
        _message = 'Digite o código recebido por e-mail.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _message = null;
    });
    try {
      await _auth.verifyRecoveryCode(email: email, code: code);
      await widget.onLoggedIn();
    } catch (error) {
      if (!mounted) return;
      final raw = error.toString().toLowerCase();
      setState(() {
        _successMessage = false;
        _message = raw.contains('expired') || raw.contains('invalid')
            ? 'Código inválido ou expirado. Solicite um novo e-mail e use o código mais recente.'
            : 'Não consegui validar o código. Confira os dados e tente novamente.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pasteRecoveryCode() async {
    try {
      final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final match =
          RegExp(r'(?<!\d)\d{6,8}(?!\d)').firstMatch(clipboard?.text ?? '');
      if (match == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Não encontrei um código no clipboard.'),
          ),
        );
        return;
      }
      setState(() {
        _recoveryCodeController.text = match.group(0)!;
        _message = null;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não consegui ler o clipboard. Cole o código manualmente.',
          ),
        ),
      );
    }
  }

  bool _isAlreadyRegistered(Object error) {
    final raw = error.toString().toLowerCase();
    return raw.contains('already registered') ||
        raw.contains('user already registered');
  }

  String _friendlyError(Object error) {
    if (error is AuthException) {
      final message = error.message.toLowerCase();

      if (message.contains('over_request_rate_limit') ||
          message.contains('too many requests') ||
          message.contains('rate limit')) {
        return 'Muitas tentativas de acesso. Aguarde alguns minutos antes de tentar novamente.';
      }

      if (message.contains('invalid login credentials')) {
        if (widget.inviteMode) {
          return 'Senha incorreta para este e-mail. Se a pessoa já tinha cadastro, use a senha antiga ou toque em Esqueci minha senha.';
        }
        return 'E-mail ou senha inválidos.';
      }

      if (message.contains('email not confirmed')) {
        return 'Seu e-mail ainda não foi confirmado. Abra o link que enviamos (confira também o spam) e depois entre.';
      }

      if (message.contains('signup disabled')) {
        return 'Novos cadastros estão desativados no momento.';
      }

      if (message.contains('already registered') ||
          message.contains('user already registered')) {
        return 'Esse e-mail já tem cadastro no Ovinci. Entramos no modo Entrar: use a senha antiga ou toque em Esqueci minha senha.';
      }

      if (message.contains('password')) {
        return 'A senha precisa ter pelo menos 12 caracteres.';
      }

      return error.message;
    }

    final raw = error.toString().toLowerCase();

    if (raw.contains('over_request_rate_limit') ||
        raw.contains('too many requests') ||
        raw.contains('rate limit')) {
      return 'Muitas tentativas de acesso. Aguarde alguns minutos antes de tentar novamente.';
    }

    if (raw.contains('already registered') ||
        raw.contains('user already registered')) {
      return 'Esse e-mail já tem cadastro no Ovinci. Entramos no modo Entrar: use a senha antiga ou toque em Esqueci minha senha.';
    }

    if (raw.contains('invalid login credentials')) {
      if (widget.inviteMode) {
        return 'Senha incorreta para este e-mail. Se a pessoa já tinha cadastro, use a senha antiga ou toque em Esqueci minha senha.';
      }
      return 'E-mail ou senha inválidos.';
    }

    if (raw.contains('failed to fetch') ||
        raw.contains('xmlhttprequest') ||
        raw.contains('network')) {
      return 'Não consegui falar com o servidor. Confira sua internet e tente novamente.';
    }

    return 'Não consegui concluir agora. Confira os dados e tente novamente.';
  }

  void updateState(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: OriaTheme.background,
      body: SafeArea(
        child: Stack(
          children: [
            const _BackgroundDecor(),
            Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(22),
                child: FadeTransition(
                  opacity: _fade,
                  child: SlideTransition(
                    position: _slide,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const AppLogo(size: 68),
                          const SizedBox(height: 20),
                          _LoginCard(state: this),
                          const SizedBox(height: 18),
                          const ParlavinciSignature(),
                          const SizedBox(height: 10),
                          const LegalFooter(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoginCard extends StatelessWidget {
  final _LoginScreenState state;

  const _LoginCard({required this.state});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: OriaTheme.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: OriaTheme.cardBorder),
        boxShadow: [
          BoxShadow(
            color: OriaTheme.shadow,
            blurRadius: 20,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: Form(
        key: state._formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!state.widget.inviteMode && !state._verificationCodeSent) ...[
              _AuthModeSwitch(
                creating: state._creating,
                onChanged: (creating) => state.updateState(() {
                  state._creating = creating;
                  state._message = null;
                  state._successMessage = false;
                }),
              ),
              const SizedBox(height: 22),
            ],
            Text(
              state._verificationCodeSent
                  ? 'Confira seu e-mail'
                  : (state._creating ? 'Criar acesso' : 'Entrar'),
              style: TextStyle(
                fontSize: 25,
                fontWeight: FontWeight.w800,
                color: OriaTheme.text,
                letterSpacing: -0.55,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              state._verificationCodeSent
                  ? (state._signupCodeSent
                      ? 'Digite o código para confirmar que este e-mail é seu.'
                      : 'Digite abaixo o código recebido para continuar com a troca da senha.')
                  : (state.widget.inviteMode
                      ? 'Você recebeu um convite. Se já usou o Ovinci, entre com sua senha. Se for novo, crie o acesso.'
                      : 'Acesse o controle financeiro da casa.'),
              style: TextStyle(
                color: OriaTheme.muted,
                fontSize: 14,
                height: 1.4,
                fontWeight: FontWeight.w500,
              ),
            ),
            if (state.widget.inviteMode) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: OriaTheme.surfaceAlt,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    Icon(Icons.group_add_rounded, color: OriaTheme.blue),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Use o mesmo e-mail do convite. Depois do login, você confirma a entrada no grupo familiar.',
                        style: TextStyle(
                          color: OriaTheme.blueDark,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (state._creating) ...[
              TextFormField(
                controller: state._nameController,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'Nome',
                  prefixIcon: Icon(Icons.person_rounded),
                ),
                validator: (value) => (value == null || value.trim().length < 2)
                    ? 'Informe seu nome.'
                    : null,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: state._emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'E-mail',
                prefixIcon: Icon(Icons.mail_rounded),
              ),
              validator: (value) => (value == null || !validEmail(value))
                  ? 'Informe um e-mail válido.'
                  : null,
            ),
            const SizedBox(height: 12),
            if (state._verificationCodeSent) ...[
              TextField(
                controller: state._recoveryCodeController,
                keyboardType: TextInputType.number,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => state._signupCodeSent
                    ? state._verifySignUpCode()
                    : state._verifyRecoveryCode(),
                decoration: const InputDecoration(
                  labelText: 'Código recebido por e-mail',
                  prefixIcon: Icon(Icons.password_rounded),
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: state._loading ? null : state._pasteRecoveryCode,
                icon: const Icon(Icons.content_paste_rounded),
                label: const Text('Colar código'),
              ),
              const SizedBox(height: 10),
              FilledButton(
                onPressed: state._loading
                    ? null
                    : (state._signupCodeSent
                        ? state._verifySignUpCode
                        : state._verifyRecoveryCode),
                child: Text(state._loading ? 'Validando...' : 'Validar código'),
              ),
              if (state._signupCodeSent)
                TextButton(
                  onPressed: state._loading ? null : state._resendSignUpCode,
                  child: const Text('Enviar outro código'),
                ),
              TextButton(
                onPressed: state._loading
                    ? null
                    : () => state.updateState(() {
                          state._recoveryCodeSent = false;
                          if (state._signupCodeSent) state._creating = true;
                          state._signupCodeSent = false;
                          state._recoveryCodeController.clear();
                          state._message = null;
                        }),
                child: Text(state._signupCodeSent
                    ? 'Voltar para o cadastro'
                    : 'Voltar para entrar'),
              ),
            ] else
              TextFormField(
                controller: state._passwordController,
                obscureText: state._obscurePassword,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) {
                  if (!state._loading) state._submit();
                },
                decoration: InputDecoration(
                  labelText: 'Senha',
                  prefixIcon: const Icon(Icons.lock_rounded),
                  suffixIcon: IconButton(
                    tooltip: state._obscurePassword
                        ? 'Mostrar senha'
                        : 'Ocultar senha',
                    onPressed: () => state.updateState(
                      () => state._obscurePassword = !state._obscurePassword,
                    ),
                    icon: Icon(
                      state._obscurePassword
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_rounded,
                    ),
                  ),
                ),
                validator: (value) =>
                    state._creating && (value == null || value.length < 12)
                        ? 'A senha precisa ter pelo menos 12 caracteres.'
                        : null,
              ),
            if (!state._verificationCodeSent && state._creating) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: state._confirmPasswordController,
                obscureText: state._obscurePassword,
                autofillHints: const [AutofillHints.newPassword],
                onFieldSubmitted: (_) {
                  if (!state._loading) state._submit();
                },
                decoration: const InputDecoration(
                  labelText: 'Confirmar senha',
                  prefixIcon: Icon(Icons.lock_outline_rounded),
                ),
                validator: (value) => value != state._passwordController.text
                    ? 'As senhas não são iguais.'
                    : null,
              ),
              const SizedBox(height: 8),
              LegalConsentField(
                value: state._acceptedLegal,
                onChanged: (value) => state.updateState(() {
                  state._acceptedLegal = value;
                  state._message = null;
                }),
              ),
            ],
            if (!state._verificationCodeSent &&
                state.widget.inviteMode &&
                !state._creating) ...[
              const SizedBox(height: 10),
              Text(
                'Dica: se aparecer que o e-mail já existe, não crie outro. Entre com a senha antiga ou redefina a senha.',
                style: TextStyle(
                  color: OriaTheme.muted,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
              ),
            ],
            if (!state._verificationCodeSent) ...[
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: state._loading ? null : state._submit,
                child: state._loading
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Text(state._creating ? 'Criar acesso' : 'Entrar'),
              ),
              const SizedBox(height: 10),
              if (state.widget.inviteMode)
                TextButton(
                  onPressed: state._loading
                      ? null
                      : () => state.updateState(() {
                            state._creating = !state._creating;
                            state._message = null;
                            state._successMessage = false;
                          }),
                  child: Text(
                    state._creating ? 'Já tenho acesso' : 'Criar novo acesso',
                  ),
                ),
              if (!state._creating)
                TextButton(
                  onPressed: state._loading ? null : state._resetPassword,
                  child: Text(
                    state.widget.inviteMode
                        ? 'Não sei a senha / esqueci minha senha'
                        : 'Esqueci minha senha',
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                      child: Divider(
                          color: OriaTheme.muted.withValues(alpha: 0.3))),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'ou',
                      style: TextStyle(
                        color: OriaTheme.muted,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                      child: Divider(
                          color: OriaTheme.muted.withValues(alpha: 0.3))),
                ],
              ),
              const SizedBox(height: 12),
              GoogleSignInButton(
                onPressed: state._loading ? null : state._signInWithGoogle,
              ),
              if (!state._creating) ...[
                const SizedBox(height: 10),
                Text(
                  'Se for seu primeiro acesso, ao continuar com o Google você aceita os Termos de Uso e a Política de Privacidade.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: OriaTheme.muted,
                    fontSize: 12,
                    height: 1.35,
                  ),
                ),
              ],
            ],
            if (state._message != null) ...[
              const SizedBox(height: 12),
              _MessageBox(
                message: state._message!,
                success: state._successMessage,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AuthModeSwitch extends StatelessWidget {
  final bool creating;
  final ValueChanged<bool> onChanged;

  const _AuthModeSwitch({required this.creating, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: OriaTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: _AuthModeOption(
              label: 'Entrar',
              icon: Icons.login_rounded,
              selected: !creating,
              onTap: () => onChanged(false),
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: _AuthModeOption(
              label: 'Criar conta',
              icon: Icons.person_add_alt_1_rounded,
              selected: creating,
              onTap: () => onChanged(true),
            ),
          ),
        ],
      ),
    );
  }
}

class _AuthModeOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _AuthModeOption({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: Material(
        color: selected ? OriaTheme.surface : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: selected ? OriaTheme.blue : OriaTheme.muted,
                ),
                const SizedBox(width: 7),
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? OriaTheme.text : OriaTheme.muted,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageBox extends StatelessWidget {
  final String message;
  final bool success;

  const _MessageBox({required this.message, required this.success});

  @override
  Widget build(BuildContext context) {
    final bg = success ? OriaTheme.successBanner : OriaTheme.errorSoft;
    final fg = success ? OriaTheme.success : OriaTheme.danger;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            message,
            style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w800,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _BackgroundDecor extends StatelessWidget {
  const _BackgroundDecor();

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned(
          top: -110,
          right: -105,
          child: _DecorCircle(
            size: 250,
            color: OriaTheme.blueLight.withValues(alpha: 0.07),
          ),
        ),
        Positioned(
          bottom: -130,
          left: -115,
          child: _DecorCircle(
            size: 270,
            color: OriaTheme.blue.withValues(alpha: 0.045),
          ),
        ),
      ],
    );
  }
}

class _DecorCircle extends StatelessWidget {
  final double size;
  final Color color;

  const _DecorCircle({required this.size, required this.color});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
