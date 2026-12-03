import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

class OptionItem {
  const OptionItem(this.id, this.label);

  final String id;
  final String label;
}

/// A scrollable single-choice list with optional search, scrolled so that the
/// current selection is visible when the page opens.
class OptionList extends StatefulWidget {
  const OptionList({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onSelected,
    this.searchable = false,
    this.searchHint = 'Search',
  });

  final List<OptionItem> items;
  final String selectedId;
  final ValueChanged<String> onSelected;
  final bool searchable;
  final String searchHint;

  @override
  State<OptionList> createState() => _OptionListState();
}

class _OptionListState extends State<OptionList> {
  static const double _rowHeight = 56;

  final TextEditingController _search = TextEditingController();
  late final ScrollController _scroll;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final index = widget.items.indexWhere((i) => i.id == widget.selectedId);
    _scroll = ScrollController(
      initialScrollOffset: index > 2 ? (index - 2) * _rowHeight : 0,
    );
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<OptionItem> get _visible {
    if (_query.isEmpty) return widget.items;
    final q = _query.toLowerCase();
    return [
      for (final i in widget.items)
        if (i.label.toLowerCase().contains(q) || i.id.toLowerCase().contains(q))
          i,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Column(
      children: [
        if (widget.searchable) ...[
          TextField(
            key: const Key('option-search'),
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: widget.searchHint,
              prefixIcon: const Icon(Icons.search, size: 20),
              filled: true,
              fillColor: AppColors.backgroundVariantDark,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    'No matches',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                )
              : ListView.builder(
                  controller: _scroll,
                  itemExtent: _rowHeight,
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final item = visible[index];
                    final selected = item.id == widget.selectedId;
                    return InkWell(
                      key: Key('option-${item.id}'),
                      onTap: () => widget.onSelected(item.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        margin: const EdgeInsets.symmetric(vertical: 2),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.backgroundVariant
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.label,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyLarge
                                    ?.copyWith(
                                      color: selected
                                          ? AppColors.onBackground
                                          : AppColors.onSurface,
                                    ),
                              ),
                            ),
                            if (selected)
                              const Icon(
                                Icons.check,
                                size: 20,
                                color: AppColors.onBackground,
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
