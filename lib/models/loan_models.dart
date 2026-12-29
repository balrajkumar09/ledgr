/// Interest calculation method for a Loan account.
enum LoanInterestMode {
  /// Standard Indian bank loan: interest = remaining principal * (rate / 1200).
  reducingMonthly,
  /// Flat annual interest: interest = original principal * (rate / 1200).
  flatAnnual,
  /// No automatic interest estimation; user posts interest or syncs balance manually.
  manualOnly,
}

extension LoanInterestModeMeta on LoanInterestMode {
  String get label => switch (this) {
        LoanInterestMode.reducingMonthly => 'Reducing Balance (Monthly)',
        LoanInterestMode.flatAnnual => 'Flat Rate (Original Principal)',
        LoanInterestMode.manualOnly => 'Manual Only',
      };

  String get shortLabel => switch (this) {
        LoanInterestMode.reducingMonthly => 'Reducing',
        LoanInterestMode.flatAnnual => 'Flat',
        LoanInterestMode.manualOnly => 'Manual',
      };

  static LoanInterestMode fromName(String? raw) {
    for (final m in LoanInterestMode.values) {
      if (m.name == raw) return m;
    }
    return LoanInterestMode.reducingMonthly;
  }
}

/// Historical interest rate entry — supports floating / repo-rate changes
/// without altering past transactions.
class LoanRateChange {
  const LoanRateChange({
    required this.effectiveDate,
    required this.annualRatePct,
    this.note,
  });

  final DateTime effectiveDate;
  final double annualRatePct;
  final String? note;

  LoanRateChange copyWith({
    DateTime? effectiveDate,
    double? annualRatePct,
    String? note,
  }) =>
      LoanRateChange(
        effectiveDate: effectiveDate ?? this.effectiveDate,
        annualRatePct: annualRatePct ?? this.annualRatePct,
        note: note ?? this.note,
      );

  Map<String, Object?> toJson() => {
        'effectiveDateMs': effectiveDate.millisecondsSinceEpoch,
        'annualRatePct': annualRatePct,
        if (note != null && note!.isNotEmpty) 'note': note,
      };

