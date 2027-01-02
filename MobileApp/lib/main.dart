import 'features/auth/presentation/widgets/session_boundary.dart';
import 'package:flutter/material.dart';
import 'core/widgets/lc_widgets.dart';
import 'core/theme/phosphor_icons.dart';
import 'core/theme/lc_tokens.dart';
import 'features/notifications/data/push_notifications.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/navigation/app_route_observer.dart';
import 'features/auth/presentation/screens/auth_screen.dart';
import 'features/auth/data/services/google_sign_in_service.dart';
import 'features/auth/domain/models/auth_session.dart';
import 'features/home/presentation/screens/home_screen.dart';
import 'features/users/data/user_api_client.dart';
import 'features/users/presentation/profile_gate.dart';
import 'features/users/presentation/profile_link_session.dart';
import 'features/users/presentation/username_profile_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await PushNotifications.initialize();
  final theme = ThemeController();
  await theme.load();
  runApp(LocCocApp(themeController: theme));
}

class LocCocApp extends StatefulWidget {
  final ProfileLinkSession? linkSession;
  final ThemeController? themeController;
  const LocCocApp({super.key, this.linkSession, this.themeController});
  @override
  State<LocCocApp> createState() => _LocCocAppState();
}

class _LocCocAppState extends State<LocCocApp> {
  late final links = widget.linkSession ?? ProfileLinkSession();
  late final theme = widget.themeController ?? ThemeController();
  @override
  void dispose() {
    if (widget.linkSession == null) links.dispose();
    if (widget.themeController == null) theme.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ThemeScope(
      controller: theme,
      child: ProfileLinkScope(
        session: links,
        child: ValueListenableBuilder<ThemeMode>(
          valueListenable: theme,
          builder: (context, mode, _) => MaterialApp(
            navigatorObservers: [appRouteObserver],
            title: 'LocCoc',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: mode,
            onGenerateRoute: (settings) {
              final name = settings.name ?? '/';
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
                    return _ProfileLinkEntry(username: username, links: links);
                  }
                  return const InvalidLinkScreen();
                },
              );
            },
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

/// Design 13: a deep link that points nowhere.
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
