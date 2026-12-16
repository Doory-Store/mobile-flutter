import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/date_format.dart';
import '../../core/format/price_format.dart';
import '../../core/l10n/checkout_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/pdp_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_tokens.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/catalog_models.dart';
import '../../data/models/commerce_models.dart';
import '../../data/models/product_engagement_models.dart';
import '../../data/repositories/repo_result.dart';
import '../cart/cart_controller.dart';
import '../cart/cart_line_row.dart';
import '../store/store_screen.dart';
import 'pdp_mock.dart';
import '../../core/widgets/safe_network_image.dart';

/// Share options. Uses the live `share.url` / `share_text` from the product.
Future<void> showPdpShareSheet(
  BuildContext context, {
  required String? url,
  required String name,
  String? text,
}) {
  return showDoorySheet<void>(
    context,
    title: PdpStrings.shareTitle,
    scrollable: false,
    builder: (sheetContext) {
      if (url == null) {
        return const Padding(
          padding: EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
          child: Text(PdpStrings.noShareLink),
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
            child: Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: DooryTypography.label(sheetContext),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.link),
            title: const Text(PdpStrings.copyLink),
            subtitle: Text(
              url,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
            ),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: url));
              if (sheetContext.mounted) {
                Navigator.of(sheetContext).pop();
                showToast(context, PdpStrings.linkCopied);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.text_snippet_outlined),
            title: const Text(PdpStrings.copyShareText),
            onTap: () async {
              await Clipboard.setData(
                ClipboardData(text: text ?? '$name\n$url'),
              );
              if (sheetContext.mounted) {
                Navigator.of(sheetContext).pop();
                showToast(context, PdpStrings.textCopied);
              }
            },
          ),
          const SizedBox(height: 16),
        ],
      );
    },
  );
}

Future<void> showPdpCampaignSheet(BuildContext context, PdpCampaign campaign) {
  return showDoorySheet<void>(
    context,
    title: PdpStrings.campaignsTitle,
    scrollable: false,
    builder: (sheetContext) => Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            campaign.title,
            style: DooryTypography.labelStrong(sheetContext),
          ),
          const SizedBox(height: 8),
          if (campaign.detail.isNotEmpty)
            Text(campaign.detail, style: DooryTypography.body(sheetContext)),
          if (campaign.code != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
              decoration: BoxDecoration(
                color: DooryColors.primarySubtle,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: DooryColors.primary),
              ),
              child: Row(
                children: [
                  Text(
                    '${PdpStrings.campaignCode}: ',
                    style: DooryTypography.label(sheetContext),
                  ),
                  Expanded(
                    child: Text(
                      campaign.code!,
                      style: DooryTypography.labelStrong(sheetContext),
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.start,
                    ),
                  ),
                  TextButton(
                    onPressed: () async {
                      await Clipboard.setData(
                        ClipboardData(text: campaign.code!),
                      );
                      if (sheetContext.mounted) {
                        Navigator.of(sheetContext).pop();
                        showToast(context, PdpStrings.codeCopied);
                      }
                    },
                    child: const Text(PdpStrings.copyCode),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// Option boxes like Trendyol's size chips. Used inline and in the sheet.
class PdpOptionBoxes extends StatelessWidget {
  const PdpOptionBoxes({
    required this.options,
    required this.selectedId,
    required this.onSelect,
    super.key,
  });

  final List<ProductOptionModel> options;
  final int? selectedId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          _OptionBox(
            option: option,
            selected: option.id == selectedId,
            onTap: option.available ? () => onSelect(option.id) : null,
          ),
      ],
    );
  }
}

class _OptionBox extends StatelessWidget {
  const _OptionBox({required this.option, required this.selected, this.onTap});

  final ProductOptionModel option;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final disabled = onTap == null;
    return Semantics(
      selected: selected,
      button: true,
      label:
          '${option.label} ${selected ? PdpStrings.selected : PdpStrings.notSelected}',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minWidth: 56, minHeight: 44),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 14,
            vertical: 8,
          ),
          decoration: BoxDecoration(
            color: selected ? DooryColors.primarySubtle : DooryColors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? DooryColors.primary : DooryColors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                option.label,
                style: DooryTypography.labelStrong(context).copyWith(
                  color: disabled ? DooryColors.textMuted : null,
                  decoration: disabled ? TextDecoration.lineThrough : null,
                ),
              ),
              if (option.lowStock && !disabled)
                Text(
                  PdpStrings.lowStock,
                  style: DooryTypography.cardMeta(
                    context,
                    color: DooryColors.danger,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Trendyol's add-to-cart sheet: product summary, option boxes, one button.
/// Resolves to the chosen option id, or null when dismissed.
Future<int?> showPdpVariantSheet(
  BuildContext context, {
  required ProductDetailModel product,
  required int? selectedId,
}) {
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) =>
        _VariantSheet(product: product, selectedId: selectedId),
  );
}

class _VariantSheet extends StatefulWidget {
  const _VariantSheet({required this.product, required this.selectedId});

  final ProductDetailModel product;
  final int? selectedId;

  @override
  State<_VariantSheet> createState() => _VariantSheetState();
}

class _VariantSheetState extends State<_VariantSheet> {
  late int? _selected = widget.selectedId;

  /// The picked option's own price (`options[].price_syp`), else the product's.
  int? _priceFor(ProductDetailModel product) {
    for (final option in product.options) {
      if (option.id == _selected && option.priceSyp != null) {
        return option.priceSyp;
      }
    }
    return product.priceSyp;
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final photo = product.photoUrls.isEmpty ? null : product.photoUrls.first;
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (product.storeName != null)
                      Text(
                        product.storeName!,
                        style: DooryTypography.labelStrong(context),
                      ),
                    Text(
                      product.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: DooryTypography.label(context),
                    ),
                    const SizedBox(height: 6),
                    if (_priceFor(product) != null)
                      Text(
                        formatSyp(_priceFor(product)!),
                        style: DooryTypography.compactPrice(context)
                            .copyWith(color: DooryColors.primary),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(
                  width: 72,
                  height: 90,
                  child: photo == null
                      ? const ColoredBox(color: DooryColors.surfaceSubtle)
                      : SafeNetworkImage(
                          imageUrl: photo,
                          fit: BoxFit.cover,
                          memCacheWidth: 200,
                        ),
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          Text(
            PdpStrings.optionsTitle,
            style: DooryTypography.section(context),
          ),
          const SizedBox(height: 10),
          PdpOptionBoxes(
            options: product.options,
            selectedId: _selected,
            onSelect: (id) => setState(() => _selected = id),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: DooryColors.primary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: _selected == null
                ? null
                : () => Navigator.of(context).pop(_selected),
            child: const Text(PdpStrings.addToCart),
          ),
        ],
      ),
    );
  }
}

