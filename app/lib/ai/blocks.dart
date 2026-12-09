/// What a reply is made of. The real model will emit these as JSON;
/// the server's show_answer tool sends them as JSON.
sealed class Block {
  const Block();
}

class TextBlock extends Block {
  const TextBlock(this.text);
  final String text;
}

enum StepKind { start, stop, transit, end, done, current, waiting }

class StepData {
  const StepData(this.time, this.title, {this.detail, this.kind = StepKind.stop, this.line});
  final String time, title;
  final String? detail, line;
  final StepKind kind;
}

class StepsBlock extends Block {
  const StepsBlock(this.steps);
  final List<StepData> steps;
}

enum RowIcon { place, calendar, clock, mail, file, pc, bus, star }

class RowData {
  const RowData(this.icon, this.title, this.subtitle, {this.value, this.button});
  final RowIcon icon;
  final String title, subtitle;
  final String? value, button;
}

class RowsBlock extends Block {
  const RowsBlock(this.rows);
  final List<RowData> rows;
}

class GradeRow {
  const GradeRow(this.subject, this.marks, this.average, {this.isNew = false});
  final String subject, marks, average;
  final bool isNew;
}

class TableBlock extends Block {
  const TableBlock(this.title, this.rows);
  final String title;
  final List<GradeRow> rows;
}

class StatBlock extends Block {
  const StatBlock(this.label, this.value, this.note);
  final String label, value, note;
}

class ApprovalBlock extends Block {
  const ApprovalBlock(this.title, this.detail, {required this.yes, required this.no, required this.doneText});
  final String title, detail, yes, no, doneText;
}

class ReminderBlock extends Block {
  const ReminderBlock(this.month, this.day, this.title, this.subtitle);
  final String month, day, title, subtitle;
}

enum ActionKind { primary, needsYou, secondary }

class ActionData {
  const ActionData(this.label, {this.kind = ActionKind.secondary, this.send, this.toast});
  final String label;
  final ActionKind kind;

  /// Tapping sends this as the next message...
  final String? send;

  /// ...or just confirms with this.
  final String? toast;
}

class ActionsBlock extends Block {
  const ActionsBlock(this.actions);
  final List<ActionData> actions;
}

class LearnedBlock extends Block {
  const LearnedBlock(this.fact);
  final String fact;
}

class SourcesBlock extends Block {
  const SourcesBlock(this.sources);
  final List<(String letter, String name, String meta)> sources;
}

/// How Duou's face looks. Thinking is shown while working; the answer picks one of the others.
enum Mood { neutral, thinking, question, happy, sad }

/// One finished answer, as the server's show_answer sends it.
class Answer {
  const Answer({
    required this.done,
    required this.headline,
    this.recall,
    this.blocks = const [],
    this.thread,
    this.mood = Mood.neutral,
  });

  /// The collapsed trail summary, like "Checked live times for bus 8".
  final String done;

  /// "Picking up from Tuesday: Dinner on Friday", when a past thread was used.
  final String? recall;
  final String headline;
  final List<Block> blocks;

  /// (title, summary, loose end): the topic this chat files under in "On my mind".
  final (String, String, String?)? thread;
  final Mood mood;
}
