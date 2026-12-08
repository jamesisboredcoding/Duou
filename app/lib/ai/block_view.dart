import 'package:material_ui/material_ui.dart';

import '../components.dart';
import '../theme.dart';
import 'blocks.dart';

/// Renders one model-produced block with the shared components.
class BlockView extends StatelessWidget {
  const BlockView(this.block, {super.key, required this.onSend});
  final Block block;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) => switch (block) {
        TextBlock(:final text) => Text(text, style: body(15, color: C.body)),
        StepsBlock(:final steps) => CardBox(child: StepList(steps)),
        RowsBlock(:final rows) => SectionCard(children: [
            for (final r in rows)
              RowTile(
                icon: rowIcon(r.icon),
                title: r.title,
                subtitle: r.subtitle,
                trailing: r.button != null
                    ? DButton(r.button!, onTap: () => toast(context, 'Opening ${r.button!.toLowerCase()}…'))
                    : r.value != null
                        ? valueText(r.value!)
                        : null,
              ),
          ]),
        TableBlock(:final title, :final rows) => GradeTable(title, rows),
        StatBlock(:final label, :final value, :final note) => StatCard(label, value, note),
        ApprovalBlock() => ApprovalCard(block as ApprovalBlock),
        ReminderBlock(:final month, :final day, :final title, :final subtitle) => CardBox(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              DateTile(month, day),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: display(20)),
                  Text(subtitle, style: body(14, color: C.muted)),
                ]),
              ),
            ]),
          ),
        ActionsBlock(:final actions) => Wrap(spacing: 8, runSpacing: 8, children: [
            for (final a in actions)
              DButton(a.label, kind: a.kind, onTap: () {
                if (a.send != null) onSend(a.send!);
                if (a.toast != null) toast(context, a.toast!);
              }),
          ]),
        LearnedBlock(:final fact) => Align(alignment: Alignment.centerLeft, child: LearnedChip(fact)),
        SourcesBlock(:final sources) => Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (l, n, m) in sources) SourcePill(l, n, m),
          ]),
      };
}