/// What the shopper picked in [showAddedToCartSheet]; null = dismissed
/// (treated as [keepShopping]).
enum AddedSheetChoice { cart, keepShopping }

/// MD-61 (design spec `_agent-tmp/specs/md61-add-to-cart-sheet.md`): the
/// product page's «تمت الإضافة» sheet, opened only after the server confirms
/// the add. «الانتقال إلى السلة» returns [AddedSheetChoice.cart] (the caller
/// opens `/cart`); «متابعة التسوق», X, swipe, scrim and back keep the shopper
/// on the page.
// BACKEND: AVAILABLE POST /carts/{public_id}/lines (the add) and the cart
// summary (item count, «مجموع المنتجات») already held by `cartProvider`.
Future<AddedSheetChoice?> showAddedToCartSheet(
  BuildContext context, {
  required ProductDetailModel product,
  ProductOptionModel? option,
  int quantity = 1,
}) {
  final title = ShopStrings.addedToCart(quantity);
  HapticFeedback.lightImpact();
  SemanticsService.sendAnnouncement(View.of(context), title, TextDirection.rtl);
  return showModalBottomSheet<AddedSheetChoice>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    isDismissible: true,
    enableDrag: true,
    builder: (sheetContext) =>
        _AddedToCartSheet(product: product, option: option, quantity: quantity),
  );
}

class _AddedToCartSheet extends ConsumerWidget {
  const _AddedToCartSheet({
    required this.product,
    required this.option,
    required this.quantity,
  });

  final ProductDetailModel product;
  final ProductOptionModel? option;
  final int quantity;

