// Debug-only Android benchmark. See the B2 report for the private fixture
// format. No passwords or tokens belong in dart-defines, source or logs.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_app/features/auth/data/services/auth_api_client.dart';
import 'package:mobile_app/features/auth/domain/models/auth_session.dart';
import 'package:mobile_app/features/users/data/user_api_client.dart';
import 'package:mobile_app/features/users/presentation/friends_screen.dart';

void main() async {
  if (!kDebugMode || !Platform.isAndroid) {
    throw UnsupportedError('Debug Android only');
  }
  WidgetsFlutterBinding.ensureInitialized();
  final file = File('${Directory.systemTemp.path}/b2-probe.json');
  final values = jsonDecode(await file.readAsString()) as List;
  await file.delete();
  final users = values.map((row) => AuthSession.fromJson(row)).toList();
  if (users.length != 2 || users.first.user.id == users.last.user.id) {
    throw StateError('Expected two independent demo sessions');
  }
  runApp(MaterialApp(home: Probe(users)));
}

class Probe extends StatefulWidget {
  final List<AuthSession> users;
  const Probe(this.users, {super.key});
  @override
  State<Probe> createState() => _ProbeState();
}

class ProbeClient extends UserApiClient {
  ProbeClient({required super.auth, required super.session});
  String? first;
  int? apiMs;
  int attempts = 0;
  @override
  Future<Map<String, dynamic>> list(
    String path, {
    String? username,
    String? q,
    String? cursor,
    int page = 1,
    String? direction,
  }) async {
    if (path != 'recommendations') throw StateError('Not a suggestion read');
    attempts++;
    final watch = Stopwatch()..start();
    final response = await super.list(
      path,
      username: username,
      q: q,
      cursor: cursor,
      page: page,
      direction: direction,
    );
    if (response['state'] == 'ready' && (response['data'] as List).isNotEmpty) {
      final item = (response['data'] as List).first;
      if (item['mutual']?['state'] != 'available') {
        throw StateError('No mutual evidence');
      }
      apiMs = watch.elapsedMilliseconds;
      first = '@${item["username"]}';
    }
    return response;
  }
}

class _ProbeState extends State<Probe> {
  final auth = AuthApiClient(baseUrl: 'http://127.0.0.1:18080');
  ProbeClient? current;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => measure());
  }

  bool displayed(String text) {
    bool found = false;
    void check(Element el) {
      final w = el.widget;
      if (w is Text && w.data == text) {
        final box = el.findRenderObject();
        if (box is RenderBox &&
            box.attached &&
            box.hasSize &&
            !box.size.isEmpty) {
          final rect = box.localToGlobal(Offset.zero) & box.size;
          found = rect.overlaps(Offset.zero & MediaQuery.sizeOf(context));
        }
      }
      if (!found) el.visitChildren(check);
    }

    (context as Element).visitChildren(check);
    return found;
  }

  Future<void> measure() async {
    try {
      for (var i = 0; i < 22; i++) {
        final api = ProbeClient(auth: auth, session: widget.users[i % 2]);
        final watch = Stopwatch()..start();
        setState(() {
          current = api;
        });
        do {
          await WidgetsBinding.instance.endOfFrame;
          if (api.first != null && displayed(api.first!)) break;
          if (watch.elapsed.inSeconds > 25) throw StateError('No visible card');
          await Future<void>.delayed(const Duration(milliseconds: 5));
        } while (true);
        debugPrint(
          'B2_PROBE ${jsonEncode({"index": i, "account": i % 2, "api_ms": api.apiMs, "first_frame_ms": watch.elapsedMilliseconds, "attempts": api.attempts})}',
        );
        await Future<void>.delayed(const Duration(milliseconds: 240));
        api.invalidate();
      }
      debugPrint('B2_PROBE_DONE');
    } catch (error) {
      debugPrint('B2_PROBE_FAILED ${error.runtimeType}');
    } finally {
      auth.close();
      if (mounted) {
        setState(() {
          current = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => current == null
      ? const SizedBox.shrink()
      : FriendsScreen(key: ObjectKey(current), api: current!, initialTab: 5);
}
