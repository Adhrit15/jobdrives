import 'package:material_ui/material_ui.dart';

import 'profile_api.dart';

/// A form field that opens a full-screen, searchable list. Works at large text sizes and with
/// screen readers, where long dropdown menus don't.
class CodePickerField extends StatelessWidget {
  const CodePickerField({
    super.key,
    required this.label,
    required this.options,
    required this.value,
    required this.onChanged,
    this.errorText,
    this.searchHint = 'Search',
    this.showGroup = false,
  });

  final String label;
  final List<CodeOption> options;
  final String? value;
  final ValueChanged<String> onChanged;

  /// Shown under the field: from the client check or from the server.
  final String? errorText;
  final String searchHint;

  /// Show each option's group (a city's state) under its name.
  final bool showGroup;

  @override
  Widget build(BuildContext context) {
    final selected = options.where((o) => o.code == value).firstOrNull;
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: '$label, ${selected?.name ?? 'not chosen'}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () async {
          final picked = await Navigator.of(context).push<CodeOption>(
            MaterialPageRoute(
              fullscreenDialog: true,
              builder: (_) => CodePickerPage(
                title: label,
                options: options,
                selected: value,
                searchHint: searchHint,
                showGroup: showGroup,
              ),
            ),
          );
          if (picked != null) onChanged(picked.code);
        },
        child: InputDecorator(
          isEmpty: selected == null,
          decoration: InputDecoration(
            labelText: label,
            errorText: errorText,
            errorMaxLines: 2,
            suffixIcon: const Icon(Icons.arrow_drop_down),
          ),
          child: selected == null ? null : Text(selected.name, style: text.bodyLarge),
        ),
      ),
    );
  }
}

class CodePickerPage extends StatefulWidget {
  const CodePickerPage({
    super.key,
    required this.title,
    required this.options,
    this.selected,
    this.searchHint = 'Search',
    this.showGroup = false,
  });

  final String title;
  final List<CodeOption> options;
  final String? selected;
  final String searchHint;
  final bool showGroup;

  @override
  State<CodePickerPage> createState() => _CodePickerPageState();
}

class _CodePickerPageState extends State<CodePickerPage> {
  String _query = '';

  List<CodeOption> get _visible {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return widget.options;
    // "Other" stays reachable whatever is typed: the answer may not be in the list.
    return widget.options
        .where(
          (o) =>
              o.isOther ||
              o.name.toLowerCase().contains(q) ||
              o.code.toLowerCase().contains(q) ||
              (o.group?.toLowerCase().contains(q) ?? false),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final showSearch = widget.options.length > 8;
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: SafeArea(
        child: Column(
          children: [
            if (showSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  decoration: InputDecoration(labelText: widget.searchHint, prefixIcon: const Icon(Icons.search)),
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
            Expanded(
              child: ListView.builder(
                itemCount: visible.length,
                itemBuilder: (context, i) {
                  final o = visible[i];
                  final isSelected = o.code == widget.selected;
                  return ListTile(
                    minTileHeight: 56,
                    title: Text(o.name),
                    subtitle: widget.showGroup && o.group != null ? Text(o.group!) : null,
                    selected: isSelected,
                    trailing: isSelected ? const Icon(Icons.check, semanticLabel: 'Selected') : null,
                    onTap: () => Navigator.pop(context, o),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