  static LoanRateChange fromJson(Map<String, dynamic> m) => LoanRateChange(
        effectiveDate: DateTime.fromMillisecondsSinceEpoch(
          (m['effectiveDateMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
        ),
        annualRatePct: (m['annualRatePct'] as num?)?.toDouble() ?? 0.0,
        note: m['note'] as String?,
      );
}

/// Optional sidecar metadata linked to a built-in `AccountGroup.loan` account.
/// Stored separately from SQLite `accounts`/`transactions` so core ledger math
/// and Money Manager backups remain 100% untouched.
class LoanMeta {
  const LoanMeta({
    required this.accountId,
    this.originalPrincipal = 0,
    this.sanctionedAmount = 0,
    required this.startDate,
    this.emiAmount = 0,
    this.dueDay = 5,
    this.defaultPayAccountId,
    this.disbursementAccountId,
    this.interestAccountId,
    this.interestCategoryId,
    this.interestSubcategory,
    this.interestMode = LoanInterestMode.reducingMonthly,
    this.tenureMonths,
    this.paidEmiCountOffset = 0,
    this.enableDueAlert = true,
    this.alertDaysBefore = 5,
    this.rateHistory = const [],
    this.note,
  });

  final String accountId;
  /// Baseline principal already disbursed prior to logging disbursement txns here.
  final double originalPrincipal;
  /// Total approved/sanctioned loan limit (e.g. Home Loan ₹50L). 0 = not tracked.
  final double sanctionedAmount;
  final DateTime startDate;
  final double emiAmount;
  final int dueDay;
  final String? defaultPayAccountId;
  final String? disbursementAccountId;
  final String? interestAccountId;
  final String? interestCategoryId;
  final String? interestSubcategory;
  final LoanInterestMode interestMode;
  final int? tenureMonths;
  /// Number of EMIs already paid before tracking started in Ledgr (shifts EMI # labels).
  final int paidEmiCountOffset;
  final bool enableDueAlert;
  final int alertDaysBefore;
  final List<LoanRateChange> rateHistory;
  final String? note;

  /// Chronologically sorted copy of rate history.
  List<LoanRateChange> get sortedRates {
    final copy = List<LoanRateChange>.from(rateHistory)
      ..sort((a, b) => a.effectiveDate.compareTo(b.effectiveDate));
    return copy;
  }

  LoanMeta copyWith({
    String? accountId,
    double? originalPrincipal,
    double? sanctionedAmount,
    DateTime? startDate,
    double? emiAmount,
    int? dueDay,
    String? defaultPayAccountId,
    bool clearDefaultPayAccountId = false,
    String? disbursementAccountId,
    bool clearDisbursementAccountId = false,
    String? interestAccountId,
    bool clearInterestAccountId = false,
    String? interestCategoryId,
    bool clearInterestCategoryId = false,
    String? interestSubcategory,
    bool clearInterestSubcategory = false,
    LoanInterestMode? interestMode,
    int? tenureMonths,
    bool clearTenureMonths = false,
    int? paidEmiCountOffset,
    bool? enableDueAlert,
    int? alertDaysBefore,
    List<LoanRateChange>? rateHistory,
    String? note,
    bool clearNote = false,
  }) =>
      LoanMeta(
        accountId: accountId ?? this.accountId,
        originalPrincipal: originalPrincipal ?? this.originalPrincipal,
        sanctionedAmount: sanctionedAmount ?? this.sanctionedAmount,
        startDate: startDate ?? this.startDate,
        emiAmount: emiAmount ?? this.emiAmount,
        dueDay: (dueDay ?? this.dueDay).clamp(1, 31),
        defaultPayAccountId: clearDefaultPayAccountId
            ? null
            : (defaultPayAccountId ?? this.defaultPayAccountId),
        disbursementAccountId: clearDisbursementAccountId
            ? null
            : (disbursementAccountId ?? this.disbursementAccountId),
        interestAccountId: clearInterestAccountId
            ? null
            : (interestAccountId ?? this.interestAccountId),
        interestCategoryId: clearInterestCategoryId
            ? null
            : (interestCategoryId ?? this.interestCategoryId),
        interestSubcategory: clearInterestSubcategory
            ? null
            : (interestSubcategory ?? this.interestSubcategory),
        interestMode: interestMode ?? this.interestMode,
        tenureMonths: clearTenureMonths ? null : (tenureMonths ?? this.tenureMonths),
        paidEmiCountOffset: (paidEmiCountOffset ?? this.paidEmiCountOffset).clamp(0, 1000),
        enableDueAlert: enableDueAlert ?? this.enableDueAlert,
        alertDaysBefore: (alertDaysBefore ?? this.alertDaysBefore).clamp(1, 15),
        rateHistory: rateHistory ?? this.rateHistory,
        note: clearNote ? null : (note ?? this.note),
      );

  Map<String, Object?> toJson() => {
        'accountId': accountId,
        'originalPrincipal': originalPrincipal,
        if (sanctionedAmount > 0) 'sanctionedAmount': sanctionedAmount,
        'startDateMs': startDate.millisecondsSinceEpoch,
        'emiAmount': emiAmount,
        'dueDay': dueDay,
        if (defaultPayAccountId != null) 'defaultPayAccountId': defaultPayAccountId,
        if (disbursementAccountId != null) 'disbursementAccountId': disbursementAccountId,
        if (interestAccountId != null) 'interestAccountId': interestAccountId,
        if (interestCategoryId != null) 'interestCategoryId': interestCategoryId,
        if (interestSubcategory != null) 'interestSubcategory': interestSubcategory,
        'interestMode': interestMode.name,
        if (tenureMonths != null) 'tenureMonths': tenureMonths,
        if (paidEmiCountOffset > 0) 'paidEmiCountOffset': paidEmiCountOffset,
        'enableDueAlert': enableDueAlert,
        'alertDaysBefore': alertDaysBefore,
        'rateHistory': sortedRates.map((r) => r.toJson()).toList(),
        if (note != null && note!.isNotEmpty) 'note': note,
      };

  static LoanMeta fromJson(Map<String, dynamic> m) {
    final ratesRaw = m['rateHistory'];
    final rates = <LoanRateChange>[];
    if (ratesRaw is List) {
      for (final item in ratesRaw) {
        if (item is Map) {
          rates.add(LoanRateChange.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return LoanMeta(
      accountId: (m['accountId'] as String?) ?? '',
      originalPrincipal: (m['originalPrincipal'] as num?)?.toDouble() ?? 0,
      sanctionedAmount: (m['sanctionedAmount'] as num?)?.toDouble() ?? 0,
      startDate: DateTime.fromMillisecondsSinceEpoch(
        (m['startDateMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      ),
      emiAmount: (m['emiAmount'] as num?)?.toDouble() ?? 0,
      dueDay: ((m['dueDay'] as num?)?.toInt() ?? 5).clamp(1, 31),
      defaultPayAccountId: m['defaultPayAccountId'] as String?,
      disbursementAccountId: m['disbursementAccountId'] as String?,
      interestAccountId: m['interestAccountId'] as String?,
      interestCategoryId: m['interestCategoryId'] as String?,
      interestSubcategory: m['interestSubcategory'] as String?,
      interestMode: LoanInterestModeMeta.fromName(m['interestMode'] as String?),
      tenureMonths: (m['tenureMonths'] as num?)?.toInt(),
      paidEmiCountOffset: ((m['paidEmiCountOffset'] as num?)?.toInt() ?? 0).clamp(0, 1000),
      enableDueAlert: (m['enableDueAlert'] as bool?) ?? true,
      alertDaysBefore: ((m['alertDaysBefore'] as num?)?.toInt() ?? 5).clamp(1, 15),
      rateHistory: rates,
      note: m['note'] as String?,
    );
  }
}
