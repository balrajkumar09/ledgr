import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../services/formatters.dart';
import '../state/app_controller.dart';
import '../theme/ledgr_theme.dart';

/// Opens a thumb-reachable multi-select tag picker sheet with live search and inline tag creation.
Future<List<String>?> showTagPickerSheet(
  BuildContext context, {
  required AppController ctrl,
  required List<String> initialSelected,
  String title = 'Select Tags',
  bool allowCreate = true,
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.p.surface,
    builder: (_) => _TagPickerSheet(
      ctrl: ctrl,
      initialSelected: initialSelected,
      title: title,
      allowCreate: allowCreate,
    ),
  );
}

class _TagPickerSheet extends StatefulWidget {
  const _TagPickerSheet({
    required this.ctrl,
    required this.initialSelected,
    required this.title,
    required this.allowCreate,
  });

  final AppController ctrl;
  final List<String> initialSelected;
  final String title;
  final bool allowCreate;

  @override
  State<_TagPickerSheet> createState() => _TagPickerSheetState();
}

class _TagPickerSheetState extends State<_TagPickerSheet> {
  final _searchCtrl = TextEditingController();
  late List<String> _selected;
  String? _feedback;

  @override
  void initState() {
    super.initState();
    _selected = List<String>.from(parseTags(widget.initialSelected.join(',')));
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  bool _isSelected(String tag) =>
      _selected.any((t) => t.toLowerCase() == tag.toLowerCase());

  void _toggle(String tag) {
    HapticFeedback.selectionClick();
    setState(() {
      _feedback = null;
      if (_isSelected(tag)) {
        _selected.removeWhere((t) => t.toLowerCase() == tag.toLowerCase());
      } else {
        _selected.add(tag);
      }
    });
  }

  Future<void> _createAndSelect(String raw) async {
    final cleanedList = parseTags(raw);
    if (cleanedList.isEmpty) return;
    HapticFeedback.mediumImpact();

    final createdNames = <String>[];
    // Update local selection synchronously first so the chip appears immediately with zero race condition.
    setState(() {
      for (final clean in cleanedList) {
        if (!_isSelected(clean)) _selected.add(clean);
        createdNames.add(clean);
      }
      _searchCtrl.clear();
      _feedback = createdNames.length == 1
          ? 'Added "#${createdNames.first}"'
          : 'Added ${createdNames.length} tags';
    });

    for (final clean in createdNames) {
      await widget.ctrl.addTag(clean);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.p;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenH = MediaQuery.of(context).size.height;

    return ListenableBuilder(
      listenable: widget.ctrl,
      builder: (context, _) {
        // Combine registry tags with any locally just-created/selected tags so UI is always consistent.
        final allMap = <String, String>{};
        for (final t in widget.ctrl.allTags) {
          allMap.putIfAbsent(t.toLowerCase(), () => t);
        }
        for (final t in _selected) {
          allMap.putIfAbsent(t.toLowerCase(), () => t);
        }
        final all = allMap.values.toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

        final stats = widget.ctrl.tagStats();
        final q = _searchCtrl.text.trim().replaceFirst(RegExp(r'^#+'), '').trim();
        final qLower = q.toLowerCase();
        final filtered = qLower.isEmpty
            ? all
            : all.where((t) => t.toLowerCase().contains(qLower)).toList();
        final exactExists =
            q.isNotEmpty && all.any((t) => t.toLowerCase() == qLower);

        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: screenH * 0.85),
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(18, 12, 18, bottomInset + 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: p.borderStrong,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Text(
                        widget.title.toUpperCase(),
                        style: microLabel(p.textSecondary, size: 10.5),
                      ),
                      if (_feedback != null) ...[
                        const SizedBox(width: 8),
                        Text(
                          _feedback!,
                          style: TextStyle(color: p.income, fontSize: 11, fontWeight: FontWeight.w700),
                        ),
                      ],
                      const Spacer(),
                      if (_selected.isNotEmpty)
                        TextButton(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selected.clear();
                              _feedback = null;
                            });
                          },
                          child: Text(
                            'Clear (${_selected.length})',
                            style: TextStyle(color: p.expense, fontSize: 12, fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _searchCtrl,
                    autofocus: widget.allowCreate && all.isEmpty,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() => _feedback = null),
                    onSubmitted: (v) {
                      if (widget.allowCreate && v.trim().isNotEmpty && !exactExists) {
                        _createAndSelect(v);
                      }
                    },
                    style: TextStyle(color: p.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: widget.allowCreate
                          ? 'Search or type new tag name...'
                          : 'Search tags...',
                      hintStyle: TextStyle(color: p.textTertiary, fontSize: 13),
                      prefixIcon: Icon(Icons.tag_rounded, color: p.accent, size: 19),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: Icon(Icons.close_rounded, color: p.textTertiary, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: p.surfaceElevated,
                      isDense: true,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: p.border),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: p.border),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(13),
                        borderSide: BorderSide(color: p.accent, width: 1.4),
                      ),
                    ),
                  ),
                  if (widget.allowCreate && q.isNotEmpty && !exactExists) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: p.accent.withValues(alpha: 0.16),
                          foregroundColor: p.accent,
                          side: BorderSide(color: p.accent.withValues(alpha: 0.5)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => _createAndSelect(_searchCtrl.text),
                        icon: Icon(Icons.add_rounded, color: p.accent, size: 19),
                        label: Text(
                          'Create "#$q"',
                          style: TextStyle(color: p.accent, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: screenH * 0.28),
                    child: filtered.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 18),
                            child: Center(
                              child: Text(
                                all.isEmpty
                                    ? 'No tags yet. Type a name above to create one!'
                                    : 'No matching tags found.',
                                style: TextStyle(color: p.textTertiary, fontSize: 12.5),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : SingleChildScrollView(
                            child: Wrap(
                              spacing: 7,
                              runSpacing: 7,
                              children: filtered.map((tag) {
                                final active = _isSelected(tag);
                                final cnt = stats[tag]?.count ?? 0;
                                return FilterChip(
                                  label: Text(cnt > 0 ? '#$tag ($cnt)' : '#$tag'),
                                  selected: active,
                                  showCheckmark: false,
                                  avatar: Icon(
                                    active ? Icons.check_circle_rounded : Icons.tag_rounded,
                                    size: 15,
                                    color: active ? p.accent : p.textTertiary,
                                  ),
                                  selectedColor: p.accent.withValues(alpha: 0.18),
                                  backgroundColor: p.surfaceElevated,
                                  side: BorderSide(color: active ? p.accent : p.border),
                                  labelStyle: TextStyle(
                                    color: active ? p.accent : p.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                                  ),
                                  onSelected: (_) => _toggle(tag),
                                );
                              }).toList(),
                            ),
                          ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: p.accent,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        Navigator.pop(context, List<String>.from(_selected));
                      },
                      child: Text(
                        _selected.isEmpty
                            ? 'Done (No tags)'
                            : 'Apply ${_selected.length} ${_selected.length == 1 ? 'tag' : 'tags'}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
