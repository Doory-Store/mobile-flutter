import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/home_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_tokens.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/category_avatar.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/safe_network_image.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import 'home_widgets.dart';

/// Roots from `GET /categories` (a labelled sample when offline).
List<CategoryNode> homeCategoryRoots(
  AsyncValue<RepoResult<List<CategoryNode>>> categories,
) {
  return switch (categories.asData?.value) {
    RepoOk<List<CategoryNode>>(:final data) => data,
    RepoUnavailable<List<CategoryNode>>(:final sample) => sample ?? const [],
    _ => const <CategoryNode>[],
  };
}

bool _categoriesFailed(AsyncValue<RepoResult<List<CategoryNode>>> value) {
  if (value.hasError && !value.hasValue) return true;
  return switch (value.asData?.value) {
    RepoRejected<List<CategoryNode>>() => true,
    RepoUnavailable<List<CategoryNode>>(:final sample) => sample == null,
    _ => false,
  };
}

/// §1 Category strip: 74×76 photo chips (MD-63, was 74×64); a tap opens that category's listing
/// (`/c/:slug`, «الكل» picked in the «الفئات» filter) on the Home tab (MD-60).
// BACKEND: AVAILABLE `GET /categories` (roots in API order; no
// `show_on_home` / sort flag). Photos: AVAILABLE `image` (MD-39); none or a
// failed load shows the letter-on-pastel disc.
class HomeCategoryStrip extends ConsumerWidget {
  const HomeCategoryStrip({required this.categories, super.key});

  final AsyncValue<RepoResult<List<CategoryNode>>> categories;

  static const _height = HomeCategoryChip.height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nodes = homeCategoryRoots(categories);
    final Widget row;
    if (nodes.isEmpty && categories.isLoading) {
      row = SizedBox(
        height: _height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
          itemCount: 6,
          separatorBuilder: (context, index) => const SizedBox(width: 6),
          itemBuilder: (context, index) =>
              const SkeletonBox(width: HomeCategoryChip.width, height: _height),
        ),
      );
    } else if (nodes.isEmpty && _categoriesFailed(categories)) {
      row = SizedBox(
        height: _height,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  HomeStrings.categoriesFailed,
                  style: DooryTypography.label(context),
                ),
              ),
              TextButton(
                onPressed: () => ref.invalidate(categoriesProvider),
                child: const Text(DooryStrings.retry),
              ),
            ],
          ),
        ),
      );
    } else if (nodes.isEmpty) {
      return const SizedBox.shrink();
    } else {
      row = SizedBox(
        height: _height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
          itemCount: nodes.length,
          separatorBuilder: (context, index) => const SizedBox(width: 6),
          itemBuilder: (context, index) =>
              HomeCategoryChip(node: nodes[index], index: index),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        row,
        const SizedBox(height: 8),
        const Divider(height: 1, thickness: 1, color: DooryColors.border),
      ],
    );
  }
}

class HomeCategoryChip extends StatefulWidget {
  const HomeCategoryChip({required this.node, required this.index, super.key});

  final CategoryNode node;
  final int index;

  /// Chip size. MD-63: 12 dp taller (64 → 76) so more of the photo shows.
  static const width = 74.0;
  static const height = 76.0;

  /// MD-63: the name sits 2 dp from the bottom (was 4) on a 30 dp fade
  /// (was 34), leaving the photo's top 44 dp clear inside the 1 dp border
  /// (was 28).
  static const labelBottomInset = 2.0;
  static const fadeHeight = 30.0;

  @override
  State<HomeCategoryChip> createState() => _HomeCategoryChipState();
}

class _HomeCategoryChipState extends State<HomeCategoryChip> {
  var _pressed = false;

