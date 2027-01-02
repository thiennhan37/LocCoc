import 'package:flutter/material.dart';
import '../../../../core/theme/lc_tokens.dart';
import '../../../../core/theme/phosphor_icons.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../../users/data/user_api_client.dart';

class AuthorChoice {
  const AuthorChoice(this.id, this.name, [this.avatarUrl]);
  final String? id;
  final String name;
  final String? avatarUrl;
}

Future<AuthorChoice?> showAuthorPicker(
  BuildContext context, {
  required UserApiClient api,
  required String selfName,
  required String? selfAvatar,
  String? selectedId,
}) => showDialog<AuthorChoice>(
  context: context,
  barrierColor: context.lc.scrim,
  builder: (_) => _AuthorPicker(
    api: api,
    selfName: selfName,
    selfAvatar: selfAvatar,
    selectedId: selectedId,
  ),
);

class _AuthorPicker extends StatefulWidget {
  const _AuthorPicker({
    required this.api,
    required this.selfName,
    required this.selfAvatar,
    this.selectedId,
  });
  final UserApiClient api;
  final String selfName;
  final String? selfAvatar;
  final String? selectedId;
  @override
  State<_AuthorPicker> createState() => _AuthorPickerState();
}

class _AuthorPickerState extends State<_AuthorPicker> {
  final _friends = <AuthorChoice>[];
  int _page = 0;
  bool _loading = false, _more = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final response = await widget.api.list('friends', page: _page + 1);
      final rows = response['data'] as List;
      final choices = rows.map((raw) {
        final row = Map<String, dynamic>.from(raw as Map);
        final peer = row['peer'] is Map
            ? Map<String, dynamic>.from(row['peer'] as Map)
            : row;
        final name = peer['displayName'] as String?;
        return AuthorChoice(
          peer['id'] as String,
          name?.trim().isNotEmpty == true
              ? name!
              : peer['username'] as String? ?? 'Bạn bè',
          peer['avatarUrl'] as String?,
        );
      }).toList();
      if (!mounted || !widget.api.isCurrent) return;
      setState(() {
        final ids = _friends.map((f) => f.id).toSet();
        _friends.addAll(
          choices.where(
            (f) => f.id != widget.api.session.user.id && ids.add(f.id),
          ),
        );
        _page++;
        _more = response['hasMore'] == true;
      });
    } catch (_) {
      if (mounted) setState(() => _error = 'Không tải được danh sách bạn bè.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _row(AuthorChoice choice, {bool all = false}) {
    final t = context.lc;
    final selected = choice.id == widget.selectedId;
    return Material(
      color: selected ? t.accentSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.pop(context, choice),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              if (all)
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: t.accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    PhosphorIconsFill.usersThree,
                    color: t.onAccent,
                    size: 22,
                  ),
                )
              else
                UserAvatar(
                  avatarUrl: choice.avatarUrl,
                  displayName: choice.name,
                  size: 40,
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  choice.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: LcType.bodyStrong.copyWith(
                    color: selected ? t.accent : t.text,
                  ),
                ),
              ),
              if (selected)
                Icon(PhosphorIconsBold.check, color: t.accent, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.fromLTRB(16, 104, 16, 24),
      backgroundColor: t.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LcTokens.rCard),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 420,
          maxHeight: MediaQuery.sizeOf(context).height * .65,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(8),
          children: [
            _row(const AuthorChoice(null, 'Tất cả bạn bè'), all: true),
            for (final friend in _friends) _row(friend),
            if (_loading)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: CircularProgressIndicator(color: t.accent),
                ),
              ),
            if (_error != null) ...[
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _error!,
                  style: LcType.caption.copyWith(color: t.text2),
                ),
              ),
              TextButton(onPressed: _load, child: const Text('Thử lại')),
            ] else if (!_loading && _more)
              TextButton(onPressed: _load, child: const Text('Xem thêm')),
            _row(
              AuthorChoice(
                widget.api.session.user.id,
                'Bạn',
                widget.selfAvatar,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
