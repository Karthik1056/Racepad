import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AccAction {
  final int slot;
  final String group;
  final String name;
  final String label;
  final String? defaultKey;
  final bool hold;

  const AccAction({
    required this.slot,
    required this.group,
    required this.name,
    required this.label,
    this.defaultKey,
    this.hold = false,
  });

  static Future<List<AccAction>> load() async {
    final source = await rootBundle.loadString('assets/acc_actions.json');
    return (jsonDecode(source) as List<dynamic>).map((item) {
      final row = item as Map<String, dynamic>;
      return AccAction(
        slot: row['slot'] as int,
        group: row['group'] as String,
        name: row['name'] as String,
        label: row['label'] as String,
        defaultKey: row['key'] as String?,
        hold: row['hold'] == true,
      );
    }).toList();
  }
}

typedef AccActionSelection = ({AccAction action, bool shortcut});

class AccActionPicker extends StatefulWidget {
  final int? nextButton;
  final Set<int> usedShortcuts;

  const AccActionPicker({
    super.key,
    required this.nextButton,
    required this.usedShortcuts,
  });

  @override
  State<AccActionPicker> createState() => _AccActionPickerState();
}

class _AccActionPickerState extends State<AccActionPicker> {
  late final _catalog = AccAction.load();
  String _query = '';

  Future<void> _choose(AccAction action) async {
    final used = widget.usedShortcuts.contains(action.slot);
    final output = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(action.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              enabled: widget.nextButton != null,
              leading: const Icon(Icons.sports_esports_outlined),
              title: Text(
                widget.nextButton == null
                    ? 'All vJoy outputs are assigned'
                    : 'vJoy Button ${widget.nextButton! + 1}',
              ),
              subtitle: const Text(
                'Bind this button in ACC → Options → Controls.',
              ),
              onTap: widget.nextButton == null
                  ? null
                  : () => Navigator.pop(context, false),
            ),
            ListTile(
              enabled: !used && !action.hold,
              leading: const Icon(Icons.keyboard_outlined),
              title: Text(
                action.hold
                    ? 'Use a vJoy button for hold controls'
                    : 'Keyboard shortcut',
              ),
              subtitle: Text(
                used
                    ? 'This shortcut is already on the layout.'
                    : action.hold
                    ? 'The starter needs to stay pressed.'
                    : action.defaultKey == null
                    ? 'Set its keys in the Windows dashboard.'
                    : '${action.defaultKey} · configurable in the Windows dashboard.',
              ),
              onTap: used || action.hold
                  ? null
                  : () => Navigator.pop(context, true),
            ),
          ],
        ),
      ),
    );
    if (mounted && output != null) {
      Navigator.pop(context, (action: action, shortcut: output));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
      child: SizedBox(
        width: 460,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                children: [
                  const Expanded(child: Text('ACC Actions')),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  hintText: 'Search TC, brake bias, pit limiter…',
                ),
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: FutureBuilder<List<AccAction>>(
                  future: _catalog,
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Center(
                        child: Text('Could not load ACC actions.'),
                      );
                    }
                    final catalog = snapshot.data;
                    if (catalog == null) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final groups = <String, List<AccAction>>{};
                    for (final action in catalog) {
                      if ('${action.name} ${action.label} ${action.group}'
                          .toLowerCase()
                          .contains(_query)) {
                        (groups[action.group] ??= []).add(action);
                      }
                    }
                    if (groups.isEmpty) {
                      return const Center(
                        child: Text('No matching ACC actions.'),
                      );
                    }
                    return ListView(
                      children: [
                        for (final group in groups.entries) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                            child: Text(
                              group.key,
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                          ),
                          for (final action in group.value)
                            ListTile(
                              dense: true,
                              title: Text(action.name),
                              trailing: Text(action.label),
                              onTap: () => _choose(action),
                            ),
                        ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
