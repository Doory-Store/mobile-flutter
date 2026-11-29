import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/favorites_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/widgets/chrome.dart';
import '../../data/models/catalog_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../search/recommended_shelf.dart';

TextStyle _t(
  double size,
  FontWeight weight, [
  Color color = DooryColors.textPrimary,
]) => TextStyle(
  fontFamily: 'Cairo',
  fontSize: size,
  fontWeight: weight,
  color: color,
);

/// One store the shopper follows on this device. [followKey] is the store
/// slug, or the numeric store id when the product page had no slug (that one
/// cannot be read by slug: it shows «متجر» with the red «غير مدعوم»).
/// BACKEND: AVAILABLE GET /followed-stores, POST/DELETE /stores/{slug}/follow
/// (auth; not wired, follows stay on the device)
/// BACKEND: MISSING store logo on the store payload (fallback letter disc)
class FollowedStoreRow extends ConsumerWidget {
  const FollowedStoreRow({
    required this.followKey,
    required this.onUnfollow,
    super.key,
  });

  final String followKey;

  /// Called with the shown name; the parent confirms and toggles.
  final ValueChanged<String> onUnfollow;

  static bool isNumericKey(String key) => RegExp(r'^\d+$').hasMatch(key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (isNumericKey(followKey)) {
      return _Card(
        name: FavoritesStrings.storeFallback,
        unsupported: true,
        onUnfollow: () => onUnfollow(FavoritesStrings.storeFallback),
      );
    }
    final async = ref.watch(storeProvider(followKey));
    if (async.isLoading && !async.hasValue) {
      return const SkeletonBox(height: 88);
    }
    final store = switch (async.valueOrNull) {
      RepoOk<StoreModel>(:final data) => data,
      RepoUnavailable<StoreModel>(:final sample) => sample,
      _ => null,
    };
    final name = store?.name ?? followKey;
    return _Card(
      name: name,
      store: store,
      onTap: () => pushStore(context, followKey),
      onUnfollow: () => onUnfollow(name),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({
    required this.name,
    required this.onUnfollow,
    this.store,
    this.onTap,
    this.unsupported = false,
  });

  final String name;
  final StoreModel? store;
  final VoidCallback? onTap;
  final VoidCallback onUnfollow;
  final bool unsupported;

  @override
  Widget build(BuildContext context) {
    final narrow = MediaQuery.sizeOf(context).width < 360;
    final button = SizedBox(
      height: 32,
      child: OutlinedButton(
        key: const ValueKey('store-row-unfollow'),
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 32),
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 10),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: const BorderSide(color: DooryColors.primary, width: 1.5),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        onPressed: onUnfollow,
        child: Text(
          FavoritesStrings.unfollow,
          style: _t(13, FontWeight.w700, DooryColors.primary),
        ),
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          key: const ValueKey('store-row-name'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: _t(16, FontWeight.w700),
        ),
        if (unsupported) const UnsupportedTag(),
        if (store?.areaLabel != null)
          Row(
            children: [
              const Icon(
                Icons.location_on_outlined,
                size: 14,
                color: DooryColors.textSecondary,
              ),
              const SizedBox(width: 2),
              Flexible(
                child: Text(
                  store!.areaLabel!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: _t(12, FontWeight.w400, DooryColors.textSecondary),
                ),
              ),
            ],
          ),
        if (store != null) _Stats(store: store!),
        if (narrow) ...[const SizedBox(height: 8), button],
      ],
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: DooryColors.shadowCard,
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 88),
            child: Padding(
              padding: const EdgeInsetsDirectional.all(12),
              child: Row(
                children: [
                  _Logo(name: name),
                  const SizedBox(width: 12),
                  Expanded(child: details),
                  if (!narrow) ...[const SizedBox(width: 8), button],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Logo extends StatelessWidget {
  const _Logo({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '؟' : name.trim().characters.first;
    return Container(
      key: const ValueKey('store-row-logo'),
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: DooryColors.primarySubtle,
        shape: BoxShape.circle,
        border: Border.all(color: DooryColors.border),
      ),
      child: Text(letter, style: _t(24, FontWeight.w700, DooryColors.primary)),
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.store});

  final StoreModel store;

  @override
  Widget build(BuildContext context) {
    final muted = _t(12, FontWeight.w400, DooryColors.textSecondary);
    final rating = store.averageRating;
    final reviews = store.reviewsCount;
    final followers = store.followersCount;
    final parts = <InlineSpan>[
      if (rating != null) ...[
        const WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: EdgeInsetsDirectional.only(end: 2),
            child: Icon(Icons.star, size: 12, color: DooryColors.rating),
          ),
        ),
        TextSpan(text: rating.toStringAsFixed(1)),
        if (reviews != null) TextSpan(text: ' ($reviews)'),
      ],
      if (rating != null && followers != null) const TextSpan(text: ' · '),
      if (followers != null)
        TextSpan(text: '${formatCompactCount(followers)} متابع'),
    ];
    if (parts.isEmpty) return const SizedBox.shrink();
    return Text.rich(
      TextSpan(children: parts),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: muted,
    );
  }
}
