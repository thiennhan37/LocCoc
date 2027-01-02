import 'package:mobile_app/core/theme/lc_tokens.dart';
import '../../../posts/data/author_feed_api.dart';
import '../widgets/author_picker.dart';
import '../../../posts/application/gallery_controller.dart';
import '../../../posts/presentation/photo_gallery_screen.dart';
import '../../application/memories_controller.dart';
import '../widgets/memories_calendar.dart';
import '../../../chat/domain/chat_models.dart';
import '../../../posts/data/post_comment_api.dart';
import '../../../posts/data/post_reaction_api.dart';
import '../../application/camera_session.dart';
import '../../../posts/application/feed_controller.dart';
import '../../../posts/data/feed_api.dart';
import '../../../posts/presentation/feed_sliver.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../../core/widgets/user_cover.dart';
import '../../../../core/widgets/full_screen_image_viewer.dart';
import '../../../users/presentation/avatar_url_screen.dart';
import '../../../debug/developer_tools.dart';
import '../../../debug/presentation/debug_screen.dart';
import '../widgets/home_navigation.dart';
import 'package:flutter/services.dart';
import '../../../auth/presentation/widgets/session_boundary.dart';
import 'capture_moment_screen.dart';
import '../../../posts/presentation/photo_editor_screen.dart';
import 'dart:async';
import '../../../chat/data/chat_api.dart';
import '../../../chat/data/chat_socket_client.dart';
import '../../../chat/presentation/chat_controller.dart';
import '../../../chat/presentation/chat_screens.dart';
import '../../../notifications/data/notification_api.dart';
import '../../../notifications/data/push_notifications.dart';
import '../../../notifications/presentation/notifications_screen.dart';
import 'package:flutter/material.dart';
import '../../../users/presentation/discovery_privacy_screen.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../core/widgets/lc_widgets.dart';
import 'package:mobile_app/core/theme/phosphor_icons.dart';
import '../../../users/presentation/profile_share_card.dart';
import '../../../users/presentation/profile_link_session.dart';

import '../../../../core/constants/app_strings.dart';
import '../../../auth/data/services/auth_api_client.dart';
import '../../../auth/data/services/google_sign_in_service.dart';
import '../../../auth/domain/models/auth_session.dart';
import '../../../auth/presentation/screens/auth_screen.dart';
import '../../../auth/presentation/widgets/logout_session_dialog.dart';
import '../../../users/data/user_api_client.dart';
import '../../../users/presentation/friends_screen.dart';
import '../../../users/presentation/edit_profile_screen.dart';
import '../../../settings/presentation/settings_privacy_screen.dart';
import '../../../subscriptions/presentation/subscription_screen.dart';
import '../../../moments/data/moment_api.dart';
import '../../../moments/presentation/moments_screen.dart';

class HomeScreen extends StatefulWidget {
  final CameraSession? camera;
  final ChatController Function()? chatControllerFactory;
  final AuthSession session;
  final GoogleAuthService? googleAuthService;
  final Map<String, dynamic>? profile;
  final UserApiClient? userApi;
  final int initialTab;
  final HomeTab? initialDestination;

