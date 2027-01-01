import 'dart:io';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../services/biometric_service.dart';
import '../services/cloud_backup_service.dart';
import '../services/export_service.dart';
import '../services/formatters.dart';
import '../services/ledgr_full_excel_service.dart';
import '../services/local_ai_service.dart';
import '../services/money_manager_excel_service.dart';
import '../services/money_manager_sqlite_service.dart';
import '../services/reminder_service.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';
import '../widgets/category_icon.dart';
import '../widgets/confirm_delete.dart';
import '../widgets/ledgr_glass.dart';
import '../widgets/motion.dart';
import 'bookmarks_screen.dart';
import 'budgets_sheet.dart';
import 'categories_screen.dart';
import 'category_migration_screen.dart';
import 'cloud_backup_screen.dart';
import 'recurring_screen.dart';
import 'tags_screen.dart';

class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key, required this.ctrl});
  final AppController ctrl;

  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  String _bioHint = 'Supports Samsung Face Unlock & Fingerprint';
  CloudBackupStatus _cloudStatus = CloudBackupStatus.empty();
  LocalAiStatus _localAiStatus = const LocalAiStatus(type: 'unknown');
  bool _checkingAi = false;
  bool _downloadingAi = false;
  /// All sections in More tab start collapsed by default.
  final Set<String> _expandedSections = {};

  @override
  void initState() {
    super.initState();
    BiometricService.instance.capabilitySummary().then((s) {
      if (mounted) setState(() => _bioHint = s);
    });
    _loadCloudStatus();
    if (widget.ctrl.localAiEnabled) {
      _refreshLocalAiStatus();
    }
  }

  Future<void> _refreshLocalAiStatus() async {
    if (_checkingAi) return;
    setState(() => _checkingAi = true);
    final st = await LocalAiService.checkStatus();
    if (mounted) {
      setState(() {
        _localAiStatus = st;
        _checkingAi = false;
      });
    }
  }

  Future<void> _downloadLocalAiModel() async {
    if (_downloadingAi) return;
    setState(() {
      _downloadingAi = true;
      _localAiStatus = const LocalAiStatus(type: 'downloading');
    });
    final st = await LocalAiService.downloadModel();
    if (mounted) {
      setState(() {
        _localAiStatus = st;
        _downloadingAi = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(st.displayLabel)),
      );
    }
  }

  Future<void> _loadCloudStatus() async {
    try {
      final st = await CloudBackupService.instance.getStatus();
      if (mounted) setState(() => _cloudStatus = st);
    } catch (_) {}
  }

  String _cloudSubtitle() {
    final st = _cloudStatus;
    if (st.needsFolderReauth) {
      return 'Permission expired · Tap to re-select folder';
    }
    if (!st.hasFolder) {
      return 'Auto every ${st.intervalDays}d · Google Drive, OneDrive, Dropbox';
    }
    final mode = st.autoEnabled ? 'Auto (${st.intervalDays}d)' : 'Manual';
    final when = st.lastSuccessAt != null
        ? 'Last: ${DateFormat('MMM d').format(st.lastSuccessAt!.toLocal())}'
        : 'Not backed up yet';
    final enc = st.encryptionEnabled ? ' · AES-256' : '';
    return '$mode · ${st.folderName ?? st.providerName ?? 'Folder'} · $when$enc';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final curr = kDefaultCurrencies.firstWhere(
      (c) => c.code == ctrl.primaryCurrency,
      orElse: () => kDefaultCurrencies.first,
    );

    final canPop = Navigator.canPop(context);
    return Scaffold(
      backgroundColor: p.scaffoldBg,
      appBar: canPop
          ? AppBar(
              title: Text(
                'Settings',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                ),
              ),
              backgroundColor: p.scaffoldBg,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
            )
          : null,
      body: SafeArea(
        top: !canPop,
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, canPop ? 6 : 12, 16, canPop ? 40 : 128),
          children: [
            if (!canPop) ...[
              Text(
                'Settings',
                style: TextStyle(
                  color: p.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 14),
            ],

            // Brand / Theme Hero Card (with OLED Black!)
            LedgrCard(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [p.heroStart, p.heroEnd],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
                        ),
                        child: const Icon(Icons.account_balance_wallet_rounded, color: Colors.white, size: 22),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Ledgr',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.4,
                              ),
                            ),
                            Text(
                              '${ctrl.transactions.length} entries · 100% offline SQLite',
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text('DESIGN SYSTEM', style: microLabel(Colors.white.withValues(alpha: 0.52), size: 9.5)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final ds in DesignSystemStyle.values) ...[
                        if (ds != DesignSystemStyle.classic) const SizedBox(width: 6),
                        _designStyleChip(ds),
                      ],
                    ],
                  ),
                  AnimatedSize(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: _buildActiveDesignOptions(context, p, ctrl),
                  ),
                  const SizedBox(height: 14),
                  Text('THEME MODE', style: microLabel(Colors.white.withValues(alpha: 0.52), size: 9.5)),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _themeChip('Obsidian', AppThemeChoice.obsidian),
                      const SizedBox(width: 5),
                      _themeChip('OLED', AppThemeChoice.oled),
                      const SizedBox(width: 5),
                      _themeChip('Alabaster', AppThemeChoice.alabaster),
                      const SizedBox(width: 5),
                      _themeChip('Porcelain', AppThemeChoice.porcelain),
                      const SizedBox(width: 5),
                      _themeChip('System', AppThemeChoice.system),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DEFAULT DARK',
                              style: microLabel(Colors.white.withValues(alpha: 0.45), size: 8.2),
                            ),
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                _defaultSubChip(
                                  'Obsidian',
                                  ctrl.defaultDarkTheme == AppThemeChoice.obsidian,
                                  () => ctrl.setDefaultDarkTheme(AppThemeChoice.obsidian),
                                ),
                                const SizedBox(width: 5),
                                _defaultSubChip(
                                  'OLED',
                                  ctrl.defaultDarkTheme == AppThemeChoice.oled,
                                  () => ctrl.setDefaultDarkTheme(AppThemeChoice.oled),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DEFAULT LIGHT',
                              style: microLabel(Colors.white.withValues(alpha: 0.45), size: 8.2),
                            ),
                            const SizedBox(height: 5),
                            Row(
                              children: [
                                _defaultSubChip(
                                  'Alabaster',
                                  ctrl.defaultLightTheme == AppThemeChoice.alabaster,
                                  () => ctrl.setDefaultLightTheme(AppThemeChoice.alabaster),
                                ),
                                const SizedBox(width: 5),
                                _defaultSubChip(
                                  'Porcelain',
                                  ctrl.defaultLightTheme == AppThemeChoice.porcelain,
                                  () => ctrl.setDefaultLightTheme(AppThemeChoice.porcelain),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          color: ctrl.liquidGlassEnabled ? p.income : Colors.white.withValues(alpha: 0.6),
                          size: 18,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Liquid Glass UI',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                ctrl.liquidGlassEnabled
                                    ? 'iOS 27 refraction, swipeable pill bar & glass controls'
                                    : 'Off · Using classic flat bars & switches',
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.62),
                                  fontSize: 10.6,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch.adaptive(
                          value: ctrl.liquidGlassEnabled,
                          activeTrackColor: p.income,
                          onChanged: (v) {
                            HapticFeedback.selectionClick();
                            ctrl.setLiquidGlassEnabled(v);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),
            _collapsibleSection(
              context,
              keyId: 'power_tools',
              title: 'TRACKING & TOOLS',
              summary: 'Rules, templates, categories, tags & budgets',
              icon: Icons.bolt_rounded,
              color: p.accent,
              child: Column(
                children: [
                  _tile(
                    context,
                    icon: Icons.repeat_rounded,
                    color: p.accent,
                    title: 'Repeat & Auto-Log',
                    subtitle: '${ctrl.recurringRules.where((r) => r.isActive).length} active schedules',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => RecurringScreen(ctrl: ctrl))),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.bookmark_rounded,
                    color: p.warning,
                    title: 'Quick Templates',
                    subtitle: '${ctrl.bookmarks.length} templates (also synced to Quick-Tap Widget)',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BookmarksScreen(ctrl: ctrl))),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.category_rounded,
                    color: p.income,
                    title: 'Categories & Subcategories',
                    subtitle: '${ctrl.categories.length} categories configured',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CategoriesScreen(ctrl: ctrl))),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.drive_file_move_rounded,
                    color: p.accent,
                    title: 'Migrate Categories',
                    subtitle: 'Move entries between categories/subcategories & tag them',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CategoryMigrationScreen(ctrl: ctrl))),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.sell_rounded,
                    color: p.accent,
                    title: 'Tags',
                    subtitle: ctrl.allTags.isEmpty
                        ? 'Create #tags to group spending across categories'
                        : '${ctrl.allTags.length} ${ctrl.allTags.length == 1 ? 'tag' : 'tags'} · Create, rename, merge & filter',
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TagsScreen(ctrl: ctrl))),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.account_balance_rounded,
                    color: p.transfer,
                    title: 'Custom Account Types',
                    subtitle: ctrl.customAccountGroups.isEmpty
                        ? 'Create Crypto, Gold, PPF, Business...'
                        : '${ctrl.customAccountGroups.length} custom types',
                    onTap: () => _manageCustomTypes(context),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.track_changes_rounded,
                    color: p.expense,
                    title: 'Add Monthly Budget',
                    subtitle: '${ctrl.budgets.length} budgets active',
                    onTap: () => showBudgetEditorSheet(context, ctrl: ctrl),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),
            _collapsibleSection(
              context,
              keyId: 'reminders_automation',
              title: 'AI, REMINDERS & WIDGETS',
              summary: '${ctrl.localAiEnabled ? 'Local AI on' : 'Regex mode'} · ${ctrl.reminderEnabled ? 'Daily ${_fmtReminderTime(ctrl.reminderHour, ctrl.reminderMinute)}' : 'Reminder off'}',
              icon: Icons.auto_awesome_rounded,
              color: ctrl.localAiEnabled ? p.accent : p.income,
              child: Column(
                children: [
                  LedgrGlassSwitchTile(
                    secondary: _iconBox(
                      Icons.auto_awesome_rounded,
                      ctrl.localAiEnabled ? p.accent : p.textSecondary,
                    ),
                    title: Text(
                      'Local AI Mode (Gemini Nano)',
                      style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      ctrl.localAiEnabled
                          ? 'On · Parses voice, text & receipts via on-device Gemini Nano (falls back to regex/OCR if unavailable)'
                          : 'Off · Uses fast deterministic offline regex & ML Kit OCR',
                      style: TextStyle(color: p.textTertiary, fontSize: 11.4),
                    ),
                    value: ctrl.localAiEnabled,
                    activeColor: p.accent,
                    onChanged: (next) async {
                      await ctrl.setLocalAiEnabled(next);
                      if (next) {
                        await _refreshLocalAiStatus();
                        LocalAiService.warmup();
                      }
                    },
                  ),
                  if (ctrl.localAiEnabled) ...[
                    _div(p),
                    _tile(
                      context,
                      icon: _localAiStatus.isReady
                          ? Icons.check_circle_rounded
                          : (_localAiStatus.isDownloadable
                              ? Icons.download_rounded
                              : (_localAiStatus.isDownloading
                                  ? Icons.downloading_rounded
                                  : Icons.info_outline_rounded)),
                      color: _localAiStatus.isReady
                          ? p.income
                          : (_localAiStatus.isDownloadable ? p.accent : p.warning),
                      title: _checkingAi
                          ? 'Checking Gemini Nano...'
                          : (_downloadingAi ? 'Downloading model...' : 'Model Status'),
                      subtitle: _localAiStatus.displayLabel,
                      onTap: _localAiStatus.isDownloadable
                          ? _downloadLocalAiModel
                          : _refreshLocalAiStatus,
                    ),
                    if (_localAiStatus.guidance != null && _localAiStatus.guidance!.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(62, 0, 14, 10),
                        child: Text(
                          _localAiStatus.guidance!,
                          style: TextStyle(color: p.textTertiary, fontSize: 10.6, height: 1.35),
                        ),
                      ),
                  ],
                  _div(p),
                  LedgrGlassSwitchTile(
                    secondary: _iconBox(Icons.alarm_rounded, ctrl.reminderEnabled ? p.income : p.textSecondary),
                    title: Text('Daily Expense Reminder', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      ctrl.reminderEnabled
                          ? 'Notification every day at ${_fmtReminderTime(ctrl.reminderHour, ctrl.reminderMinute)}'
                          : 'Nudge with Log Now, Voice Log & Already Logged actions',
                      style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                    ),
                    value: ctrl.reminderEnabled,
                    activeColor: p.income,
                    onChanged: (next) async {
                      if (next) {
                        final granted = await ReminderService.requestPermission();
                        if (!granted) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Notification permission denied. Enable it in Android settings.')),
                            );
                          }
                          return;
                        }
                      }
                      await ctrl.setReminderSettings(enabled: next);
                      await ReminderService.syncSchedule(
                        enabled: next,
                        hour: ctrl.reminderHour,
                        minute: ctrl.reminderMinute,
                      );
                    },
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.schedule_rounded,
                    color: p.accent,
                    title: 'Reminder Time',
                    subtitle: _fmtReminderTime(ctrl.reminderHour, ctrl.reminderMinute),
                    onTap: () => _pickReminderTime(context),
                  ),
                  _div(p),
                  LedgrGlassSwitchTile(
                    secondary: _iconBox(Icons.edit_notifications_rounded, ctrl.quickParseNotifEnabled ? p.accent : p.textSecondary),
                    title: Text('Persistent Quick-Parse Bar', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      ctrl.quickParseNotifEnabled
                          ? 'Pinned silent notification · inline text box for light & dark mode'
                          : 'Always-available notification text box to parse entries into drafts',
                      style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                    ),
                    value: ctrl.quickParseNotifEnabled,
                    activeColor: p.accent,
                    onChanged: (next) async {
                      if (next) {
                        final granted = await ReminderService.requestPermission();
                        if (!granted) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Notification permission denied. Enable it in Android settings.')),
                            );
                          }
                          return;
                        }
                      }
                      await ctrl.setQuickParseNotifEnabled(next);
                      await ReminderService.syncQuickParseNotification(enabled: next);
                    },
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.widgets_rounded,
                    color: p.accent,
                    title: 'Home Screen Widgets',
                    subtitle: '13 widgets · Quick-Tap Log & Quick Parse Box',
                    onTap: () => _showWidgetsGuide(context),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),
            _collapsibleSection(
              context,
              keyId: 'home_banners',
              title: 'HOME BANNERS',
              summary: '${_enabledBannerCount(ctrl)} of 7 alerts shown when triggered',
              icon: Icons.view_agenda_rounded,
              color: p.warning,
              child: Column(
                children: [
                  _bannerToggle(p, ctrl, 'banner_budget_alerts', 'Budget Alerts', 'Warn when approaching or exceeding budgets', ctrl.showBannerBudgetAlerts, Icons.track_changes_rounded, p.expense),
                  _div(p),
                  _bannerToggle(p, ctrl, 'banner_low_balance', 'Low Balance Alerts', 'Alert when an account drops below minimum balance', ctrl.showBannerLowBalance, Icons.account_balance_outlined, p.warning),
                  _div(p),
                  _bannerToggle(p, ctrl, 'banner_insufficient_sip', 'Insufficient SIP Balance', 'Alert when balance cannot cover remaining SIPs this month', ctrl.showBannerInsufficientSip, Icons.savings_outlined, p.expense),
                  _div(p),
                  _bannerToggle(p, ctrl, 'banner_urgent_cards', 'Urgent Card Due Alerts', 'Show credit card bills due within 5 days', ctrl.showBannerUrgentCards, Icons.credit_card_rounded, p.expense),
                  _div(p),
                  _bannerToggle(p, ctrl, 'banner_upcoming_loan', 'Upcoming Loan EMI', 'Show upcoming loan EMI installments', ctrl.showBannerUpcomingLoan, Icons.home_work_outlined, p.accent),
                  _div(p),
                  _bannerToggle(p, ctrl, 'banner_ongoing_emis', 'Ongoing Purchase EMIs', 'Show consolidated progress of card/account EMIs', ctrl.showBannerOngoingEmis, Icons.credit_score_rounded, p.accent),
                  _div(p),
                  _bannerToggle(p, ctrl, 'banner_upcoming_sips', 'Upcoming SIPs This Month', 'Show remaining active SIPs due this month', ctrl.showBannerUpcomingSips, Icons.trending_up_rounded, p.income),
                ],
              ),
            ),

            const SizedBox(height: 10),
            _collapsibleSection(
              context,
              keyId: 'preferences',
              title: 'PREFERENCES',
              summary: '${curr.code} · ${monthStartShortLabel(ctrl.monthStartDay, mode: ctrl.monthStartMode)} · ${ctrl.hideBalances ? 'Privacy On' : 'Visible'}',
              icon: Icons.tune_rounded,
              color: p.warning,
              child: Column(
                children: [
                  _tile(
                    context,
                    icon: Icons.swipe_rounded,
                    color: p.accent,
                    title: 'Swipe Gesture Mode',
                    subtitle: ctrl.swipeMode.description,
                    onTap: () => _pickSwipeMode(context),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.currency_rupee_rounded,
                    color: p.income,
                    title: 'Primary Currency',
                    subtitle: '${curr.name} (${curr.symbol})',
                    onTap: () => _pickCurrency(context),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.currency_exchange_rounded,
                    color: p.warning,
                    title: 'Custom Currencies & Rates',
                    subtitle: ctrl.customCurrencies.isEmpty
                        ? 'Add reward points (e.g. 4 PTS = ₹1) or custom FX'
                        : '${ctrl.customCurrencies.length} custom units configured',
                    onTap: () => _manageCustomCurrencies(context),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.calendar_month_rounded,
                    color: p.accent,
                    title: 'Month Start Date',
                    subtitle: monthStartSummaryLabel(ctrl.monthStartDay, mode: ctrl.monthStartMode),
                    onTap: () => _pickStartDay(context),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.verified_rounded,
                    color: p.income,
                    title: 'Balance Verification Days',
                    subtitle: 'Bank & wallet tick valid for ${ctrl.defaultVerifyValidDays}d (pill from day ${ctrl.defaultVerifyValidDays + 1})',
                    onTap: () => _pickVerifyDays(context),
                  ),
                  _div(p),
                  LedgrGlassSwitchTile(
                    secondary: _iconBox(Icons.format_list_numbered_rounded, p.warning),
                    title: Text('Indian Number Format', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(ctrl.indianGrouping ? '1,25,000' : '125,000', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
                    value: ctrl.indianGrouping,
                    activeColor: p.accent,
                    onChanged: ctrl.setIndianGrouping,
                  ),
                  _div(p),
                  LedgrGlassSwitchTile(
                    secondary: _iconBox(Icons.visibility_off_rounded, p.textSecondary),
                    title: Text('Privacy Mode', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text('Mask amounts across app & widgets', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
                    value: ctrl.hideBalances,
                    activeColor: p.accent,
                    onChanged: (_) async {
                      final res = await ctrl.toggleHideBalancesWithAuth();
                      if (!res.toggled && res.error != null && context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(res.error!)),
                        );
                      }
                    },
                  ),
                  _div(p),
                  LedgrGlassSwitchTile(
                    secondary: _iconBox(Icons.account_balance_wallet_rounded, p.income),
                    title: Text('Total Net Worth Card', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      ctrl.showNetWorthCard
                          ? 'Shown collapsed by default on Assets tab'
                          : 'Completely hidden from Assets tab',
                      style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                    ),
                    value: ctrl.showNetWorthCard,
                    activeColor: p.income,
                    onChanged: ctrl.setShowNetWorthCard,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),
            _collapsibleSection(
              context,
              keyId: 'security',
              title: 'SECURITY',
              summary: ctrl.biometricEnabled ? 'Biometric lock enabled' : 'Biometric lock off',
              icon: Icons.shield_rounded,
              color: ctrl.biometricEnabled ? p.income : p.textSecondary,
              child: Column(
                children: [
                  LedgrGlassSwitchTile(
                    secondary: _iconBox(Icons.fingerprint_rounded, ctrl.biometricEnabled ? p.income : p.textSecondary),
                    title: Text('Biometric Lock', style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: Text(_bioHint, style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
                    value: ctrl.biometricEnabled,
                    activeColor: p.income,
                    onChanged: (next) async {
                      if (next) {
                        final res = await BiometricService.instance.authenticate(
                          reason: 'Verify Face Unlock or Fingerprint to enable lock',
                        );
                        if (!res.success) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(res.error ?? 'Biometric verification failed')),
                          );
                          return;
                        }
                      }
                      await ctrl.setBiometricEnabled(next);
                    },
                  ),
                  if (ctrl.biometricEnabled) ...[
                    _div(p),
                    _tile(
                      context,
                      icon: Icons.lock_rounded,
                      color: p.accent,
                      title: 'Lock App Now',
                      subtitle: 'Immediately lock with Face Unlock or Fingerprint',
                      onTap: ctrl.lockApp,
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 10),
            _collapsibleSection(
              context,
              keyId: 'cloud_backup',
              title: 'CLOUD BACKUP & RESTORE',
              summary: _cloudSubtitle(),
              icon: _cloudStatus.needsFolderReauth ? Icons.cloud_off_rounded : Icons.cloud_sync_rounded,
              color: _cloudStatus.needsFolderReauth
                  ? p.expense
                  : _cloudStatus.autoEnabled
                      ? p.income
                      : p.accent,
              child: _tile(
                context,
                icon: _cloudStatus.needsFolderReauth
                    ? Icons.cloud_off_rounded
                    : _cloudStatus.autoEnabled
                        ? Icons.cloud_done_rounded
                        : Icons.cloud_sync_rounded,
                color: _cloudStatus.needsFolderReauth
                    ? p.expense
                    : _cloudStatus.autoEnabled
                        ? p.income
                        : p.accent,
                title: 'Backup & Restore (Cloud / SAF)',
                subtitle: _cloudSubtitle(),
                onTap: () async {
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => CloudBackupScreen(ctrl: ctrl)),
                  );
                  _loadCloudStatus();
                },
              ),
            ),

            const SizedBox(height: 10),
            _collapsibleSection(
              context,
              keyId: 'sqlite_backup',
              title: 'SQLITE BACKUP & RESTORE',
              summary: 'Export / Import .db & Money Manager .sqlite',
              icon: Icons.storage_rounded,
              color: p.accent,
              child: Column(
                children: [
                  _tile(
                    context,
                    icon: Icons.storage_rounded,
                    color: p.accent,
                    title: 'Export Full Backup (.db)',
                    subtitle: 'Lossless SQLite · Optional media attachments zip',
                    onTap: () => _exportFullBackupFlow(context, isSqlite: true),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.dataset_rounded,
                    color: p.income,
                    title: 'Export for Money Manager (.sqlite)',
                    subtitle: 'Realbyte schema v19 with opening balances, transfers & fees',
                    onTap: () async {
                      ctrl.suppressNextAutoLock = true;
                      try {
                        await ExportService.shareMoneyManagerSqlite(
                          accounts: ctrl.accounts,
                          customAccountGroups: ctrl.customAccountGroups,
                          accountGroupOrder: ctrl.accountGroupOrder,
                          categories: ctrl.categories,
                          transactions: ctrl.transactions,
                          budgets: ctrl.budgets,
                          recurringRules: ctrl.recurringRules,
                          bookmarks: ctrl.bookmarks,
                          quickNotes: ctrl.quickNotes,
                          customCurrencies: ctrl.customCurrencies,
                          primaryCurrency: ctrl.primaryCurrency,
                          monthStartDay: ctrl.monthStartDay,
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Money Manager SQLite export failed: $e')));
                      }
                    },
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.settings_backup_restore_rounded,
                    color: p.warning,
                    title: 'Import Full Backup (.db / .sqlite / .zip)',
                    subtitle: 'Restore 100% of Ledgr data, settings & optional media',
                    onTap: () => _importFullSqliteFlow(context),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.download_for_offline_rounded,
                    color: p.transfer,
                    title: 'Import from Money Manager (.sqlite)',
                    subtitle: 'Exact types, starting balances, fees, tags & budgets (keeps Ledgr extras)',
                    onTap: () => _importMoneyManagerSqliteFlow(context),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),
            _collapsibleSection(
              context,
              keyId: 'excel_backup',
              title: 'EXCEL BACKUP & RESTORE',
              summary: 'Export / Import .xlsx & Money Manager template',
              icon: Icons.grid_on_rounded,
              color: p.income,
              child: Column(
                children: [
                  _tile(
                    context,
                    icon: Icons.cloud_upload_rounded,
                    color: p.accent,
                    title: 'Export Full Backup (.xlsx)',
                    subtitle: 'All accounts, budgets, rules & settings · Optional media zip',
                    onTap: () => _exportFullBackupFlow(context, isSqlite: false),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.grid_on_rounded,
                    color: p.income,
                    title: 'Export for Money Manager (.xlsx)',
                    subtitle: 'Exact 12-column template ready for Money Manager import',
                    onTap: () async {
                      ctrl.suppressNextAutoLock = true;
                      try {
                        await ExportService.shareMoneyManagerExcel(
                          transactions: ctrl.transactions,
                          accountMap: ctrl.accountMap,
                          categoryMap: ctrl.categoryMap,
                          currencyCode: ctrl.primaryCurrency,
                        );
                      } catch (e) {
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Money Manager export failed: $e')));
                      }
                    },
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.restore_rounded,
                    color: p.warning,
                    title: 'Import Full Backup (.xlsx / .json / .zip)',
                    subtitle: 'Restore everything + optional media from a Ledgr backup',
                    onTap: () => _importFullBackupFlow(context),
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.upload_file_rounded,
                    color: p.transfer,
                    title: 'Import from Money Manager (.xlsx)',
                    subtitle: 'Auto-infers accounts, balances & categories',
                    onTap: () => _importExcelFlow(context),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 10),
            _collapsibleSection(
              context,
              keyId: 'workspace',
              title: 'WORKSPACE',
              summary: 'Reload sample data or clear workspace',
              icon: Icons.workspaces_rounded,
              color: p.expense,
              child: Column(
                children: [
                  _tile(
                    context,
                    icon: Icons.auto_awesome_rounded,
                    color: p.accent,
                    title: 'Reload Sample Data',
                    subtitle: 'Populate 3 months of demo entries',
                    onTap: () async {
                      await ctrl.loadSampleWorkspace();
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Sample workspace restored')));
                    },
                  ),
                  _div(p),
                  _tile(
                    context,
                    icon: Icons.cleaning_services_rounded,
                    color: p.expense,
                    title: 'Clear All & Start Fresh',
                    subtitle: 'Keep default categories, reset balances to 0',
                    onTap: () async {
                      final ok = await confirmDelete(
                        context,
                        title: 'Clear all data?',
                        message: 'Deletes all transactions, budgets, recurring rules, and notes so you can start at zero.',
                        confirmLabel: 'Clear Data',
                      );
                      if (ok) {
                        await ctrl.clearToFreshWorkspace();
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Fresh workspace ready!')));
                      }
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Text(
                'LEDGR v2.5.0',
                style: microLabel(p.textTertiary, size: 9.5, spacing: 1.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtReminderTime(int hour, int minute) {
    final dt = DateTime(2026, 1, 1, hour, minute);
    return DateFormat('h:mm a').format(dt);
  }

  int _enabledBannerCount(AppController ctrl) => [
        ctrl.showBannerBudgetAlerts,
        ctrl.showBannerLowBalance,
        ctrl.showBannerInsufficientSip,
        ctrl.showBannerUrgentCards,
        ctrl.showBannerUpcomingLoan,
        ctrl.showBannerOngoingEmis,
        ctrl.showBannerUpcomingSips,
      ].where((v) => v).length;

  Widget _bannerToggle(
    LedgrPalette p,
    AppController ctrl,
    String key,
    String title,
    String subtitle,
    bool value,
    IconData icon,
    Color color,
  ) {
    return LedgrGlassSwitchTile(
      secondary: _iconBox(icon, value ? color : p.textTertiary),
      title: Text(title, style: TextStyle(color: p.textPrimary, fontSize: 13.6, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: TextStyle(color: p.textTertiary, fontSize: 11.2)),
      value: value,
      activeColor: color,
      onChanged: (next) => ctrl.setBannerVisibility(key, next),
    );
  }

  Future<void> _pickReminderTime(BuildContext context) async {
    final ctrl = widget.ctrl;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: ctrl.reminderHour, minute: ctrl.reminderMinute),
    );
    if (picked == null || !context.mounted) return;
    await ctrl.setReminderSettings(hour: picked.hour, minute: picked.minute);
    await ReminderService.syncSchedule(
      enabled: ctrl.reminderEnabled,
      hour: picked.hour,
      minute: picked.minute,
    );
  }

  Widget _collapsibleSection(
    BuildContext context, {
    required String keyId,
    required String title,
    required String summary,
    required IconData icon,
    required Color color,
    required Widget child,
  }) {
    final p = context.p;
    final expanded = _expandedSections.contains(keyId);
    return LedgrCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => setState(() {
              if (expanded) {
                _expandedSections.remove(keyId);
              } else {
                _expandedSections.add(keyId);
              }
            }),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  _iconBox(icon, color),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: microLabel(p.textPrimary, size: 11, spacing: 0.9),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          summary,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: p.textTertiary, fontSize: 11.2),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.keyboard_arrow_down_rounded, color: p.textSecondary, size: 22),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity, height: 0),
            secondChild: Column(
              children: [
                Divider(height: 1, color: p.border),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: child,
                ),
              ],
            ),
            crossFadeState: expanded ? CrossFadeState.showSecond : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
            sizeCurve: Curves.easeOutCubic,
          ),
        ],
      ),
    );
  }

  Widget _designStyleChip(DesignSystemStyle style) {
    final active = widget.ctrl.designStyle == style;
    return Expanded(
      child: BouncyTap(
        scaleFactor: 0.94,
        onTap: () => widget.ctrl.setDesignStyle(style),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: active ? Colors.white : Colors.white.withValues(alpha: 0.16),
            ),
          ),
          child: Column(
            children: [
              Text(
                style.label,
                style: TextStyle(
                  color: active ? const Color(0xFF101223) : Colors.white,
                  fontSize: 12.2,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                switch (style) {
                  DesignSystemStyle.classic => 'Original',
                  DesignSystemStyle.atelier => 'Glass 3D',
                  DesignSystemStyle.mono => 'Editorial',
                },
                style: TextStyle(
                  color: active
                      ? const Color(0xFF4B5263)
                      : Colors.white.withValues(alpha: 0.56),
                  fontSize: 9.2,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActiveDesignOptions(BuildContext context, LedgrPalette p, AppController ctrl) {
    if (ctrl.designStyle == DesignSystemStyle.classic) {
      return const SizedBox.shrink();
    }

    if (ctrl.designStyle == DesignSystemStyle.atelier) {
      return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'AURORA MESH',
                      style: microLabel(Colors.white.withValues(alpha: 0.58), size: 8.6),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Ambient wash behind glass cards',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 10.6),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              for (final intensity in AtelierMeshIntensity.values) ...[
                if (intensity != AtelierMeshIntensity.subtle) const SizedBox(width: 5),
                SizedBox(
                  width: 58,
                  child: _subChipBox(
                    intensity.label,
                    ctrl.atelierMeshIntensity == intensity,
                    () => ctrl.setAtelierMeshIntensity(intensity),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    // Mono customizations: 6 presets + custom hex picker + live WCAG AA badge + Soft/Sharp + Cover Hero toggle
    final currentHex = ctrl.monoAccentHex.toUpperCase();
    final ratio = p.minContrastRatio;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'MONO TONE',
                  style: microLabel(Colors.white.withValues(alpha: 0.62), size: 8.8),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                  decoration: BoxDecoration(
                    color: (ratio >= 4.5 ? const Color(0xFF10B981) : const Color(0xFFF59E0B))
                        .withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(99),
                    border: Border.all(
                      color: (ratio >= 4.5 ? const Color(0xFF34D399) : const Color(0xFFFBBF24))
                          .withValues(alpha: 0.55),
                    ),
                  ),
                  child: Text(
                    'AA ${ratio >= 4.5 ? '✓' : '!'} ${ratio.toStringAsFixed(1)}:1',
                    style: numericStyle(
                      color: ratio >= 4.5 ? const Color(0xFF6EE7B7) : const Color(0xFFFCD34D),
                      size: 9.4,
                      fontFamily: p.monoFont,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                for (final preset in kMonoAccentPresets) ...[
                  Expanded(
                    child: Center(
                      child: BouncyTap(
                        scaleFactor: 0.86,
                        onTap: () => ctrl.setMonoAccentHex(preset.hex),
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            color: parseHexColor(preset.hex),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: currentHex == preset.hex.toUpperCase()
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.22),
                              width: currentHex == preset.hex.toUpperCase() ? 2.5 : 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                BouncyTap(
                  scaleFactor: 0.9,
                  onTap: () => _openMonoHexPickerDialog(context, ctrl),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                    ),
                    child: Text(
                      currentHex,
                      style: numericStyle(
                        color: Colors.white,
                        size: 9.4,
                        fontFamily: p.monoFont,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 11),
            Row(
              children: [
                Text(
                  'CORNERS',
                  style: microLabel(Colors.white.withValues(alpha: 0.56), size: 8.6),
                ),
                const SizedBox(width: 10),
                for (final c in MonoCorners.values) ...[
                  if (c != MonoCorners.soft) const SizedBox(width: 5),
                  SizedBox(
                    width: 56,
                    child: _subChipBox(
                      c.label,
                      ctrl.monoCorners == c,
                      () => ctrl.setMonoCorners(c),
                    ),
                  ),
                ],
                const Spacer(),
                Text(
                  'Cover',
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.72),
                    fontSize: 10.6,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                SizedBox(
                  height: 26,
                  child: Transform.scale(
                    scale: 0.78,
                    child: Switch.adaptive(
                      value: ctrl.monoShowCover,
                      activeTrackColor: Colors.white.withValues(alpha: 0.8),
                      onChanged: (v) {
                        HapticFeedback.selectionClick();
                        ctrl.setMonoShowCover(v);
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openMonoHexPickerDialog(BuildContext context, AppController ctrl) async {
    final p = context.p;
    final textCtrl = TextEditingController(text: ctrl.monoAccentHex.toUpperCase());
    double hue = HSLColor.fromColor(parseHexColor(ctrl.monoAccentHex)).hue;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) {
          final previewHex = colorToHex(HSLColor.fromAHSL(1, hue, 0.52, 0.45).toColor());
          final previewPalette = LedgrPalette.resolve(
            choice: ctrl.themeChoice,
            style: DesignSystemStyle.mono,
            monoAccentHex: textCtrl.text.trim().length >= 4 ? textCtrl.text.trim() : previewHex,
            monoCorners: ctrl.monoCorners,
          );
          return AlertDialog(
            backgroundColor: p.surface,
            title: Text('Custom Mono Tone', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pick any hue or enter a hex code. Lightness auto-adjusts for WCAG AA readability.',
                  style: TextStyle(color: p.textSecondary, fontSize: 12),
                ),
                const SizedBox(height: 12),
                Container(
                  height: 44,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: previewPalette.bg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: previewPalette.borderStrong),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: previewPalette.accent,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '₹76,850',
                          style: numericStyle(color: previewPalette.heroAccent, size: 17),
                        ),
                      ),
                      Text(
                        'AA ${previewPalette.minContrastRatio.toStringAsFixed(1)}:1',
                        style: monoLabelStyle(previewPalette, color: previewPalette.accent, size: 9.5),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Slider(
                  value: hue,
                  min: 0,
                  max: 360,
                  activeColor: parseHexColor(previewHex),
                  onChanged: (v) {
                    setD(() {
                      hue = v;
                      textCtrl.text = colorToHex(HSLColor.fromAHSL(1, hue, 0.52, 0.45).toColor());
                    });
                  },
                ),
                TextField(
                  controller: textCtrl,
                  style: TextStyle(color: p.textPrimary, fontFamily: p.monoFont),
                  decoration: InputDecoration(
                    labelText: 'Hex color (e.g. #4B679A)',
                    filled: true,
                    fillColor: p.surfaceElevated,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onChanged: (v) {
                    final parsed = parseHexColor(v, fallback: Colors.transparent);
                    if (parsed != Colors.transparent) {
                      setD(() => hue = HSLColor.fromColor(parsed).hue);
                    }
                  },
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              FilledButton(
                onPressed: () async {
                  final raw = textCtrl.text.trim();
                  final valid = parseHexColor(raw, fallback: Colors.transparent);
                  if (valid == Colors.transparent) return;
                  await ctrl.setMonoAccentHex(colorToHex(valid));
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Apply'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _themeChip(String label, AppThemeChoice choice) {
    final active = widget.ctrl.themeChoice == choice;
    return Expanded(
      child: BouncyTap(
        onTap: () => widget.ctrl.setThemeChoice(choice),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8.5, horizontal: 2),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.white.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: active ? Colors.white : Colors.white.withValues(alpha: 0.14)),
          ),
          alignment: Alignment.center,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                color: active ? const Color(0xFF101223) : Colors.white.withValues(alpha: 0.82),
                fontSize: 10.6,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _defaultSubChip(String label, bool active, VoidCallback onTap) {
    return Expanded(child: _subChipBox(label, active, onTap));
  }

  Widget _subChipBox(String label, bool active, VoidCallback onTap) {
    return BouncyTap(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        decoration: BoxDecoration(
          color: active ? Colors.white.withValues(alpha: 0.24) : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: active ? Colors.white.withValues(alpha: 0.72) : Colors.white.withValues(alpha: 0.12),
          ),
        ),
        alignment: Alignment.center,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              color: active ? Colors.white : Colors.white.withValues(alpha: 0.65),
              fontSize: 10,
              fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconBox(IconData icon, Color color) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, color: color, size: 19),
    );
  }

  Widget _tile(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    final p = context.p;
    return ListTile(
      leading: _iconBox(icon, color),
      title: Text(title, style: TextStyle(color: p.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: Text(subtitle, style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
      trailing: Icon(Icons.chevron_right_rounded, color: p.textTertiary, size: 20),
      onTap: onTap,
    );
  }

  Widget _div(LedgrPalette p) => Divider(height: 1, indent: 66, endIndent: 16, color: p.border);

  void _pickSwipeMode(BuildContext context) {
    final p = context.p;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('SWIPE GESTURE MODE', style: microLabel(p.textSecondary)),
              const SizedBox(height: 12),
              ...SwipeMode.values.map((m) {
                final active = widget.ctrl.swipeMode == m;
                return ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  tileColor: active ? p.accent.withValues(alpha: 0.12) : null,
                  leading: Icon(
                    m == SwipeMode.monthSwitch ? Icons.swap_horiz_rounded : Icons.swipe_left_rounded,
                    color: active ? p.accent : p.textSecondary,
                  ),
                  title: Text(m.label, style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                  subtitle: Text(m.description, style: TextStyle(color: p.textSecondary, fontSize: 12)),
                  trailing: active ? Icon(Icons.check_circle_rounded, color: p.accent) : null,
                  onTap: () {
                    widget.ctrl.setSwipeMode(m);
                    Navigator.pop(context);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _manageCustomTypes(BuildContext context) {
    final p = context.p;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('CUSTOM ACCOUNT TYPES', style: microLabel(p.textSecondary)),
                    TextButton.icon(
                      onPressed: () async {
                        final nameCtrl = TextEditingController();
                        bool isLiab = false;
                        final created = await showDialog<CustomAccountGroup>(
                          context: ctx,
                          builder: (dCtx) => StatefulBuilder(
                            builder: (dCtx, setD) => AlertDialog(
                              title: Text('New Account Type', style: TextStyle(color: p.textPrimary)),
                              content: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextField(
                                    controller: nameCtrl,
                                    autofocus: true,
                                    style: TextStyle(color: p.textPrimary),
                                    decoration: const InputDecoration(labelText: 'Name (e.g. Crypto, Gold, PPF)'),
                                  ),
                                  SwitchListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text('Liability type', style: TextStyle(color: p.textPrimary, fontSize: 13.5)),
                                    value: isLiab,
                                    onChanged: (v) => setD(() => isLiab = v),
                                  ),
                                ],
                              ),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Cancel')),
                                FilledButton(
                                  onPressed: () {
                                    if (nameCtrl.text.trim().isEmpty) return;
                                    Navigator.pop(
                                      dCtx,
                                      CustomAccountGroup(
                                        id: generateId('cg'),
                                        name: nameCtrl.text.trim(),
                                        iconName: 'wallet',
                                        isLiability: isLiab,
                                      ),
                                    );
                                  },
                                  child: const Text('Create'),
                                ),
                              ],
                            ),
                          ),
                        );
                        if (created != null) {
                          await widget.ctrl.saveCustomAccountGroup(created);
                          setS(() {});
                        }
                      },
                      icon: Icon(Icons.add_rounded, size: 17, color: p.accent),
                      label: Text('New', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (widget.ctrl.customAccountGroups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Center(
                      child: Text('No custom types yet.', style: TextStyle(color: p.textSecondary)),
                    ),
                  )
                else
                  ...widget.ctrl.customAccountGroups.map((cg) => ListTile(
                        leading: CategoryBadge(iconName: cg.iconName, color: cg.isLiability ? p.expense : p.income, size: 36, radius: 10),
                        title: Text(cg.name, style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
                        subtitle: Text(cg.isLiability ? 'Liability' : 'Asset', style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
                        trailing: IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: p.expense),
                          onPressed: () async {
                            final ok = await confirmDelete(
                              ctx,
                              title: 'Delete "${cg.name}"?',
                              message: 'Accounts under this type will move safely to Other.',
                            );
                            if (ok) {
                              await widget.ctrl.deleteCustomAccountGroup(cg.id);
                              setS(() {});
                            }
                          },
                        ),
                      )),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showWidgetsGuide(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    final availableGroups = ctrl.accountGroupOrder
        .where((k) => ctrl.accounts.any((a) => a.groupKey == k))
        .toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('HOME SCREEN WIDGETS (13)', style: microLabel(p.accent, size: 9.5)),
                  const SizedBox(height: 6),
                  Text(
                    'Long-press your home screen → tap Widgets → scroll to Ledgr. '
                    'Turning on Privacy Mode masks every number across all 13 widgets.',
                    style: TextStyle(color: p.textSecondary, fontSize: 12.6, height: 1.42),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '• Quick Parse Box (4×1) — Tap & type e.g. "chai 40 hdfc bank", hit Send; auto-parses into Bell Drafts\n'
                    '• Quick-Tap Log (4×2) — Instant 1-tap logging from your Quick Templates without opening the app\n'
                    '• Balance Overview (4×2) — Net worth, income, expense, budget & quick add\n'
                    '• Quick Add Bar (4×1) — One-tap + Expense, + Income, + Transfer & Stats\n'
                    '• Compact Balance Pill (2×1) — Mini net worth + today spend\n'
                    '• Credit Cards (4×2) — Separate Billed & Unbilled totals + card list\n'
                    '• Account Group (4×2) — Live balances for any account type below\n'
                    '• 14-Day Activity Chart (4×2) — Green/red sparkbar chart\n'
                    '• Top Categories (4×2) — This month\'s top spending bars\n'
                    '• Budgets Tracker (4×2) — Progress bars with alert colors\n'
                    '• Net Worth Trend (4×2) — 30-day sparkline & delta\n'
                    '• Budget Pace (4×1) — Daily spending pace bar\n'
                    '• 7-Day No-Spend Streak (4×1) — Visual weekly streak tiles',
                    style: TextStyle(color: p.textPrimary, fontSize: 12.3, height: 1.55),
                  ),
                  if (availableGroups.isNotEmpty) ...[
                    const SizedBox(height: 14),
                    Text('ACCOUNT GROUP WIDGET DISPLAYS', style: microLabel(p.textTertiary, size: 9)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: availableGroups.map((k) {
                        final active = ctrl.widgetAccountGroupKey == k;
                        return ChoiceChip(
                          label: Text(ctrl.groupShortLabel(k)),
                          selected: active,
                          selectedColor: p.accent.withValues(alpha: 0.2),
                          backgroundColor: p.surfaceElevated,
                          side: BorderSide(color: active ? p.accent : p.border),
                          labelStyle: TextStyle(
                            color: active ? p.accent : p.textSecondary,
                            fontSize: 11.8,
                            fontWeight: FontWeight.w700,
                          ),
                          onSelected: (_) async {
                            await ctrl.setWidgetAccountGroupKey(k);
                            setS(() {});
                          },
                        );
                      }).toList(),
                    ),
                  ],
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: p.accent,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Done', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _pickCurrency(BuildContext context) {
    final p = context.p;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      builder: (_) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.symmetric(vertical: 12),
          children: kDefaultCurrencies.map((c) {
            return ListTile(
              leading: CircleAvatar(
                backgroundColor: p.surfaceElevated,
                child: Text(c.symbol, style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
              ),
              title: Text(c.name, style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600)),
              subtitle: Text(c.code, style: TextStyle(color: p.textTertiary, fontSize: 11.5)),
              trailing: widget.ctrl.primaryCurrency == c.code ? Icon(Icons.check_circle_rounded, color: p.accent) : null,
              onTap: () {
                widget.ctrl.setPrimaryCurrency(c.code);
                Navigator.pop(context);
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _pickVerifyDays(BuildContext context) {
    final p = context.p;
    final customCtrl = TextEditingController(text: widget.ctrl.defaultVerifyValidDays.toString());
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('BALANCE VERIFICATION VALIDITY', style: microLabel(p.textSecondary)),
              const SizedBox(height: 6),
              Text(
                'For Bank & Wallet accounts: a green verified tick stays valid for this many days. '
                'Starting the next day, a pill shows "Verified Xd ago". You can also override this per account.',
                style: TextStyle(color: p.textTertiary, fontSize: 12, height: 1.4),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [3, 6, 7, 14, 30].map((d) {
                  final active = d == widget.ctrl.defaultVerifyValidDays;
                  return ChoiceChip(
                    label: Text('$d days'),
                    selected: active,
                    selectedColor: p.income.withValues(alpha: 0.2),
                    backgroundColor: p.surfaceElevated,
                    labelStyle: TextStyle(
                      color: active ? p.income : p.textPrimary,
                      fontWeight: FontWeight.w700,
                    ),
                    side: BorderSide(color: active ? p.income : p.border),
                    onSelected: (_) {
                      widget.ctrl.setDefaultVerifyValidDays(d);
                      Navigator.pop(ctx);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: customCtrl,
                      keyboardType: TextInputType.number,
                      style: TextStyle(color: p.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Custom days (1–365)',
                        filled: true,
                        fillColor: p.surfaceElevated,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: p.accent,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () {
                      final val = int.tryParse(customCtrl.text.trim());
                      if (val == null || val < 1) return;
                      widget.ctrl.setDefaultVerifyValidDays(val.clamp(1, 365));
                      Navigator.pop(ctx);
                    },
                    child: const Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickStartDay(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    var selectedMode = ctrl.monthStartMode;
    var selectedDay = ctrl.monthStartDay.clamp(1, 31);
    final now = DateTime.now();

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final nextMonthLabel = monthStartUsesNextMonthLabel(selectedDay, mode: selectedMode);
          final previewBase = financialMonthForDate(now, selectedDay, mode: selectedMode);
          final previews = List.generate(4, (i) {
            final m = DateTime(previewBase.year, previewBase.month + i, 1);
            final (ws, we) = monthCycleWindow(m.year, m.month, selectedDay, mode: selectedMode);
            final endInc = we.subtract(const Duration(days: 1));
            return (
              month: DateFormat('MMM yyyy').format(m),
              range: '${DateFormat('d MMM').format(ws)} – ${DateFormat('d MMM').format(endInc)}',
            );
          });

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(color: p.borderStrong, borderRadius: BorderRadius.circular(2)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('FINANCIAL MONTH START DATE', style: microLabel(p.textSecondary)),
                  const SizedBox(height: 4),
                  Text(
                    'Sat & Sun are treated as non-working days. Cycles starting after the 15th are labeled under the next month (e.g. 17 Nov → December).',
                    style: TextStyle(color: p.textTertiary, fontSize: 11.8),
                  ),
                  const SizedBox(height: 14),
                  // Mode options
                  for (final m in MonthStartMode.values) ...[
                    InkWell(
                      borderRadius: BorderRadius.circular(13),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setS(() => selectedMode = m);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        margin: const EdgeInsets.only(bottom: 7),
                        decoration: BoxDecoration(
                          color: selectedMode == m ? p.accent.withValues(alpha: 0.14) : p.surfaceElevated,
                          borderRadius: BorderRadius.circular(13),
                          border: Border.all(
                            color: selectedMode == m ? p.accent : p.border,
                            width: selectedMode == m ? 1.4 : 1.0,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selectedMode == m ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                              size: 19,
                              color: selectedMode == m ? p.accent : p.textTertiary,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.label,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    switch (m) {
                                      MonthStartMode.fixedDay =>
                                        'Day $selectedDay of every month (clamped to month end)',
                                      MonthStartMode.lastWorkingDay =>
                                        'Last weekday (Mon–Fri) before month end',
                                      MonthStartMode.secondLastWorkingDay =>
                                        'Second-last weekday (Mon–Fri) — matches salary credit',
                                    },
                                    style: TextStyle(color: p.textTertiary, fontSize: 11),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  if (selectedMode == MonthStartMode.fixedDay) ...[
                    const SizedBox(height: 6),
                    Text('SELECT DATE (1–31)', style: microLabel(p.textTertiary, size: 9)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: List.generate(31, (i) {
                        final d = i + 1;
                        final active = d == selectedDay;
                        final isNextMonth = d > 15;
                        return ChoiceChip(
                          label: Text('$d'),
                          visualDensity: VisualDensity.compact,
                          selected: active,
                          selectedColor: p.accent.withValues(alpha: 0.22),
                          backgroundColor: isNextMonth
                              ? p.surfaceElevated.withValues(alpha: 0.9)
                              : p.surfaceElevated,
                          labelStyle: TextStyle(
                            color: active ? p.accent : (isNextMonth ? p.textPrimary : p.textSecondary),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                          side: BorderSide(color: active ? p.accent : p.border),
                          onSelected: (_) => setS(() => selectedDay = d),
                        );
                      }),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      nextMonthLabel
                          ? 'Day $selectedDay > 15: entries from day $selectedDay onward appear under the next month.'
                          : 'Day $selectedDay ≤ 15: cycle stays under the same calendar month.',
                      style: TextStyle(color: p.accent, fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // Live Preview Box
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.surfaceElevated,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: p.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('RESOLVED CYCLE PREVIEW', style: microLabel(p.textTertiary, size: 8.8)),
                        const SizedBox(height: 6),
                        for (final row in previews)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2.5),
                            child: Row(
                              children: [
                                Text(
                                  row.month,
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 12.2,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  row.range,
                                  style: numericStyle(
                                    color: p.income,
                                    size: 11.8,
                                    weight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                      ),
                      onPressed: () {
                        HapticFeedback.mediumImpact();
                        ctrl.setMonthStartConfig(mode: selectedMode, day: selectedDay);
                        Navigator.pop(ctx);
                      },
                      child: const Text('Save Month Start Rule', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _exportFullBackupFlow(BuildContext context, {required bool isSqlite}) async {
    final p = context.p;
    final ctrl = widget.ctrl;
    final media = ExportService.countLocalReceipts(ctrl.transactions);
    final sizeMb = media.bytes / (1024 * 1024);
    final mediaLabel = media.count == 0
        ? 'No local receipt attachments found'
        : '${media.count} ${media.count == 1 ? 'file' : 'files'} (${sizeMb >= 0.1 ? '${sizeMb.toStringAsFixed(1)} MB' : '${(media.bytes / 1024).toStringAsFixed(0)} KB'})';

    bool includeMedia = false; // Default: NOT included
    final proceed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSqlite ? 'Export Full Backup (.db)' : 'Export Full Backup (.xlsx)',
                  style: TextStyle(color: p.textPrimary, fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Exports all accounts, transactions, categories, budgets, recurring rules, bookmarks, notes, custom types, custom currencies, and settings.',
                  style: TextStyle(color: p.textSecondary, fontSize: 12.2, height: 1.4),
                ),
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: p.surfaceElevated,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: includeMedia ? p.accent : p.border),
                  ),
                  child: SwitchListTile(
                    value: includeMedia,
                    activeTrackColor: p.accent,
                    onChanged: media.count == 0 ? null : (v) => setS(() => includeMedia = v),
                    title: Text(
                      'Include media attachments',
                      style: TextStyle(color: p.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      includeMedia
                          ? '$mediaLabel · Bundled inside a .zip archive'
                          : '$mediaLabel · Excluded by default (smaller file)',
                      style: TextStyle(color: p.textSecondary, fontSize: 11.2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(backgroundColor: p.accent),
                        onPressed: () => Navigator.pop(ctx, true),
                        icon: const Icon(Icons.upload_rounded, color: Colors.white, size: 18),
                        label: Text(
                          includeMedia ? 'Export .zip' : (isSqlite ? 'Export .db' : 'Export .xlsx'),
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (proceed != true || !context.mounted) return;

    ctrl.suppressNextAutoLock = true;
    try {
      if (isSqlite) {
        await ExportService.shareFullBackupSqlite(
          settings: ctrl.buildFullBackupSettings(),
          txCount: ctrl.transactions.length,
          transactions: ctrl.transactions,
          includeMedia: includeMedia,
        );
      } else {
        await ExportService.shareFullBackupExcel(
          ctrl.buildFullBackupData(),
          includeMedia: includeMedia,
        );
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Full backup export failed: $e')),
      );
    }
  }

  Future<void> _importFullSqliteFlow(BuildContext context) async {
    final p = context.p;
    final ctrl = widget.ctrl;
    ctrl.suppressNextAutoLock = true;

    ({String tempPath, Map<String, String> receiptPathMap})? bundle;
    try {
      bundle = await ExportService.pickLedgrSqliteBackupBundle();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open SQLite backup: $e')),
      );
      return;
    }
    if (bundle == null || !context.mounted) return;
    final pickedPath = bundle.tempPath;
    final mediaMap = bundle.receiptPathMap;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Restore Full SQLite Backup?', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 17)),
        content: Text(
          mediaMap.isNotEmpty
              ? 'Replaces all current data & settings with this backup and restores ${mediaMap.length} media attachment${mediaMap.length == 1 ? '' : 's'}.'
              : 'Replaces all current accounts, categories, transactions, budgets, recurring rules, notes, bookmarks, custom types, custom currencies, and preferences with this Ledgr SQLite (.db) backup.',
          style: TextStyle(color: p.textSecondary, fontSize: 12.8, height: 1.42),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.accent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore All', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) {
      try {
        await File(pickedPath).delete();
      } catch (_) {}
      return;
    }

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: p.accent),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                'Restoring SQLite database...',
                style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );

    try {
      final restored = await ctrl.importFullSqliteBackup(pickedPath, receiptPathMap: mediaMap);
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restored ${restored.transactions.length} entries, ${restored.accounts.length} accounts & ${restored.settings.length} settings${mediaMap.isNotEmpty ? ' + ${mediaMap.length} media' : ''}!',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('SQLite restore failed: $e')));
    } finally {
      try {
        await File(pickedPath).delete();
      } catch (_) {}
    }
  }

  Future<void> _importMoneyManagerSqliteFlow(BuildContext context) async {
    final p = context.p;
    final ctrl = widget.ctrl;
    ctrl.suppressNextAutoLock = true;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: p.accent),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                'Opening file picker & parsing SQLite...',
                style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );

    MoneyManagerSqliteData? parsed;
    try {
      parsed = await ExportService.pickAndParseMoneyManagerSqlite();
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not read Money Manager SQLite: $e')),
        );
      }
      return;
    }
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    if (parsed == null || !context.mounted) return;

    final st = parsed.stats;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Import Money Manager SQLite', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 17)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Smart non-destructive merge: keeps your Ledgr logos, card skins, icons, subcategory icons, budget thresholds, receipts, OLED theme & biometric lock intact.',
                style: TextStyle(color: p.textSecondary, fontSize: 12.2, height: 1.4),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  children: [
                    _importStatRow(p, 'Account Groups', '${st.groupsCount}'),
                    _importStatRow(p, 'Accounts (disabled / excl.)', '${st.accountsCount} (${st.disabledAccountsCount} / ${st.excludedAccountsCount})'),
                    _importStatRow(p, 'Categories / Subcategories', '${st.categoriesCount} / ${st.subcategoriesCount}'),
                    _importStatRow(p, 'Transactions', '${st.transactionsCount}'),
                    _importStatRow(p, 'Paired Transfers (merged fees)', '${st.transfersCount} (${st.feesMergedCount})'),
                    _importStatRow(p, 'Starting Balance Adj.', '${st.openingAdjustmentsCount}'),
                    _importStatRow(p, 'Budgets', '${st.budgetsCount}'),
                    _importStatRow(p, 'Recurring Rules', '${st.recurringCount}'),
                    _importStatRow(p, 'Daily Notes / Memos', '${st.notesCount}'),
                    _importStatRow(p, 'Tags / Custom Currencies', '${st.tagsCount} / ${st.currenciesCount}'),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.accent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Merge Import', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: p.accent),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                'Importing ${st.transactionsCount} entries & ${st.accountsCount} accounts...',
                style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );

    try {
      final res = await ctrl.importMoneyManagerSqlite(parsed);
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported: +${res.transactionsAdded} tx (${res.transactionsUpdated} updated), '
            '${res.accountsAdded} new / ${res.accountsMerged} merged accounts, '
            '${res.budgetsUpserted} budgets, ${res.notesUpserted} notes',
          ),
          duration: const Duration(seconds: 5),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('SQLite import failed: $e')));
    }
  }

  Future<void> _importFullBackupFlow(BuildContext context) async {
    final p = context.p;
    final ctrl = widget.ctrl;
    ctrl.suppressNextAutoLock = true;

    LedgrFullBackupData? data;
    try {
      data = await ExportService.pickAndParseFullBackup();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not read backup file: $e')),
      );
      return;
    }
    if (data == null || !context.mounted) return;
    final backup = data;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Restore Full Backup', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 17)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'This replaces all current data & settings with everything saved in this Ledgr backup.',
                style: TextStyle(color: p.textSecondary, fontSize: 12.5, height: 1.4),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  children: [
                    _importStatRow(p, 'Transactions', '${backup.transactions.length}'),
                    _importStatRow(p, 'Accounts (incl. disabled)', '${backup.accounts.length}'),
                    _importStatRow(p, 'Categories', '${backup.categories.length}'),
                    _importStatRow(p, 'Budgets', '${backup.budgets.length}'),
                    _importStatRow(p, 'Recurring Rules', '${backup.recurringRules.length}'),
                    _importStatRow(p, 'Bookmarks', '${backup.bookmarks.length}'),
                    _importStatRow(p, 'Notes', '${backup.quickNotes.length}'),
                    if (backup.customAccountGroups.isNotEmpty)
                      _importStatRow(p, 'Custom Types', '${backup.customAccountGroups.length}'),
                    if (backup.settings.isNotEmpty)
                      _importStatRow(p, 'Settings Included', '${backup.settings.length}'),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.accent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore All', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: p.accent),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                'Restoring ${backup.transactions.length} entries...',
                style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );

    try {
      await ctrl.importFullBackup(backup);
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restored ${backup.transactions.length} entries, ${backup.accounts.length} accounts & ${backup.budgets.length} budgets',
          ),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
    }
  }

  Future<void> _importExcelFlow(BuildContext context) async {
    final p = context.p;
    final ctrl = widget.ctrl;
    ctrl.suppressNextAutoLock = true;

    MoneyManagerImportResult? parsed;
    try {
      parsed = await ExportService.pickAndParseMoneyManagerExcel();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not read Excel file: $e')),
      );
      return;
    }
    if (parsed == null || !context.mounted) return;

    final df = DateFormat('dd MMM yyyy');
    final dateSpan = (parsed.earliestDate != null && parsed.latestDate != null)
        ? '${df.format(parsed.earliestDate!)} – ${df.format(parsed.latestDate!)}'
        : '—';

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Import Money Manager Excel', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w800, fontSize: 17)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Parsed cleanly from single worksheet. Accounts, balances, categories & subcategories were inferred automatically.',
                style: TextStyle(color: p.textSecondary, fontSize: 12.5, height: 1.4),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: p.surfaceElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  children: [
                    _importStatRow(p, 'Transactions', '${parsed!.transactions.length}'),
                    _importStatRow(p, 'Expense / Income / Transfer', '${parsed.expenseCount} / ${parsed.incomeCount} / ${parsed.transferCount}'),
                    _importStatRow(p, 'Inferred Accounts', '${parsed.accounts.length}'),
                    _importStatRow(p, 'Inferred Categories', '${parsed.categories.length}'),
                    _importStatRow(p, 'Date Range', dateSpan),
                    _importStatRow(p, 'Currency', parsed.currencyCode),
                    if (parsed.skippedRows > 0) _importStatRow(p, 'Skipped Rows', '${parsed.skippedRows}'),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '• Replace All: Replaces accounts, categories & transactions (clears budgets/rules/bookmarks; keeps Quick Notes).\n'
                '• Merge: Keeps existing data and adds non-duplicate entries.',
                style: TextStyle(color: p.textTertiary, fontSize: 11.2, height: 1.4),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'merge'),
            child: Text('Merge', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.income),
            onPressed: () => Navigator.pop(ctx, 'replace'),
            child: const Text('Replace All', style: TextStyle(color: Color(0xFF0A0F14), fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (action == null || !context.mounted) return;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(color: p.accent),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                'Importing ${parsed!.transactions.length} entries...',
                style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w600),
              ),
            ),
          ],
        ),
      ),
    );

    try {
      String msg;
      if (action == 'replace') {
        await ctrl.importExcelReplace(parsed);
        msg = 'Imported ${parsed.transactions.length} entries · ${parsed.accounts.length} accounts · ${parsed.categories.length} categories';
      } else {
        final s = await ctrl.importExcelMerge(parsed);
        msg = 'Merged ${s.transactionsAdded} new entries (${s.duplicatesSkipped} duplicates skipped, ${s.accountsAdded} new accounts)';
      }
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!context.mounted) return;
      Navigator.of(context, rootNavigator: true).pop();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e')));
    }
  }

  Widget _importStatRow(LedgrPalette p, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: p.textSecondary, fontSize: 11.8)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(color: p.textPrimary, fontSize: 11.8, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  void _manageCustomCurrencies(BuildContext context) {
    final p = context.p;
    final ctrl = widget.ctrl;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text('CUSTOM CURRENCIES & RATES', style: microLabel(p.textSecondary)),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () async {
                        final codeCtrl = TextEditingController();
                        final symCtrl = TextEditingController();
                        final nameCtrl = TextEditingController();
                        final rateCtrl = TextEditingController(text: '0.25');
                        final created = await showDialog<CustomCurrency>(
                          context: ctx,
                          builder: (dCtx) => AlertDialog(
                            backgroundColor: p.surface,
                            title: Text('Add Currency / Points', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700)),
                            content: SingleChildScrollView(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextField(
                                    controller: codeCtrl,
                                    textCapitalization: TextCapitalization.characters,
                                    style: TextStyle(color: p.textPrimary),
                                    decoration: const InputDecoration(labelText: 'Code (e.g. PTS, USD, EUR)'),
                                  ),
                                  TextField(
                                    controller: symCtrl,
                                    style: TextStyle(color: p.textPrimary),
                                    decoration: const InputDecoration(labelText: 'Symbol (e.g. pts, \$)'),
                                  ),
                                  TextField(
                                    controller: nameCtrl,
                                    style: TextStyle(color: p.textPrimary),
                                    decoration: const InputDecoration(labelText: 'Name (e.g. Reward Points)'),
                                  ),
                                  const SizedBox(height: 6),
                                  TextField(
                                    controller: rateCtrl,
                                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                    style: TextStyle(color: p.textPrimary),
                                    decoration: InputDecoration(
                                      labelText: '1 unit = ? ${ctrl.primaryCurrency}',
                                      helperText: 'Example: 4 PTS = ₹1 → enter 0.25',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            actions: [
                              TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Cancel')),
                              FilledButton(
                                style: FilledButton.styleFrom(backgroundColor: p.accent),
                                onPressed: () {
                                  final code = codeCtrl.text.trim().toUpperCase();
                                  final rate = double.tryParse(rateCtrl.text.trim());
                                  if (code.isEmpty || rate == null || rate <= 0) return;
                                  Navigator.pop(
                                    dCtx,
                                    CustomCurrency(
                                      code: code,
                                      symbol: symCtrl.text.trim().isEmpty ? code : symCtrl.text.trim(),
                                      name: nameCtrl.text.trim().isEmpty ? code : nameCtrl.text.trim(),
                                      rateToPrimary: rate,
                                    ),
                                  );
                                },
                                child: const Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                        );
                        if (created != null) {
                          await ctrl.saveCustomCurrency(created);
                          setS(() {});
                        }
                      },
                      icon: Icon(Icons.add_rounded, size: 17, color: p.accent),
                      label: Text('Add', style: TextStyle(color: p.accent, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'All entries convert automatically into ${ctrl.primaryCurrency} for net worth, balances & charts.',
                  style: TextStyle(color: p.textTertiary, fontSize: 11.5),
                ),
                const SizedBox(height: 10),
                if (ctrl.customCurrencies.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Center(
                      child: Text(
                        'No custom currencies yet.\nTap + Add to create Reward Points (PTS), Crypto, etc.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: p.textSecondary, fontSize: 12.5, height: 1.45),
                      ),
                    ),
                  )
                else
                  ...ctrl.customCurrencies.map((cc) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(
                          backgroundColor: p.warning.withValues(alpha: 0.16),
                          child: Text(
                            cc.symbol.length > 3 ? cc.symbol.substring(0, 3) : cc.symbol,
                            style: TextStyle(color: p.warning, fontWeight: FontWeight.w800, fontSize: 11),
                          ),
                        ),
                        title: Text('${cc.name} (${cc.code})', style: TextStyle(color: p.textPrimary, fontWeight: FontWeight.w700, fontSize: 13.5)),
                        subtitle: Text(
                          '1 ${cc.code} = ${cc.rateToPrimary} ${ctrl.primaryCurrency}  (${(1 / cc.rateToPrimary).toStringAsFixed(2)} ${cc.code} = 1 ${ctrl.primaryCurrency})',
                          style: TextStyle(color: p.textTertiary, fontSize: 11),
                        ),
                        trailing: IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: p.expense, size: 19),
                          onPressed: () async {
                            await ctrl.deleteCustomCurrency(cc.code);
                            setS(() {});
                          },
                        ),
                      )),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
