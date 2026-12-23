import 'package:flutter/material.dart';

import '../data/content.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

const _allTitle = 'Alles';

/// Reference of every sign, lamp and gesture: browse by category or search.
class SignCatalogScreen extends StatefulWidget {
  const SignCatalogScreen({super.key, this.category});

  /// Shown first; all categories when null or unknown.
  final String? category;

  @override
  State<SignCatalogScreen> createState() => _SignCatalogScreenState();
}

class _SignCatalogScreenState extends State<SignCatalogScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  late final Content _content = AppScope.read(context).content;
  late final Map<String, List<SignInfo>> _byCategory = _group(_content.signs.values);
  late String? _category = _byCategory.containsKey(widget.category) ? widget.category : null;

  /// The signs worth practising first, the variants after them.
  static Map<String, List<SignInfo>> _group(Iterable<SignInfo> signs) {
    final groups = <String, List<SignInfo>>{};
    for (final trainer in [true, false]) {
      for (final s in signs) {
        if (s.trainer == trainer) (groups[s.category] ??= []).add(s);
      }
    }
    return groups;
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _toTop() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _pickCategory(String? category) {
    setState(() => _category = category);
    _toTop();
  }

  @override
  Widget build(BuildContext context) {
    final c = RoadColors.of(context);
    final searching = _search.text.trim().isNotEmpty;
    // A search always covers everything: you look something up because you do
    // not know where it belongs.
    final groups = searching
        ? _group(findSigns(_content.signs.values, _search.text))
        : {
            for (final e in _byCategory.entries)
              if (_category == null || e.key == _category) e.key: e.value,
          };
    final rows = <Object>[
      for (final e in groups.entries) ...[if (searching || _category == null) e.key, ...e.value],
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bordenboek', style: TextStyle(fontWeight: FontWeight.w800)),
        backgroundColor: Theme.of(context).colorScheme.surface,
      ),
      body: SafeArea(
        top: false,
        child: Centered(
          child: CustomScrollView(
            controller: _scroll,
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  child: TextField(
                    controller: _search,
                    onChanged: (_) {
                      setState(() {});
                      _toTop();
                    },
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      labelText: 'Zoek op betekenis of code',
                      labelStyle: TextStyle(color: c.muted),
                      prefixIcon: Icon(Icons.search, color: c.muted),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Zoekopdracht wissen',
                              icon: Icon(Icons.close, color: c.muted),
                              onPressed: () {
                                _search.clear();
                                setState(() {});
                                _toTop();
                              },
                            ),
                      filled: true,
                      fillColor: c.card,
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: c.control),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: Theme.of(context).colorScheme.primary, width: 2.5),
                      ),
                    ),
                  ),
                ),
              ),
              if (!searching)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _CategoryPicker(categories: _byCategory.keys, selected: _category, onPicked: _pickCategory),
                  ),
                ),
              if (rows.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
                    child: Semantics(
                      liveRegion: true,
                      child: Text(
                        'Niets gevonden. Probeer een ander woord, zoals ‘fiets’ of ‘B6’.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    ),
                  ),
                ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, searching || _category == null ? 0 : 14, 16, 24),
                sliver: SliverList.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) => switch (rows[i]) {
                    final SignInfo sign => _SignRow(sign, key: ValueKey(sign.code)),
                    final String title => _Heading(title),
                    _ => null,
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

/// Every word of [query] has to occur; a query that is a code comes out on top.
List<SignInfo> findSigns(Iterable<SignInfo> signs, String query) {
  final words = query.toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  final exact = <SignInfo>[], rest = <SignInfo>[];
  for (final s in signs) {
    if (s.code.toLowerCase() == words.join('-')) {
      exact.add(s);
      continue;
    }
    final text = '${s.code} ${s.short} ${s.name} ${s.look} ${s.category}'.toLowerCase();
    if (words.every(text.contains)) rest.add(s);
  }
  return [...exact, ...rest];
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
    child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleLarge)),
  );
}

class _CategoryPicker extends StatelessWidget {
  const _CategoryPicker({required this.categories, required this.selected, required this.onPicked});
  final Iterable<String> categories;
  final String? selected;
  final ValueChanged<String?> onPicked;

  Future<void> _open(BuildContext context) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          for (final name in [_allTitle, ...categories])
            ListTile(
              title: Text(name, style: Theme.of(context).textTheme.titleMedium),
              selected: name == (selected ?? _allTitle),
              trailing: name == (selected ?? _allTitle) ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, name),
            ),
        ],
      ),
    );
    if (picked != null) onPicked(picked == _allTitle ? null : picked);
  }

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      label: 'Categorie',
      child: RoadCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        onTap: () => _open(context),
        child: Row(
          children: [
            Expanded(child: Text(selected ?? _allTitle, style: Theme.of(context).textTheme.titleMedium)),
            Icon(Icons.expand_more, color: RoadColors.of(context).muted),
          ],
        ),
      ),
    ),
  );
}

class _SignRow extends StatelessWidget {
  const _SignRow(this.sign, {super.key});
  final SignInfo sign;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: MergeSemantics(
        child: RoadCard(
          padding: const EdgeInsets.all(12),
          onTap: () => showSign(context, sign),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: SignPlate(padding: const EdgeInsets.all(7), radius: 12, child: SignImage(sign.code, size: 64)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(sign.short, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 3),
                    Text(sign.hint, style: text.bodyMedium?.copyWith(color: RoadColors.of(context).muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> showSign(BuildContext context, SignInfo sign) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _SignSheet(sign),
);

class _SignSheet extends StatefulWidget {
  const _SignSheet(this.sign);
  final SignInfo sign;

  @override
  State<_SignSheet> createState() => _SignSheetState();
}

class _SignSheetState extends State<_SignSheet> {
  late SignInfo _sign = widget.sign;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = RoadColors.of(context).muted;
    final signs = AppScope.read(context).content.signs;
    final similar = [for (final code in _sign.confusedWith) ?signs[code]];
    return SingleChildScrollView(
      key: ValueKey(_sign.code),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Center(
            child: SignPlate(child: SignImage(_sign.code, size: 180, label: _sign.look)),
          ),
          const SizedBox(height: 16),
          Semantics(header: true, child: Text(_sign.short, style: text.titleLarge)),
          const SizedBox(height: 6),
          Text(_sign.hint, style: text.bodyLarge),
          const SizedBox(height: 16),
          if (_sign.source case final source?) ...[
            Text('Officiële tekst', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text('${_sign.name}.', style: text.bodyMedium),
            Text(source, style: text.bodySmall?.copyWith(color: muted)),
          ] else if (_sign.kind == 'bord')
            Text('${_sign.name}.', style: text.bodyMedium?.copyWith(color: muted)),
          if (similar.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Niet verwarren met', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            for (final s in similar)
              MergeSemantics(
                child: Semantics(
                  button: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _sign = s),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          ExcludeSemantics(
                            child: SignPlate(
                              padding: const EdgeInsets.all(5),
                              radius: 10,
                              child: SignImage(s.code, size: 44),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(s.short, style: text.titleMedium)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
