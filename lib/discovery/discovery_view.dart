import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/cat.dart';
import '../ui/breed_details.dart';
import '../ui/cat_photo.dart';
import '../ui/load_status.dart';
import 'discovery_model.dart';

class DiscoveryView extends StatefulWidget {
  const DiscoveryView({
    super.key,
    required this.model,
    this.imageFor = catImage,
  });

  final DiscoveryModel model;
  final CatImageBuilder imageFor;

  @override
  State<DiscoveryView> createState() => _DiscoveryViewState();
}

class _DiscoveryViewState extends State<DiscoveryView>
    with SingleTickerProviderStateMixin {
  late final _motion = AnimationController(vsync: this);
  double _from = 0;
  double _to = 0;

  double get _position =>
      _from + (_to - _from) * Curves.easeOutCubic.transform(_motion.value);

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _dragBy(double delta) {
    if (widget.model.phase != CardPhase.ready) return;
    final position = _position;
    _motion.stop();
    setState(() => _from = _to = position + delta);
  }

  Future<void> _move(double destination, Duration duration) {
    final position = _position;
    setState(() {
      _from = position;
      _to = destination;
    });
    _motion.duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : duration;
    return _motion.forward(from: 0).orCancel;
  }

  Future<void> _springBack() async {
    if (widget.model.phase != CardPhase.ready) return;
    try {
      await _move(0, const Duration(milliseconds: 190));
    } on TickerCanceled {
      // A new gesture or the disposal of this screen cancelled the motion.
    }
  }

  Future<void> _act(int presentation, CardDecision decision) async {
    final model = widget.model;
    if (!model.decide(presentation, decision)) return;

    final distance = MediaQuery.sizeOf(context).width + 48;
    try {
      await _move(
        decision == CardDecision.like ? distance : -distance,
        const Duration(milliseconds: 260),
      );
    } on TickerCanceled {
      if (!mounted) return;
    }
    if (!mounted) return;
    setState(() => _from = _to = 0);
    await model.finishDecision(presentation);
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) {
          final presentation = model.presentation;
          final cat = model.cat;
          final ready = model.phase == CardPhase.ready;
          final showing = ready || model.phase == CardPhase.leaving;
          final cardHeight = (constraints.maxHeight - 134).clamp(200.0, 520.0);
          final cardWidth = math.min(constraints.maxWidth - 32, 500.0);
          return SingleChildScrollView(
            padding: const EdgeInsets.only(top: 8, bottom: 12),
            child: Column(
              children: [
                SizedBox(
                  width: constraints.maxWidth,
                  height: cardHeight,
                  child: showing && cat != null
                      ? ClipRect(
                          child: Center(
                            child: SizedBox(
                              width: cardWidth,
                              height: cardHeight,
                              child: AnimatedBuilder(
                                animation: _motion,
                                builder: (context, _) {
                                  final offset = _position;
                                  return Transform.translate(
                                    offset: Offset(offset, 0),
                                    child: Transform.rotate(
                                      angle: (offset / cardWidth * .18).clamp(
                                        -.24,
                                        .24,
                                      ),
                                      child: GestureDetector(
                                        key: ValueKey(presentation),
                                        onTap: ready
                                            ? () => _details(context, cat)
                                            : null,
                                        onHorizontalDragUpdate: ready
                                            ? (event) => _dragBy(event.delta.dx)
                                            : null,
                                        onHorizontalDragCancel: ready
                                            ? _springBack
                                            : null,
                                        onHorizontalDragEnd: ready
                                            ? (_) {
                                                final threshold = math.min(
                                                  cardWidth * .27,
                                                  100,
                                                );
                                                if (_position.abs() <
                                                    threshold) {
                                                  _springBack();
                                                  return;
                                                }
                                                _act(
                                                  presentation,
                                                  _position > 0
                                                      ? CardDecision.like
                                                      : CardDecision.dislike,
                                                );
                                              }
                                            : null,
                                        child: TweenAnimationBuilder<double>(
                                          tween: Tween(begin: .96, end: 1),
                                          duration:
                                              MediaQuery.disableAnimationsOf(
                                                context,
                                              )
                                              ? Duration.zero
                                              : const Duration(
                                                  milliseconds: 170,
                                                ),
                                          curve: Curves.easeOut,
                                          builder: (context, scale, child) =>
                                              Transform.scale(
                                                scale: scale,
                                                child: child,
                                              ),
                                          child: _CatCard(
                                            cat: cat,
                                            provider: widget.imageFor(
                                              cat.photo,
                                            ),
                                            drag: offset,
                                            available: ready,
                                            onPhotoError: () => model
                                                .photoUnavailable(presentation),
                                            onPhotoRetry: () =>
                                                model.retryPhoto(presentation),
                                            photoPhase: model.photoPhase,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        )
                      : LoadStatus(
                          failure: model.failure,
                          onRetry: model.load,
                          loadingLabel: 'Ищем следующего кота…',
                        ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _DecisionButton(
                      like: false,
                      onPressed: ready
                          ? () => _act(presentation, CardDecision.dislike)
                          : null,
                    ),
                    const SizedBox(width: 32),
                    _DecisionButton(
                      like: true,
                      onPressed: ready
                          ? () => _act(presentation, CardDecision.like)
                          : null,
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _details(BuildContext context, Cat cat) {
    if (widget.model.phase != CardPhase.ready || widget.model.cat != cat) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BreedDetails(
          breed: cat.breed,
          repository: widget.model.repository,
          imageFor: widget.imageFor,
          initialPhoto: BreedPhoto(id: cat.id, url: cat.photo),
        ),
      ),
    );
  }
}

class _CatCard extends StatelessWidget {
  const _CatCard({
    required this.cat,
    required this.provider,
    required this.drag,
    required this.available,
    required this.onPhotoError,
    required this.onPhotoRetry,
    required this.photoPhase,
  });

  final Cat cat;
  final ImageProvider<Object> provider;
  final double drag;
  final bool available;
  final VoidCallback onPhotoError;
  final VoidCallback onPhotoRetry;
  final PhotoPhase photoPhase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final like = drag > 0;
    final opacity = (drag.abs() / 76).clamp(0.0, 1.0);
    return Semantics(
      identifier: 'cat_card',
      button: available,
      child: Card(
        key: const ValueKey('cat_card'),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            CatPhoto(
              provider: provider,
              fit: BoxFit.cover,
              onError: onPhotoError,
              onRetry: onPhotoRetry,
              waiting: photoPhase == PhotoPhase.loading,
              failed: photoPhase == PhotoPhase.failed,
            ),
            const IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.center,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xD9000000)],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 20,
              right: 20,
              bottom: 20,
              child: Semantics(
                identifier: 'cat_breed_name',
                child: Text(
                  cat.breed.name,
                  key: const ValueKey('cat_breed_name'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (opacity > 0)
              Positioned(
                top: 16,
                left: like ? null : 16,
                right: like ? 16 : null,
                child: ExcludeSemantics(
                  child: Opacity(
                    opacity: opacity,
                    child: Chip(
                      avatar: Icon(
                        like ? Icons.favorite : Icons.close,
                        size: 18,
                      ),
                      label: Text(like ? 'Лайк' : 'Дизлайк'),
                      backgroundColor: theme.colorScheme.surface,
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

class _DecisionButton extends StatelessWidget {
  const _DecisionButton({required this.like, required this.onPressed});

  final bool like;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final label = like ? 'Лайк' : 'Дизлайк';
    final id = like ? 'like_button' : 'dislike_button';
    final icon = Icon(like ? Icons.favorite : Icons.close);
    return Semantics(
      identifier: id,
      child: Column(
        children: [
          if (like)
            IconButton.filled(
              key: ValueKey(id),
              tooltip: label,
              icon: icon,
              iconSize: 28,
              style: IconButton.styleFrom(minimumSize: const Size.square(56)),
              onPressed: onPressed,
            )
          else
            IconButton.outlined(
              key: ValueKey(id),
              tooltip: label,
              icon: icon,
              iconSize: 28,
              style: IconButton.styleFrom(minimumSize: const Size.square(56)),
              onPressed: onPressed,
            ),
          const SizedBox(height: 4),
          ExcludeSemantics(child: Text(label)),
        ],
      ),
    );
  }
}