  static const _chipMaxWidth = 160.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tokens = DooryTokens.of(context);
    final summary = ref.watch(cartProvider.select((s) => s.summary));
    // MD-62: the line just added (same product and option), live from the
    // cart, so the stepper and the price follow quantity changes.
    final line = ref.watch(
      cartProvider.select((s) {
        for (final l in s.snapshot.lines) {
          if (l.sameItem(product.id, option?.id)) return l;
        }
        return null;
      }),
    );
    final busy = ref.watch(
      cartProvider.select(
        (s) => line != null && s.busyLineIds.contains(line.id),
      ),
    );
    final title = ShopStrings.addedToCart(quantity);
    final photo = product.photoUrls.isEmpty ? null : product.photoUrls.first;
    final unitPrice = option?.priceSyp ?? product.priceSyp;
    // The picked option's (or product's) price × the line's live quantity.
    final price = unitPrice == null
        ? line?.lineTotalSyp
        : unitPrice * (line?.quantity ?? quantity);
    final secondary = DooryColors.textSecondary;
    Widget placeholder() => ColoredBox(
      color: tokens.surfaceSubtle,
      child: const Center(
        child: Icon(
          Icons.image_outlined,
          size: 28,
          color: DooryColors.textMuted,
        ),
      ),
    );
    Widget chip(String text, Key key) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _chipMaxWidth),
      child: DecoratedBox(
        key: key,
        decoration: BoxDecoration(
          color: tokens.surfaceSubtle,
          borderRadius: BorderRadius.circular(tokens.radiusChip),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 8,
            vertical: 2,
          ),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: DooryTypography.cardMeta(context, color: secondary),
          ),
        ),
      ),
    );
    final productLabel = [
      ?product.storeName,
      product.name,
      ?option?.label,
      if (price != null) formatSyp(price),
    ].join('، ');

    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: SingleChildScrollView(
        key: addedToCartSheetKey,
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Icon(
                      Icons.check_circle_rounded,
                      size: 24,
                      color: tokens.success,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: DooryTypography.labelStrong(context).copyWith(
                        fontSize: 16,
                        height: 24 / 16,
                        fontWeight: FontWeight.w600,
                        color: DooryColors.textPrimary,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: IconButton(
                      key: addedToCartCloseKey,
                      padding: EdgeInsetsDirectional.zero,
                      tooltip: DooryStrings.close,
                      icon: Icon(Icons.close, size: 24, color: secondary),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            MergeSemantics(
              child: Semantics(
                label: productLabel,
                child: ExcludeSemantics(
                  child: Row(
                    key: addedToCartProductKey,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 72,
                          height: 90,
                          child: photo == null
                              ? placeholder()
                              : SafeNetworkImage(
                                  imageUrl: photo,
                                  fit: BoxFit.cover,
                                  memCacheWidth: 200,
                                  errorWidget: (context, url, error) =>
                                      placeholder(),
                                ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (product.storeName != null)
                              Text(
                                product.storeName!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: DooryTypography.labelStrong(context),
                              ),
                            Text(
                              product.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: DooryTypography.label(context),
                            ),
                            if (option != null) ...[
                              const SizedBox(height: 6),
                              chip(option!.label, addedToCartOptionKey),
                            ],
                            if (price != null) ...[
                              const SizedBox(height: 6),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  formatSyp(price),
                                  key: addedToCartPriceKey,
                                  style: DooryTypography.compactPrice(context)
                                      .copyWith(color: tokens.cardPrice),
                                ),
                              ),
                              if (product.priceIsEstimate)
                                Text(
                                  DooryStrings.estimate,
                                  style: DooryTypography.cardMeta(
                                    context,
                                    color: secondary,
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            // MD-62: the cart page's «+ n −» pill on the line just added;
            // same path as the cart (setQuantity → PATCH line, 1–99).
            if (line != null) ...[
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 84),
                child: Row(
                  key: addedToCartStepperRowKey,
                  children: [
                    Expanded(
                      child: Text(
                        DooryStrings.quantity,
                        style: DooryTypography.label(context)
                            .copyWith(color: secondary),
                      ),
                    ),
                    CartLineStepper(line: line, busy: busy),
                  ],
                ),
              ),
            ],
            if (summary.itemCount > 0) ...[
              const SizedBox(height: 12),
              MergeSemantics(
                child: Container(
                  key: addedToCartTotalKey,
                  padding: const EdgeInsetsDirectional.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: tokens.surfaceSubtle,
                    borderRadius: BorderRadius.circular(tokens.radiusCard),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          CartStrings.itemsTotal(summary.itemCount),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.label(context)
                              .copyWith(color: secondary),
                        ),
                      ),
                      if (summary.itemsTotalSyp != null) ...[
                        const SizedBox(width: 12),
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerEnd,
                            child: Text(
                              formatSyp(summary.itemsTotalSyp!),
                              style: DooryTypography.labelStrong(context)
                                  .copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: DooryColors.textPrimary,
                                  ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: FilledButton.icon(
                key: addedToCartGoKey,
                style: FilledButton.styleFrom(
                  backgroundColor: DooryColors.primary,
                  foregroundColor: DooryColors.textOnStrong,
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () =>
                    Navigator.of(context).pop(AddedSheetChoice.cart),
                icon: const Icon(Icons.shopping_cart_outlined, size: 20),
                label: const Text(PdpStrings.goToCart),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 48,
              child: OutlinedButton(
                key: addedToCartContinueKey,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                onPressed: () =>
                    Navigator.of(context).pop(AddedSheetChoice.keepShopping),
                child: const Text(DooryStrings.continueShopping),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Test keys of [showAddedToCartSheet].
const addedToCartSheetKey = ValueKey<String>('added-to-cart-sheet');
const addedToCartCloseKey = ValueKey<String>('added-to-cart-close');
const addedToCartProductKey = ValueKey<String>('added-to-cart-product');
const addedToCartOptionKey = ValueKey<String>('added-to-cart-option');
const addedToCartStepperRowKey = ValueKey<String>('added-to-cart-stepper');
const addedToCartPriceKey = ValueKey<String>('added-to-cart-price');
const addedToCartTotalKey = ValueKey<String>('added-to-cart-total');
const addedToCartGoKey = ValueKey<String>('added-to-cart-go');
const addedToCartContinueKey = ValueKey<String>('added-to-cart-continue');

class PdpQuestionCard extends StatefulWidget {
  const PdpQuestionCard({
    required this.question,
    this.sellerName,
    this.width,
    super.key,
  });

  final PdpQuestion question;
  final String? sellerName;
  final double? width;

  @override
  State<PdpQuestionCard> createState() => _PdpQuestionCardState();
}

class _PdpQuestionCardState extends State<PdpQuestionCard> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final q = widget.question;
    return Container(
      width: widget.width,
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: DooryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  q.author,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DooryTypography.labelStrong(context),
                ),
              ),
              Text(q.date, style: DooryTypography.cardMeta(context)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            q.question,
            maxLines: _open ? null : 2,
            overflow: _open ? TextOverflow.visible : TextOverflow.ellipsis,
            style: DooryTypography.body(context),
          ),
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsetsDirectional.symmetric(vertical: 6),
              child: Text(
                _open ? PdpStrings.showLess : PdpStrings.showMore,
                style: DooryTypography.label(context)
                    .copyWith(color: DooryColors.primary),
              ),
            ),
          ),
          if (q.answer != null)
            PdpSellerReply(
              title: widget.sellerName ?? PdpStrings.sellerAnswer,
              text: q.answer!,
              maxLines: _open ? null : 2,
            ),
        ],
      ),
    );
  }
}

/// The seller's grey reply box: the «أسئلة وأجوبة» answer, reused under
/// reviews (`seller_reply`, MD-34) with a start [indent].
class PdpSellerReply extends StatelessWidget {
  const PdpSellerReply({
    required this.title,
    required this.text,
    this.maxLines,
    this.indent = 0,
    this.date,
    super.key,
  });

  final String title;
  final String text;
  final int? maxLines;
  final double indent;

  /// Shown at the end of the title row (left in Arabic), e.g. the review's
  /// `seller_replied_at` (MD-65).
  final String? date;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: EdgeInsetsDirectional.only(start: indent),
      padding: const EdgeInsetsDirectional.all(10),
      decoration: BoxDecoration(
        color: DooryColors.surfaceSubtle,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (date == null)
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: DooryTypography.labelStrong(context),
                  ),
                )
              else ...[
                Text(
                  title,
                  maxLines: 1,
                  style: DooryTypography.labelStrong(context),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    date!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: DooryTypography.cardMeta(context),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            text,
            maxLines: maxLines,
            overflow: maxLines == null
                ? TextOverflow.visible
                : TextOverflow.ellipsis,
            style: DooryTypography.label(context),
          ),
        ],
      ),
    );
  }
}

Future<void> showPdpQuestionsSheet(
  BuildContext context, {
  required List<PdpQuestion> questions,
  String? sellerName,
  VoidCallback? onAsk,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    PdpStrings.questionsTitle,
                    style: DooryTypography.section(context),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              controller: controller,
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
              itemCount: questions.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (context, index) => PdpQuestionCard(
                question: questions[index],
                sellerName: sellerName,
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 12),
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: onAsk,
                icon: const Icon(Icons.help_outline),
                label: const Text(PdpStrings.askQuestion),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

/// «اسأل البائع» sheet (MD-36): a text field with a counter (backend max
/// 500) and send. [submit] posts the question; a new question is `pending`
/// moderation, so the sheet says it will appear after review. [onSent] runs
/// after a successful post (refresh the list). The sign-in gate is the
/// caller's (a guest never reaches this sheet).
Future<void> showPdpAskSheet(
  BuildContext context, {
  required Future<RepoResult<SubmittedQuestion>> Function(String text) submit,
  VoidCallback? onSent,
}) {
  return showDoorySheet<void>(
    context,
    title: PdpStrings.askQuestion,
    builder: (sheetContext) => _AskForm(submit: submit, onSent: onSent),
  );
}

class _AskForm extends StatefulWidget {
  const _AskForm({required this.submit, this.onSent});

  final Future<RepoResult<SubmittedQuestion>> Function(String text) submit;
  final VoidCallback? onSent;

  @override
  State<_AskForm> createState() => _AskFormState();
}

class _AskFormState extends State<_AskForm> {
  final _field = TextEditingController();
  bool _sending = false;
  SubmittedQuestion? _sent;
  String? _error;

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _field.text.trim();
    if (text.isEmpty || text.length > QuestionLimits.questionMax) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final result = await widget.submit(text);
    if (!mounted) return;
    switch (result) {
      case RepoOk(:final data):
        setState(() {
          _sending = false;
          _sent = data;
        });
        widget.onSent?.call();
      case RepoRejected(:final message):
        setState(() {
          _sending = false;
          _error = message;
        });
      case RepoUnavailable(:final message):
        setState(() {
          _sending = false;
          _error = message ?? DooryStrings.unavailable;
        });
      case RepoNotFound():
        setState(() {
          _sending = false;
          _error = DooryStrings.unavailable;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sent;
    if (sent != null) {
      return Padding(
        key: const ValueKey('pdp-ask-sent'),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              sent.pending
                  ? Icons.hourglass_top_rounded
                  : Icons.check_circle_outline,
              size: 40,
              color: sent.pending ? DooryColors.textMuted : DooryColors.success,
            ),
            const SizedBox(height: 8),
            Text(
              sent.pending
                  ? PdpStrings.questionPending
                  : PdpStrings.questionPublished,
              key: ValueKey(
                sent.pending ? 'pdp-ask-pending' : 'pdp-ask-published',
              ),
              textAlign: TextAlign.center,
              style: DooryTypography.label(context),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(DooryStrings.close),
            ),
          ],
        ),
      );
    }
    final length = _field.text.trim().length;
    final tooLong = length > QuestionLimits.questionMax;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('pdp-ask-field'),
            controller: _field,
            enabled: !_sending,
            minLines: 3,
            maxLines: 5,
            maxLength: QuestionLimits.questionMax,
            // The counter turns to the error colour past the limit; sending
            // is blocked instead of silently cutting the text.
            maxLengthEnforcement: MaxLengthEnforcement.none,
            decoration: InputDecoration(
              hintText: PdpStrings.questionHint,
              errorText: tooLong ? PdpStrings.questionTooLong : null,
            ),
            onChanged: (_) => setState(() => _error = null),
          ),
          if (_error != null) ...[
            Row(
              key: const ValueKey('pdp-ask-error'),
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 18,
                  color: DooryColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(_error!, style: DooryTypography.label(context)),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ] else
            const SizedBox(height: 8),
          FilledButton(
            key: const ValueKey('pdp-ask-submit'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _sending || length == 0 || tooLong ? null : _send,
            child: _sending
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(PdpStrings.sendQuestion),
          ),
        ],
      ),
    );
  }
}

/// «الإبلاغ عن هذا المنتج»: a reason, optional details and send. [submit]
/// posts the report; the sheet then confirms it was received. The sign-in
/// gate is the caller's; [onNeedsLogin] runs after a 401 closes the sheet.
Future<void> showPdpReportSheet(
  BuildContext context, {
  required Future<ReportOutcome> Function(String reason, String? details)
  submit,
  required VoidCallback onNeedsLogin,
}) {
  return showDoorySheet<void>(
    context,
    title: ShopStrings.reportListing,
    builder: (sheetContext) =>
        _ReportForm(submit: submit, onNeedsLogin: onNeedsLogin),
  );
}

class _ReportForm extends StatefulWidget {
  const _ReportForm({required this.submit, required this.onNeedsLogin});

  final Future<ReportOutcome> Function(String reason, String? details) submit;
  final VoidCallback onNeedsLogin;

  @override
  State<_ReportForm> createState() => _ReportFormState();
}

class _ReportFormState extends State<_ReportForm> {
  final _details = TextEditingController();
  String? _reason;
  bool _sending = false;
  bool _sent = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final reason = _reason;
    if (reason == null || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final text = _details.text.trim();
    // MD-44: whatever submit does (throws, hangs, fails), the spinner ends.
    ReportOutcome outcome;
    try {
      outcome = await widget
          .submit(reason, text.isEmpty ? null : text)
          .timeout(ReportLimits.timeout + const Duration(seconds: 1));
    } on TimeoutException {
      outcome = const ReportFailed(PdpStrings.reportTimeout);
    } catch (_) {
      outcome = const ReportFailed(PdpStrings.reportFailed);
    }
    if (!mounted) return;
    if (outcome is ReportNeedsLogin) {
      Navigator.of(context).pop();
      widget.onNeedsLogin();
      return;
    }
    setState(() {
      _sending = false;
      switch (outcome) {
        case ReportSent():
          _sent = true;
        case ReportFailed(:final message):
          _error = message;
        case ReportNeedsLogin():
          break;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return Padding(
        key: const ValueKey('pdp-report-sent'),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.check_circle_outline,
              size: 40,
              color: DooryColors.success,
            ),
            const SizedBox(height: 8),
            Text(
              PdpStrings.reportSent,
              textAlign: TextAlign.center,
              style: DooryTypography.label(context),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text(DooryStrings.close),
            ),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            PdpStrings.reportReasonLabel,
            style: DooryTypography.labelStrong(context),
          ),
          for (final reason in PdpStrings.reportReasons)
            InkWell(
              key: ValueKey('pdp-report-reason-$reason'),
              onTap: _sending ? null : () => setState(() => _reason = reason),
              child: Padding(
                padding: const EdgeInsetsDirectional.symmetric(vertical: 10),
                child: Row(
                  children: [
                    Icon(
                      _reason == reason
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      size: 20,
                      color: _reason == reason
                          ? DooryColors.primary
                          : DooryColors.textMuted,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        reason,
                        style: DooryTypography.label(context),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 4),
          TextField(
            key: const ValueKey('pdp-report-details'),
            controller: _details,
            enabled: !_sending,
            minLines: 2,
            maxLines: 4,
            maxLength: ReportLimits.detailsMax,
            decoration: const InputDecoration(
              hintText: PdpStrings.reportDetailsHint,
            ),
          ),
          if (_error != null) ...[
            Row(
              key: const ValueKey('pdp-report-error'),
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 18,
                  color: DooryColors.textSecondary,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(_error!, style: DooryTypography.label(context)),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
          FilledButton(
            key: const ValueKey('pdp-report-submit'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: _reason == null || _sending ? null : _send,
            child: _sending
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(PdpStrings.sendReport),
          ),
        ],
      ),
    );
  }
}

/// All reviews with a star filter that works in place.
Future<void> showPdpReviewsSheet(
  BuildContext context, {
  required List<Review> reviews,
  required double? averageRating,
  required int reviewsCount,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (sheetContext) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.9,
      maxChildSize: 0.95,
      builder: (context, controller) => _ReviewsSheet(
        reviews: reviews,
        averageRating: averageRating,
        reviewsCount: reviewsCount,
        controller: controller,
      ),
    ),
  );
}

class _ReviewsSheet extends StatefulWidget {
  const _ReviewsSheet({
    required this.reviews,
    required this.averageRating,
    required this.reviewsCount,
    required this.controller,
  });

  final List<Review> reviews;
  final double? averageRating;
  final int reviewsCount;
  final ScrollController controller;

  @override
  State<_ReviewsSheet> createState() => _ReviewsSheetState();
}

class _ReviewsSheetState extends State<_ReviewsSheet> {
  int? _stars;

  @override
  Widget build(BuildContext context) {
    final filtered = [
      for (final review in widget.reviews)
        if (_stars == null || review.rating == _stars) review,
    ];
    final average = widget.averageRating;
    return ListView(
      controller: widget.controller,
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                PdpStrings.reviewsTitle,
                style: DooryTypography.section(context),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (average != null)
          Row(
            children: [
              Text(
                average.toStringAsFixed(1),
                style: DooryTypography.page(context),
              ),
              const SizedBox(width: 8),
              StarsRow(rating: average, size: 16),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  PdpStrings.ratingsCount(widget.reviewsCount),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DooryTypography.label(context),
                ),
              ),
            ],
          ),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _FilterChip(
                label: PdpStrings.allStars,
                selected: _stars == null,
                onTap: () => setState(() => _stars = null),
              ),
              for (var s = 5; s >= 1; s--)
                _FilterChip(
                  label: PdpStrings.stars(s),
                  icon: Icons.star_rounded,
                  selected: _stars == s,
                  onTap: () => setState(() => _stars = s),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.symmetric(vertical: 32),
            child: Center(
              child: Text(
                PdpStrings.noReviewsForFilter,
                style: DooryTypography.label(context),
              ),
            ),
          )
        else
          for (final review in filtered)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 12),
              child: PdpReviewCard(review: review),
            ),
      ],
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: FilterChip(
        avatar: icon == null
            ? null
            : Icon(icon, size: 16, color: DooryColors.rating),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: DooryColors.primarySubtle,
        side: BorderSide(
          color: selected ? DooryColors.primary : DooryColors.border,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }
}

/// One review. In the PDP rail every card has the same [width] and [height]
/// (MD-65, like Trendyol): the comment takes the room the other rows leave
/// and ends with «…». The reviews sheet passes neither and shows everything.
class PdpReviewCard extends StatelessWidget {
  const PdpReviewCard({
    required this.review,
    this.width,
    this.height,
    super.key,
  });

  /// The fixed size of every card in the PDP reviews rail (MD-65).
  static const railWidth = 260.0;
  static const railHeight = 230.0;

  final Review review;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final fixed = height != null;
    final truncate = fixed || width != null;
    final comment = review.comment;
    final repliedAt = review.sellerRepliedAt;
    return Container(
      width: width,
      height: height,
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: DooryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              StarsRow(rating: review.rating, size: 14),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  formatDate(review.createdAt),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: DooryTypography.cardMeta(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            review.authorName,
            maxLines: truncate ? 1 : null,
            overflow: truncate ? TextOverflow.ellipsis : null,
            style: DooryTypography.labelStrong(context),
          ),
          if (comment != null) ...[
            const SizedBox(height: 4),
            if (fixed)
              Expanded(
                child: _FittedComment(
                  key: ValueKey('pdp-review-comment-${review.id}'),
                  text: comment,
                  style: DooryTypography.body(context),
                ),
              )
            else
              Text(
                comment,
                maxLines: truncate ? 3 : null,
                overflow: truncate ? TextOverflow.ellipsis : null,
                style: DooryTypography.body(context),
              ),
          ] else if (fixed)
            const Spacer(),
          // BACKEND: AVAILABLE GET /products/{id}/reviews → seller_reply and
          // seller_replied_at; shown only when the review has a reply.
          if (review.sellerReply != null) ...[
            const SizedBox(height: 8),
            PdpSellerReply(
              key: ValueKey('pdp-review-reply-${review.id}'),
              title: PdpStrings.sellerReply,
              date: repliedAt == null ? null : formatDate(repliedAt),
              text: review.sellerReply!,
              maxLines: truncate ? 2 : null,
              indent: 12,
            ),
          ],
        ],
      ),
    );
  }
}

/// A comment in a fixed-height review card: as many whole lines as fit the
/// room left, then «…» (MD-65).
class _FittedComment extends StatelessWidget {
  const _FittedComment({required this.text, required this.style, super.key});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final effective = DefaultTextStyle.of(context).style.merge(style);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(text: 'ا', style: effective),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout();
        final lineHeight = painter.height;
        painter.dispose();
        final lines = lineHeight <= 0
            ? 1
            : (constraints.maxHeight / lineHeight).floor();
        if (lines < 1) return const SizedBox.shrink();
        return Text(
          text,
          maxLines: lines,
          overflow: TextOverflow.ellipsis,
          style: style,
        );
      },
    );
  }
}
