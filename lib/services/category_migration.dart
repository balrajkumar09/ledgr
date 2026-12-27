import '../models/models.dart';
import 'formatters.dart';

/// Which subcategories of the source category should be included.
enum MigrationSubScope {
  /// Move all transactions in the source category (with or without subcategory).
  all,

  /// Move only transactions that have NO subcategory (`subcategory == null`).
  onlyNone,

  /// Move only transactions whose subcategory is in `sourceSubcategories`.
  specific,
}

/// How the destination subcategory is chosen for each migrated transaction.
enum MigrationTargetSubMode {
  /// Clear subcategory (`null` — assign to main target category only).
  none,

  /// Move all matched transactions into one specific subcategory name.
  specific,

  /// Preserve each transaction's original subcategory name (auto-adding missing ones to target).
  keepOriginal,
}

/// How tags on each migrated transaction are updated.
enum MigrationTagAction {
  keep,
  add,
  replace,
  remove,
}

/// Full customisable specification for a category/subcategory migration.
class CategoryMigrationPlan {
  const CategoryMigrationPlan({
    required this.type,
    required this.sourceCategoryId,
    required this.targetCategoryId,
    this.subScope = MigrationSubScope.all,
    this.sourceSubcategories = const {},
    this.targetSubMode = MigrationTargetSubMode.none,
    this.targetSubcategory,
    this.tagAction = MigrationTagAction.keep,
    this.tags = const [],
    this.dateStart,
    this.dateEndExclusive,
    this.accountIds = const {},
    this.minAmount,
    this.maxAmount,
    this.query = '',
    this.filterTags = const [],
    this.onlyUntagged = false,
    this.updateBookmarks = true,
    this.updateRecurring = true,
    this.moveBudgets = false,
    this.copySubIcons = true,
    this.deleteSourceSubcategoriesIfEmpty = false,
    this.deleteSourceCategoryIfEmpty = false,
  });

  final TxnType type;
  final String sourceCategoryId;
  final String targetCategoryId;

  final MigrationSubScope subScope;
  final Set<String> sourceSubcategories;

  final MigrationTargetSubMode targetSubMode;
  final String? targetSubcategory;

  final MigrationTagAction tagAction;
  final List<String> tags;

  // Optional narrowing filters
  final DateTime? dateStart;
  final DateTime? dateEndExclusive;
  final Set<String> accountIds;
  final double? minAmount;
  final double? maxAmount;
  final String query;
  final List<String> filterTags;
  final bool onlyUntagged;

  // Related cleanup & sync options
  final bool updateBookmarks;
  final bool updateRecurring;
  final bool moveBudgets;
  final bool copySubIcons;
  final bool deleteSourceSubcategoriesIfEmpty;
  final bool deleteSourceCategoryIfEmpty;

  bool get hasNarrowingFilters =>
      dateStart != null ||
      dateEndExclusive != null ||
      accountIds.isNotEmpty ||
      minAmount != null ||
      maxAmount != null ||
      query.trim().isNotEmpty ||
      filterTags.isNotEmpty ||
      onlyUntagged;

  bool get isSameCategory => sourceCategoryId == targetCategoryId;

  bool matchesCategoryAndSub(TxnType tType, String? catId, String? sub) {
    if (tType != type) return false;
    if (catId != sourceCategoryId) return false;
    switch (subScope) {
      case MigrationSubScope.all:
        return true;
      case MigrationSubScope.onlyNone:
        return sub == null || sub.trim().isEmpty;
      case MigrationSubScope.specific:
        if (sub == null || sub.trim().isEmpty) return false;
        return sourceSubcategories.contains(sub);
    }
  }

  String? resolveTargetSubcategory(String? oldSub) {
    switch (targetSubMode) {
      case MigrationTargetSubMode.none:
        return null;
      case MigrationTargetSubMode.specific:
        final clean = targetSubcategory?.trim();
        return (clean == null || clean.isEmpty) ? null : clean;
      case MigrationTargetSubMode.keepOriginal:
        final clean = oldSub?.trim();
        return (clean == null || clean.isEmpty) ? null : clean;
    }
  }

  String resolveTags(String oldRawTag) {
    final normalizedInput = parseTags(tags.join(','));
    switch (tagAction) {
      case MigrationTagAction.keep:
        return oldRawTag;
      case MigrationTagAction.add:
        if (normalizedInput.isEmpty) return oldRawTag;
        return joinTags([...parseTags(oldRawTag), ...normalizedInput]);
      case MigrationTagAction.replace:
        return joinTags(normalizedInput);
      case MigrationTagAction.remove:
        if (normalizedInput.isEmpty) return oldRawTag;
        final removeLower = normalizedInput.map((t) => t.toLowerCase()).toSet();
        final remaining = parseTags(oldRawTag)
            .where((t) => !removeLower.contains(t.toLowerCase()));
        return joinTags(remaining);
    }
  }
}

