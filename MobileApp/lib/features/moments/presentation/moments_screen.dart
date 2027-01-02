import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import 'package:image_picker/image_picker.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../../users/data/profile_image_picker.dart';
import '../data/moment_api.dart';

class MomentsScreen extends StatefulWidget {
  final MomentApi api;
  final bool active;
  const MomentsScreen({super.key, required this.api, this.active = true});
  @override
  State<MomentsScreen> createState() => _MomentsScreenState();
}

class _MomentsScreenState extends State<MomentsScreen> {
  final query = TextEditingController();
  final place = TextEditingController();
  final resultsScroll = ScrollController();
  List<Map<String, dynamic>> items = [];
  final images = <String, Future<Uint8List>>{};
  String appliedQuery = '';
  String? cursor;
  String? error;
  bool busy = false;
  bool degraded = false;
  bool loaded = false;
  Map<String, dynamic> appliedFilters = {};
  int epoch = 0;
  DateTimeRange? dates;
  Timer? poll;
  bool get current => mounted && widget.api.isCurrent;

  @override
  void initState() {
    super.initState();
    if (widget.active) unawaited(load());
  }

  @override
  void didUpdateWidget(covariant MomentsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      poll?.cancel();
      epoch++;
      busy = false;
    }
    if (widget.active && !oldWidget.active) unawaited(load());
  }

  Future<void> load({
    bool search = false,
    bool more = false,
    bool silent = false,
  }) async {
    if (!current || !widget.active) return;
    if (search) appliedQuery = query.text.trim();
    final revision = ++epoch;
    poll?.cancel();
    if (!silent) {
      setState(() {
        busy = true;
        error = null;
      });
    }
    try {
      final result = appliedQuery.isEmpty
          ? await widget.api.list(cursor: more ? cursor : null)
          : await widget.api.search(
              appliedQuery,
              place: place.text,
              from: dates?.start,
              to: dates == null
                  ? null
                  : DateTime(
                      dates!.end.year,
                      dates!.end.month,
                      dates!.end.day,
                      23,
                      59,
                      59,
                      999,
                    ),
            );
      if (!current || revision != epoch) return;
      final next = (result['items'] as List).cast<Map<String, dynamic>>();
      setState(() {
        items = more ? [...items, ...next] : next;
        cursor = result['nextCursor'] as String?;
        degraded = result['mode'] == 'metadata_only';
        appliedFilters =
            (result['appliedFilters'] as Map<String, dynamic>?) ?? {};
        busy = false;
        loaded = true;
        error = null;
        images.removeWhere((id, _) => !items.any((x) => x['id'] == id));
      });
      if (search) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (current &&
              widget.active &&
              revision == epoch &&
              resultsScroll.hasClients) {
            resultsScroll.jumpTo(0);
          }
        });
      }
      if (items.any(
        (m) => m['indexStatus'] == 'pending' && m['state'] == 'active',
      )) {
        schedulePoll();
      }
    } catch (e) {
      if (current && revision == epoch) {
        setState(() {
          error = momentError(e);
          busy = false;
        });
      }
    }
  }

  void schedulePoll() {
    poll?.cancel();
    if (!current ||
        !widget.active ||
        !items.any(
          (m) => m['indexStatus'] == 'pending' && m['state'] == 'active',
        )) {
      return;
    }
    poll = Timer(const Duration(seconds: 5), () => unawaited(refreshPending()));
  }

  Future<void> refreshPending() async {
    final revision = epoch;
    final pending = items
        .where((m) => m['indexStatus'] == 'pending' && m['state'] == 'active')
        .take(3)
        .map((m) => m['id'] as String)
        .toList();
    for (final id in pending) {
      if (!current || !widget.active || revision != epoch) return;
      try {
        final next = await widget.api.get(id);
        if (!current || revision != epoch) return;
        setState(
          () => items = items.map((m) => m['id'] == id ? next : m).toList(),
        );
      } catch (e) {
        if (!current || revision != epoch) return;
        if (e is AuthApiException && e.statusCode == 404) {
          setState(() => items.removeWhere((m) => m['id'] == id));
          images.remove(id);
        }
      }
    }
    if (current && revision == epoch) schedulePoll();
  }

  Future<Uint8List> imageFor(String id) {
    final cached = images[id];
    if (cached != null) return cached;
    while (images.length >= 30) {
      images.remove(images.keys.first);
    }
    return images[id] = widget.api.image(id);
  }

  Future<void> chooseDates() async {
    final selected = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      initialDateRange: dates,
    );
    if (current && selected != null) setState(() => dates = selected);
  }

  Future<void> choosePlace() async {
    final draft = TextEditingController(text: place.text);
    final value = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          20 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Lọc theo địa điểm',
              style: LcType.barTitle.copyWith(color: ctx.lc.text),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: draft,
              autofocus: true,
              maxLength: 120,
              textInputAction: TextInputAction.done,
              onSubmitted: (v) => Navigator.pop(ctx, v),
              decoration: const InputDecoration(
                hintText: 'Ví dụ: Đà Lạt',
                prefixIcon: Icon(PhosphorIconsRegular.mapPin),
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            LcButton(
              label: 'Áp dụng',
              onPressed: () => Navigator.pop(ctx, draft.text),
            ),
          ],
        ),
      ),
    );
    draft.dispose();
    if (value == null || !current) return;
    setState(() => place.text = value.trim());
    if (appliedQuery.isNotEmpty) await load(search: true);
  }

  Future<void> add() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MomentUploadScreen(api: widget.api),
      ),
    );
    if (current) {
      appliedQuery = '';
      query.clear();
      await load();
    }
  }

  Future<void> remove(Map<String, dynamic> moment) async {
    final t = context.lc;
    final id = moment['id'] as String;
    final caption = (moment['caption'] as String?)?.trim();
    final confirmed = await showLcConfirmSheet(
      context,
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(LcTokens.rCard),
        child: SizedBox(
          width: 84,
          height: 84,
          child: moment['state'] == 'active'
              ? FutureBuilder<Uint8List>(
                  future: imageFor(id),
                  builder: (_, snap) => snap.hasData
                      ? Image.memory(snap.data!, fit: BoxFit.cover)
                      : ColoredBox(color: t.surface2),
                )
              : ColoredBox(color: t.surface2),
        ),
      ),
      title: 'Xóa khoảnh khắc này?',
      subtitle: caption == null || caption.isEmpty ? null : caption,
      message:
          'Ảnh sẽ không còn xuất hiện trong thư viện hoặc kết quả tìm kiếm.',
      confirmLabel: 'Xóa khoảnh khắc',
      confirmKey: const Key('confirm_delete_moment'),
      danger: true,
    );
    if (!confirmed || !current) return;
    try {
      await widget.api.remove(moment['id'] as String);
      if (current) {
        images.remove(moment['id']);
        await load();
      }
    } catch (e) {
      if (current) setState(() => error = momentError(e));
    }
  }

  @override
  void dispose() {
    epoch++;
    poll?.cancel();
    images.clear();
    query.dispose();
    place.dispose();
    resultsScroll.dispose();
    super.dispose();
  }

  String _dd(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';

  Widget _filterChip({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
    VoidCallback? onClear,
  }) {
    final t = context.lc;
    return Material(
      color: active ? t.ink : t.surface,
      shape: StadiumBorder(side: BorderSide(color: active ? t.ink : t.line)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: active && onClear != null ? onClear : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                active && onClear != null ? PhosphorIconsBold.x : icon,
                size: 16,
                color: active ? t.onInk : t.text,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: LcType.label.copyWith(
                  color: active ? t.onInk : t.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _empty() {
    final (title, message) = appliedQuery.isEmpty
        ? ('Chưa có khoảnh khắc', 'Hãy thêm bức ảnh đầu tiên của bạn.')
        : degraded
        ? (
            'Chưa có kết quả',
            'Chưa có kết quả theo chú thích. Tìm kiếm nội dung ảnh đang tạm gián đoạn.',
          )
        : (
            'Không tìm thấy khoảnh khắc phù hợp.',
            'Thử từ khóa khác hoặc bỏ bớt bộ lọc.',
          );
    return Padding(
      padding: const EdgeInsets.only(top: 32),
      child: LcEmptyState(
        framed: true,
        icon: appliedQuery.isEmpty
            ? PhosphorIconsRegular.camera
            : PhosphorIconsRegular.magnifyingGlass,
        title: title,
        message: message,
        actions: [
          if (appliedQuery.isEmpty)
            LcButton(
              label: 'Thêm khoảnh khắc',
              icon: PhosphorIconsBold.plus,
              expand: false,
              onPressed: busy ? null : add,
            ),
        ],
      ),
    );
  }

  String get _countLine {
    if (appliedQuery.isEmpty) {
      return '${items.length}${cursor == null ? '' : '+'} khoảnh khắc';
    }
    final where = place.text.trim().isEmpty ? '' : ' ở ${place.text.trim()}';
    return '${items.length} kết quả cho “$appliedQuery”$where';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.api.isCurrent) return const SizedBox.shrink();
    final t = context.lc;
    final placeText = place.text.trim();
    return Scaffold(
      backgroundColor: t.bg,
      appBar: LcTopBar(
        title: 'Khoảnh khắc của tôi',
        trailing: IconButton(
          onPressed: busy ? null : add,
          tooltip: 'Thêm ảnh',
          icon: Icon(PhosphorIconsBold.plus, color: t.text),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: query,
                  maxLength: 500,
                  textInputAction: TextInputAction.search,
                  onSubmitted: (_) => load(search: true),
                  onChanged: (_) => setState(() {}),
                  style: LcType.body.copyWith(color: t.text),
                  decoration: InputDecoration(
                    hintText: 'Tìm khoảnh khắc',
                    counterText: '',
                    prefixIcon: IconButton(
                      tooltip: 'Tìm kiếm',
                      onPressed: busy ? null : () => load(search: true),
                      icon: const Icon(PhosphorIconsRegular.magnifyingGlass),
                    ),
                    suffixIcon: query.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Xóa tìm kiếm',
                            onPressed: () {
                              query.clear();
                              load(search: true);
                            },
                            icon: const Icon(PhosphorIconsFill.xCircle),
                          ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _filterChip(
                      icon: PhosphorIconsRegular.mapPin,
                      label: placeText.isEmpty ? 'Địa điểm' : placeText,
                      active: placeText.isNotEmpty,
                      onTap: choosePlace,
                      onClear: () {
                        setState(place.clear);
                        if (appliedQuery.isNotEmpty) load(search: true);
                      },
                    ),
                    const SizedBox(width: 8),
                    _filterChip(
                      icon: PhosphorIconsRegular.calendarBlank,
                      label: dates == null
                          ? 'Chọn ngày'
                          : '${_dd(dates!.start)} – ${_dd(dates!.end)}',
                      active: dates != null,
                      onTap: chooseDates,
                      onClear: () => setState(() => dates = null),
                    ),
                  ],
                ),
                if (degraded)
                  const Padding(
                    padding: EdgeInsets.only(top: 10),
                    child: LcNotice(
                      tone: LcTone.warning,
                      icon: PhosphorIconsRegular.info,
                      message:
                          'Tìm kiếm hình ảnh tạm gián đoạn. Đang tìm theo chú thích, thẻ và địa điểm.',
                    ),
                  ),
                if (appliedFilters['dateFrom'] != null ||
                    appliedFilters['dateTo'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Khoảng ngày đang áp dụng: ${filterDate(appliedFilters['dateFrom'])} – ${filterDate(appliedFilters['dateTo'])}',
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                  ),
                if (error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: LcNotice(
                      tone: LcTone.danger,
                      icon: PhosphorIconsFill.warningCircle,
                      message: error!,
                      actions: [
                        TextButton(
                          onPressed: () => load(),
                          child: const Text('Thử lại'),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          if (busy) LinearProgressIndicator(color: t.accent),
          Expanded(
            child: RefreshIndicator(
              color: t.accent,
              onRefresh: () => load(),
              child: ListView.builder(
                key: const Key('moment_search_results'),
                controller: resultsScroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: items.isEmpty
                    ? (loaded ? 1 : 0)
                    : items.length + 1 + (cursor == null ? 0 : 1),
                itemBuilder: (context, index) {
                  if (items.isEmpty) return _empty();
                  if (index == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        _countLine,
                        style: LcType.caption.copyWith(color: t.text2),
                      ),
                    );
                  }
                  if (index <= items.length) return _card(items[index - 1]);
                  return LcButton(
                    label: 'Xem thêm',
                    kind: LcButtonKind.tonal,
                    onPressed: busy ? null : () => load(more: true),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card(Map<String, dynamic> m) {
    final t = context.lc;
    final id = m['id'] as String;
    final caption = (m['caption'] as String?)?.isNotEmpty == true
        ? m['caption'] as String
        : 'Khoảnh khắc';
    final taken = DateTime.tryParse(
      (m['capturedAt'] ?? m['createdAt'] ?? '') as String,
    )?.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final meta = [
      if (taken != null)
        '${two(taken.day)}/${two(taken.month)}/${taken.year}, ${two(taken.hour)}:${two(taken.minute)}',
      if ((m['place'] as String?)?.isNotEmpty == true) m['place'] as String,
    ].join(' · ');
    final status = m['state'] == 'draft'
        ? 'Bản nháp · Chưa tải ảnh'
        : m['indexStatus'] == 'ready'
        ? null
        : m['indexStatus'] == 'failed'
        ? 'Chưa lập chỉ mục · Ảnh đã được lưu'
        : 'Đã lưu ảnh · Đang lập chỉ mục';
    Widget photo;
    if (m['state'] == 'active') {
      photo = FutureBuilder<Uint8List>(
        future: imageFor(id),
        builder: (context, snap) {
          if (snap.hasData && widget.api.isCurrent) {
            return Image.memory(
              snap.data!,
              fit: BoxFit.cover,
              gaplessPlayback: false,
            );
          }
          if (snap.hasError) {
            return Center(
              child: LcButton(
                label: 'Tải lại ảnh',
                icon: PhosphorIconsRegular.arrowClockwise,
                kind: LcButtonKind.neutral,
                expand: false,
                onPressed: () => setState(() => images.remove(id)),
              ),
            );
          }
          return Center(child: CircularProgressIndicator(color: t.accent));
        },
      );
    } else {
      photo = Center(
        child: Icon(PhosphorIconsRegular.image, size: 40, color: t.text3),
      );
    }
    return Padding(
      key: ValueKey(id),
      padding: const EdgeInsets.only(bottom: 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LcTokens.rPhoto * .7),
        child: LayoutBuilder(
          builder: (context, box) => SizedBox(
            height: (box.maxWidth / .86).clamp(0, 440),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: t.surface2, child: photo),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment(0, .3),
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black54],
                    ),
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: LcCircleButton(
                    tooltip: 'Xóa khoảnh khắc',
                    icon: PhosphorIconsRegular.trash,
                    size: 36,
                    background: Colors.black.withValues(alpha: .35),
                    foreground: Colors.white,
                    onPressed: () => remove(m),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 14,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (status != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: .4),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              status,
                              style: LcType.caption.copyWith(
                                fontSize: 11,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      Text(
                        caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: LcType.bodyStrong.copyWith(color: Colors.white),
                      ),
                      if (meta.isNotEmpty)
                        Text(
                          meta,
                          style: LcType.caption.copyWith(color: Colors.white70),
                        ),
                      if (m['indexStatus'] == 'failed')
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: LcButton(
                            label: 'Thử lập chỉ mục lại',
                            kind: LcButtonKind.neutral,
                            height: 36,
                            expand: false,
                            onPressed: () async {
                              try {
                                await widget.api.retry(id);
                                if (current) await load();
                              } catch (e) {
                                if (current) {
                                  setState(() => error = momentError(e));
                                }
                              }
                            },
                          ),
                        ),
                    ],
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

class MomentUploadScreen extends StatefulWidget {
  final MomentApi api;
  final ProfileImagePicker? picker;
  const MomentUploadScreen({super.key, required this.api, this.picker});
  @override
  State<MomentUploadScreen> createState() => _MomentUploadScreenState();
}

class _MomentUploadScreenState extends State<MomentUploadScreen> {
  final caption = TextEditingController();
  final place = TextEditingController();
  late final picker = widget.picker ?? ProfileImagePicker();
  PickedProfileImage? selected;
  DateTime capturedAt = DateTime.now();
  String? draftId;
  bool busy = false;
  bool uncertainCreate = false;
  String? error;
  bool get current => mounted && widget.api.isCurrent;
  Future<void> choose(ImageSource source) async {
    setState(() => busy = true);
    try {
      final image = await picker.pick(source, 'moment');
      if (current) setState(() => selected = image);
    } catch (_) {
      if (current) {
        setState(
          () => error = 'Chưa thể mở ảnh. Hãy kiểm tra quyền camera/thư viện.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> save() async {
    if (selected == null || busy || !current || uncertainCreate) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      draftId ??=
          (await widget.api.create(caption.text, place.text, capturedAt))['id']
              as String;
      if (!current) return;
      await widget.api.upload(draftId!, selected!.bytes, selected!.contentType);
      if (mounted && widget.api.isCurrent) Navigator.of(context).pop();
    } catch (e) {
      if (current) {
        setState(() {
          uncertainCreate =
              draftId == null &&
              (e is! AuthApiException || e.statusCode >= 500);
          error = uncertainCreate
              ? 'Kết nối bị gián đoạn. Quay lại thư viện để kiểm tra bản nháp trước khi đăng lại.'
              : momentError(e);
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    caption.dispose();
    place.dispose();
    super.dispose();
  }

  static const _weekdays = [
    'Thứ Hai',
    'Thứ Ba',
    'Thứ Tư',
    'Thứ Năm',
    'Thứ Sáu',
    'Thứ Bảy',
    'Chủ Nhật',
  ];

  Future<void> _pickDate() async {
    final date = await showDatePicker(
      context: context,
      initialDate: capturedAt,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (current && date != null) setState(() => capturedAt = date);
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(text, style: LcType.label.copyWith(color: context.lc.text2)),
  );

  Widget _picker() {
    final t = context.lc;
    final locked = busy || draftId != null;
    if (selected != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(LcTokens.rCard),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.memory(selected!.bytes, fit: BoxFit.cover),
              Positioned(
                right: 12,
                bottom: 12,
                child: LcButton(
                  label: 'Đổi ảnh',
                  icon: PhosphorIconsRegular.image,
                  kind: LcButtonKind.ink,
                  height: 36,
                  expand: false,
                  onPressed: locked ? null : () => choose(ImageSource.gallery),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return CustomPaint(
      foregroundPainter: _DashedRRect(color: t.accent, radius: LcTokens.rCard),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 36, 20, 28),
        decoration: BoxDecoration(
          color: t.accentSoft,
          borderRadius: BorderRadius.circular(LcTokens.rCard),
        ),
        child: Column(
          children: [
            Icon(PhosphorIconsRegular.image, size: 40, color: t.accent),
            const SizedBox(height: 10),
            Text(
              'Thêm một bức ảnh',
              style: LcType.bodyStrong.copyWith(color: t.text),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: LcButton(
                    label: 'Thư viện',
                    icon: PhosphorIconsRegular.images,
                    onPressed: locked
                        ? null
                        : () => choose(ImageSource.gallery),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: LcButton(
                    label: 'Chụp ảnh',
                    icon: PhosphorIconsRegular.camera,
                    kind: LcButtonKind.neutral,
                    onPressed: locked ? null : () => choose(ImageSource.camera),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final editable = !busy && draftId == null;
    String two(int n) => n.toString().padLeft(2, '0');
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        backgroundColor: t.bg,
        appBar: const LcTopBar(title: 'Thêm khoảnh khắc'),
        body: LcPinnedFooterScroll(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          maxWidth: 520,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _picker(),
              _label('Chú thích'),
              TextField(
                controller: caption,
                maxLength: 1000,
                enabled: editable,
                style: LcType.body.copyWith(color: t.text),
                decoration: const InputDecoration(
                  hintText: 'Kể một chút về bức ảnh',
                  prefixIcon: Icon(PhosphorIconsRegular.textT),
                  counterText: '',
                ),
              ),
              _label('Địa điểm'),
              TextField(
                controller: place,
                maxLength: 120,
                enabled: editable,
                style: LcType.body.copyWith(color: t.text),
                decoration: const InputDecoration(
                  hintText: 'Ví dụ: Đà Lạt',
                  prefixIcon: Icon(PhosphorIconsRegular.mapPin),
                  counterText: '',
                ),
              ),
              const SizedBox(height: 12),
              Material(
                color: t.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(LcTokens.rControl),
                  side: BorderSide(color: t.line),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(LcTokens.rControl),
                  onTap: editable ? _pickDate : null,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: t.accentSoft,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            PhosphorIconsRegular.calendarBlank,
                            color: t.accent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ngày chụp',
                                style: LcType.bodyStrong.copyWith(
                                  color: t.text,
                                ),
                              ),
                              Text(
                                '${_weekdays[capturedAt.weekday - 1]}, ${two(capturedAt.day)}/${two(capturedAt.month)}/${capturedAt.year}',
                                style: LcType.caption.copyWith(color: t.text2),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          PhosphorIconsRegular.caretRight,
                          size: 18,
                          color: t.text3,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(PhosphorIconsRegular.sparkle, size: 16, color: t.text2),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Khi tìm kiếm thông minh được bật, ảnh đã xử lý và câu tìm kiếm được gửi tới Google Gemini.',
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                  ),
                ],
              ),
              if (error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: LcNotice(
                    tone: LcTone.danger,
                    icon: PhosphorIconsFill.warningCircle,
                    message: error!,
                  ),
                ),
            ],
          ),
          footer: LcButton(
            label: busy
                ? 'Đang lưu ảnh…'
                : draftId == null
                ? 'Lưu khoảnh khắc'
                : 'Thử tải ảnh lại',
            loading: busy,
            onPressed: selected == null || busy || uncertainCreate
                ? null
                : save,
          ),
        ),
      ),
    );
  }
}

class _DashedRRect extends CustomPainter {
  _DashedRRect({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ).deflate(.75),
      );
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 12) {
        canvas.drawPath(metric.extractPath(d, d + 6), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRRect old) =>
      old.color != color || old.radius != radius;
}

String momentError(Object e) {
  if (e is AuthApiException) {
    if (e.code == '1113') {
      return 'Tìm kiếm ảnh thông minh cần gói Pro trở lên.';
    }
    if (e.statusCode == 413) return 'Ảnh vượt quá giới hạn 10 MiB.';
    if (e.statusCode == 429) {
      return 'Đã đạt giới hạn yêu cầu. Vui lòng thử lại sau.';
    }
    if (e.statusCode == 503) {
      return 'Tính năng tạm thời chưa sẵn sàng. Vui lòng thử lại sau.';
    }
    if (e.statusCode == 400 || e.statusCode == 415) {
      return 'Ảnh hoặc bộ lọc không hợp lệ. Hỗ trợ JPEG, PNG và WebP tĩnh.';
    }
  }
  return 'Chưa thể hoàn tất yêu cầu. Kiểm tra kết nối và thử lại.';
}

String filterDate(dynamic value) {
  if (value is! String) return 'không giới hạn';
  final date = DateTime.tryParse(value)?.toLocal();
  return date == null
      ? 'không giới hạn'
      : '${date.day}/${date.month}/${date.year}';
}
