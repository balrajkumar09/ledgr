/// Sidecar metadata for an Investments account (`AccountGroup.investment`
/// or a custom group named "Investments"/"Investment").
/// Keeps default source/withdraw banks without modifying the SQLite schema.
class InvestmentMeta {
  const InvestmentMeta({
    required this.accountId,
    this.defaultSourceAccountId,
    this.defaultWithdrawAccountId,
    this.note,
  });

  final String accountId;
  final String? defaultSourceAccountId;
  final String? defaultWithdrawAccountId;
  final String? note;

  InvestmentMeta copyWith({
    String? accountId,
    String? defaultSourceAccountId,
    bool clearDefaultSourceAccountId = false,
    String? defaultWithdrawAccountId,
    bool clearDefaultWithdrawAccountId = false,
    String? note,
  }) =>
      InvestmentMeta(
        accountId: accountId ?? this.accountId,
        defaultSourceAccountId: clearDefaultSourceAccountId
            ? null
            : (defaultSourceAccountId ?? this.defaultSourceAccountId),
        defaultWithdrawAccountId: clearDefaultWithdrawAccountId
            ? null
            : (defaultWithdrawAccountId ?? this.defaultWithdrawAccountId),
        note: note ?? this.note,
      );

  Map<String, Object?> toJson() => {
        'accountId': accountId,
        if (defaultSourceAccountId != null) 'defaultSourceAccountId': defaultSourceAccountId,
        if (defaultWithdrawAccountId != null) 'defaultWithdrawAccountId': defaultWithdrawAccountId,
        if (note != null && note!.isNotEmpty) 'note': note,
      };

  static InvestmentMeta fromJson(Map<String, dynamic> m) => InvestmentMeta(
        accountId: (m['accountId'] as String?) ?? '',
        defaultSourceAccountId: m['defaultSourceAccountId'] as String?,
        defaultWithdrawAccountId: m['defaultWithdrawAccountId'] as String?,
        note: m['note'] as String?,
      );
}

/// Sidecar record linking an SIP inside an Investments account to its
/// underlying `RecurringRule` (synced 1:1) plus any manually attached
/// historical transaction IDs.
class InvestmentSipPlan {
  const InvestmentSipPlan({
    required this.id,
    required this.accountId,
    required this.title,
    required this.recurringRuleId,
    this.linkedHistoricalTxnIds = const [],
    this.note,
    this.isStopped = false,
    this.stoppedAt,
    this.stoppedAfterCount,
    this.stoppedTotalAmount,
    required this.createdAt,
  });

  final String id;
  final String accountId;
  final String title;
  final String recurringRuleId;
  final List<String> linkedHistoricalTxnIds;
  final String? note;
  final bool isStopped;
  final DateTime? stoppedAt;
  final int? stoppedAfterCount;
  final double? stoppedTotalAmount;
  final DateTime createdAt;

  InvestmentSipPlan copyWith({
    String? id,
    String? accountId,
    String? title,
    String? recurringRuleId,
    bool clearRecurringRuleId = false,
    List<String>? linkedHistoricalTxnIds,
    String? note,
    bool? isStopped,
    DateTime? stoppedAt,
    bool clearStoppedAt = false,
    int? stoppedAfterCount,
    bool clearStoppedAfterCount = false,
    double? stoppedTotalAmount,
    bool clearStoppedTotalAmount = false,
    DateTime? createdAt,
  }) =>
      InvestmentSipPlan(
        id: id ?? this.id,
        accountId: accountId ?? this.accountId,
        title: title ?? this.title,
        recurringRuleId: clearRecurringRuleId ? '' : (recurringRuleId ?? this.recurringRuleId),
        linkedHistoricalTxnIds: linkedHistoricalTxnIds ?? this.linkedHistoricalTxnIds,
        note: note ?? this.note,
        isStopped: isStopped ?? this.isStopped,
        stoppedAt: clearStoppedAt ? null : (stoppedAt ?? this.stoppedAt),
        stoppedAfterCount: clearStoppedAfterCount ? null : (stoppedAfterCount ?? this.stoppedAfterCount),
        stoppedTotalAmount: clearStoppedTotalAmount ? null : (stoppedTotalAmount ?? this.stoppedTotalAmount),
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'accountId': accountId,
        'title': title,
        'recurringRuleId': recurringRuleId,
        'linkedHistoricalTxnIds': linkedHistoricalTxnIds,
        if (note != null && note!.isNotEmpty) 'note': note,
        if (isStopped) 'isStopped': true,
        if (stoppedAt != null) 'stoppedAtMs': stoppedAt!.millisecondsSinceEpoch,
        if (stoppedAfterCount != null) 'stoppedAfterCount': stoppedAfterCount,
        if (stoppedTotalAmount != null) 'stoppedTotalAmount': stoppedTotalAmount,
        'createdAtMs': createdAt.millisecondsSinceEpoch,
      };

  static InvestmentSipPlan fromJson(Map<String, dynamic> m) {
    final rawIds = m['linkedHistoricalTxnIds'];
    final ids = <String>[];
    if (rawIds is List) {
      for (final item in rawIds) {
        if (item is String && item.isNotEmpty) ids.add(item);
      }
    }
    return InvestmentSipPlan(
      id: (m['id'] as String?) ?? '',
      accountId: (m['accountId'] as String?) ?? '',
      title: (m['title'] as String?) ?? 'SIP',
      recurringRuleId: (m['recurringRuleId'] as String?) ?? '',
      linkedHistoricalTxnIds: ids,
      note: m['note'] as String?,
      isStopped: (m['isStopped'] as bool?) ?? false,
      stoppedAt: m['stoppedAtMs'] != null
          ? DateTime.fromMillisecondsSinceEpoch((m['stoppedAtMs'] as num).toInt())
          : null,
      stoppedAfterCount: (m['stoppedAfterCount'] as num?)?.toInt(),
      stoppedTotalAmount: (m['stoppedTotalAmount'] as num?)?.toDouble(),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (m['createdAtMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}
