import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'package:flutter/material.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../../core/widgets/custom_button.dart';
import '../../../../core/widgets/custom_text_field.dart';
import '../../../home/presentation/screens/home_screen.dart';
import '../../../users/presentation/profile_gate.dart';
import '../../../users/data/user_api_client.dart';
import '../../data/services/auth_api_client.dart';
import '../../data/services/google_sign_in_service.dart';
import '../../domain/models/auth_result.dart';
import '../../domain/models/auth_session.dart';
import '../widgets/auth_divider.dart';
import '../widgets/google_sign_in_button.dart';
import 'registration_screen.dart';

class LoginForm extends StatefulWidget {
  final GoogleAuthService? googleAuthService;
  final AuthApiClient? authApiClient;
  final ValueChanged<AuthSession>? onLoginSuccess;
  final String initialEmail;

  const LoginForm({
    super.key,
    this.googleAuthService,
    this.authApiClient,
    this.onLoginSuccess,
    this.initialEmail = '',
  });

  @override
  State<LoginForm> createState() => _LoginFormState();
}

class _LoginFormState extends State<LoginForm> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();

  bool _isLoading = false;
  bool _isGoogleLoading = false;

  @override
  void initState() {
    super.initState();
    _identifierController.text = widget.initialEmail;
  }

  late final GoogleAuthService _googleAuthService =
      widget.googleAuthService ?? GoogleAuthService();
  late final AuthApiClient _apiClient =
      widget.authApiClient ?? _googleAuthService.apiClient;

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _onSuccess(AuthSession session, [String? message]) async {
    await _googleAuthService.acceptLogin(session, remember: true, retain: true);
    if (!mounted) return;
    _passwordController.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: context.lc.success,
        content: Text(
          message ??
              '${AppStrings.googleLoginSuccess} (${session.user.email ?? session.user.id})',
        ),
      ),
    );
    if (widget.onLoginSuccess != null) {
      widget.onLoginSuccess!(session);
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => session.accessToken.startsWith('demo-')
              ? HomeScreen(
                  session: session,
                  googleAuthService: _googleAuthService,
                )
              : ProfileGate(
                  session: session,
                  authService: _googleAuthService,
                  userApi: UserApiClient(
                    auth: _apiClient,
                    session: session,
                    onSessionChanged: _googleAuthService.updateSession,
                    refreshSession: _googleAuthService.refreshSession,
                    coordinator: _googleAuthService,
                  ),
                ),
        ),
      );
    }
  }

  void _enterDemoSession() {
    final demoSession = AuthSession(
      authenticated: false,
      accessToken: 'demo-access-token-jwt-loccoc-preview',
      refreshToken: 'demo-refresh-token-preview',
      tokenType: 'Bearer',
      expiresIn: 3600,
      refreshExpiresIn: 86400,
      user: AuthUser(
        id: 'acc-demo-minhanh',
        email: 'demo@loccoc.example',
        role: 'demo',
        status: 'demo',
      ),
    );
    _onSuccess(demoSession, 'Chào mừng đến với LocCoc!');
  }

  Future<void> _submit() async {
    if (_isLoading || _isGoogleLoading) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);
    final email = _identifierController.text.trim();
    final password = _passwordController.text;

    try {
      final result = await _apiClient.loginWithPassword(
        email: email,
        password: password,
      );
      if (!mounted) return;

      switch (result) {
        case AuthSuccess(:final session):
          await _onSuccess(session, 'Đăng nhập thành công!');
        case AuthCancelled():
          break;
        case AuthFailure(:final message):
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: context.lc.danger,
              content: Text(message),
            ),
          );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.lc.danger,
          content: const Text('Chưa thể đăng nhập. Vui lòng thử lại.'),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isLoading || _isGoogleLoading) return;
    setState(() => _isGoogleLoading = true);
    try {
      final result = await _googleAuthService.signInWithGoogle();
      if (!mounted) return;

      switch (result) {
        case AuthSuccess(:final session):
          await _onSuccess(session);
        case AuthCancelled():
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text(AppStrings.googleLoginCancelled)),
          );
        case AuthFailure(:final message):
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: context.lc.danger,
              content: Text(message),
            ),
          );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: context.lc.danger,
          content: const Text(AppStrings.googleLoginFailed),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isGoogleLoading = false);
      }
    }
  }

  Future<void> _openRegistration() async {
    if (_isLoading || _isGoogleLoading) return;
    final email = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => RegistrationScreen(
          api: _apiClient,
          initialEmail: _identifierController.text.trim(),
        ),
      ),
    );
    if (!mounted || email == null) return;
    _identifierController.text = email;
    _passwordController.clear();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: context.lc.success,
        content: Text(
          'Xác thực email thành công! Đăng nhập bằng mật khẩu bạn vừa tạo.',
        ),
      ),
    );
    _passwordFocusNode.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CustomTextField(
            label: 'Email',
            hint: 'Nhập email của bạn',
            controller: _identifierController,
            keyboardType: TextInputType.emailAddress,
            prefixIcon: Icons.alternate_email_rounded,
            nextFocusNode: _passwordFocusNode,
            validator: (value) {
              final email = value?.trim() ?? '';
              if (email.isEmpty) return AppStrings.requiredField;
              if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
                return 'Vui lòng nhập email hợp lệ.';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),
          CustomTextField(
            label: AppStrings.password,
            hint: AppStrings.passwordHint,
            controller: _passwordController,
            isPassword: true,
            prefixIcon: Icons.lock_outline_rounded,
            focusNode: _passwordFocusNode,
            textInputAction: TextInputAction.done,
            validator: (value) {
              if (value == null || value.isEmpty) {
                return AppStrings.requiredField;
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          CustomButton(
            text: AppStrings.loginButton,
            isLoading: _isLoading,
            onPressed: (_isLoading || _isGoogleLoading) ? null : _submit,
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: (_isLoading || _isGoogleLoading)
                ? null
                : _openRegistration,
            child: const Text('Đăng ký'),
          ),
          const SizedBox(height: 24),
          const AuthDivider(),
          const SizedBox(height: 24),
          GoogleSignInButton(
            onPressed: (_isLoading || _isGoogleLoading)
                ? null
                : _handleGoogleSignIn,
            isLoading: _isGoogleLoading,
          ),
          const SizedBox(height: 16),
          Center(
            child: TextButton(
              onPressed: (_isLoading || _isGoogleLoading)
                  ? null
                  : _enterDemoSession,
              child: Text(
                'Khám phá ngay (Tài khoản thử nghiệm)',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: context.lc.accent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