  void _setPressed(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final url = node.imageUrl?.trim();
    final pastels = DooryTokens.of(context).shortcutPastels;
    final fallback = Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(top: 4),
        child: CategoryAvatar(
          name: node.name,
          size: 36,
          backgroundColor: pastels.toneAt(widget.index),
        ),
      ),
    );
    final fill = _pressed
        ? DooryColors.homeChipPressed
        : DooryColors.surfaceSubtle;
    return Semantics(
      button: true,
      label: HomeStrings.categorySemantics(node.name),
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _setPressed(true),
        onTapCancel: () => _setPressed(false),
        onTapUp: (_) => _setPressed(false),
        onTap: () => pushCategory(context, node.slug),
        child: Container(
          width: HomeCategoryChip.width,
          height: HomeCategoryChip.height,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: _pressed
                  ? DooryColors.primary.withValues(alpha: 0.45)
                  : DooryColors.border,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (url == null || url.isEmpty)
                fallback
              else
                SafeNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  memCacheWidth: 160,
                  errorWidget: (context, url, error) => fallback,
                ),
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                height: HomeCategoryChip.fadeHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        fill.withValues(alpha: 0),
                        fill.withValues(alpha: 0.92),
                      ],
                    ),
                  ),
                ),
              ),
              Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    4,
                    0,
                    4,
                    HomeCategoryChip.labelBottomInset,
                  ),
                  child: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Text(
                      node.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontFamily: DooryTypography.family,
                        fontSize: 11,
                        height: 14 / 11,
                        fontWeight: FontWeight.w700,
                        color: DooryColors.textPrimary,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// §9 «فئات شائعة»: every root (title row) with its level-2 chips; each
/// carries the category photo, or the letter-on-pastel disc without one.
// BACKEND: AVAILABLE `GET /categories` (levels 1–2 shown; no popularity
// order, so roots stay in API order). Photos: AVAILABLE `image` (MD-39).
class HomePopularCategories extends StatelessWidget {
  const HomePopularCategories({required this.categories, super.key});

  final AsyncValue<RepoResult<List<CategoryNode>>> categories;

  @override
  Widget build(BuildContext context) {
    final roots = homeCategoryRoots(categories);
    if (roots.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const HomeSectionHeader(title: DooryStrings.popularCategories),
          const SizedBox(height: 4),
          for (var i = 0; i < roots.length; i++) ...[
            if (i > 0) const SizedBox(height: 16),
            _PopularGroup(root: roots[i]),
          ],
        ],
      ),
    );
  }
}

class _PopularGroup extends StatelessWidget {
  const _PopularGroup({required this.root});

  final CategoryNode root;

  @override
  Widget build(BuildContext context) {
    final pastels = DooryTokens.of(context).shortcutPastels;
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => pushCategory(context, root.slug),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: CategoryAvatar(
                      name: root.name,
                      imageUrl: root.imageUrl,
                      size: 32,
                      backgroundColor: pastels.toneAt(root.id),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      root.name,
                      style: DooryTypography.body(context).copyWith(
                        fontSize: 16,
                        height: 22 / 16,
                        fontWeight: FontWeight.w700,
                        color: DooryColors.textPrimary,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_left,
                    size: 18,
                    color: DooryColors.textMuted,
                  ),
                ],
              ),
            ),
          ),
          if (root.children.isNotEmpty)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final child in root.children)
                  _PopularChip(
                    label: child.name,
                    imageUrl: child.imageUrl,
                    tone: pastels.toneAt(child.id),
                    onTap: () => pushCategory(context, child.slug),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _PopularChip extends StatefulWidget {
  const _PopularChip({
    required this.label,
    required this.onTap,
    this.imageUrl,
    this.tone,
  });

  final String label;
  final VoidCallback onTap;
  final String? imageUrl;
  final Color? tone;

  @override
  State<_PopularChip> createState() => _PopularChipState();
}

class _PopularChipState extends State<_PopularChip> {
  var _pressed = false;

  void _set(bool value) {
    if (_pressed != value) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => _set(true),
        onTapCancel: () => _set(false),
        onTapUp: (_) => _set(false),
        onTap: widget.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 36),
          padding: const EdgeInsetsDirectional.fromSTEB(6, 0, 14, 0),
          decoration: BoxDecoration(
            color: _pressed ? DooryColors.primarySubtle : DooryColors.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: _pressed
                  ? DooryColors.primary.withValues(alpha: 0.45)
                  : DooryColors.border,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: CategoryAvatar(
                        name: widget.label,
                        imageUrl: widget.imageUrl,
                        size: 24,
                        backgroundColor: widget.tone,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.label,
                      style: DooryTypography.label(context).copyWith(
                        fontSize: 13,
                        height: 18 / 13,
                        fontWeight: FontWeight.w600,
                        color: DooryColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
