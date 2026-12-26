import 'package:material_ui/material_ui.dart';
import '../models/models.dart';
import '../theme/ledgr_theme.dart';
import 'brand_logos.dart';
import 'motion.dart';

const List<List<Color>> kCardSkins = [
  [Color(0xFF1A1D2B), Color(0xFF0E1019), Color(0xFF2B324B)], // Obsidian Steel
  [Color(0xFF2B1E4A), Color(0xFF130E24), Color(0xFF4F378B)], // Royal Iris (Slice/CRED)
  [Color(0xFF0D2E28), Color(0xFF081A17), Color(0xFF14594B)], // Emerald Matte
  [Color(0xFF2F1A24), Color(0xFF140C10), Color(0xFF5D263E)], // Velvet Wine
  [Color(0xFF2E2614), Color(0xFF141109), Color(0xFF5C481B)], // Champagne Gold
];

/// CRED-inspired luxury metallic virtual card widget.
class BankCardWidget extends StatelessWidget {
  const BankCardWidget({
    super.key,
    required this.account,
    required this.balanceText,
    this.subtitle,
    this.onTap,
    this.width = 256,
  });

  final Account account;
  final String balanceText;
  final String? subtitle;
  final VoidCallback? onTap;
  final double width;

  @override
  Widget build(BuildContext context) {
    final skin = kCardSkins[account.skinIndex % kCardSkins.length];
    final isCard = account.group == AccountGroup.creditCard;
    final hasLimit = isCard && (account.creditLimit ?? 0) > 0;
    final util = hasLimit ? (account.balance / account.creditLimit!).clamp(0.0, 1.0) : 0.0;

    return BouncyTap(
      onTap: onTap,
      scaleFactor: 0.97,
      child: Container(
        width: width,
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [skin[0], skin[1]],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.14),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: skin[2].withValues(alpha: 0.25),
              blurRadius: 20,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Metallic diagonal sheen accent
            Positioned(
              right: -34,
              top: -34,
              child: Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      skin[2].withValues(alpha: 0.55),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    AccountLogoBadge(account: account, size: 28, radius: 8),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        account.group.shortLabel.toUpperCase(),
                        style: microLabel(Colors.white.withValues(alpha: 0.65), size: 9.5, spacing: 1.6),
                      ),
                    ),
                    // Minimal chip mark
                    Container(
                      width: 28,
                      height: 20,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
                        gradient: LinearGradient(
                          colors: [
                            Colors.white.withValues(alpha: 0.22),
                            Colors.white.withValues(alpha: 0.06),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const Spacer(),
                Text(
                  account.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  balanceText,
                  style: numericStyle(color: Colors.white, size: 22, letterSpacing: -0.6),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 10),
                if (hasLimit) ...[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: util,
                      minHeight: 4,
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        util > 0.75 ? const Color(0xFFFF5E73) : const Color(0xFF00E5A0),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                ],
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      account.lastFour != null && account.lastFour!.isNotEmpty
                          ? '•••• ${account.lastFour}'
                          : 'ACTIVE',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.62),
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (subtitle != null)
                      Flexible(
                        child: Text(
                          subtitle!,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
