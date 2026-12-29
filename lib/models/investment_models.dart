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
    required this.createdAt,
  });

  final String id;
  final String accountId;
  final String title;
  final String recurringRuleId;
  final List<String> linkedHistoricalTxnIds;
  final String? note;
  final DateTime createdAt;

  InvestmentSipPlan copyWith({
    String? id,
    String? accountId,
    String? title,
    String? recurringRuleId,
    List<String>? linkedHistoricalTxnIds,
    String? note,
    DateTime? createdAt,
  }) =>
      InvestmentSipPlan(
        id: id ?? this.id,
        accountId: accountId ?? this.accountId,
        title: title ?? this.title,
        recurringRuleId: recurringRuleId ?? this.recurringRuleId,
        linkedHistoricalTxnIds: linkedHistoricalTxnIds ?? this.linkedHistoricalTxnIds,
        note: note ?? this.note,
        createdAt: createdAt ?? this.createdAt,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'accountId': accountId,
        'title': title,
        'recurringRuleId': recurringRuleId,
        'linkedHistoricalTxnIds': linkedHistoricalTxnIds,
        if (note != null && note!.isNotEmpty) 'note': note,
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
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        (m['createdAtMs'] as num?)?.toInt() ?? DateTime.now().millisecondsSinceEpoch,
      ),
    );
  }
}
