import 'dart:async';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

class PaymentRedirect {
  final Uri uri;
  final String? status;
  final int? orderCode;

  const PaymentRedirect({
    required this.uri,
    required this.status,
    required this.orderCode,
  });
}

class PaymentLinkSession extends ChangeNotifier {
  final AppLinks _appLinks;
  StreamSubscription<Uri>? _subscription;
  PaymentRedirect? _latestRedirect;
  Object? _linkError;
  String? _lastUri;
  bool _started = false;

  PaymentLinkSession({AppLinks? appLinks}) : _appLinks = appLinks ?? AppLinks();

  PaymentRedirect? get latestRedirect => _latestRedirect;
  Object? get linkError => _linkError;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    try {
      _subscription = _appLinks.uriLinkStream.listen(
        _acceptUri,
        onError: (Object error) {
          _linkError = error;
          notifyListeners();
        },
      );
      _acceptUri(await _appLinks.getInitialLink());
    } catch (error) {
      _linkError = error;
      notifyListeners();
    }
  }

  void clear() {
    _latestRedirect = null;
    _lastUri = null;
    notifyListeners();
  }

  void _acceptUri(Uri? uri) {
    if (uri == null || uri.toString() == _lastUri) return;
    final redirect = parseUri(uri);
    if (redirect == null) return;
    _lastUri = uri.toString();
    _latestRedirect = redirect;
    _linkError = null;
    notifyListeners();
  }

  static PaymentRedirect? parseUri(Uri uri) {
    if (uri.scheme != 'loccoc' || uri.host != 'payment' || uri.path != '/result') {
      return null;
    }
    return _parseRedirect(uri);
  }

  static PaymentRedirect? parseRouteName(String routeName) {
    final uri = Uri.tryParse(routeName);
    if (uri == null) return null;
    if (uri.scheme == 'loccoc' && uri.host == 'payment' && uri.path == '/result') {
      return _parseRedirect(uri);
    }
    if (!uri.hasScheme &&
        !uri.hasAuthority &&
        (uri.path == '/result' || uri.path == '/payment/result')) {
      return _parseRedirect(uri);
    }
    return null;
  }

  static PaymentRedirect? _parseRedirect(Uri uri) {
    final rawOrderCode = uri.queryParameters['orderCode'];
    final orderCode = rawOrderCode == null ? null : int.tryParse(rawOrderCode);
    if (rawOrderCode != null && (orderCode == null || orderCode <= 0)) return null;
    return PaymentRedirect(
      uri: uri,
      status: uri.queryParameters['status']?.toLowerCase(),
      orderCode: orderCode,
    );
  }

  @override
  void dispose() {
    final subscription = _subscription;
    if (subscription != null) unawaited(subscription.cancel());
    super.dispose();
  }
}

class PaymentLinkScope extends InheritedNotifier<PaymentLinkSession> {
  const PaymentLinkScope({
    super.key,
    required PaymentLinkSession session,
    required super.child,
  }) : super(notifier: session);

  static PaymentLinkSession? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PaymentLinkScope>()?.notifier;
}
