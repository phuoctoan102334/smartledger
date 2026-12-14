import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:smartledger/core/providers.dart';
import 'package:smartledger/core/result.dart';
import 'package:smartledger/features/category/domain/category.dart';
import 'package:smartledger/features/category/domain/category_rule.dart';
import 'package:smartledger/features/category/domain/category_rule_suggestion.dart';
import 'package:smartledger/l10n/app_localizations.dart';

class CategoryListScreen extends ConsumerStatefulWidget {
  const CategoryListScreen({super.key});

  @override
  ConsumerState<CategoryListScreen> createState() => _CategoryListScreenState();
}

class _CategoryListScreenState extends ConsumerState<CategoryListScreen> {
  late Future<Result<List<Category>>> _future;
  late Future<Result<List<CategoryRule>>> _rulesFuture;
  late Future<Result<List<CategoryRuleSuggestion>>> _suggestionsFuture;

  @override
  void initState() {
    super.initState();
    _future = _load();
    _rulesFuture = _loadRules();
    _suggestionsFuture = _loadSuggestions();
  }

  Future<Result<List<Category>>> _load() async {
    final repo = ref.read(categoryRepositoryProvider);
    final result = await repo.list(includeHidden: true);
    return result;
  }

  Future<Result<List<CategoryRule>>> _loadRules() =>
      ref.read(categoryRepositoryProvider).listRules();

  Future<Result<List<CategoryRuleSuggestion>>> _loadSuggestions() =>
      ref.read(categoryRepositoryProvider).ruleSuggestions();

  void _reloadSync() {
    _future = _load();
    _rulesFuture = _loadRules();
    _suggestionsFuture = _loadSuggestions();
    setState(() {});
  }

  String _categoryName(List<Category> categories, String id) =>
      categories.where((c) => c.id == id).map((c) => c.name).firstOrNull ?? id;

