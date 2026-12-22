// Strona przeglądarki: pola, przełączniki, menu, arkusz, okno, dymek i karta.
import 'package:material_ui/material_ui.dart';
import 'package:rc_ui/rc_ui.dart';

/// Pokaz komponentów WYG-09 i WYG-10.
class PolaMenuDemo extends StatefulWidget {
  const PolaMenuDemo({super.key});

  @override
  State<PolaMenuDemo> createState() => _PolaMenuDemoState();
}

class _PolaMenuDemoState extends State<PolaMenuDemo> {
  bool _toggle = true;
  bool? _checkbox = false;
  String _last = '—';

  static const _sections = [
    RcMenuSection<String>(
      title: 'Create new',
      items: [
        RcMenuItem(value: 'channel', label: 'Channel', icon: Icons.tag),
        RcMenuItem(
          value: 'discussion',
          label: 'Discussion',
          icon: Icons.forum_outlined,
        ),
        RcMenuItem(
          value: 'team',
          label: 'Team',
          icon: Icons.groups_outlined,
          enabled: false,
        ),
      ],
    ),
    RcMenuSection<String>(
      items: [
        RcMenuItem(
          value: 'delete',
          label: 'Delete',
          icon: Icons.delete_outline,
          danger: true,
        ),
      ],
    ),
  ];

  Future<void> _openMenu(BuildContext context) async {
    final value = await showRcMenu<String>(
      context: context,
      sections: _sections,
      semanticLabel: 'Menu',
    );
    if (value != null && mounted) setState(() => _last = value);
  }

  Future<void> _openSheet(BuildContext context) => showRcActionSheet<void>(
    context: context,
    semanticLabel: 'Sheet',
    builder: (context) => Padding(
      padding: EdgeInsets.all(RcMetrics.of(context).spacing(16)),
      child: const Text('Action sheet content'),
    ),
  );

  Future<void> _openModal(BuildContext context) => showRcModal<void>(
    context: context,
    builder: (context) => RcModal(
      title: 'Create channel',
      closeLabel: 'Close',
      actions: [
        RcButton(
          variant: RcButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        RcButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Create'),
        ),
      ],
      child: const RcTextField(label: 'Name', isRequired: true),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final m = RcMetrics.of(context);
    final gap = SizedBox(height: m.spacing(12));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: m.modalWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const RcTextField(
                label: 'Name',
                placeholder: 'Placeholder',
                description: 'Hint text',
                isRequired: true,
              ),
              gap,
              const RcTextField(
                label: 'Email',
                errorText: 'Invalid email',
                keyboardType: TextInputType.emailAddress,
              ),
              gap,
              const RcSearchField(clearLabel: 'Clear', placeholder: 'Search'),
              gap,
              const RcPasswordField(
                label: 'Password',
                showLabel: 'Show password',
                hideLabel: 'Hide password',
              ),
            ],
          ),
        ),
        gap,
        Wrap(
          spacing: m.spacing(16),
          runSpacing: m.spacing(8),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            RcToggle(
              value: _toggle,
              semanticLabel: 'Toggle',
              onChanged: (v) => setState(() => _toggle = v),
            ),
            const RcToggle(value: false, onChanged: null),
            RcCheckbox(
              value: _checkbox,
              tristate: true,
              label: const Text('Checkbox'),
              onChanged: (v) => setState(() => _checkbox = v),
            ),
          ],
        ),
        gap,
        Wrap(
          spacing: m.spacing(8),
          runSpacing: m.spacing(8),
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Builder(
              builder: (context) => RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: () => _openMenu(context),
                child: const Text('Menu'),
              ),
            ),
            RcButton(
              variant: RcButtonVariant.secondary,
              onPressed: () => _openSheet(context),
              child: const Text('Action sheet'),
            ),
            RcButton(
              variant: RcButtonVariant.secondary,
              onPressed: () => _openModal(context),
              child: const Text('Modal'),
            ),
            RcTooltip(
              message: 'Tooltip text',
              child: RcButton(
                variant: RcButtonVariant.secondary,
                onPressed: () {},
                child: const Text('Tooltip'),
              ),
            ),
            Text('Selected: $_last'),
          ],
        ),
        gap,
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: m.modalWidth),
          child: RcCard(
            title: const Text('Create channels'),
            body: const Text(
              'Create a public channel that new workspace members can join.',
            ),
            footer: RcButton(
              variant: RcButtonVariant.secondary,
              onPressed: () {},
              child: const Text('Create'),
            ),
          ),
        ),
      ],
    );
  }
}
