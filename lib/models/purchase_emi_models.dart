/// Sidecar plan metadata for a Purchase EMI (e.g., phone/appliance bought on
/// credit card or account EMI). Stored in app preferences separately from the
/// SQLite `accounts`/`transactions` schema so core ledger & exports stay clean.
class PurchaseEmiPlan {
  const PurchaseEmiPlan({
    required this.id,
    required this.accountId,
    required this.title,
    required this.principalAmount,
    required this.annualRatePct,
    required this.tenureMonths,
    required this.monthlyEmi,
    this.processingFee = 0.0,
    this.gstRatePct = 18.0,
    required this.purchaseDate,
    required this.firstEmiDate,
    this.categoryId,
    this.subcategory,
    this.chargesCategoryId,
    this.chargesSubcategory,
    this.extraTag,
    this.linkedTxnIds = const [],
    this.note,
    required this.createdAt,
  });

  final String id;
  final String accountId;
  final String title;
  final double principalAmount;
  final double annualRatePct;
  final int tenureMonths;
  final double monthlyEmi;
  final double processingFee;
  final double gstRatePct;
  final DateTime purchaseDate;
  final DateTime firstEmiDate;
  final String? categoryId;
  final String? subcategory;
  final String? chargesCategoryId;
  final String? chargesSubcategory;
  final String? extraTag;
  final List<String> linkedTxnIds;
  final String? note;
  final DateTime createdAt;

  PurchaseEmiPlan copyWith({
    String? id,
    String? accountId,
    String? title,
    double? principalAmount,
    double? annualRatePct,
    int? tenureMonths,
    double? monthlyEmi,
    double? processingFee,
    double? gstRatePct,
    DateTime? purchaseDate,
    DateTime? firstEmiDate,
    String? categoryId,
    String? subcategory,
    String? chargesCategoryId,
    String? chargesSubcategory,
    String? extraTag,
    List<String>? linkedTxnIds,
    String? note,
    DateTime? createdAt,
  }) =>
      PurchaseEmiPlan(
        id: id ?? this.id,
        accountId: accountId ?? this.accountId,
        title: title ?? this.title,
        principalAmount: principalAmount ?? this.principalAmount,
        annualRatePct: annualRatePct ?? this.annualRatePct,
        tenureMonths: tenureMonths ?? this.tenureMonths,
        monthlyEmi: monthlyEmi ?? this.monthlyEmi,
        processingFee: processingFee ?? this.processingFee,
        gstRatePct: gstRatePct ?? this.gstRatePct,
        purchaseDate: purchaseDate ?? this.purchaseDate,
        firstEmiDate: firstEmiDate ?? this.firstEmiDate,
        categoryId: categoryId ?? this.categoryId,
        subcategory: subcategory ?? this.subcategory,
        chargesCategoryId: chargesCategoryId ?? this.chargesCategoryId,
        chargesSubcategory: chargesSubcategory ?? this.chargesSubcategory,
        extraTag: extraTag ?? this.extraTag,
        linkedTxnIds: linkedTxnIds ?? this.linkedTxnIds,
        note: note ?? this.note,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'accountId': accountId,
        'title': title,
        'principalAmount': principalAmount,
        'annualRatePct': annualRatePct,
        'tenureMonths': tenureMonths,
        'monthlyEmi': monthlyEmi,
        'processingFee': processingFee,
        'gstRatePct': gstRatePct,
        'purchaseDateMs': purchaseDate.millisecondsSinceEpoch,
        'firstEmiDateMs': firstEmiDate.millisecondsSinceEpoch,
        if (categoryId != null) 'categoryId': categoryId,
        if (subcategory != null) 'subcategory': subcategory,
        if (chargesCategoryId != null) 'chargesCategoryId': chargesCategoryId,
        if (chargesSubcategory != null) 'chargesSubcategory': chargesSubcategory,
        if (extraTag != null && extraTag!.isNotEmpty) 'extraTag': extraTag,
        'linkedTxnIds': linkedTxnIds,
        if (note != null && note!.isNotEmpty) 'note': note,
        'createdAtMs': createdAt.millisecondsSinceEpoch,
      };

  static PurchaseEmiPlan fromJson(Map<String, dynamic> m) {
    final idsRaw = m['linkedTxnIds'];
    final ids = <String>[];
    if (idsRaw is List) {
      for (final item in idsRaw) {
        if (item is String && item.isNotEmpty) ids.add(item);
      }
    }
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    return PurchaseEmiPlan(
      id: (m['id'] as String?) ?? '',
      accountId: (m['accountId'] as String?) ?? '',
      title: (m['title'] as String?) ?? 'EMI Purchase',
      principalAmount: (m['principalAmount'] as num?)?.toDouble() ?? 0,
      annualRatePct: (m['annualRatePct'] as num?)?.toDouble() ?? 0,
      tenureMonths: ((m['tenureMonths'] as num?)?.toInt() ?? 1).clamp(1, 120),
      monthlyEmi: (m['monthlyEmi'] as num?)?.toDouble() ?? 0,
      processingFee: (m['processingFee'] as num?)?.toDouble() ?? 0,
      gstRatePct: (m['gstRatePct'] as num?)?.toDouble() ?? 18.0,
      purchaseDate: DateTime.fromMillisecondsSinceEpoch((m['purchaseDateMs'] as num?)?.toInt() ?? nowMs),
      firstEmiDate: DateTime.fromMillisecondsSinceEpoch((m['firstEmiDateMs'] as num?)?.toInt() ?? nowMs),
      categoryId: m['categoryId'] as String?,
      subcategory: m['subcategory'] as String?,
      chargesCategoryId: m['chargesCategoryId'] as String?,
      chargesSubcategory: m['chargesSubcategory'] as String?,
      extraTag: m['extraTag'] as String?,
      linkedTxnIds: ids,
      note: m['note'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch((m['createdAtMs'] as num?)?.toInt() ?? nowMs),
    );
  }
}