class TxMigrationChange {
  const TxMigrationChange({
    required this.tx,
    required this.oldCategoryId,
    required this.oldSubcategory,
    required this.oldTag,
    required this.newCategoryId,
    required this.newSubcategory,
    required this.newTag,
  });

  final Txn tx;
  final String? oldCategoryId;
  final String? oldSubcategory;
  final String oldTag;
  final String newCategoryId;
  final String? newSubcategory;
  final String newTag;

  bool get hasAnyChange =>
      oldCategoryId != newCategoryId ||
      (oldSubcategory ?? '') != (newSubcategory ?? '') ||
      oldTag != newTag;
}

class CategoryMigrationUndoState {
  const CategoryMigrationUndoState({
    required this.txChanges,
    required this.previousCategories,
    required this.previousBookmarks,
    required this.previousRecurring,
    required this.previousBudgets,
    this.deletedCategoryId,
  });

  final List<TxMigrationChange> txChanges;
  final List<Category> previousCategories;
  final List<Bookmark> previousBookmarks;
  final List<RecurringRule> previousRecurring;
  final List<Budget> previousBudgets;
  final String? deletedCategoryId;
}

class CategoryMigrationResult {
  const CategoryMigrationResult({
    required this.txCount,
    required this.bookmarkCount,
    required this.recurringCount,
    required this.budgetCount,
    required this.removedSubCount,
    required this.deletedSourceCategory,
    required this.undoState,
  });

  final int txCount;
  final int bookmarkCount;
  final int recurringCount;
  final int budgetCount;
  final int removedSubCount;
  final bool deletedSourceCategory;
  final CategoryMigrationUndoState undoState;
}

/// Computes the exact list of transaction updates that [plan] would apply.
/// Pure and side-effect free so the UI can show instant live counts & previews.
List<TxMigrationChange> previewCategoryMigration({
  required CategoryMigrationPlan plan,
  required Iterable<Txn> transactions,
}) {
  final q = plan.query.trim().toLowerCase();
  final filterTagLowers = plan.filterTags.map((t) => t.toLowerCase()).toSet();
  final out = <TxMigrationChange>[];

  for (final tx in transactions) {
    if (!plan.matchesCategoryAndSub(tx.type, tx.categoryId, tx.subcategory)) {
      continue;
    }
    if (plan.dateStart != null && tx.date.isBefore(plan.dateStart!)) continue;
    if (plan.dateEndExclusive != null && !tx.date.isBefore(plan.dateEndExclusive!)) {
      continue;
    }
    if (plan.accountIds.isNotEmpty && !plan.accountIds.contains(tx.accountId)) {
      continue;
    }
    if (plan.minAmount != null && tx.amount < plan.minAmount!) continue;
    if (plan.maxAmount != null && tx.amount > plan.maxAmount!) continue;
    if (q.isNotEmpty) {
      final hay = '${tx.note} ${tx.description} ${tx.tag}'.toLowerCase();
      if (!hay.contains(q)) continue;
    }
    if (plan.onlyUntagged && parseTags(tx.tag).isNotEmpty) continue;
    if (filterTagLowers.isNotEmpty) {
      final txTagLowers = parseTags(tx.tag).map((t) => t.toLowerCase()).toSet();
      if (!filterTagLowers.any(txTagLowers.contains)) continue;
    }

    final newSub = plan.resolveTargetSubcategory(tx.subcategory);
    final newTag = plan.resolveTags(tx.tag);
    final change = TxMigrationChange(
      tx: tx,
      oldCategoryId: tx.categoryId,
      oldSubcategory: tx.subcategory,
      oldTag: tx.tag,
      newCategoryId: plan.targetCategoryId,
      newSubcategory: newSub,
      newTag: newTag,
    );
    if (change.hasAnyChange) {
      out.add(change);
    }
  }
  return out;
}

/// Counts remaining transactions in the source category/subcategories AFTER [changes].
int remainingTxCountInSource({
  required CategoryMigrationPlan plan,
  required Iterable<Txn> allTransactions,
  required Iterable<TxMigrationChange> changes,
  bool wholeCategory = false,
}) {
  final movedIds = {for (final c in changes) c.tx.id};
  final byId = {for (final c in changes) c.tx.id: c};
  var count = 0;
  for (final tx in allTransactions) {
    final effCat = movedIds.contains(tx.id) ? byId[tx.id]!.newCategoryId : tx.categoryId;
    final effSub = movedIds.contains(tx.id) ? byId[tx.id]!.newSubcategory : tx.subcategory;
    if (wholeCategory) {
      if (tx.type == plan.type && effCat == plan.sourceCategoryId) count++;
    } else if (plan.matchesCategoryAndSub(tx.type, effCat, effSub)) {
      count++;
    }
  }
  return count;
}
