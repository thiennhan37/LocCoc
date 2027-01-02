import 'package:flutter/material.dart';
import '../../../../core/theme/lc_tokens.dart';
import '../../../../core/theme/phosphor_icons.dart';
import '../../../../core/widgets/lc_widgets.dart';
import '../../application/memories_controller.dart';
import '../../../posts/data/feed_api.dart';

const _weekdays = [
  'Thứ Hai',
  'Thứ Ba',
  'Thứ Tư',
  'Thứ Năm',
  'Thứ Sáu',
  'Thứ Bảy',
  'Chủ Nhật',
];

String _two(int v) => v.toString().padLeft(2, '0');
String _hm(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}';

/// One month at a time (designs 47–50): photo days show their latest
/// thumbnail, the selected day's moments sit in a strip below.
class MemoriesCalendar extends StatefulWidget {
  const MemoriesCalendar({
    super.key,
    required this.controller,
    this.now,
    this.imageBuilder,
    this.enabled = true,
    this.onCapture,
  });
  final MemoriesController controller;
  final DateTime? now;
  final Widget Function(FeedPost)? imageBuilder;
  final bool enabled;
  final VoidCallback? onCapture;

  @override
  State<MemoriesCalendar> createState() => _MemoriesCalendarState();
}

class _MemoriesCalendarState extends State<MemoriesCalendar> {
  late DateTime _month;
  DateTime? _selected;

  DateTime get _today {
    final d = (widget.now ?? DateTime.now()).toLocal();
    return DateTime(d.year, d.month, d.day);
  }

  @override
  void initState() {
    super.initState();
    _month = DateTime(_today.year, _today.month);
  }

