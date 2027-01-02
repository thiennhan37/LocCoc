import 'dart:async';

import 'package:flutter/material.dart';

import 'core/navigation/app_route_observer.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/lc_tokens.dart';
import 'core/theme/phosphor_icons.dart';
import 'core/theme/theme_controller.dart';
import 'core/widgets/lc_widgets.dart';
import 'features/auth/data/services/google_sign_in_service.dart';
import 'features/auth/domain/models/auth_session.dart';
import 'features/auth/presentation/screens/auth_screen.dart';
import 'features/auth/presentation/widgets/session_boundary.dart';
import 'features/billing/data/billing_api_client.dart';
import 'features/billing/data/payment_link_session.dart';
import 'features/billing/presentation/payment_result_screen.dart';
import 'features/home/presentation/screens/home_screen.dart';
import 'features/notifications/data/push_notifications.dart';
import 'features/users/data/user_api_client.dart';
import 'features/users/presentation/profile_gate.dart';
import 'features/users/presentation/profile_link_session.dart';
import 'features/users/presentation/username_profile_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await PushNotifications.initialize();
  final paymentLinks = PaymentLinkSession();
  await paymentLinks.start();
  final theme = ThemeController();
  await theme.load();
  runApp(LocCocApp(paymentLinkSession: paymentLinks, themeController: theme));
}

class LocCocApp extends StatefulWidget {
  final ProfileLinkSession? linkSession;
  final PaymentLinkSession? paymentLinkSession;
  final ThemeController? themeController;

  const LocCocApp({
    super.key,
    this.linkSession,
    this.paymentLinkSession,
    this.themeController,
  });

  @override
  State<LocCocApp> createState() => _LocCocAppState();
}

class _LocCocAppState extends State<LocCocApp> {
  late final links = widget.linkSession ?? ProfileLinkSession();
  late final paymentLinks = widget.paymentLinkSession ?? PaymentLinkSession();
  late final theme = widget.themeController ?? ThemeController();
  final navigatorKey = GlobalKey<NavigatorState>();
  String? lastNavigatedPaymentUri;

  @override
  void initState() {
    super.initState();
    paymentLinks.addListener(_onPaymentLink);
    links.addListener(_onPaymentLink);
    if (widget.paymentLinkSession == null) unawaited(paymentLinks.start());
    if (widget.themeController == null) unawaited(theme.load());
  }

