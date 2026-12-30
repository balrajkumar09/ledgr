import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../services/local_ai_tx_parser.dart';
import '../theme/ledgr_theme.dart';

/// Compact, collapsed-by-default inspector showing every piece of Local AI
/// parsing metadata (engine, model, latency, tokens, system prompt, user prompt,
/// raw response, extracted JSON, and any fallback reason) without cluttering
/// the core Parse & Review UI.
class LocalAiInspectorCard extends StatefulWidget {
  const LocalAiInspectorCard({super.key, required this.trace});
  final LocalAiParseTrace trace;

  @override
  State<LocalAiInspectorCard> createState() => _LocalAiInspectorCardState();
}

class _LocalAiInspectorCardState extends State<LocalAiInspectorCard> {
  bool _expanded = false;

  void _copy(BuildContext context, String label, String text) {
    Clipboard.setData(ClipboardData(text: text));
    HapticFeedback.selectionClick();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copied'),
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final t = widget.trace;
    final accent = t.isLocalAi ? p.accent : p.warning;

    final summaryParts = <String>[t.engine];
    if (t.modelName != null && t.modelName!.isNotEmpty) summaryParts.add(t.modelName!);
    if (t.latencyMs > 0) summaryParts.add('${t.latencyMs}ms');
    if (t.totalTokens != null) summaryParts.add('${t.totalTokens} tok');

    return Container(
      decoration: BoxDecoration(
        color: p.surfaceElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: t.fallbackReason != null ? p.warning.withValues(alpha: 0.45) : p.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              HapticFeedback.selectionClick();
              setState(() => _expanded = !_expanded);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    t.isLocalAi ? Icons.auto_awesome_rounded : Icons.rule_rounded,
                    size: 14,
                    color: accent,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      summaryParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 11.2,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    _expanded ? 'Hide details' : 'AI details',
                    style: TextStyle(color: p.textTertiary, fontSize: 10.2, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    _expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 17,
                    color: p.textTertiary,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(height: 1, color: p.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(11, 9, 11, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      _metaChip(p, 'Format', t.isFormatValid ? 'Valid JSON' : 'Warning',
                          t.isFormatValid ? p.income : p.warning),
                      if (t.inputTokens != null || t.outputTokens != null)
                        _metaChip(
                          p,
                          'Tokens',
                          'in ${t.inputTokens ?? '-'} · out ${t.outputTokens ?? '-'}',
                          p.accent,
                        ),
                      if (t.latencyMs > 0)
                        _metaChip(p, 'Latency', '${t.latencyMs} ms', p.textSecondary),
                    ],
                  ),
                  if (t.fallbackReason != null && t.fallbackReason!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                      decoration: BoxDecoration(
                        color: p.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: p.warning.withValues(alpha: 0.35)),
                      ),
                      child: Text(
                        'Fallback used: ${t.fallbackReason}',
                        style: TextStyle(color: p.warning, fontSize: 10.8, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                  if (t.formatWarning != null && t.formatWarning!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'Format warning: ${t.formatWarning}',
                      style: TextStyle(color: p.warning, fontSize: 10.6),
                    ),
                  ],
                  if (t.systemPrompt.isNotEmpty)
                    _codeBlock(context, p, 'SYSTEM PROMPT', t.systemPrompt),
                  if (t.userPrompt.isNotEmpty)
                    _codeBlock(context, p, 'USER PROMPT', t.userPrompt),
                  if (t.rawResponse.isNotEmpty)
                    _codeBlock(context, p, 'RAW RESPONSE', t.rawResponse),
                  if (t.cleanedJson.isNotEmpty && t.cleanedJson != t.rawResponse)
                    _codeBlock(context, p, 'PARSED JSON', t.cleanedJson),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaChip(LedgrPalette p, String label, String value, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          '$label: $value',
          style: TextStyle(color: color, fontSize: 9.8, fontWeight: FontWeight.w700),
        ),
      );

  Widget _codeBlock(BuildContext context, LedgrPalette p, String title, String content) {
    return Padding(
      padding: const EdgeInsets.only(top: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: microLabel(p.textTertiary, size: 8.4)),
              const Spacer(),
              GestureDetector(
                onTap: () => _copy(context, title, content),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.copy_rounded, size: 12, color: p.accent),
                    const SizedBox(width: 3),
                    Text('Copy', style: TextStyle(color: p.accent, fontSize: 10, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 150),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: p.bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: p.border),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                content,
                style: TextStyle(
                  color: p.textSecondary,
                  fontSize: 10.2,
                  fontFamily: 'monospace',
                  height: 1.35,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