  Widget _image(FeedPost post) {
    if (widget.imageBuilder != null) return widget.imageBuilder!(post);
    try {
      return Image.network(
        widget.controller.api.imageUri(post.mediaKey).toString(),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) =>
            const Center(child: Icon(PhosphorIconsRegular.imageBroken)),
      );
    } on FormatException {
      return const Center(child: Icon(PhosphorIconsRegular.imageBroken));
    }
  }

  void _openDay(DateTime day, List<FeedPost> posts) {
    setState(() => _selected = day);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) {
        final t = context.lc;
        return FractionallySizedBox(
          heightFactor: .9,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${_weekdays[day.weekday - 1]}, '
                            '${_two(day.day)}/${_two(day.month)}/${day.year}',
                            style: LcType.contentTitle.copyWith(color: t.text),
                          ),
                          Text(
                            '${posts.length} khoảnh khắc',
                            style: LcType.caption.copyWith(color: t.text2),
                          ),
                        ],
                      ),
                    ),
                    LcCircleButton(
                      tooltip: 'Đóng',
                      icon: PhosphorIconsBold.x,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: posts.length,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  separatorBuilder: (_, _) => const SizedBox(height: 14),
                  itemBuilder: (_, index) {
                    final post = posts[index];
                    return ClipRRect(
                      borderRadius: BorderRadius.circular(LcTokens.rCard),
                      child: AspectRatio(
                        aspectRatio: .95,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ColoredBox(color: t.surface2, child: _image(post)),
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
                              left: 16,
                              right: 16,
                              bottom: 14,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (post.caption?.isNotEmpty == true)
                                    Text(
                                      post.caption!,
                                      style: LcType.bodyStrong.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                                  Text(
                                    _hm(post.createdAt.toLocal()),
                                    style: LcType.caption.copyWith(
                                      color: Colors.white70,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final t = context.lc;
      final controller = widget.controller;
      final today = _today;
      final days = controller.days;
      final oldest = days.keys.fold(today, (a, b) => a.isBefore(b) ? a : b);
      final canPrev = _month.isAfter(DateTime(oldest.year, oldest.month));
      final canNext = _month.isBefore(DateTime(today.year, today.month));
      final monthDays =
          days.entries
              .where(
                (e) => e.key.year == _month.year && e.key.month == _month.month,
              )
              .toList()
            ..sort((a, b) => b.key.compareTo(a.key));
      final selected =
          _selected != null &&
              _selected!.year == _month.year &&
              _selected!.month == _month.month &&
              days.containsKey(_selected)
          ? _selected!
          : monthDays.isEmpty
          ? null
          : monthDays.first.key;
      return ColoredBox(
        color: t.bg,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: RefreshIndicator(
              color: t.accent,
              onRefresh: widget.enabled ? controller.refresh : () async {},
              child: ListView(
                key: const PageStorageKey('memories-calendar'),
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                children: [
                  if (controller.loading)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: LinearProgressIndicator(color: t.accent),
                    ),
                  if (controller.error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: LcNotice(
                        tone: LcTone.danger,
                        icon: PhosphorIconsFill.warningCircle,
                        message: controller.error!,
                        actions: [
                          TextButton(
                            onPressed: controller.loading
                                ? null
                                : controller.refresh,
                            child: const Text('Thử lại'),
                          ),
                        ],
                      ),
                    ),
                  _monthCard(t, today, days, canPrev, canNext, selected),
                  const SizedBox(height: 20),
                  if (selected != null)
                    _dayStrip(t, selected, days[selected]!)
                  else if (!controller.loading && controller.error == null)
                    LcEmptyState(
                      icon: PhosphorIconsRegular.image,
                      title: widget.enabled
                          ? 'Tháng này chưa có ảnh'
                          : 'Đăng nhập để xem kỷ niệm',
                      message: widget.enabled
                          ? 'Đăng khoảnh khắc đầu tiên để lấp đầy ô lịch hôm nay.'
                          : 'Đăng nhập để xem kỷ niệm của bạn.',
                      tileColor: Colors.transparent,
                      actions: [
                        if (widget.enabled && widget.onCapture != null)
                          LcButton(
                            label: 'Chụp khoảnh khắc',
                            icon: PhosphorIconsRegular.camera,
                            expand: false,
                            onPressed: widget.onCapture,
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _monthCard(
    LcTokens t,
    DateTime today,
    Map<DateTime, List<FeedPost>> days,
    bool canPrev,
    bool canNext,
    DateTime? selected,
  ) {
    final month = _month;
    final offset = month.weekday - 1;
    final count = DateTime(month.year, month.month + 1, 0).day;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(LcTokens.rCard),
        border: Border.all(color: t.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tháng ${month.month}, ${month.year}',
                  style: LcType.contentTitle.copyWith(color: t.text),
                ),
              ),
              LcCircleButton(
                tooltip: 'Tháng trước',
                size: 36,
                icon: PhosphorIconsBold.caretLeft,
                onPressed: canPrev
                    ? () => setState(
                        () => _month = DateTime(month.year, month.month - 1),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              LcCircleButton(
                tooltip: 'Tháng sau',
                size: 36,
                icon: PhosphorIconsBold.caretRight,
                onPressed: canNext
                    ? () => setState(
                        () => _month = DateTime(month.year, month.month + 1),
                      )
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final label in ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'])
                Expanded(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: LcType.caption.copyWith(color: t.text2),
                  ),
                ),
            ],
          ),
          GridView.builder(
            key: const ValueKey('memories-month-grid'),
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 8),
            itemCount: ((offset + count) / 7).ceil() * 7,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              crossAxisSpacing: 4,
              mainAxisSpacing: 6,
            ),
            itemBuilder: (context, index) {
              final dayNumber = index - offset + 1;
              if (dayNumber < 1 || dayNumber > count) {
                return const SizedBox.shrink();
              }
              final day = DateTime(month.year, month.month, dayNumber);
              final posts = days[day] ?? const <FeedPost>[];
              final isToday = day == today;
              final isSelected = day == selected;
              final future = day.isAfter(today);
              return Semantics(
                button: posts.isNotEmpty,
                label:
                    '$dayNumber/${month.month}/${month.year}, ${posts.length} bài đăng${isToday ? ', hôm nay' : ''}',
                child: Tooltip(
                  message: '$dayNumber/${month.month}/${month.year}',
                  child: GestureDetector(
                    onTap: posts.isEmpty ? null : () => _openDay(day, posts),
                    child: Container(
                      decoration: BoxDecoration(
                        color: isToday && posts.isEmpty ? t.surface2 : null,
                        borderRadius: BorderRadius.circular(12),
                        border: isToday || isSelected
                            ? Border.all(color: t.accent, width: 2)
                            : null,
                      ),
                      padding: EdgeInsets.all(isToday || isSelected ? 2 : 0),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(9),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (posts.isNotEmpty) ...[
                              ColoredBox(
                                color: t.surface2,
                                child: _image(posts.first),
                              ),
                              const ColoredBox(color: Colors.black26),
                            ],
                            Center(
                              child: Text(
                                '$dayNumber',
                                style: LcType.label.copyWith(
                                  color: posts.isNotEmpty
                                      ? Colors.white
                                      : future
                                      ? t.text3
                                      : isToday
                                      ? t.text
                                      : t.text2,
                                  fontWeight: posts.isNotEmpty || isToday
                                      ? FontWeight.w800
                                      : FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _dayStrip(LcTokens t, DateTime day, List<FeedPost> posts) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              '${_weekdays[day.weekday - 1]}, ${_two(day.day)}/${_two(day.month)}',
              style: LcType.barTitle.copyWith(
                color: t.text,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            '${posts.length} khoảnh khắc',
            style: LcType.caption.copyWith(color: t.text2),
          ),
        ],
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 150,
        child: ListView.separated(
          key: const ValueKey('memories-day-strip'),
          scrollDirection: Axis.horizontal,
          itemCount: posts.length,
          separatorBuilder: (_, _) => const SizedBox(width: 10),
          itemBuilder: (context, index) {
            final post = posts[index];
            return GestureDetector(
              onTap: () => _openDay(day, posts),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(
                  width: 112,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ColoredBox(color: t.surface2, child: _image(post)),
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
                        left: 10,
                        bottom: 8,
                        child: Text(
                          _hm(post.createdAt.toLocal()),
                          style: LcType.label.copyWith(color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ],
  );
}