  const HomeScreen({
    super.key,
    required this.session,
    this.camera,
    this.chatControllerFactory,
    this.googleAuthService,
    this.profile,
    this.userApi,
    this.initialTab = 0,
    this.initialDestination,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  late final FeedController _feed = FeedController(
    AuthorFeedApi(SessionFeedApi(_effectiveUserApi), () => _selectedAuthor.id),
  );
  late final PostReactionApi _reactions = PostReactionApi(_effectiveUserApi);
  late final PostCommentApi _comments = PostCommentApi(_effectiveUserApi);
  late final MemoriesController _calendar = MemoriesController(
    SessionFeedApi(_effectiveUserApi),
    session.user.id,
  );
  final PageController _homePages = PageController();
  int _homePage = 0;
  AuthorChoice _selectedAuthor = const AuthorChoice(null, 'Tất cả bạn bè');
  bool _authorMenuOpen = false;

  List<Map<String, dynamic>> _memories = [];
  bool _memoriesLoading = false;
  bool _memoriesLoadingMore = false;
  bool _memoriesLoaded = false;
  String? _memoriesCursor;
  String? _memoriesError;
  String? _memoriesMoreError;
  int _memoriesRevision = 0;
  final Map<String, Future<Uint8List>> _memoryImages = {};

  Future<void> _refreshHome() async {
    await Future.wait([
      _refreshSocialSummary(),
      if (_realSession) _feed.refresh(),
      if (_realSession) _loadMemories(),
    ]);
  }

  Future<void> _loadMemories({bool more = false}) async {
    if (!mounted || !_realSession || _isLoggingOut || _isDeletingAccount) {
      return;
    }
    if (more &&
        (_memoriesLoading || _memoriesLoadingMore || _memoriesCursor == null)) {
      return;
    }
    final cursor = more ? _memoriesCursor : null;
    final revision = ++_memoriesRevision;
    setState(() {
      _memoriesLoading = !more;
      _memoriesLoadingMore = more;
      _memoriesError = null;
      _memoriesMoreError = null;
    });
    try {
      final api = MomentApi(_effectiveUserApi);
      final res = await api.list(cursor: cursor);
      if (!mounted || revision != _memoriesRevision) return;
      final rawItems = res['items'];
      if (rawItems is! List) throw const FormatException('Invalid memories');
      final items = rawItems
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final nextCursor = res['nextCursor'] as String?;
      setState(() {
        _memories = more
            ? {
                for (final item in [..._memories, ...items]) item['id']: item,
              }.values.toList()
            : items;
        _memoriesCursor = nextCursor;
        _memoriesLoaded = true;
        _memoriesLoading = false;
        _memoriesLoadingMore = false;
        _memoriesError = null;
      });
    } catch (e) {
      if (!mounted || revision != _memoriesRevision) return;
      setState(() {
        _memoriesLoaded = true;
        _memoriesLoading = false;
        _memoriesLoadingMore = false;
        if (more) {
          _memoriesMoreError = 'Chưa thể tải thêm kỷ niệm. Hãy thử lại.';
        } else {
          _memoriesError = 'Chưa thể tải kỷ niệm. Hãy thử lại.';
        }
      });
    }
  }

  Future<Uint8List> _getMemoryImage(String id) {
    return _memoryImages.putIfAbsent(
      id,
      () => _effectiveUserApi.momentImage(id),
    );
  }

  void _retryMemoryImage(String id) {
    setState(() {
      _memoryImages.remove(id);
    });
  }

  String _formatMemoryDate(dynamic rawDate) {
    if (rawDate == null) return 'Hôm nay';
    DateTime? dt;
    if (rawDate is DateTime) {
      dt = rawDate.toLocal();
    } else if (rawDate is String) {
      dt = DateTime.tryParse(rawDate)?.toLocal();
    }
    if (dt == null) return 'Hôm nay';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(target).inDays;
    if (diffDays == 0) return 'Hôm nay';
    if (diffDays == 1) return 'Hôm qua';
    if (dt.year == now.year) {
      return '${dt.day} tháng ${dt.month}';
    }
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  Future<void> _openMomentsSearch() async {
    if (!_realSession) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            MomentsScreen(api: MomentApi(_effectiveUserApi), active: true),
      ),
    );
    unawaited(_loadMemories());
  }

  Map<String, dynamic>? _editedProfile;
  Map<String, dynamic>? get _profile => _editedProfile ?? widget.profile;
  int _unseenCount = 0;
  int _countsVersion = 0;
  int? _friendCount;
  bool _friendCountError = false;
  int _socialVersion = 0;
  PushNotifications? _push;
  ChatController? _chat;
  StreamSubscription<ChatEvent>? _feedEvents;

  void _startRealtime() {
    if (!session.authenticated || session.accessToken.isEmpty) return;
    final chat = _chat = _createChatController();
    chat.addListener(_onChatChanged);
    _feedEvents = chat.socket.events.listen((event) {
      if (event.name == 'connect' ||
          (event.name == 'feed:new' &&
              event.data['ownerId'] != session.user.id)) {
        _checkHomeFeed();
      }
    });
    final state = WidgetsBinding.instance.lifecycleState;
    if (state == null || state == AppLifecycleState.resumed) {
      chat.start();
    } else {
      chat.setForeground(false);
    }
  }

  int _unreadChats = 0;
  bool _unreadSyncQueued = false;

  // ChatController can notify while a chat route is building; defer the
  // header badge update to after the frame.
  void _onChatChanged() {
    if (_unreadSyncQueued) return;
    _unreadSyncQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _unreadSyncQueued = false;
      final count =
          _chat?.conversations.where((c) => c.unreadCount > 0).length ?? 0;
      if (mounted && count != _unreadChats) {
        setState(() => _unreadChats = count);
      }
    });
  }

  void _stopRealtime() {
    unawaited(_feedEvents?.cancel());
    _feedEvents = null;
    _chat?.removeListener(_onChatChanged);
    _chat?.dispose();
    _chat = null;
  }

  ChatController _createChatController() =>
      widget.chatControllerFactory?.call() ??
      ChatController(
        api: ChatApi(_effectiveUserApi),
        socket: ChatSocketClient(),
      );

  Future<void> _openChat() async {
    if (!_realSession ||
        !session.authenticated ||
        session.accessToken.isEmpty) {
      return;
    }
    final controller = _chat;
    if (controller == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatInboxScreen(controller: controller),
      ),
    );
  }

  bool _openingAuthorChat = false;
  Future<void> _messageAuthor(FeedPost post) async {
    if (post.mine) return;
    await _messagePeer(
      post.ownerId,
      attachment: ChatPostAttachment(postId: post.id, mediaKey: post.mediaKey),
    );
  }

  /// Opens (or creates) the direct conversation with [peerId].
  Future<void> _messagePeer(
    String peerId, {
    ChatPostAttachment? attachment,
  }) async {
    if (_openingAuthorChat ||
        _isLoggingOut ||
        _isDeletingAccount ||
        !_realSession ||
        peerId == session.user.id ||
        !session.authenticated ||
        session.accessToken.isEmpty) {
      return;
    }
    final controller = _chat;
    if (controller == null) return;
    _openingAuthorChat = true;
    final accountId = session.user.id;
    try {
      final conversation = await controller.openDirect(peerId);
      if (!mounted ||
          _isLoggingOut ||
          _isDeletingAccount ||
          session.user.id != accountId) {
        return;
      }
      if (conversation == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(controller.error ?? 'Chưa thể mở cuộc trò chuyện.'),
          ),
        );
        return;
      }
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ChatDetailScreen(
            controller: controller,
            conversationId: conversation.id,
            postAttachment: attachment,
          ),
        ),
      );
    } finally {
      _openingAuthorChat = false;
    }
  }

  bool _feedCheckPending = false;
  bool _checkingFeed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if ((ModalRoute.isCurrentOf(context) ?? true) && _feedCheckPending) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _flushFeedCheck());
    }
  }

  bool _canUpdateFeed() {
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    if (!mounted ||
        !_realSession ||
        _isLoggingOut ||
        _isDeletingAccount ||
        _currentTab != HomeTab.home ||
        (lifecycle != null && lifecycle != AppLifecycleState.resumed) ||
        !(ModalRoute.isCurrentOf(context) ?? true)) {
      _feedCheckPending = true;
      return false;
    }
    // Page zero is the camera. Never shift a reader's older post mid-swipe.
    if (_homePage > 1 ||
        (_homePages.hasClients &&
            _homePages.position.isScrollingNotifier.value)) {
      _feedCheckPending = true;
      return false;
    }
    return true;
  }

  void _checkHomeFeed() {
    if (!mounted || !_realSession) return;
    _feedCheckPending = true;
    _flushFeedCheck();
  }

  // A hint during a request may be newer than its database snapshot.
  // Collapse a burst into one follow-up check once the current request ends.
  void _flushFeedCheck() {
    if (!mounted ||
        !_feedCheckPending ||
        _checkingFeed ||
        _feed.loading ||
        !_canUpdateFeed()) {
      return;
    }
    _feedCheckPending = false;
    _checkingFeed = true;
    unawaited(
      _feed.refreshLatest(canApply: _canUpdateFeed).whenComplete(() {
        _checkingFeed = false;
        _flushFeedCheck();
      }),
    );
  }

  Timer? _notificationTimer;
  late final UserApiClient _notificationUserApi = _effectiveUserApi;
  late final NotificationApi _notifications = NotificationApi(
    _notificationUserApi,
  );
  bool get _realSession => !session.accessToken.startsWith('demo-');
  @override
  void initState() {
    super.initState();
    _authService.updateSession(session);
    if (_realSession) {
      _feed.addListener(_flushFeedCheck);
      unawaited(_feed.refresh());
      _startRealtime();
    }
    if (_realSession && _currentTab == HomeTab.memories) {
      unawaited(_calendar.refresh());
    }
    _authService.addReplacementCleanup(_prepareSessionReplacement);
    WidgetsBinding.instance.addObserver(this);
    if (_realSession) {
      _refreshSocialSummary();
      if (_currentTab == HomeTab.memories || _currentTab == HomeTab.profile) {
        unawaited(_loadMemories());
      }
      if (widget.profile == null) unawaited(_loadProfile());
      _refreshNotifications();
      _notificationTimer = Timer.periodic(const Duration(seconds: 30), (_) {
        unawaited(_refreshNotifications());
        _checkHomeFeed();
      });
      _push = PushNotifications(_notifications, (data) {
        if (mounted && !_isLoggingOut && !_isDeletingAccount) {
          unawaited(
            openNotification(
              context,
              _notifications,
              data,
            ).then((_) => _refreshAfterNotifications()),
          );
        }
      }, () => unawaited(_refreshNotifications()));
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_push!.start().catchError((Object _) {}));
      });
    }
  }

  Future<void> _refreshNotifications() async {
    if (!mounted || !_realSession || _isLoggingOut || _isDeletingAccount) {
      return;
    }
    try {
      final version = ++_countsVersion;
      final counts = await _notifications.counts();
      if (mounted && version == _countsVersion) {
        setState(() => _unseenCount = counts['unseenCount'] as int);
      }
    } catch (_) {}
  }

  Future<void> _refreshSocialSummary() async {
    if (!mounted || !_realSession || _isLoggingOut || _isDeletingAccount) {
      return;
    }
    final version = ++_socialVersion;
    try {
      final data = await _effectiveUserApi.request('GET', 'me/social-summary');
      final count = data['friendCount'];
      if (count is! int || count < 0) {
        throw const FormatException('Invalid summary');
      }
      if (mounted && version == _socialVersion) {
        setState(() {
          _friendCount = count;
          _friendCountError = false;
        });
      }
    } catch (_) {
      if (mounted && version == _socialVersion) {
        setState(() {
          _friendCount = null;
          _friendCountError = true;
        });
      }
    }
  }

  Future<void> _openAccounts({int tab = 0}) async {
    if (!_realSession) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Hãy đăng nhập tài khoản thật để tìm và kết nối bạn bè.',
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FriendsScreen(
          api: _effectiveUserApi,
          initialTab: tab,
          autofocus: tab == 0,
          singleTab: tab == 0,
        ),
      ),
    );
    await _refreshSocialSummary();
    if (mounted && _realSession) await _feed.refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _chat?.setForeground(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed &&
        !_isLoggingOut &&
        !_isDeletingAccount) {
      unawaited(_refreshNotifications());
      unawaited(_refreshSocialSummary());
      unawaited(_push?.sync());
      _checkHomeFeed();
    }
  }

  @override
  void dispose() {
    _homePages.dispose();
    _feed.dispose();
    _calendar.dispose();
    _authService.removeReplacementCleanup(_prepareSessionReplacement);
    _stopRealtime();
    WidgetsBinding.instance.removeObserver(this);
    _notificationTimer?.cancel();
    _push?.dispose();
    super.dispose();
  }

  Future<void> _openNotifications() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NotificationsScreen(
          api: _notifications,
          onChanged: () => unawaited(_refreshNotifications()),
          onMessage: _chat == null ? null : (peerId) => _messagePeer(peerId),
        ),
      ),
    );
    await _refreshAfterNotifications();
  }

  Future<void> _refreshAfterNotifications() async {
    await Future.wait([_refreshNotifications(), _refreshSocialSummary()]);
  }

  late HomeTab _currentTab =
      widget.initialDestination == HomeTab.debug && !developerToolsEnabled
      ? HomeTab.home
      : widget.initialDestination ?? homeTabFromLegacy(widget.initialTab);
  bool _isLoggingOut = false;
  bool _awaitingLogoutChoice = false;
  bool _isDeletingAccount = false;

  UserApiClient? _fallbackUserApi;
  AuthSession get session =>
      widget.userApi?.session ?? _fallbackUserApi?.session ?? widget.session;
  late final GoogleAuthService _authService =
      widget.googleAuthService ?? GoogleAuthService();
  UserApiClient get _effectiveUserApi =>
      widget.userApi ??
      (_fallbackUserApi ??= UserApiClient(
        auth: _authService.apiClient,
        session: session,
        onSessionChanged: _authService.updateSession,
        refreshSession: _authService.refreshSession,
        coordinator: _authService,
      ));

  Future<void> _loadProfile() async {
    try {
      final profile = await _effectiveUserApi.me();
      if (!mounted ||
          _isLoggingOut ||
          _isDeletingAccount ||
          profile['id'] != session.user.id) {
        return;
      }
      setState(() => _editedProfile = profile);
    } catch (_) {
      /* Keep an unknown profile rather than fabricated data. */
    }
  }

  void _openRetainedFriends() {
    if (!_realSession) {
      _openAccounts(tab: 3);
      return;
    }
    setState(() => _currentTab = HomeTab.friends);
  }

  Future<void> _shareProfile() async {
    if (!_realSession) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hãy đăng nhập tài khoản thật để chia sẻ hồ sơ.'),
        ),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 520),
      builder: (sheetContext) => SizedBox(
        width: double.infinity,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: ProfileShareCard(
              api: _effectiveUserApi,
              profile: _profile,
              showCard: false,
              onSearch: () {
                Navigator.pop(sheetContext);
                _openRetainedFriends();
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _ownAvatar(double size) => UserAvatar(
    avatarUrl: _realSession ? (_profile?['avatarUrl'] as String?) : null,
    displayName: _displayName,
    size: size,
  );

  void _viewOwnAvatar() {
    FullScreenImageViewer.open(
      context,
      imageUrl: _realSession ? (_profile?['avatarUrl'] as String?) : null,
      title: 'Ảnh đại diện',
      subtitle: _displayName,
      emptyMessage: 'Bạn chưa cập nhật ảnh đại diện.',
    );
  }

  void _viewOwnCover() {
    FullScreenImageViewer.open(
      context,
      imageUrl: _realSession ? (_profile?['coverUrl'] as String?) : null,
      title: 'Ảnh bìa',
      subtitle: _displayName,
      emptyMessage: 'Bạn chưa cập nhật ảnh bìa.',
    );
  }

  Future<void> _editAvatar() async {
    if (!_realSession) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hãy đăng nhập tài khoản thật để đổi ảnh đại diện.'),
        ),
      );
      return;
    }
    if (_profile == null) await _loadProfile();
    if (!mounted || _profile == null || !_effectiveUserApi.isCurrent) return;
    final updated = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) =>
            AvatarUrlScreen(api: _effectiveUserApi, profile: _profile!),
      ),
    );
    if (!mounted || updated == null || !_effectiveUserApi.isCurrent) return;
    await _applyProfile(updated);
  }

  Future<void> _applyProfile(Map<String, dynamic> updated) async {
    if (!_effectiveUserApi.isCurrent || !mounted) return;
    setState(() => _editedProfile = updated);
    ProfileLinkScope.maybeOf(
      context,
    )?.attach(_effectiveUserApi, _authService, updated);
    await _authService.vault.profile(
      session.user.id,
      updated,
      isCurrent: () => _effectiveUserApi.isCurrent,
    );
  }

  Future<void> _debugReloadProfile() async {
    if (!developerToolsEnabled ||
        !_realSession ||
        !_effectiveUserApi.isCurrent) {
      throw StateError('Unavailable');
    }
    final profile = await _effectiveUserApi.me();
    if (profile['id'] != session.user.id ||
        !_effectiveUserApi.isCurrent ||
        !mounted) {
      throw StateError('Session changed');
    }
    await _applyProfile(profile);
  }

  Future<void> _debugReloadCounts() async {
    if (!developerToolsEnabled ||
        !_realSession ||
        !_effectiveUserApi.isCurrent) {
      throw StateError('Unavailable');
    }
    final responses = await Future.wait([
      _notifications.counts(),
      _effectiveUserApi.request('GET', 'me/social-summary'),
    ]);
    final unseen = responses[0]['unseenCount'],
        friends = responses[1]['friendCount'];
    if (unseen is! int ||
        friends is! int ||
        unseen < 0 ||
        friends < 0 ||
        !mounted ||
        !_effectiveUserApi.isCurrent) {
      throw StateError('Invalid summary');
    }
    _countsVersion++;
    _socialVersion++;
    setState(() {
      _unseenCount = unseen;
      _friendCount = friends;
      _friendCountError = false;
    });
  }

  Future<void> _logout() => _leaveAccount();

  Future<void> _editProfile() async {
    if (!_realSession) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Hãy đăng nhập tài khoản thật để chỉnh sửa hồ sơ.'),
        ),
      );
      return;
    }
    final updated = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(api: _effectiveUserApi),
      ),
    );
    if (!mounted ||
        !_effectiveUserApi.isCurrent ||
        _isLoggingOut ||
        _isDeletingAccount) {
      return;
    }
    if (updated != null) {
      await _applyProfile(updated);
    } else {
      // Media has its own commit; backing out of unsaved name edits still refreshes it.
      await _loadProfile();
    }
  }

  Future<void> _openSettings() async {
    if (!_realSession) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Hãy đăng nhập tài khoản thật để xem lịch sử đăng nhập.',
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsPrivacyScreen(
          account: _effectiveUserApi,
          onCurrentSessionRevoked: _handleCurrentSessionRevoked,
        ),
      ),
    );
    await _refreshSocialSummary();
  }

  void _stopSessionWork() {
    _isLoggingOut = true;
    _stopRealtime();
    _notificationTimer?.cancel();
    _countsVersion++;
    _socialVersion++;
    _memoriesRevision++;
    _memoriesLoaded = false;
    _memoriesCursor = null;
    _memoriesLoadingMore = false;
    _memoriesMoreError = null;
    _memories.clear();
    _memoryImages.clear();
    _push?.dispose();
  }

  Future<void> _handleCurrentSessionRevoked() =>
      _authService.clearRevokedSession(_effectiveUserApi.session);

  Future<void> _prepareSessionReplacement() async {
    _stopSessionWork();
    await _push?.settleRegistration();
  }

  Future<void> _switchAccount() => _leaveAccount();

  Future<void> _leaveAccount() async {
    if (_isLoggingOut || _isDeletingAccount) return;
    setState(() {
      _isLoggingOut = true;
      _awaitingLogoutChoice = true;
    });
    try {
      final retain = await chooseLogoutRetention(
        context,
        _authService,
        _notificationUserApi.session,
        displayName: _displayName,
        avatarUrl: _profile?['avatarUrl'] as String?,
      );
      if (retain == null || !mounted) return;
      setState(() => _awaitingLogoutChoice = false);
      await _push?.unregister(strict: retain);
      if (retain) {
        await _authService.leaveRetainingSession(_notificationUserApi.session);
      } else {
        await _authService.signOut(session: _notificationUserApi.session);
      }
      _stopRealtime();
      _effectiveUserApi.invalidate();
      _socialVersion++;
      _countsVersion++;
      _notificationTimer?.cancel();
      _push?.dispose();
      if (!mounted) return;
      ProfileLinkScope.maybeOf(context)?.clear();
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) =>
              AuthScreen(googleAuthService: _authService, autoRestore: false),
        ),
        (_) => false,
      );
    } catch (_) {
      await _push?.sync();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text(AppStrings.logoutFailed)));
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoggingOut = false;
          _awaitingLogoutChoice = false;
        });
      }
    }
  }

  Future<void> _confirmDeleteAccount() async {
    if (_isDeletingAccount || _isLoggingOut) return;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) {
        final t = sheetContext.lc;
        Widget point(IconData icon, String text) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Icon(icon, size: 18, color: t.danger),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text, style: LcType.label.copyWith(color: t.text)),
              ),
            ],
          ),
        );
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: LcBadgedAvatar(
                    avatar: _ownAvatar(64),
                    icon: PhosphorIconsFill.trash,
                    danger: true,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Xóa tài khoản vĩnh viễn?',
                  textAlign: TextAlign.center,
                  style: LcType.contentTitle.copyWith(color: t.text),
                ),
                Text(
                  _displayHandle,
                  textAlign: TextAlign.center,
                  style: LcType.label.copyWith(color: t.text2),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: t.dangerSoft,
                    borderRadius: BorderRadius.circular(LcTokens.rControl),
                  ),
                  child: Column(
                    children: [
                      point(
                        PhosphorIconsRegular.prohibit,
                        'Tài khoản bị vô hiệu hóa vĩnh viễn',
                      ),
                      point(
                        PhosphorIconsRegular.signIn,
                        'Bạn không thể đăng nhập lại',
                      ),
                      point(
                        PhosphorIconsRegular.arrowCounterClockwise,
                        'Không thể hoàn tác sau khi xác nhận',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                LcButton(
                  key: const Key('confirm_delete_account_button'),
                  label: 'Xóa vĩnh viễn',
                  kind: LcButtonKind.danger,
                  onPressed: () => Navigator.of(sheetContext).pop(true),
                ),
                const SizedBox(height: 10),
                LcButton(
                  key: const Key('cancel_delete_account_button'),
                  label: 'Giữ lại tài khoản',
                  kind: LcButtonKind.neutral,
                  onPressed: () => Navigator.of(sheetContext).pop(false),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (confirmed != true) return;
    if (!mounted || _isDeletingAccount || _isLoggingOut) return;

    setState(() => _isDeletingAccount = true);
    try {
      await _push?.unregister();
      await _notificationUserApi.deleteAccount();
      _push?.dispose();
      await _authService.clearSession();
      _stopRealtime();
      _effectiveUserApi.invalidate();
      _notificationTimer?.cancel();
      _countsVersion++;
      _socialVersion++;
      if (mounted) ProfileLinkScope.maybeOf(context)?.clear();

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) =>
              AuthScreen(googleAuthService: _authService, autoRestore: false),
        ),
        (_) => false,
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(AppStrings.deleteAccountSuccess)),
      );
    } catch (e) {
      await _push?.sync();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e is AuthApiException
                ? userError(e)
                : AppStrings.deleteAccountFailed,
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isDeletingAccount = false);
    }
  }

  String get _displayName {
    if (_profile != null) {
      final name = _profile!['displayName'] as String?;
      return name != null && name.trim().isNotEmpty
          ? name
          : (_profile!['username'] as String? ?? 'Người dùng');
    }
    if (_realSession) return 'Người dùng';
    final email = session.user.email;
    if (email != null && email.isNotEmpty) {
      final namePart = email.split('@').first;
      if (namePart.isNotEmpty) {
        return namePart[0].toUpperCase() + namePart.substring(1);
      }
    }
    return _realSession ? 'Người dùng' : 'Minh Anh';
  }

  String get _displayHandle {
    if (_realSession) {
      final username = _profile?['username'];
      return username is String && username.isNotEmpty
          ? '@$username'
          : 'Chưa có username';
    }
    final email = session.user.email;
    if (email != null && email.isNotEmpty) {
      return '@${email.split('@').first}';
    }
    return '@minhanh';
  }

  Widget _buildSafeAssetImage(
    String assetPath, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.cover,
    Widget? fallback,
  }) {
    return Image.asset(
      assetPath,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (context, error, stackTrace) {
        return fallback ??
            Container(
              width: width,
              height: height,
              color: context.lc.accentSoft,
              child: Icon(
                Icons.image_outlined,
                color: context.lc.accent,
                size: 20,
              ),
            );
      },
    );
  }

  @override
  Widget build(BuildContext context) => SessionBoundary(
    auth: _authService,
    api: _effectiveUserApi,
    onEnding: _stopSessionWork,
    child: Builder(builder: _buildContent),
  );

  Widget _buildContent(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: context.lc.bg,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: SafeArea(
          child: Column(
            children: [
              if (!_realSession && MediaQuery.viewInsetsOf(context).bottom == 0)
                _buildDemoBanner(),
              Expanded(
                child: IndexedStack(
                  index: _currentTab.index,
                  children: [
                    _buildHomeTab(),
                    _buildMemoriesTab(),
                    _buildProfileTab(),
                    if (_realSession)
                      FriendsScreen(
                        api: _effectiveUserApi,
                        initialTab: 3,
                        embedded: true,
                        active: _currentTab == HomeTab.friends,
                        header: _buildFriendStories(),
                      )
                    else
                      SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _buildFriendStories(),
                            _buildDemoFriends(),
                          ],
                        ),
                      ),
                    if (developerToolsEnabled)
                      DebugScreen(
                        api: _effectiveUserApi,
                        push: _push,
                        reloadProfile: _debugReloadProfile,
                        reloadCounts: _debugReloadCounts,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: HomeNavigation(
        selected: _currentTab,
        onSelected: _selectTab,
      ),
    );
  }

  // ==========================================
  // TAB 0: TRANG CHỦ (HOME PAGE)
  // ==========================================
  Widget _buildDemoFriends() {
    final t = context.lc;
    const friends = [
      ('Nam', 'assets/images/story_nam_clean.png'),
      ('Thảo Vy', null),
      ('Linh', 'assets/images/story_linh_clean.png'),
      ('Bân', null),
    ];
    return LcListCard(
      children: [
        for (final (name, asset) in friends)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  height: 44,
                  child: asset == null
                      ? UserAvatar(displayName: name, size: 44)
                      : ClipOval(
                          child: _buildSafeAssetImage(
                            asset,
                            fallback: UserAvatar(displayName: name, size: 44),
                          ),
                        ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    name,
                    style: LcType.bodyStrong.copyWith(color: t.text),
                  ),
                ),
                const LcStatusPill(label: 'Mẫu', tone: LcTone.neutral),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildDemoBanner() {
    final t = context.lc;
    return Container(
      key: const Key('demo_banner'),
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      decoration: BoxDecoration(
        color: t.warningSoft,
        borderRadius: BorderRadius.circular(LcTokens.rControl),
      ),
      child: Row(
        children: [
          Icon(PhosphorIconsRegular.warning, size: 18, color: t.warning),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Đang dùng thử, thay đổi sẽ không được lưu',
              style: LcType.caption.copyWith(
                color: t.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
          LcButton(
            key: const Key('demo_register'),
            label: 'Đăng ký',
            kind: LcButtonKind.ink,
            height: 34,
            expand: false,
            onPressed: () => Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(
                builder: (_) => AuthScreen(
                  googleAuthService: _authService,
                  autoRestore: false,
                ),
              ),
              (_) => false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFriendStories() => Padding(
    padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildTitleSection(),
        const SizedBox(height: 12),
        _buildStoriesRow(),
      ],
    ),
  );

  Widget _buildProtectedPhoto(FeedApi api, FeedPost post) =>
      FutureBuilder<Uint8List>(
        future: (api as ProtectedFeedImages).image(post.mediaKey),
        builder: (_, snapshot) {
          if (snapshot.hasData) {
            return Image.memory(
              snapshot.data!,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) =>
                  const Icon(Icons.broken_image_outlined),
            );
          }
          return Icon(
            snapshot.hasError
                ? Icons.broken_image_outlined
                : Icons.photo_outlined,
          );
        },
      );

  Future<void> _openPhotoGallery() async {
    final controller = GalleryController(
      SessionFeedApi(_effectiveUserApi),
      session.user.id,
    );
    if (_realSession) unawaited(controller.refresh());
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => PhotoGalleryScreen(
            controller: controller,
            imageBuilder: (post) => _buildProtectedPhoto(controller.api, post),
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Widget _buildHomeTab() => Column(
    children: [
      Expanded(
        child: NotificationListener<ScrollEndNotification>(
          onNotification: (event) {
            if (event.depth == 0 && _feedCheckPending && _homePage <= 1) {
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => _checkHomeFeed(),
              );
            }
            return false;
          },
          child: RefreshIndicator(
            onRefresh: _refreshHome,
            child: FeedPages(
              controller: _feed,
              pageController: _homePages,
              selectedPage: _homePage,
              reactions: _realSession ? _reactions : null,
              comments: _realSession ? _comments : null,
              onMessage: _messageAuthor,
              postHeader: _buildHomeHeader(),
              active:
                  _currentTab == HomeTab.home &&
                  _homePage > 0 &&
                  !_isLoggingOut &&
                  !_isDeletingAccount &&
                  (ModalRoute.isCurrentOf(context) ?? true),
              onPageChanged: (page) => setState(() => _homePage = page),
              onCapture: () => _homePages.animateToPage(
                0,
                duration: const Duration(milliseconds: 320),
                curve: Curves.easeOutCubic,
              ),
              onFindFriends: () => _selectTab(HomeTab.friends),
              leading: _buildCameraTab(),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _buildCameraTab() => CaptureMomentScreen(
    camera: widget.camera,
    ownerId: session.user.id,
    userApi: _effectiveUserApi,
    embedded: true,
    active:
        _currentTab == HomeTab.home &&
        _homePage == 0 &&
        !_isLoggingOut &&
        !_isDeletingAccount,
    onHistory: _openHistory,
    onPublished: (_) {
      unawaited(_feed.refresh());
      unawaited(_loadMemories());
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã đăng khoảnh khắc của bạn.')),
      );
    },
    header: _buildHomeHeader(),
  );

  Future<void> _chooseHomeAuthor() async {
    setState(() => _authorMenuOpen = true);
    final choice = await showAuthorPicker(
      context,
      api: _effectiveUserApi,
      selfName: _displayName,
      selfAvatar: _profile?['avatarUrl'] as String?,
      selectedId: _selectedAuthor.id,
    );
    if (!mounted) return;
    setState(() => _authorMenuOpen = false);
    if (choice == null || choice.id == _selectedAuthor.id) return;
    setState(() {
      _selectedAuthor = choice;
      _homePage = 0;
    });
    if (_homePages.hasClients) _homePages.jumpToPage(0);
    await _feed.refresh();
  }

  Widget _buildHomeHeader() {
    final t = context.lc;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          LcCircleButton(
            key: const ValueKey('open-photo-gallery'),
            tooltip: 'Thư viện ảnh',
            icon: PhosphorIconsRegular.squaresFour,
            onPressed: _openPhotoGallery,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Material(
              color: t.surface2,
              shape: const StadiumBorder(),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: _realSession ? _chooseHomeAuthor : null,
                child: SizedBox(
                  height: 44,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (_selectedAuthor.id == null)
                          Icon(
                            PhosphorIconsFill.usersThree,
                            size: 20,
                            color: t.text,
                          )
                        else
                          UserAvatar(
                            avatarUrl: _selectedAuthor.avatarUrl,
                            displayName: _selectedAuthor.name,
                            size: 26,
                          ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            _selectedAuthor.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: LcType.bodyStrong.copyWith(
                              color: t.text,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          _authorMenuOpen
                              ? PhosphorIconsBold.caretUp
                              : PhosphorIconsBold.caretDown,
                          size: 14,
                          color: t.text2,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          LcCircleButton(
            key: const Key('home_chat'),
            tooltip: 'Tin nhắn',
            icon: PhosphorIconsRegular.chatCircle,
            badge: _unreadChats,
            onPressed: _realSession ? _openChat : null,
          ),
          const SizedBox(width: 8),
          LcCircleButton(
            tooltip: 'Thông báo',
            icon: PhosphorIconsRegular.bell,
            badge: _unseenCount,
            onPressed: _realSession ? _openNotifications : null,
          ),
        ],
      ),
    );
  }

  Future<void> _openHistory() async {
    if (!_homePages.hasClients) return;
    await _homePages.animateToPage(
      1,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeOut,
    );
  }

  bool _openingCamera = false;
  Future<void> _openCamera() async {
    if (_openingCamera || _isLoggingOut || _isDeletingAccount) return;
    if (!_realSession || !session.authenticated || session.user.id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hãy đăng nhập để gửi ảnh.')),
      );
      return;
    }
    _openingCamera = true;
    try {
      final result = await Navigator.of(context).push<PublishedPhoto>(
        MaterialPageRoute(
          builder: (_) => CaptureMomentScreen(
            ownerId: session.user.id,
            userApi: _effectiveUserApi,
          ),
        ),
      );
      if (mounted && result != null) {
        await Future.wait([_feed.refresh(), _loadMemories()]);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã đăng khoảnh khắc của bạn.')),
        );
      }
    } finally {
      _openingCamera = false;
    }
  }

  Widget _buildTitleSection() {
    final t = context.lc;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Bạn bè', style: LcType.tabTitle.copyWith(color: t.text)),
              Text(
                AppStrings.homeSubtitle,
                style: LcType.caption.copyWith(color: t.text2),
              ),
            ],
          ),
        ),
        LcCircleButton(
          tooltip: 'Thêm bạn',
          icon: PhosphorIconsRegular.userPlus,
          onPressed: _realSession ? () => _openAccounts() : null,
        ),
        const SizedBox(width: 8),
        LcCircleButton(
          tooltip: 'Quyền riêng tư kết bạn',
          icon: PhosphorIconsRegular.slidersHorizontal,
          onPressed: _realSession
              ? () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) =>
                        DiscoveryPrivacyScreen(api: _effectiveUserApi),
                  ),
                )
              : null,
        ),
      ],
    );
  }

  Widget _buildStoriesRow() {
    final t = context.lc;
    const stories = [
      ('Nam', 'assets/images/story_nam_clean.png'),
      ('Thảo Vy', 'assets/images/story_thaovy_clean.png'),
      ('Linh', 'assets/images/story_linh_clean.png'),
      ('Bân', 'assets/images/story_ban_clean.png'),
    ];
    Widget card({required Widget child, VoidCallback? onTap, Color? color}) =>
        Padding(
          padding: const EdgeInsets.only(right: 10),
          child: SizedBox(
            width: 104,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(LcTokens.rCard),
              child: Material(
                color: color ?? t.surface2,
                child: InkWell(onTap: onTap, child: child),
              ),
            ),
          ),
        );
    return SizedBox(
      height: 140,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          card(
            color: t.accentSoft,
            onTap: _openCamera,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(PhosphorIconsBold.plus, color: t.accent, size: 28),
                    const SizedBox(height: 6),
                    Text(
                      'Thêm ảnh',
                      style: LcType.label.copyWith(
                        color: t.accent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          for (final (name, asset) in stories)
            card(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _buildSafeAssetImage(
                    asset,
                    fallback: Center(
                      child: Text(
                        name[0],
                        style: LcType.contentTitle.copyWith(color: t.accent),
                      ),
                    ),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment(0, .2),
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Colors.black54],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    bottom: 8,
                    right: 8,
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: LcType.label.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _selectTab(HomeTab tab) {
    setState(() => _currentTab = tab);
    if (tab == HomeTab.home) _checkHomeFeed();
    if (tab == HomeTab.memories && _realSession) {
      unawaited(_calendar.refresh());
    }
    if (tab == HomeTab.profile) unawaited(_refreshSocialSummary());
    if ((tab == HomeTab.profile || tab == HomeTab.memories) &&
        _realSession &&
        !_memoriesLoaded) {
      unawaited(_loadMemories());
    }
  }

  Future<void> _openMemoriesCalendar() async {
    if (_realSession) unawaited(_calendar.refresh());
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => Scaffold(
          appBar: const LcTopBar(title: 'Lịch kỷ niệm'),
          body: MemoriesCalendar(
            controller: _calendar,
            enabled: _realSession,
            onCapture: () {
              Navigator.of(routeContext).pop();
              _openCamera();
            },
            imageBuilder: (post) => _buildProtectedPhoto(_calendar.api, post),
          ),
        ),
      ),
    );
  }

  Widget _memoryImage(String id) => FutureBuilder<Uint8List>(
    future: _getMemoryImage(id),
    builder: (context, snap) {
      final t = context.lc;
      if (snap.hasData) return Image.memory(snap.data!, fit: BoxFit.cover);
      if (snap.hasError) {
        return ColoredBox(
          color: t.surface2,
          child: Center(
            child: IconButton(
              tooltip: 'Tải lại ảnh',
              icon: Icon(PhosphorIconsRegular.arrowClockwise, color: t.accent),
              onPressed: () => _retryMemoryImage(id),
            ),
          ),
        );
      }
      return ColoredBox(
        color: t.surface2,
        child: Center(
          child: SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: t.accent),
          ),
        ),
      );
    },
  );

  String _memoryTime(dynamic raw) {
    final dt = raw is DateTime
        ? raw.toLocal()
        : raw is String
        ? DateTime.tryParse(raw)?.toLocal()
        : null;
    if (dt == null) return '';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  /// Photo card with a bottom gradient, caption and time · place line.
  Widget _memoryCard({
    required Widget image,
    required String caption,
    required String meta,
    required VoidCallback? onTap,
    bool wide = false,
  }) => ClipRRect(
    borderRadius: BorderRadius.circular(LcTokens.rCard),
    child: Material(
      color: context.lc.surface2,
      child: InkWell(
        onTap: onTap,
        child: Stack(
          fit: StackFit.expand,
          children: [
            image,
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(0, .1),
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Colors.black54],
                ),
              ),
            ),
            Positioned(
              left: 14,
              right: 14,
              bottom: 12,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (caption.isNotEmpty)
                    Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: (wide ? LcType.bodyStrong : LcType.label).copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  if (wide && meta.isNotEmpty)
                    Text(
                      meta,
                      style: LcType.caption.copyWith(color: Colors.white70),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _memorySection(
    String label,
    List<({Widget image, String caption, String meta, VoidCallback? onTap})>
    items,
  ) {
    final t = context.lc;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(2, 20, 2, 10),
          child: Text(
            label,
            style: LcType.barTitle.copyWith(
              color: t.text,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        AspectRatio(
          aspectRatio: 1.9,
          child: _memoryCard(
            image: items.first.image,
            caption: items.first.caption,
            meta: items.first.meta,
            onTap: items.first.onTap,
            wide: true,
          ),
        ),
        if (items.length > 1) ...[
          const SizedBox(height: 10),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.25,
            children: [
              for (final item in items.skip(1))
                _memoryCard(
                  image: item.image,
                  caption: item.caption,
                  meta: item.meta,
                  onTap: item.onTap,
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildMemoriesTab() {
    final t = context.lc;
    final demo = !_realSession;
    final groups =
        <
          String,
          List<
            ({Widget image, String caption, String meta, VoidCallback? onTap})
          >
        >{};
    if (demo) {
      for (final (tag, asset, desc) in const [
        ('Hôm nay', 'assets/images/p1_sunset.png', 'Hoàng hôn bên hồ'),
        ('24 tháng 10', 'assets/images/p2_cat.png', 'Mèo cưng phơi nắng'),
        ('24 tháng 10', 'assets/images/p3_coffee.png', 'Cà phê sớm'),
      ]) {
        groups.putIfAbsent(tag, () => []).add((
          image: _buildSafeAssetImage(asset),
          caption: desc,
          meta: '',
          onTap: null,
        ));
      }
    } else {
      for (final m in _memories) {
        final raw = m['capturedAt'] ?? m['createdAt'];
        final place = (m['place'] as String?)?.trim() ?? '';
        final time = _memoryTime(raw);
        groups.putIfAbsent(_formatMemoryDate(raw), () => []).add((
          image: _memoryImage(m['id']?.toString() ?? ''),
          caption: (m['caption'] as String?)?.trim() ?? '',
          meta: [time, if (place.isNotEmpty) place].join(' · '),
          onTap: () => _showMemoryDetailDialog(m),
        ));
      }
    }
    final count = demo ? 3 : _memories.length;
    final Widget body;
    if (!demo && _memoriesLoading && _memories.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 64),
        child: Center(child: CircularProgressIndicator(color: t.accent)),
      );
    } else if (!demo && _memoriesError != null && _memories.isEmpty) {
      body = LcEmptyState(
        icon: PhosphorIconsRegular.wifiSlash,
        title: 'Chưa tải được kỷ niệm',
        message: _memoriesError!,
        actions: [
          LcButton(label: 'Thử lại', expand: false, onPressed: _loadMemories),
        ],
      );
    } else if (groups.isEmpty) {
      body = Padding(
        padding: const EdgeInsets.only(top: 48),
        child: LcEmptyState(
          framed: true,
          icon: PhosphorIconsRegular.image,
          title: 'Chưa có kỷ niệm nào',
          message: 'Hãy ghi lại và lưu giữ khoảnh khắc đầu tiên của bạn.',
          actions: [
            LcButton(
              label: 'Chụp khoảnh khắc',
              icon: PhosphorIconsRegular.camera,
              expand: false,
              onPressed: _openCamera,
            ),
          ],
        ),
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in groups.entries) _memorySection(e.key, e.value),
        ],
      );
    }
    final content = SingleChildScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.memoryGallery,
                      style: LcType.tabTitle.copyWith(color: t.text),
                    ),
                    Text(
                      demo
                          ? 'Bản xem trước'
                          : count == 0
                          ? 'Chưa có kỷ niệm'
                          : '$count kỷ niệm gần đây',
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                  ],
                ),
              ),
              LcCircleButton(
                key: const Key('memories_calendar'),
                tooltip: 'Lịch kỷ niệm',
                icon: PhosphorIconsRegular.calendarBlank,
                onPressed: demo ? null : _openMemoriesCalendar,
              ),
              const SizedBox(width: 8),
              LcCircleButton(
                tooltip: 'Tìm khoảnh khắc',
                icon: PhosphorIconsRegular.magnifyingGlass,
                onPressed: demo ? null : _openMomentsSearch,
              ),
            ],
          ),
          body,
          if (!demo && _memoriesMoreError != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                _memoriesMoreError!,
                textAlign: TextAlign.center,
                style: LcType.caption.copyWith(color: t.danger),
              ),
            ),
          if (!demo && _memoriesCursor != null)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Center(
                child: LcButton(
                  key: const Key('memories_load_more'),
                  label: _memoriesLoadingMore
                      ? 'Đang tải thêm...'
                      : 'Xem thêm kỷ niệm',
                  kind: LcButtonKind.tonal,
                  expand: false,
                  onPressed: _memoriesLoading || _memoriesLoadingMore
                      ? null
                      : () => _loadMemories(more: true),
                ),
              ),
            ),
        ],
      ),
    );
    return ColoredBox(
      color: t.bg,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: demo
              ? content
              : RefreshIndicator(
                  color: t.accent,
                  onRefresh: _loadMemories,
                  child: content,
                ),
        ),
      ),
    );
  }

  void _showMemoryDetailDialog(Map<String, dynamic> m) {
    final id = m['id']?.toString() ?? '';
    final raw = m['capturedAt'] ?? m['createdAt'];
    final dateTag = _formatMemoryDate(raw);
    final time = _memoryTime(raw);
    final caption = (m['caption'] as String?)?.trim();
    final place = (m['place'] as String?)?.trim();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (ctx) {
        final t = ctx.lc;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(LcTokens.rCard),
                child: AspectRatio(aspectRatio: .95, child: _memoryImage(id)),
              ),
              const SizedBox(height: 14),
              if (caption != null && caption.isNotEmpty)
                Text(
                  caption,
                  style: LcType.contentTitle.copyWith(color: t.text),
                ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(PhosphorIconsRegular.clock, size: 16, color: t.text2),
                  const SizedBox(width: 6),
                  Text(
                    time.isEmpty ? dateTag : '$dateTag, $time',
                    style: LcType.caption.copyWith(color: t.text2),
                  ),
                  if (place != null && place.isNotEmpty) ...[
                    const SizedBox(width: 14),
                    Icon(PhosphorIconsRegular.mapPin, size: 16, color: t.text2),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LcType.caption.copyWith(color: t.text2),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Builder(
                      builder: (buttonContext) => LcButton(
                        label: 'Chia sẻ',
                        icon: PhosphorIconsRegular.shareNetwork,
                        onPressed: () =>
                            _shareMemory(buttonContext, id, caption),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: LcButton(
                      label: 'Mở khoảnh khắc',
                      kind: LcButtonKind.neutral,
                      onPressed: () {
                        Navigator.pop(ctx);
                        _openMomentsSearch();
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _shareMemory(
    BuildContext buttonContext,
    String id,
    String? caption,
  ) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bytes = await _getMemoryImage(id);
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'image/png', name: 'loccoc.png'),
          ],
          text: caption?.isNotEmpty == true ? caption : null,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Chưa thể chia sẻ ảnh này. Hãy thử lại.')),
      );
    }
  }

  // ==========================================
  // TAB 2: HỒ SƠ CÁ NHÂN (PROFILE PAGE)
  // ==========================================
  Widget _profileStat(String value, String label) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(value, style: LcType.contentTitle.copyWith(color: context.lc.text)),
      Text(label, style: LcType.caption.copyWith(color: context.lc.text2)),
    ],
  );

  Widget _profileMemoryThumb(Widget image) => Expanded(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: AspectRatio(
        aspectRatio: .8,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Material(
            color: context.lc.surface2,
            child: InkWell(
              onTap: () => _selectTab(HomeTab.memories),
              child: Ink(child: SizedBox.expand(child: image)),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _buildProfileTab() {
    final t = context.lc;
    final busy = _isLoggingOut || _isDeletingAccount;
    final memoriesCount = _memoriesCursor == null
        ? '${_memories.length}'
        : '${_memories.length}+';
    return ColoredBox(
      color: t.bg,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: RefreshIndicator(
            color: t.accent,
            onRefresh: () async {
              await Future.wait([
                _refreshSocialSummary(),
                if (_realSession) _loadMemories(),
              ]);
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Cá nhân',
                          style: LcType.tabTitle.copyWith(color: t.text),
                        ),
                      ),
                      Semantics(
                        label: 'Tìm tài khoản',
                        child: LcCircleButton(
                          key: const Key('home_account_search'),
                          tooltip: 'Tìm bạn bằng tên hoặc @username',
                          icon: PhosphorIconsRegular.magnifyingGlass,
                          onPressed: () => _openAccounts(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      LcCircleButton(
                        tooltip: 'Thông báo',
                        icon: PhosphorIconsRegular.bell,
                        badge: _unseenCount,
                        onPressed: _realSession ? _openNotifications : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Cover with the avatar overlapping its bottom edge.
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(bottom: 56),
                        child: GestureDetector(
                          key: const Key('view_own_cover'),
                          onTap: _viewOwnCover,
                          child: UserCover(
                            coverUrl: _realSession
                                ? (_profile?['coverUrl'] as String?)
                                : null,
                            onTap: _viewOwnCover,
                          ),
                        ),
                      ),
                      Positioned(
                        right: 12,
                        top: 12,
                        child: LcCircleButton(
                          key: const Key('edit_cover_photo'),
                          tooltip: 'Chỉnh sửa ảnh bìa',
                          icon: PhosphorIconsRegular.camera,
                          size: 38,
                          background: Colors.black.withValues(alpha: .4),
                          foreground: Colors.white,
                          onPressed: _editProfile,
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Center(
                          child: SizedBox(
                            width: 112,
                            height: 112,
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                GestureDetector(
                                  key: const Key('view_own_avatar'),
                                  onTap: _viewOwnAvatar,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(color: t.bg, width: 4),
                                    ),
                                    child: ClipOval(child: _ownAvatar(104)),
                                  ),
                                ),
                                Positioned(
                                  right: -2,
                                  bottom: 4,
                                  child: LcCircleButton(
                                    key: const Key('edit_avatar_url'),
                                    tooltip: 'Đổi ảnh đại diện',
                                    icon: PhosphorIconsFill.camera,
                                    size: 36,
                                    background: t.accent,
                                    foreground: t.onAccent,
                                    onPressed: _editAvatar,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _displayName,
                    textAlign: TextAlign.center,
                    style: LcType.contentTitle.copyWith(
                      color: t.text,
                      fontSize: 22,
                    ),
                  ),
                  Text(
                    _displayHandle,
                    textAlign: TextAlign.center,
                    style: LcType.label.copyWith(color: t.text2),
                  ),
                  if (!_realSession)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        'Bản xem trước · Thống kê mẫu',
                        textAlign: TextAlign.center,
                        style: LcType.caption.copyWith(color: t.text3),
                      ),
                    ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          key: const Key('profile_friend_count'),
                          borderRadius: BorderRadius.circular(16),
                          onTap: _openRetainedFriends,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: _profileStat(
                              _realSession
                                  ? (_friendCount?.toString() ?? '—')
                                  : '8',
                              'Bạn bè',
                            ),
                          ),
                        ),
                      ),
                      Container(width: 1, height: 32, color: t.line),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _selectTab(HomeTab.memories),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: _profileStat(
                              _realSession ? memoriesCount : '128',
                              AppStrings.momentsCountLabel,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_friendCountError)
                    Center(
                      child: TextButton.icon(
                        onPressed: _refreshSocialSummary,
                        icon: const Icon(
                          PhosphorIconsRegular.arrowClockwise,
                          size: 18,
                        ),
                        label: const Text('Thử tải lại số bạn bè'),
                      ),
                    ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: LcButton(
                          label: AppStrings.editProfile,
                          icon: PhosphorIconsRegular.pencilSimple,
                          kind: LcButtonKind.tonal,
                          height: 48,
                          onPressed: _editProfile,
                        ),
                      ),
                      const SizedBox(width: 10),
                      LcCircleButton(
                        key: const Key('profile_share'),
                        tooltip: 'Chia sẻ hồ sơ',
                        icon: PhosphorIconsRegular.shareNetwork,
                        size: 48,
                        onPressed: _shareProfile,
                      ),
                    ],
                  ),
                  if (_realSession) ...[
                    const SizedBox(height: 14),
                    Material(
                      color: t.text,
                      borderRadius: BorderRadius.circular(LcTokens.rCard),
                      child: InkWell(
                        key: const Key('profile_upgrade_subscription'),
                        borderRadius: BorderRadius.circular(LcTokens.rCard),
                        onTap: busy
                            ? null
                            : () => Navigator.of(context).push<void>(
                                MaterialPageRoute(
                                  builder: (_) => SubscriptionScreen(
                                    account: _effectiveUserApi,
                                    onSessionExpired:
                                        _handleCurrentSessionRevoked,
                                  ),
                                ),
                              ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF2B233),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: const Icon(
                                  PhosphorIconsFill.crown,
                                  color: Color(0xFF3A2500),
                                  size: 22,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Nâng cấp tài khoản',
                                      style: LcType.bodyStrong.copyWith(
                                        color: t.bg,
                                      ),
                                    ),
                                    Text(
                                      'Thêm dung lượng, AI và nhiều bạn bè hơn',
                                      style: LcType.caption.copyWith(
                                        color: t.bg.withValues(alpha: .7),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                PhosphorIconsBold.caretRight,
                                color: t.bg,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          AppStrings.memoryGallery,
                          style: LcType.barTitle.copyWith(
                            color: t.text,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: _realSession ? _openMemoriesCalendar : null,
                        style: TextButton.styleFrom(
                          foregroundColor: t.accent,
                          textStyle: LcType.label,
                        ),
                        child: const Text(AppStrings.seeAll),
                      ),
                    ],
                  ),
                  if (_realSession && _memories.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Text(
                        'Chưa có kỷ niệm nào.',
                        style: LcType.caption.copyWith(color: t.text2),
                      ),
                    )
                  else
                    Padding(
                      padding: EdgeInsets.zero,
                      child: Row(
                        children: [
                          if (_realSession)
                            for (final m in _memories.take(3))
                              _profileMemoryThumb(
                                _memoryImage(m['id']?.toString() ?? ''),
                              )
                          else
                            for (final asset in const [
                              'assets/images/p1_sunset.png',
                              'assets/images/p2_cat.png',
                              'assets/images/p3_coffee.png',
                            ])
                              _profileMemoryThumb(_buildSafeAssetImage(asset)),
                          for (
                            var i = _realSession ? _memories.length : 3;
                            i < 3;
                            i++
                          )
                            const Expanded(child: SizedBox()),
                        ],
                      ),
                    ),
                  const SizedBox(height: 18),
                  LcListCard(
                    children: [
                      LcListRow(
                        icon: PhosphorIconsRegular.users,
                        title: 'Bạn bè của bạn',
                        subtitle: _friendCount == null
                            ? null
                            : '$_friendCount người',
                        onTap: _openRetainedFriends,
                      ),
                      LcListRow(
                        key: const Key('profile_settings'),
                        icon: PhosphorIconsRegular.shieldCheck,
                        title: AppStrings.settingsPrivacy,
                        subtitle: 'Thông báo, chế độ tối, quyền riêng tư',
                        onTap: _openSettings,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  LcListCard(
                    children: [
                      LcListRow(
                        icon: PhosphorIconsRegular.arrowsLeftRight,
                        title: 'Chuyển tài khoản',
                        onTap: busy ? null : _switchAccount,
                      ),
                      LcListRow(
                        key: const Key('profile_logout'),
                        icon: PhosphorIconsRegular.signOut,
                        title: AppStrings.logout,
                        onTap: busy ? null : _logout,
                        trailing: _isLoggingOut && !_awaitingLogoutChoice
                            ? SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: t.accent,
                                ),
                              )
                            : null,
                      ),
                      LcListRow(
                        key: const Key('delete_account_button'),
                        icon: PhosphorIconsRegular.trash,
                        title: _isDeletingAccount
                            ? AppStrings.deletingAccount
                            : AppStrings.deleteAccount,
                        danger: true,
                        onTap: busy ? null : _confirmDeleteAccount,
                        trailing: _isDeletingAccount
                            ? SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: t.danger,
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