  void _onPaymentLink() {
    final redirect = paymentLinks.latestRedirect;
    final account = links.api;
    if (redirect == null ||
        account == null ||
        !account.isCurrent ||
        _paymentRedirectKey(redirect) == lastNavigatedPaymentUri) {
      return;
    }
    final redirectKey = _paymentRedirectKey(redirect);
    lastNavigatedPaymentUri = redirectKey;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !account.isCurrent) return;
      navigatorKey.currentState?.pushNamed(
        '/payment/result',
        arguments: redirect,
      );
    });
  }

  String _paymentRedirectKey(PaymentRedirect redirect) => Uri(
    path: '/result',
    queryParameters: redirect.uri.queryParameters,
  ).toString();

  @override
  void dispose() {
    links.removeListener(_onPaymentLink);
    paymentLinks.removeListener(_onPaymentLink);
    if (widget.linkSession == null) links.dispose();
    if (widget.paymentLinkSession == null) paymentLinks.dispose();
    if (widget.themeController == null) theme.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasInitialPaymentRedirect = paymentLinks.latestRedirect != null;
    return ThemeScope(
      controller: theme,
      child: PaymentLinkScope(
        session: paymentLinks,
        child: ProfileLinkScope(
          session: links,
          child: ValueListenableBuilder<ThemeMode>(
            valueListenable: theme,
            builder: (context, mode, _) => MaterialApp(
              navigatorKey: navigatorKey,
              navigatorObservers: [appRouteObserver],
              title: 'LocCoc',
              debugShowCheckedModeBanner: false,
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: mode,
              initialRoute: hasInitialPaymentRedirect ? '/' : null,
              onGenerateRoute: (settings) {
                final name = settings.name ?? '/';
                final paymentRedirect = settings.arguments is PaymentRedirect
                    ? settings.arguments as PaymentRedirect
                    : PaymentLinkSession.parseRouteName(name);
                if (paymentRedirect != null) {
                  final account = links.api;
                  if (account == null || !account.isCurrent) {
                    return MaterialPageRoute(
                      settings: settings,
                      builder: (_) => const AuthScreen(),
                    );
                  }
                  lastNavigatedPaymentUri = _paymentRedirectKey(
                    paymentRedirect,
                  );
                  return MaterialPageRoute(
                    settings: settings,
                    builder: (_) => PaymentResultScreen(
                      account: account,
                      billing: BillingApiClient.forUserApi(account),
                      orderCode: paymentRedirect.orderCode,
                    ),
                  );
                }
                final username = profileUsernameFromLink(name);
                return MaterialPageRoute(
                  settings: settings,
                  builder: (_) {
                    if (name == '/') {
                      return AnimatedBuilder(
                        animation: links,
                        builder: (_, _) {
                          final api = links.api;
                          return api == null
                              ? const AuthScreen()
                              : HomeScreen(
                                  session: api.session,
                                  googleAuthService: links.auth,
                                  profile: links.profile,
                                  userApi: api,
                                );
                        },
                      );
                    }
                    if (username != null) {
                      return _ProfileLinkEntry(
                        username: username,
                        links: links,
                      );
                    }
                    return const InvalidLinkScreen();
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileLinkEntry extends StatefulWidget {
  final String username;
  final ProfileLinkSession links;

  const _ProfileLinkEntry({required this.username, required this.links});

  @override
  State<_ProfileLinkEntry> createState() => _ProfileLinkEntryState();
}

class _ProfileLinkEntryState extends State<_ProfileLinkEntry> {
  AuthSession? signedIn;
  late final auth = widget.links.auth ?? GoogleAuthService();
  UserApiClient? api;

  @override
  Widget build(BuildContext context) {
    if (signedIn != null) {
      return ProfileGate(
        session: signedIn!,
        authService: auth,
        userApi: api,
        completedBuilder: (client, _) =>
            UsernameProfileScreen(username: widget.username, api: client),
      );
    }
    final current = widget.links.api;
    if (current != null) {
      return SessionBoundary(
        auth: widget.links.auth!,
        api: current,
        child: UsernameProfileScreen(username: widget.username, api: current),
      );
    }
    return AuthScreen(
      googleAuthService: auth,
      onLoginSuccess: (session) {
        if (session.accessToken.startsWith('demo-')) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Hãy đăng nhập tài khoản thật để xem hồ sơ này.'),
            ),
          );
          return;
        }
        setState(() {
          signedIn = session;
          api = UserApiClient(
            auth: auth.apiClient,
            session: session,
            onSessionChanged: auth.updateSession,
            refreshSession: auth.refreshSession,
            coordinator: auth,
          );
        });
      },
    );
  }
}

class InvalidLinkScreen extends StatelessWidget {
  const InvalidLinkScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.lc.bg,
    appBar: const LcTopBar(title: 'Liên kết'),
    body: Center(
      child: LcEmptyState(
        framed: true,
        icon: PhosphorIconsRegular.linkBreak,
        title: 'Không tìm thấy trang',
        message: 'Liên kết này đã hết hạn hoặc không còn tồn tại.',
        actions: [
          LcButton(
            label: 'Về trang chủ',
            icon: PhosphorIconsRegular.house,
            expand: false,
            onPressed: () => Navigator.of(
              context,
            ).pushNamedAndRemoveUntil('/', (_) => false),
          ),
        ],
      ),
    ),
  );
}