  /// BR-14: quy tắc chỉ được tạo khi người dùng bấm đồng ý đề xuất.
  Future<void> _acceptSuggestion(CategoryRuleSuggestion suggestion) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref
        .read(categoryRepositoryProvider)
        .createRule(suggestion.toInput());
    if (!mounted) return;
    if (result case Failure(:final message)) {
      messenger.showSnackBar(
        SnackBar(content: Text(message ?? l10n.loadError)),
      );
      return;
    }
    _reloadSync();
  }

  Future<void> _showForm({Category? existing}) async {
    final l10n = AppLocalizations.of(context);
    final nameController = TextEditingController(text: existing?.name ?? '');
    var kind = existing?.kind ?? CategoryKind.expense;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(existing == null ? l10n.addCategory : l10n.editCategory),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('category-name-field'),
                controller: nameController,
                autofocus: true,
                decoration: InputDecoration(labelText: l10n.categoryName),
              ),
              const SizedBox(height: 12),
              SegmentedButton<CategoryKind>(
                segments: [
                  ButtonSegment(
                    value: CategoryKind.expense,
                    label: Text(l10n.kindExpense),
                  ),
                  ButtonSegment(
                    value: CategoryKind.income,
                    label: Text(l10n.kindIncome),
                  ),
                ],
                selected: {kind},
                onSelectionChanged: (selection) =>
                    setDialogState(() => kind = selection.first),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const Key('category-save'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;

    final input = CategoryInput(name: nameController.text.trim(), kind: kind);
    final error = input.validate();
    final repo = ref.read(categoryRepositoryProvider);
    final result = error != null
        ? Failure<dynamic>(FailureCode.validation, error)
        : existing == null
        ? await repo.create(input)
        : await repo.update(existing.id, input);
    if (!mounted) return;
    if (result is Failure) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message ?? l10n.loadError)));
      return;
    }
    _reloadSync();
  }

  Future<void> _showRuleForm() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final categoryResult = await ref.read(categoryRepositoryProvider).list();
    if (!mounted) return;
    if (categoryResult case Failure(:final message)) {
      messenger.showSnackBar(
        SnackBar(content: Text(message ?? l10n.loadError)),
      );
      return;
    }
    final categories = (categoryResult as Success<List<Category>>).value;
    if (categories.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.ruleNeedCategory)));
      return;
    }

    final patternController = TextEditingController();
    var matchType = RuleMatchType.contains;
    var categoryId = categories.first.id;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(l10n.addRule),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                key: const Key('rule-pattern-field'),
                controller: patternController,
                autofocus: true,
                decoration: InputDecoration(labelText: l10n.rulePattern),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<RuleMatchType>(
                initialValue: matchType,
                key: const Key('rule-match-field'),
                decoration: InputDecoration(labelText: l10n.ruleMatchType),
                items: [
                  for (final type in RuleMatchType.values)
                    DropdownMenuItem(
                      value: type,
                      child: Text(switch (type) {
                        RuleMatchType.exact => l10n.ruleMatchExact,
                        RuleMatchType.contains => l10n.ruleMatchContains,
                        RuleMatchType.regex => l10n.ruleMatchRegex,
                      }),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => matchType = value);
                  }
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: categoryId,
                key: const Key('rule-category-field'),
                decoration: InputDecoration(labelText: l10n.ruleCategory),
                items: [
                  for (final category in categories)
                    DropdownMenuItem(
                      value: category.id,
                      child: Text(category.name),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => categoryId = value);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              key: const Key('rule-save'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.save),
            ),
          ],
        ),
      ),
    );
    if (saved != true || !mounted) return;

    final input = CategoryRuleInput(
      pattern: patternController.text,
      matchType: matchType,
      categoryId: categoryId,
    );
    final result = await ref.read(categoryRepositoryProvider).createRule(input);
    if (!mounted) return;
    if (result case Failure(:final message)) {
      messenger.showSnackBar(SnackBar(content: Text(message ?? l10n.loadError)));
      return;
    }
    _reloadSync();
  }

  Future<void> _deleteRule(String id) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref.read(categoryRepositoryProvider).deleteRule(id);
    if (!mounted) return;
    if (result case Failure(:final message)) {
      messenger.showSnackBar(SnackBar(content: Text(message ?? l10n.loadError)));
      return;
    }
    _reloadSync();
  }

  Future<void> _confirmDelete(Category category) async {
    final l10n = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.deleteCategoryTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            key: const Key('confirm-delete-category'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.delete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final result = await ref
        .read(categoryRepositoryProvider)
        .softDelete(category.id);
    if (!mounted) return;
    if (result is Failure) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result.message ?? l10n.loadError)));
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(l10n.deletedCategory)));
    _reloadSync();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navCategories),
        actions: [
          IconButton(
            key: const Key('add-rule'),
            tooltip: l10n.addRule,
            icon: const Icon(Icons.rule_outlined),
            onPressed: _showRuleForm,
          ),
          IconButton(
            key: const Key('add-category'),
            tooltip: l10n.addCategory,
            icon: const Icon(Icons.add),
            onPressed: () => _showForm(),
          ),
        ],
      ),
      body: FutureBuilder<Result<List<Category>>>(
        future: _future,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null ||
              snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (data case Failure(:final message)) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(message ?? l10n.loadError),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: _reloadSync,
                    child: Text('Thử lại'),
                  ),
                ],
              ),
            );
          }
          final categories = (data as Success<List<Category>>).value;
          if (categories.isEmpty) {
            return Center(
              child: Text(
                l10n.emptyCategories,
                key: const Key('empty-categories'),
              ),
            );
          }
          return FutureBuilder<Result<List<CategoryRule>>>(
            future: _rulesFuture,
            builder: (context, ruleSnapshot) {
              final rules = ruleSnapshot.data is Success<List<CategoryRule>>
                  ? (ruleSnapshot.data as Success<List<CategoryRule>>).value
                  : <CategoryRule>[];
              return FutureBuilder<Result<List<CategoryRuleSuggestion>>>(
                future: _suggestionsFuture,
                builder: (context, suggestionSnapshot) {
                  final suggestions =
                      suggestionSnapshot.data
                              is Success<List<CategoryRuleSuggestion>>
                          ? (suggestionSnapshot.data
                                  as Success<List<CategoryRuleSuggestion>>)
                              .value
                          : <CategoryRuleSuggestion>[];
                  final suggestionTiles = <Widget>[
                    if (suggestions.isNotEmpty)
                      ListTile(
                        key: const Key('rule-suggestions-section'),
                        title: Text(l10n.ruleSuggestionsTitle),
                      ),
                    for (var i = 0; i < suggestions.length; i++)
                      ListTile(
                        key: ValueKey(
                          'rule-suggestion-${suggestions[i].merchant}',
                        ),
                        title: Text(suggestions[i].merchant),
                        subtitle: Text(
                          '${l10n.ruleSuggestionCount(suggestions[i].count)} · '
                          '${_categoryName(categories, suggestions[i].categoryId)}',
                        ),
                        trailing: TextButton(
                          key: ValueKey('rule-suggestion-accept-$i'),
                          onPressed: () => _acceptSuggestion(suggestions[i]),
                          child: Text(l10n.ruleSuggestionAccept),
                        ),
                      ),
                  ];
                  return ListView(
                    children: [
                      ...suggestionTiles,
              for (final category in categories)
                ListTile(
                  key: ValueKey('category-${category.id}'),
                  leading: category.isDefault
                      ? const Icon(Icons.lock_outline)
                      : CircleAvatar(
                          child: Text(
                            category.name.isEmpty
                                ? '?'
                                : category.name[0].toUpperCase(),
                          ),
                        ),
                  title: Text(category.name),
                  subtitle: Text(
                    category.kind == CategoryKind.income
                        ? l10n.kindIncome
                        : l10n.kindExpense,
                  ),
                  trailing: category.isDefault
                      ? Tooltip(
                          message: l10n.defaultBadge,
                          child: const Icon(Icons.workspace_premium_outlined),
                        )
                      : PopupMenuButton<String>(
                          key: ValueKey('category-menu-${category.id}'),
                          icon: const Icon(Icons.more_vert),
                          itemBuilder: (context) => [
                            PopupMenuItem(
                              value: 'edit',
                              child: Text(l10n.edit),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(l10n.delete),
                            ),
                          ],
                          onSelected: (value) async {
                            if (value == 'edit') {
                              await _showForm(existing: category);
                            } else {
                              await _confirmDelete(category);
                            }
                          },
                        ),
                  onTap: category.isDefault
                      ? null
                      : () => _showForm(existing: category),
                ),
              ListTile(
                key: const Key('category-rules-section'),
                title: Text(l10n.categoryRulesTitle),
              ),
              for (final rule in rules)
                ListTile(
                  key: ValueKey('category-rule-${rule.id}'),
                  title: Text(rule.pattern),
                  subtitle: Text(
                    '${rule.matchType.dbValue} · ${rule.categoryId}',
                  ),
                  trailing: IconButton(
                    key: ValueKey('category-rule-delete-${rule.id}'),
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _deleteRule(rule.id),
                  ),
                ),
                    ],
                  );
                },
              );
            },
          );
        },
      ),
    );
  }
}
