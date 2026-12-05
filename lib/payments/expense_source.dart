class ExpenseSource {
  const ExpenseSource({
    required this.id,
    required this.name,
    required this.isBuiltIn,
    this.logoId,
  });

  final int id;
  final String name;
  final bool isBuiltIn;
  final String? logoId;
}

enum BuiltInExpenseSource {
  netflix(1, 'Netflix'),
  spotify(2, 'Spotify'),
  youtubePremium(3, 'YouTube Premium');

  const BuiltInExpenseSource(this.id, this.label);

  final int id;
  final String label;

  ExpenseSource get source =>
      ExpenseSource(id: id, name: label, isBuiltIn: true);
}

enum SourceNameProblem { blank, duplicate }

class SourceNameException implements Exception {
  const SourceNameException(this.problem);

  final SourceNameProblem problem;
}
