import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/providers.dart';
import '../../../core/database/app_database.dart';
import '../../../l10n/app_localizations.dart';
import '../../../app/ui/widgets.dart';
import '../domain/category_style.dart';

/// Create, edit and delete categories (FR-19). Opened from Settings.
class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => const CategoriesScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final categories = ref.watch(categoriesProvider);

    return Scaffold(
      appBar: AppBar(),
      floatingActionButton: FloatingActionButton(
        heroTag: 'categories-fab',
        tooltip: l.newCategory,
        onPressed: () => CategoryEditor.show(context),
        child: const Icon(Icons.add_rounded, size: 28),
      ),
      body: Column(children: [
        ScreenHeader(
          title: l.categoriesTitle,
          padding: const EdgeInsets.fromLTRB(20, 0, 16, 12),
        ),
        Expanded(
          child: switch (categories) {
            AsyncData(:final value) when value.isEmpty => EmptyState(
                icon: Icons.label_rounded,
                title: l.categoriesTitle,
                body: l.noCategories,
              ),
            AsyncData(:final value) => ListView(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 120),
                children: [
                  GroupedSection(children: [
                    for (final c in value)
                      InkWell(
                        onTap: () => CategoryEditor.show(context, existing: c),
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 8, 4, 8),
                          child: Row(children: [
                            CategoryTile(category: c, size: 40),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(c.name,
                                  style: Theme.of(context).textTheme.titleMedium),
                            ),
                            IconButton(
                              tooltip: l.delete,
                              icon: Icon(Icons.delete_outline_rounded,
                                  color: Theme.of(context).colorScheme.outline),
                              onPressed: () => _confirmDelete(context, ref, c),
                            ),
                          ]),
                        ),
                      ),
                  ]),
                ],
              ),
            AsyncError(:final error) => Center(child: Text('$error')),
            _ => const Center(child: CircularProgressIndicator()),
          },
        ),
      ]),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, WidgetRef ref, Category category) async {
    final l = AppLocalizations.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l.deleteCategoryTitle(category.name)),
        content: Text(l.deleteCategoryBody),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l.cancel)),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l.delete)),
        ],
      ),
    );
    if (ok == true) await ref.read(categoryRepositoryProvider).delete(category.id);
  }
}

/// Bottom sheet to create or edit a category: name, colour and icon.
class CategoryEditor extends ConsumerStatefulWidget {
  const CategoryEditor({super.key, this.existing});
  final Category? existing;

  static Future<void> show(BuildContext context, {Category? existing}) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        builder: (_) => Padding(
          padding: EdgeInsets.only(
              bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: CategoryEditor(existing: existing),
        ),
      );

  @override
  ConsumerState<CategoryEditor> createState() => _CategoryEditorState();
}

class _CategoryEditorState extends ConsumerState<CategoryEditor> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.existing?.name);
  late int _color = widget.existing == null
      ? CategoryStyle.colors.first
      : CategoryStyle.color(widget.existing!.color).toARGB32();
  late String _icon = widget.existing?.icon ?? 'other';

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final repo = ref.read(categoryRepositoryProvider);
    final existing = widget.existing;
    if (existing == null) {
      await repo.create(name: _name.text, color: _color, icon: _icon);
    } else {
      await repo.update(existing.id, name: _name.text, color: _color, icon: _icon);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = Color(_color);
    return SafeArea(
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                CategoryTile(
                    color: color, icon: CategoryStyle.icon(_icon), size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                      widget.existing == null ? l.newCategory : l.editCategory,
                      style: theme.textTheme.headlineSmall),
                ),
              ]),
              const SizedBox(height: 18),
              TextFormField(
                controller: _name,
                autofocus: widget.existing == null,
                maxLength: 60,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: l.fieldName, counterText: ''),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? l.nameRequired : null,
              ),
              SectionLabel(l.fieldColor),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final c in CategoryStyle.colors)
                    Semantics(
                      selected: c == _color,
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => setState(() => _color = c),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: Color(c),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: c == _color ? scheme.onSurface : Colors.transparent,
                              width: 2.5,
                            ),
                          ),
                          child: c == _color
                              ? const Icon(Icons.check_rounded, color: Colors.white)
                              : null,
                        ),
                      ),
                    ),
                ],
              ),
              SectionLabel(l.fieldIcon),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final entry in CategoryStyle.icons.entries)
                    Semantics(
                      selected: entry.key == _icon,
                      button: true,
                      label: entry.key,
                      child: Material(
                        color: entry.key == _icon
                            ? color.withValues(alpha: 0.16)
                            : scheme.surfaceContainer,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: entry.key == _icon ? color : Colors.transparent,
                            width: 1.5,
                          ),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
                          onTap: () => setState(() => _icon = entry.key),
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: Icon(entry.value,
                                color: entry.key == _icon
                                    ? color
                                    : scheme.onSurfaceVariant),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              FilledButton(onPressed: _save, child: Text(l.save)),
            ],
          ),
        ),
      ),
    );
  }
}
